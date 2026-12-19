import '../../../services/localization/l10n.dart';
import '../../../components/codec/fap/api_version.dart';
import 'models/card.dart';

/// How the official part of the catalog works right now. Resolved
/// automatically from the firmware API and the catalog SDK list; the user only
/// ever overrides it from the apps settings.
///
/// The merged catalog always lists all-the-plugins and the DONNY BOY build
/// server as well. [extraSources] is the mode in which the official catalog
/// contributes nothing - it serves no API this firmware loads, or it did not
/// answer - and those two are the whole list.
enum CatalogMode {
  resolving,
  normal,
  extraSources,
  nearestApi,
  managerOnly;

  String get label => switch (this) {
    CatalogMode.resolving => l10n.catalogModeResolving,
    CatalogMode.normal => l10n.catalogModeNormal,
    CatalogMode.extraSources => l10n.catalogModeExtraSources,
    CatalogMode.nearestApi => l10n.catalogModeNearestApi,
    CatalogMode.managerOnly => l10n.catalogModeManagerOnly,
  };
}

/// What the apps settings page allows instead of the automatic decision.
enum CatalogModePreference {
  auto,
  catalog,
  manager;

  static CatalogModePreference parse(String? raw) {
    for (final value in CatalogModePreference.values) {
      if (value.name == raw) return value;
    }
    return CatalogModePreference.auto;
  }
}

enum ApiVerdict { normal, mismatch, tooOld, tooNew }

/// Picks the working mode: the official catalog as is when the API matches,
/// its nearest API when it does not, and the other sources alone when it
/// serves nothing this firmware can load. Only the user sends the screen to
/// the apps manager: the build server and all-the-plugins still have apps to
/// offer when the official catalog has none.
CatalogMode resolveCatalogMode({
  required ApiVerdict verdict,
  required bool hasNearestApi,
  CatalogModePreference preference = CatalogModePreference.auto,
}) {
  if (preference == CatalogModePreference.manager) {
    return CatalogMode.managerOnly;
  }
  switch (verdict) {
    case ApiVerdict.normal:
      return CatalogMode.normal;
    case ApiVerdict.mismatch:
      return hasNearestApi ? CatalogMode.nearestApi : CatalogMode.extraSources;
    case ApiVerdict.tooNew:
    case ApiVerdict.tooOld:
      return CatalogMode.extraSources;
  }
}

class ApiResolution {
  const ApiResolution(this.verdict, [this.api]);

  final ApiVerdict verdict;
  final String? api;
}

ApiResolution resolveCatalogApi(List<AppSdk> sdks, String? deviceApi) {
  final device = parseApi(deviceApi);

  ((int, int), String)? sameBelow;
  ((int, int), String)? sameAbove;
  ((int, int), String)? adjacentBelow;
  int? maxMajor;

  for (final s in sdks) {
    final a = parseApi(s.api);
    if (a == null) continue;
    if (maxMajor == null || a.$1 > maxMajor) maxMajor = a.$1;
    if (device == null) continue;
    if (a.$1 == device.$1) {
      if (a.$2 <= device.$2) {
        if (sameBelow == null || a.$2 > sameBelow.$1.$2) sameBelow = (a, s.api);
      } else {
        if (sameAbove == null || a.$2 < sameAbove.$1.$2) sameAbove = (a, s.api);
      }
    } else if (a.$1 == device.$1 - 1) {
      if (adjacentBelow == null || compareApi(a, adjacentBelow.$1) > 0) {
        adjacentBelow = (a, s.api);
      }
    }
  }

  if (maxMajor == null) return ApiResolution(ApiVerdict.normal, deviceApi);
  if (device == null) {
    return ApiResolution(ApiVerdict.mismatch, latestSdk(sdks)?.api);
  }
  if (sameBelow != null) return ApiResolution(ApiVerdict.normal, sameBelow.$2);
  if (sameAbove != null) {
    return ApiResolution(ApiVerdict.mismatch, sameAbove.$2);
  }
  if (adjacentBelow != null) {
    return ApiResolution(ApiVerdict.mismatch, adjacentBelow.$2);
  }
  return maxMajor > device.$1
      ? const ApiResolution(ApiVerdict.tooOld)
      : const ApiResolution(ApiVerdict.tooNew);
}

AppSdk? latestSdk(List<AppSdk> sdks) {
  AppSdk? best;
  (int, int)? bestApi;
  for (final s in sdks) {
    if (s.isLatestRelease) return s;
    final a = parseApi(s.api);
    if (a == null) continue;
    if (bestApi == null || compareApi(a, bestApi) > 0) {
      best = s;
      bestApi = a;
    }
  }
  return best;
}
