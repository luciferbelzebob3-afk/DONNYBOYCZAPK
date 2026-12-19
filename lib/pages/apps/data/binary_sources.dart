import '../../../services/localization/l10n.dart';

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../services/http/app_http.dart';
import 'atp/atp_index.dart';
import 'atp/atp_source.dart';
import 'catalog_api.dart';
import 'catalog_context.dart';
import 'donny_apps_source.dart';
import 'models/card.dart';

enum BinaryStage { queued, download, build }

typedef BinaryProgress = void Function(BinaryStage stage, double progress);

abstract class AppBinarySource {
  Future<List<int>> fetch(
    AppCard card, {
    required AppCurrentVersion version,
    required BinaryProgress onProgress,
    required bool Function() isCancelled,
  });

  String buildApi(AppCard card, AppCurrentVersion version);

  Future<String> iconBase64(AppCard card, AppCurrentVersion version);
}

class CatalogBinarySource implements AppBinarySource {
  CatalogBinarySource({required this.api, required this.catalog});

  final AppsCatalogApi api;
  final CatalogContext catalog;

  @override
  String buildApi(AppCard card, AppCurrentVersion version) =>
      version.currentBuild?.sdk?.api ?? api.api ?? '';

  @override
  Future<String> iconBase64(AppCard card, AppCurrentVersion version) async {
    if (version.iconUri.isEmpty) return '';
    try {
      return base64Encode(await AppHttp.getBytes(Uri.parse(version.iconUri)));
    } catch (_) {
      return '';
    }
  }

  @override
  Future<List<int>> fetch(
    AppCard card, {
    required AppCurrentVersion version,
    required BinaryProgress onProgress,
    required bool Function() isCancelled,
  }) async {
    // Original compatible binary only; no source build fallback.
    void report(int received, int? total) {
      if (total == null || total <= 0) return;
      onProgress(BinaryStage.download, received / total);
    }

    try {
      return await api.fetchFapBuild(version.id, onProgress: report);
    } on AppHttpException catch (e) {
      if (e.statusCode != 404) rethrow;
      final appApi = await _appApi(card, version);
      final canFallback = appApi.isNotEmpty && appApi != api.api;
      if (canFallback && catalog.apiFallbackEnabled && appApi == api.api) {
        return api.fetchFapBuild(
          version.id,
          onProgress: report,
          apiOverride: appApi,
        );
      }
      throw StateError(
        canFallback
            ? l10n.appsErrorApiMismatch(appApi, api.api ?? '?')
            : l10n.appsErrorNoBuild(api.api ?? '?'),
      );
    }
  }

  Future<String> _appApi(AppCard card, AppCurrentVersion version) async {
    final known = version.currentBuild?.sdk?.api ?? '';
    if (known.isNotEmpty) return known;
    try {
      final detail = await api.fetchApp(card.alias);
      return detail.card.currentVersion?.currentBuild?.sdk?.api ?? '';
    } catch (_) {
      return '';
    }
  }
}

class AtpBinarySource implements AppBinarySource {
  AtpBinarySource(this.source);

  final AtpSource source;

  @override
  String buildApi(AppCard card, AppCurrentVersion version) =>
      source.block?.api ?? '';

  @override
  Future<String> iconBase64(AppCard card, AppCurrentVersion version) async =>
      source.entryFor(card.alias)?.iconBase64 ?? '';

  @override
  Future<List<int>> fetch(
    AppCard card, {
    required AppCurrentVersion version,
    required BinaryProgress onProgress,
    required bool Function() isCancelled,
  }) async {
    final entry = source.entryFor(card.alias);
    if (entry == null) {
      throw StateError(l10n.appsErrorNotInPack(card.alias));
    }
    final url = source.block?.urlFor(entry);
    if (url == null || url.isEmpty) {
      throw StateError(l10n.appsErrorNoPackArchive(entry.pack));
    }
    final bytes = await AtpArchive.instance.fetchFap(
      entry,
      url,
      tag: source.tag,
      onProgress: (received, total) {
        if (total == null || total <= 0) return;
        onProgress(BinaryStage.download, received / total);
      },
    );
    _verify(entry, bytes);
    return bytes;
  }

  void _verify(AtpEntry entry, List<int> bytes) {
    if (entry.size > 0 && bytes.length != entry.size) {
      throw StateError(
        '${entry.appId}.fap is ${bytes.length} bytes, index says ${entry.size}',
      );
    }
    if (entry.md5.isEmpty) return;
    final actual = md5.convert(bytes).toString().toLowerCase();
    if (actual != entry.md5) {
      throw StateError(
        '${entry.appId}.fap md5 $actual, index says ${entry.md5}',
      );
    }
  }
}

/// FAPs the DONNY BOY build server compiled, downloaded from its releases and
/// checked against the SHA-256 its index published before they go anywhere
/// near the Flipper.
class DonnyBinarySource implements AppBinarySource {
  DonnyBinarySource(this.source);

  final DonnyAppsSource source;

  @override
  String buildApi(AppCard card, AppCurrentVersion version) =>
      source.index?.api ?? version.currentBuild?.sdk?.api ?? '';

  /// The icon travels inside the FAP, and the install engine reads it from
  /// there once the bytes arrive.
  @override
  Future<String> iconBase64(AppCard card, AppCurrentVersion version) async =>
      '';

  @override
  Future<List<int>> fetch(
    AppCard card, {
    required AppCurrentVersion version,
    required BinaryProgress onProgress,
    required bool Function() isCancelled,
  }) async {
    await source.ensureLoaded();
    final entry = source.entryFor(card.alias);
    if (entry == null) {
      throw StateError(l10n.appsErrorNotOnBuildServer(card.alias));
    }
    final bytes = await AppHttp.getBytes(
      Uri.parse(entry.downloadUrl),
      onProgress: (received, total) {
        final expected = total ?? entry.size;
        if (expected == null || expected <= 0) return;
        onProgress(BinaryStage.download, received / expected);
      },
    );
    verifyDonnyFap(entry, bytes);
    return bytes;
  }
}

/// Throws unless [bytes] are exactly the FAP the build server published.
void verifyDonnyFap(DonnyAppEntry entry, List<int> bytes) {
  final size = entry.size;
  if (size != null && bytes.length != size) {
    throw StateError(
      '${entry.appId}.fap is ${bytes.length} bytes, index says $size',
    );
  }
  final actual = sha256.convert(bytes).toString();
  if (actual != entry.sha256) {
    throw StateError(l10n.appsErrorChecksum(entry.appId));
  }
}

class AppSourceRegistry {
  AppSourceRegistry({
    required this.catalog,
    required this.atp,
    required this.donny,
  });

  final CatalogBinarySource catalog;
  final AtpBinarySource atp;
  final DonnyBinarySource donny;

  AppBinarySource forCard(AppCard card) {
    if (card.isDonny) return donny;
    return card.isAtp ? atp : catalog;
  }

  String? installDir(String alias) => atp.source.entryFor(alias)?.installDir;
}
