import 'package:flutter/foundation.dart';

import '../../../components/codec/fap/api_version.dart';
import '../../../services/http/app_http.dart';
import '../../../services/logging.dart';

/// Where the DONNY BOY build server publishes the list of apps it compiled.
///
/// The build server takes apps from compatible sources - the official Flipper
/// catalog, all-the-plugins, flipperzero-good-faps and the firmware forks that
/// carry external apps - and compiles each one against the SDK of the latest
/// DONNY BOY CZ release. Only apps whose licence allows redistribution and that
/// actually build for that API end up here. Some are compiled unchanged, others
/// with their texts translated; the index marks those with `language`.
const String kDonnyAppsIndexUrl =
    'https://raw.githubusercontent.com/luciferbelzebob3-afk/'
    'DONNYBOYCZ-BUILD-SERVER/main/distribution/donny-apps.json';

/// The only place a build-server FAP may come from: a release asset of the
/// build server repository. Compared case-insensitively because GitHub is.
const String kDonnyAppsDownloadPrefix =
    '/luciferbelzebob3-afk/donnyboycz-build-server/releases/download/';

const Duration _kIndexTtl = Duration(hours: 6);

/// Whether a Flipper with [deviceApi] loads a FAP built against [built]: the
/// same major version and a minor at least as new, which is the rule the
/// firmware's loader applies. Either one unknown is not a reason to hide an
/// app.
bool apiServesDevice({required String? built, required String? deviceApi}) {
  final device = parseApi(deviceApi);
  final app = parseApi(built);
  if (device == null || app == null) return true;
  return device.$1 == app.$1 && device.$2 >= app.$2;
}

class DonnyAppEntry {
  const DonnyAppEntry({
    required this.appId,
    required this.name,
    required this.version,
    required this.category,
    required this.description,
    required this.author,
    required this.repository,
    required this.license,
    required this.source,
    required this.downloadUrl,
    required this.sha256,
    required this.size,
    required this.updatedAt,
    required this.language,
  });

  final String appId;
  final String name;
  final String version;

  /// The build server's category key: `games`, `gpio`, `subghz`… - the icon
  /// names of the bundled category list.
  final String category;
  final String description;
  final String author;

  /// `owner/repo` the app was compiled from.
  final String repository;
  final String? license;

  /// Which collection listed it: `official`, `unleashed`, `good-faps`…
  final String source;
  final String downloadUrl;
  final String sha256;
  final int? size;

  /// Seconds since the epoch, or null when the build server did not know.
  final int? updatedAt;

  /// The language the app's texts were translated to, or null for an app
  /// compiled as its author wrote it.
  final String? language;

  bool get isCzech => language == 'cs';

  String get displayName => name.isNotEmpty ? name : appId;

  /// Reads one entry, or returns null for one that cannot be installed
  /// safely: no id, a download that is not a build server release asset, or
  /// no SHA-256 to check the bytes against.
  static DonnyAppEntry? tryParse(Object? raw) {
    if (raw is! Map) return null;
    String text(String key) {
      final value = raw[key];
      return value is String ? value.trim() : '';
    }

    final appId = text('id');
    if (!RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(appId)) return null;
    final url = text('download_url');
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        !uri.path.toLowerCase().startsWith(kDonnyAppsDownloadPrefix) ||
        !uri.path.endsWith('.fap')) {
      return null;
    }
    final hash = text('sha256').toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) return null;
    final size = raw['size'];
    final updated = raw['updated_at'];
    final license = text('license');
    final language = text('language').toLowerCase();
    return DonnyAppEntry(
      appId: appId,
      name: text('name'),
      version: text('version'),
      category: text('category').toLowerCase(),
      description: text('description'),
      author: text('author'),
      repository: text('repository'),
      license: license.isEmpty ? null : license,
      source: text('source'),
      downloadUrl: url,
      sha256: hash,
      size: size is num && size > 0 ? size.toInt() : null,
      updatedAt: updated is num && updated > 0 ? updated.toInt() : null,
      language: language.isEmpty ? null : language,
    );
  }
}

