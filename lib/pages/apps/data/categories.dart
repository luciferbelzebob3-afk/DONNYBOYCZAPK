import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../../../services/logging.dart';
import 'catalog_api.dart';
import 'models/category.dart';

const String kCategoriesAsset = 'assets/atp/categories.json';
const String kCategoryIconFolder = 'assets/ic/appcat';

/// The bundled categories by their icon key, which is also the key the DONNY
/// BOY build server files apps under. Kept in step with [kCategoriesAsset] by
/// `test/apps_merged_catalog_test.dart`.
const Map<String, String> kCategoryIdsByKey = {
  'subghz': '64971d0f6617ba37a4bc79b3',
  'rfid': '64971d10577d519190ede5c2',
  'nfc': '64971d10be1a76c06747de26',
  'infrared': '64971d106617ba37a4bc79b6',
  'gpio': '64971d106617ba37a4bc79b9',
  'ibutton': '64971d11be1a76c06747de29',
  'usb': '64971d11be1a76c06747de2c',
  'games': '64971d11be1a76c06747de2f',
  'media': '64971d116617ba37a4bc79bc',
  'tools': '64971d11577d519190ede5c5',
  'bluetooth': '64a69817effe1f448a4053b4',
};

/// Reads a category as the sources spell it - `Sub-GHz`, `subghz`, `GPIO`,
/// an all-the-plugins folder such as `Tools` - into a key of
/// [kCategoryIdsByKey]. Anything it does not know is a tool, which is where
/// the firmware's own launcher puts it too.
String categoryKeyFor(String raw) {
  final key = raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (kCategoryIdsByKey.containsKey(key)) return key;
  return switch (key) {
    'subghzapps' || 'radio' || 'subg' => 'subghz',
    'ir' => 'infrared',
    'ble' || 'bt' => 'bluetooth',
    'game' => 'games',
    'music' || 'sound' => 'media',
    'badusb' || 'hid' => 'usb',
    'rfid125' || 'lfrfid' => 'rfid',
    _ => 'tools',
  };
}

class CategoryRegistry {
  CategoryRegistry._();

  static final CategoryRegistry instance = CategoryRegistry._();

  List<AppCategory> _bundled = const [];
  List<AppCategory> _all = const [];
  final Map<String, String> _assetsById = {};

  Future<List<AppCategory>> ensureBundled() async {
    if (_bundled.isNotEmpty) return _all;
    try {
      final raw = jsonDecode(await rootBundle.loadString(kCategoriesAsset));
      final out = <AppCategory>[];
      for (final item in (raw as List)) {
        final entry = item as Map<String, dynamic>;
        final id = (entry['id'] ?? '') as String;
        final icon = (entry['icon'] ?? '') as String;
        if (icon.isNotEmpty) _assetsById[id] = '$kCategoryIconFolder/$icon.svg';
        out.add(
          AppCategory(
            id: id,
            name: (entry['name'] ?? '') as String,
            color: (entry['color'] ?? '') as String,
            iconAsset: _assetsById[id],
            priority: (entry['priority'] as num?)?.toInt(),
          ),
        );
      }
      _bundled = out;
      if (_all.isEmpty) _all = out;
    } catch (e) {
      // A bundled asset, so a packaging fault rather than a network one, and
      // there is no user action that helps - which is why #112 gave this no
      // failed state while its three siblings got one.
      //
      // It leaves _assetsById empty and _bundled with it, so the guard at the
      // top of this method lets the next call try again and the icons come
      // back the moment the asset parses. What does not recover is a build
      // that shipped a broken asset, and nothing on screen could fix that.
      LogService.warn('[Categories] bundled list failed: $e');
    }
    return _all;
  }

  /// The category id for a source's category name or key.
  String idForKey(String raw) => kCategoryIdsByKey[categoryKeyFor(raw)]!;

  /// Resolves a category name by id, going to the catalog only when the id is
  /// not in the list already loaded.
  Future<String?> nameFor(AppsCatalogApi api, String id) async {
    if (id.isEmpty) return null;
    String? pick(List<AppCategory> list) {
      for (final category in list) {
        if (category.id == id && category.name.isNotEmpty) return category.name;
      }
      return null;
    }

    return pick(_all) ?? pick(await refreshFromCatalog(api));
  }

  Future<List<AppCategory>> refreshFromCatalog(AppsCatalogApi api) async {
    await ensureBundled();
    final fetched = await api.fetchCategories();
    if (fetched.isEmpty) return _all;
    final byId = {for (final c in _bundled) c.id: c};
    final out = <AppCategory>[];
    for (final category in fetched) {
      final bundled = byId.remove(category.id);
      out.add(category.withIconAsset(_assetsById[category.id]));
      if (bundled == null) {
        LogService.info('[Categories] new category "${category.name}"');
      }
    }
    out.addAll(byId.values);
    out.sort((a, b) => (a.priority ?? 0).compareTo(b.priority ?? 0));
    _all = out;
    return _all;
  }
}
