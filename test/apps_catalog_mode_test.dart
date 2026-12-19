import 'package:flutter_test/flutter_test.dart';
import 'package:qunleashed/pages/apps/data/catalog_mode.dart';
import 'package:qunleashed/pages/apps/data/models/card.dart';

AppSdk _sdk(String api, {String target = 'f7', bool latest = false}) => AppSdk(
  id: api,
  name: 'unlshd-$api',
  target: target,
  api: api,
  isLatestRelease: latest,
);

CatalogMode _modeFor(
  List<AppSdk> sdks,
  String deviceApi, {
  CatalogModePreference preference = CatalogModePreference.auto,
}) {
  final res = resolveCatalogApi(sdks, deviceApi);
  return resolveCatalogMode(
    verdict: res.verdict,
    hasNearestApi: res.api != null,
    preference: preference,
  );
}

void main() {
  final catalog = [_sdk('86.0'), _sdk('87.0'), _sdk('87.1', latest: true)];

  test('api served by the catalog runs it as is', () {
    expect(_modeFor(catalog, '87.1'), CatalogMode.normal);
    expect(_modeFor(catalog, '87.6'), CatalogMode.normal);
  });

  test('the nearest catalog api stands in when there is one', () {
    expect(_modeFor(catalog, '88.0'), CatalogMode.nearestApi);
    expect(_modeFor(catalog, '87.0'), CatalogMode.normal);
  });

  // The build server and all-the-plugins still have apps for a firmware the
  // official catalog cannot serve, so the screen no longer gives up on it.
  test('firmware the catalog cannot serve lists the other sources', () {
    expect(_modeFor(catalog, '85.0'), CatalogMode.extraSources);
    expect(_modeFor(catalog, '90.0'), CatalogMode.extraSources);
  });

  test('only the user sends the screen to the manager', () {
    expect(
      _modeFor(catalog, '87.1', preference: CatalogModePreference.manager),
      CatalogMode.managerOnly,
    );
    expect(
      _modeFor(catalog, '88.0', preference: CatalogModePreference.catalog),
      CatalogMode.nearestApi,
    );
  });

  test('stored preference names survive a reload', () {
    for (final value in CatalogModePreference.values) {
      expect(CatalogModePreference.parse(value.name), value);
    }
    expect(CatalogModePreference.parse(null), CatalogModePreference.auto);
    expect(CatalogModePreference.parse('gone'), CatalogModePreference.auto);
    // A build-from-source choice stored by an older version.
    expect(
      CatalogModePreference.parse('sourceBuild'),
      CatalogModePreference.auto,
    );
  });
}
