import 'catalog_api.dart';
import 'unified_catalog.dart';
import 'models/card.dart';
import 'models/category.dart';

class CatalogFeed {
  CatalogFeed(this.api);

  final AppsCatalogApi api;

  int _offset = 0;
  List<AppCard>? _all;
  bool _hasMore = true;

  bool get hasMore => _hasMore;

  void reset() {
    _offset = 0;
    _all = null;
    _hasMore = true;
  }

  Future<List<AppCard>> next({
    required int limit,
    required AppsSort sort,
    AppCategory? category,
    String query = '',
  }) async {
    if (!_hasMore) return const [];
    final all = _all ??= await UnifiedCatalog.load(api);
    final needle = query.toLowerCase();
    final filtered = all.where((c) =>
      (category == null || c.categoryId == category.id) &&
      (needle.isEmpty || '${c.name} ${c.alias} ${c.shortDescription}'.toLowerCase().contains(needle))
    ).toList();
    final page = filtered.skip(_offset).take(limit).toList();
    _offset += page.length;
    _hasMore = _offset < filtered.length;
    return page;
  }
}