class DonnyAppsIndex {
  const DonnyAppsIndex({
    required this.firmware,
    required this.api,
    required this.target,
    required this.entries,
  });

  /// The DONNY BOY CZ release whose SDK the apps were compiled against.
  final String firmware;
  final String api;
  final String target;
  final List<DonnyAppEntry> entries;

  (int, int)? get apiVersion => parseApi(api);

  /// Whether a Flipper with [deviceApi] on [deviceTarget] loads the apps.
  bool servesDevice({String? deviceApi, String? deviceTarget}) {
    if (deviceTarget != null &&
        deviceTarget.isNotEmpty &&
        target.isNotEmpty &&
        deviceTarget != target) {
      return false;
    }
    return apiServesDevice(built: api, deviceApi: deviceApi);
  }

  /// Reads the index entry by entry and names what it skipped, rather than
  /// losing the whole list to one bad row (ADR 0005).
  static DonnyAppsIndex? parse(Object? body) {
    if (body is! Map) return null;
    final apps = body['applications'];
    if (apps is! List) return null;
    final entries = <DonnyAppEntry>[];
    final seen = <String>{};
    var dropped = 0;
    for (final raw in apps) {
      final entry = DonnyAppEntry.tryParse(raw);
      if (entry == null || !seen.add(entry.appId)) {
        dropped++;
        continue;
      }
      entries.add(entry);
    }
    if (dropped > 0) {
      LogService.warn(
        '[DonnyApps] dropped $dropped of ${apps.length} applications',
      );
    }
    String text(String key) {
      final value = body[key];
      return value is String ? value.trim() : (value?.toString() ?? '');
    }

    return DonnyAppsIndex(
      firmware: text('firmware'),
      api: text('api'),
      target: text('target'),
      entries: List.unmodifiable(entries),
    );
  }
}

/// The DONNY BOY build server's half of the merged catalog.
class DonnyAppsSource extends ChangeNotifier {
  DonnyAppsSource({Future<Object?> Function()? fetch})
    : _fetch = fetch ?? _fetchIndex;

  final Future<Object?> Function() _fetch;

  DonnyAppsIndex? _index;
  final Map<String, DonnyAppEntry> _byAppId = {};
  bool _loading = false;
  bool _failed = false;
  Future<void>? _inFlight;

  DonnyAppsIndex? get index => _index;
  bool get loading => _loading;

  /// The last fetch failed. The list then keeps what it had, which may be
  /// nothing - and nothing must not read as "the build server has no apps".
  bool get failed => _failed;
  List<DonnyAppEntry> get entries => _index?.entries ?? const [];
  DonnyAppEntry? entryFor(String appId) =>
      appId.isEmpty ? null : _byAppId[appId];

  static Future<Object?> _fetchIndex() =>
      AppHttp.getJsonCached(Uri.parse(kDonnyAppsIndexUrl), ttl: _kIndexTtl);

  Future<void> ensureLoaded() => _inFlight ??= _load().whenComplete(() {
    _inFlight = null;
  });

  Future<void> _load() async {
    _loading = true;
    notifyListeners();
    try {
      final parsed = DonnyAppsIndex.parse(await _fetch());
      if (parsed == null) {
        _failed = true;
        LogService.warn('[DonnyApps] index is not a catalog');
        return;
      }
      _failed = false;
      _index = parsed;
      _byAppId
        ..clear()
        ..addEntries(parsed.entries.map((e) => MapEntry(e.appId, e)));
      LogService.info(
        '[DonnyApps] ${parsed.firmware} api ${parsed.api}: '
        '${parsed.entries.length} apps',
      );
    } catch (e) {
      _failed = true;
      LogService.warn('[DonnyApps] index download failed: $e');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
