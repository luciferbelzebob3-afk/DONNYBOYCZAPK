import '../atp/atp_index.dart';
import '../donny_apps_source.dart';

const String kAtpUidPrefix = 'atp:';

/// Apps compiled by the DONNY BOY build server.
const String kDonnyUidPrefix = 'donny:';

class AppSdk {
  final String id;
  final String name;
  final String target;
  final String api;
  final bool isLatestRelease;

  const AppSdk({
    required this.id,
    required this.name,
    required this.target,
    required this.api,
    required this.isLatestRelease,
  });

  factory AppSdk.fromJson(Map<String, dynamic> json) {
    return AppSdk(
      id: (json['id'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      target: (json['target'] ?? '') as String,
      api: (json['api'] ?? '').toString(),
      isLatestRelease: (json['is_latest_release'] ?? false) as bool,
    );
  }
}

class AppBuild {
  final String id;
  final AppSdk? sdk;

  const AppBuild({required this.id, this.sdk});

  factory AppBuild.fromJson(Map<String, dynamic> json) {
    return AppBuild(
      id: (json['id'] ?? '') as String,
      sdk: json['sdk'] is Map<String, dynamic>
          ? AppSdk.fromJson(json['sdk'] as Map<String, dynamic>)
          : null,
    );
  }
}

class AppCurrentVersion {
  final String id;
  final String name;
  final String version;
  final String shortDescription;
  final String iconUri;
  final List<String> screenshots;
  final AppBuild? currentBuild;

  const AppCurrentVersion({
    required this.id,
    required this.name,
    required this.version,
    required this.shortDescription,
    required this.iconUri,
    required this.screenshots,
    this.currentBuild,
  });

  factory AppCurrentVersion.fromJson(Map<String, dynamic> json) {
    final shots =
        (json['screenshots'] as List?)?.whereType<String>().toList(
          growable: false,
        ) ??
        const <String>[];
    return AppCurrentVersion(
      id: (json['id'] ?? json['_id'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      version: (json['version'] ?? '') as String,
      shortDescription: (json['short_description'] ?? '') as String,
      iconUri: (json['icon_uri'] ?? '') as String,
      screenshots: shots,
      currentBuild: json['current_build'] is Map<String, dynamic>
          ? AppBuild.fromJson(json['current_build'] as Map<String, dynamic>)
          : null,
    );
  }
}

class AppCard {
  final String id;
  final String alias;
  final String categoryId;
  final String author;
  final int createdAt;
  final int updatedAt;
  final AppCurrentVersion? currentVersion;
  final AtpEntry? atp;

  /// Installing this card puts a Czech translation of the app on the Flipper.
  final bool isCzech;

  const AppCard({
    required this.id,
    required this.alias,
    required this.categoryId,
    required this.author,
    required this.createdAt,
    required this.updatedAt,
    this.currentVersion,
    this.atp,
    this.isCzech = false,
  });

  factory AppCard.fromAtp(
    AtpEntry entry, {
    required String api,
    String categoryId = '',
  }) {
    return AppCard(
      id: '$kAtpUidPrefix${entry.appId}',
      alias: entry.appId,
      categoryId: categoryId,
      author: '',
      createdAt: 0,
      updatedAt: 0,
      currentVersion: AppCurrentVersion(
        id: entry.md5,
        name: entry.displayName,
        version: entry.version,
        shortDescription: '',
        iconUri: '',
        screenshots: const [],
        currentBuild: AppBuild(
          id: entry.md5,
          sdk: AppSdk(
            id: api,
            name: api,
            target: '',
            api: api,
            isLatestRelease: false,
          ),
        ),
      ),
      atp: entry,
    );
  }

  /// A card for an app the DONNY BOY build server compiled against [api].
  ///
  /// The version id is the SHA-256 of the FAP, so a rebuild with any change
  /// in it reads as an update and an identical one does not.
  factory AppCard.fromDonny(
    DonnyAppEntry entry, {
    required String api,
    required String categoryId,
  }) {
    final updated = entry.updatedAt ?? 0;
    return AppCard(
      id: '$kDonnyUidPrefix${entry.appId}',
      alias: entry.appId,
      categoryId: categoryId,
      author: entry.author,
      createdAt: updated,
      updatedAt: updated,
      currentVersion: AppCurrentVersion(
        id: entry.sha256,
        name: entry.displayName,
        version: entry.version,
        shortDescription: entry.description,
        iconUri: '',
        screenshots: const [],
        currentBuild: AppBuild(
          id: entry.sha256,
          sdk: AppSdk(
            id: api,
            name: api,
            target: '',
            api: api,
            isLatestRelease: false,
          ),
        ),
      ),
      isCzech: entry.isCzech,
    );
  }

  /// This card with the icon and screenshots of [other], for a source that
  /// publishes the app without pictures.
  AppCard withPicturesOf(AppCard other) {
    final version = currentVersion;
    if (version == null) return this;
    return AppCard(
      id: id,
      alias: alias,
      categoryId: categoryId,
      author: author,
      createdAt: createdAt,
      updatedAt: updatedAt,
      currentVersion: AppCurrentVersion(
        id: version.id,
        name: version.name,
        version: version.version,
        shortDescription: version.shortDescription,
        iconUri: other.iconUri,
        screenshots: other.screenshots,
        currentBuild: version.currentBuild,
      ),
      atp: atp,
      isCzech: isCzech,
    );
  }

  bool get isAtp => id.startsWith(kAtpUidPrefix);

  bool get isDonny => id.startsWith(kDonnyUidPrefix);

  factory AppCard.fromJson(Map<String, dynamic> json) {
    return AppCard(
      id: (json['id'] ?? json['_id'] ?? '') as String,
      alias: (json['alias'] ?? '') as String,
      categoryId: (json['category_id'] ?? '') as String,
      author: (json['author'] ?? '') as String,
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
      currentVersion: json['current_version'] is Map<String, dynamic>
          ? AppCurrentVersion.fromJson(
              json['current_version'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  String get name => currentVersion?.name ?? alias;
  String get shortDescription => currentVersion?.shortDescription ?? '';
  String get iconUri => currentVersion?.iconUri ?? '';
  List<String> get screenshots =>
      currentVersion?.screenshots ?? const <String>[];
}
