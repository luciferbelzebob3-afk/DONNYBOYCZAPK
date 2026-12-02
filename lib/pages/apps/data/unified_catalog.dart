import '../../../services/http/app_http.dart';
import 'catalog_api.dart';
import 'models/card.dart';
import 'models/detail.dart';
import 'atp/atp_source.dart';

class UnifiedCatalog {
  static const _categoryIds = <String,String>{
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
  static String categoryId(String category, String context) {
    final key = category.toLowerCase().replaceAll('-', '');
    if (_categoryIds.containsValue(category)) return category;
    if (_categoryIds.containsKey(key)) return _categoryIds[key]!;
    final text = context.toLowerCase().replaceAll(RegExp(r'[_/-]'), ' ');
    const patterns = <String,String>{'subghz':r'sub.?ghz|radio|433mhz','nfc':r'nfc|mifare','rfid':r'rfid|125khz','infrared':r'infrared|\bir\b','gpio':r'gpio|uart|spi|i2c|esp32','ibutton':r'ibutton|onewire','bluetooth':r'bluetooth|\bble\b','usb':r'usb','games':r'games?|tetris|snake|chess|doom|emulator','media':r'media|music|audio|video|image'};
    for (final entry in patterns.entries) {
      if (RegExp(entry.value).hasMatch(text)) return _categoryIds[entry.key]!;
    }
    return _categoryIds['tools']!;
  }
  static final _uri = Uri.parse('https://raw.githubusercontent.com/luciferbelzebob3-afk/DONNYBOYCZ-BUILD-SERVER/main/distribution/install-catalog.json');
  static final _identities = <String, Map<String, dynamic>>{};
  static Map<String, dynamic>? identity(String alias) => _identities[alias];
  static final _cards = <String, AppCard>{};
  static bool isServerOnly(AppCard c) => c.id.startsWith('donny-source:');

  static Future<List<AppCard>> load(AppsCatalogApi api) async {
    final cards = <String, AppCard>{};
    final identities = <String, Map<String, dynamic>>{};
    final ambiguous = <String>{};
    try {
      final body = await AppHttp.getJsonCached(_uri, ttl: const Duration(minutes: 5));
      if (body is Map && body['applications'] is List) {
        for (final row in body['applications']) {
          if (row is! Map) continue;
          final id = row['id'];
          if (id is! String || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) continue;
          if (row['repository'] is String && row['revision'] is String) {
            if (identities.containsKey(id)) ambiguous.add(id);
            identities[id] = Map<String, dynamic>.from(row);
          }
          final revision = row['revision']?.toString() ?? '';
          cards.putIfAbsent(id, () => AppCard(
            id: 'donny-source:$id', alias: id, categoryId: categoryId(row['category']?.toString() ?? '', '$id ${row['name']} ${row['subdir']}'),
            author: row['author']?.toString() ?? '', createdAt: 0, updatedAt: 0,
            currentVersion: AppCurrentVersion(id: revision, name: row['name']?.toString() ?? id,
              version: '', shortDescription: row['license_information']?.toString() ?? '',
              iconUri: '', screenshots: const []),
          ));
        }
      }
    } catch (_) {}
    try {
      await AtpSource.instance.ensureLoaded();
      final block = AtpSource.instance.block;
      if (block != null) {
        for (final entry in block.entries) {
          final card = AppCard.fromAtp(entry, api: block.api);
          final row = identities[entry.appId];
          cards[entry.appId] = AppCard(id: card.id, alias: card.alias,
            categoryId: categoryId(row?['category']?.toString() ?? '', '${card.alias} ${card.name}'),
            author: card.author, createdAt: card.createdAt, updatedAt: card.updatedAt,
            currentVersion: card.currentVersion, atp: card.atp);
        }
      }
    } catch (_) {}
    try {
      var offset = 0;
      while (true) {
        final page = await api.fetchApps(offset: offset, limit: 100);
        for (final card in page.items) {
          if (card.alias.isNotEmpty) cards[card.alias] = card;
        }
        if (!page.hasMore || page.nextOffset <= offset) break;
        offset = page.nextOffset;
      }
    } catch (_) {
      if (cards.isEmpty) rethrow;
    }
    for (final id in ambiguous) { identities.remove(id); }
    _identities..clear()..addAll(identities);
    _cards..clear()..addAll(cards);
    return cards.values.toList();
  }

  static Future<AppDetail> detail(AppsCatalogApi api, String alias) async {
    final card = _cards[alias];
    if (card != null && (isServerOnly(card) || card.isAtp)) {
      return AppDetail(card: card, description: card.shortDescription, changelog: '');
    }
    return api.fetchApp(alias);
  }
}
