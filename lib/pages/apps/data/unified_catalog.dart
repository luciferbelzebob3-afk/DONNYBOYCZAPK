import '../../../services/http/app_http.dart';
import 'catalog_api.dart';
import 'models/card.dart';
import 'models/detail.dart';
import 'atp/atp_source.dart';

class UnifiedCatalog {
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
            id: 'donny-source:$id', alias: id, categoryId: row['category']?.toString() ?? '',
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
          cards[entry.appId] = AppCard.fromAtp(entry, api: block.api);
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
