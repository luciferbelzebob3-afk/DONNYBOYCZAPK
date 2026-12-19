import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../services/guarded.dart';
import '../../../services/assembler/controller.dart';
import '../data/apps_backend.dart';
import '../data/catalog_api.dart';
import '../data/catalog_mode.dart';
import '../data/categories.dart';
import '../data/catalog_state.dart';
import '../data/donny_apps_source.dart';
import '../data/merged_catalog.dart';
import '../data/models/detail.dart';
import '../../../services/logging.dart';
import '../data/install_engine.dart';
import '../data/manifest_registry.dart';
import '../data/models/card.dart';
import '../data/models/category.dart';
import '../data/sort.dart';
import '../icons/icon_resolver.dart';

export '../data/catalog_mode.dart' show CatalogMode;
export '../data/catalog_state.dart' show CatalogAppState;
export '../data/install_engine.dart'
    show AppAction, AppActionType, AppActionStage;

class AppsCatalogController extends ChangeNotifier {
  AppsCatalogController({this.pageSize = 48}) {
    _backend.manifests.addListener(notifyListeners);
    _backend.engine.addListener(notifyListeners);
    _backend.mode.addListener(_onModeChanged);
    // Switching between the local and the server builder changes what the
    // install buttons do, so the grid has to hear about it.
    AssemblerController.instance.addListener(notifyListeners);
  }

  final AppsBackend _backend = AppsBackend.instance;
  final int pageSize;

  AppsCatalogApi get api => _backend.api;
  InstallEngine get engine => _backend.engine;
  ManifestRegistry get manifests => _backend.manifests;

  /// The whole official catalog for this firmware, loaded once per mode and
  /// filtered here. The merged list cannot be paged by the server: the other
  /// two sources are not on it.
  List<AppCard>? _officialCards;

  /// Every app of the merged catalog by alias, before the category and search
  /// filters - so a detail page can find a card the filters hide.
  final Map<String, AppCard> _merged = {};

  List<AppCategory> _categories = const [];
  List<AppCategory> get categories => _categories;

  AppCategory? _currentCategory;
  AppCategory? get currentCategory => _currentCategory;

  AppsSort _sort = AppsSort.newUpdates;
  AppsSort get sort => _sort;

  String _query = '';

  final List<AppCard> _apps = [];
  List<AppCard> get apps => List.unmodifiable(_apps);

  bool _categoriesLoading = false;
  bool get categoriesLoading => _categoriesLoading;

  bool _appsLoading = false;
  bool get appsLoading => _appsLoading;

  bool _reachedEnd = false;
  bool get reachedEnd => _reachedEnd;

  Object? _lastError;
  Object? get lastError => _lastError;

  CatalogAppState stateFor(AppCard app) => catalogAppState(
    card: app,
    manifest: app.id.isNotEmpty
        ? manifests.byUid(app.id)
        : manifests.byAlias(app.alias),
    targetSdk: _backend.targetSdk,
    ignoreSdkMismatch: _backend.ignoreSdkMismatch,
  );

  ValueListenable<CatalogMode> get mode => _backend.mode;
  String? get deviceApi => _backend.deviceApi;
  String? get serverApi => _backend.serverApi;
  String? get compatApi => _backend.compatApi;

  AppCategory? categoryById(String id) {
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  AppCategory? categoryFor(AppCard app) => categoryById(app.categoryId);

  Future<void> initialize() async {
    unawaited(
      guarded('[AppsCatalog] refresh manifests', manifests.ensureFresh),
    );
    await _backend.resolveMode();
    await _maybeLoad();
  }

  static bool showsCatalog(CatalogMode mode) =>
      mode == CatalogMode.normal ||
      mode == CatalogMode.nearestApi ||
      mode == CatalogMode.extraSources;

  /// Whether the official catalog takes part in the merged list.
  static bool usesOfficial(CatalogMode mode) =>
      mode == CatalogMode.normal || mode == CatalogMode.nearestApi;

  Future<void> _maybeLoad() async {
    if (!showsCatalog(_backend.mode.value)) return;
    if (_categories.isEmpty) await loadCategories();
    if (_apps.isEmpty) await refresh();
  }

  void _onModeChanged() {
    _officialCards = null;
    unawaited(guarded('[AppsCatalog] refresh on mode change', refresh));
    if (showsCatalog(_backend.mode.value)) {
      unawaited(guarded('[AppsCatalog] load on mode change', _maybeLoad));
    }
  }

  Future<void> loadCategories() async {
    _categoriesLoading = true;
    _categories = await CategoryRegistry.instance.ensureBundled();
    notifyListeners();
    try {
      _categories = await CategoryRegistry.instance.refreshFromCatalog(api);
    } catch (e) {
      // The bundled list stands in, and it is the list every source files
      // its apps under anyway.
      LogService.warn('[AppsCatalog] categories from catalog failed: $e');
    } finally {
      _categoriesLoading = false;
      notifyListeners();
    }
  }

  void selectCategory(AppCategory? category) {
    if (_currentCategory?.id == category?.id) return;
    _currentCategory = category;
    refresh();
  }

  void selectSort(AppsSort sort) {
    if (_sort == sort) return;
    _sort = sort;
    refresh();
  }

  void setQuery(String query) {
    final trimmed = query.trim();
    if (_query == trimmed) return;
    _query = trimmed;
    refresh();
  }

  /// Reloads every source, which is what the pull-to-refresh asks for.
  Future<void> reload() async {
    _officialCards = null;
    await refresh();
  }

  /// Rebuilds the list for the current category, sort and search. The
  /// sources are fetched only when nothing is loaded yet.
  Future<void> refresh() async {
    if (_appsLoading) {
      _refreshAgain = true;
      return;
    }
    _appsLoading = true;
    _lastError = null;
    notifyListeners();
    try {
      final mode = _backend.mode.value;
      Object? officialError;
      if (usesOfficial(mode) && _officialCards == null) {
        try {
          _officialCards = await _loadOfficial();
        } catch (e) {
          // The other two sources still have apps; the error is kept for the
          // screen only when nothing at all could be listed.
          officialError = e;
          LogService.warn('[AppsCatalog] official catalog failed: $e');
        }
      }
      await _backend.ensureIndex();
      final cards = mergeCatalogSources(
        official: usesOfficial(mode) ? _officialCards ?? const [] : const [],
        donny: _donnyCards(),
        atp: _atpCards(),
        preferOfficial: mode == CatalogMode.normal,
      );
      _merged
        ..clear()
        ..addEntries(cards.map((c) => MapEntry(c.alias, c)));
      IconResolver.instance.warmFromCatalog(cards);
      _apps
        ..clear()
        ..addAll(
          sortAppCards(
            filterCatalog(
              cards,
              categoryId: _currentCategory?.id,
              query: _query,
            ),
            _sort,
          ),
        );
      if (cards.isEmpty) {
        _lastError =
            officialError ??
            (_backend.donny.failed || _backend.atp.failed
                ? StateError('No catalog source answered')
                : null);
      }
    } catch (e) {
      _lastError = e;
    } finally {
      _reachedEnd = true;
      _appsLoading = false;
      notifyListeners();
    }
    if (_refreshAgain) {
      _refreshAgain = false;
      await refresh();
    }
  }

  bool _refreshAgain = false;

  /// Kept for the grid's scroll listener: the merged list arrives whole.
  Future<void> loadMore() async {}

  Future<List<AppCard>> _loadOfficial() async {
    const pageSize = 500;
    final out = <AppCard>[];
    final seen = <String>{};
    for (var offset = 0; offset < 20 * pageSize;) {
      final page = await api.fetchApps(
        offset: offset,
        limit: pageSize,
        sortBy: AppsSort.newUpdates,
      );
      for (final card in page.items) {
        if (card.alias.isNotEmpty && seen.add(card.alias)) out.add(card);
      }
      if (!page.hasMore || page.items.isEmpty) break;
      offset = page.nextOffset;
    }
    return out;
  }

  List<AppCard> _donnyCards() {
    final index = _backend.donny.index;
    if (index == null ||
        !index.servesDevice(
          deviceApi: _backend.deviceApi,
          deviceTarget: _backend.deviceTarget,
        )) {
      return const [];
    }
    return [
      for (final entry in index.entries)
        AppCard.fromDonny(
          entry,
          api: index.api,
          categoryId: CategoryRegistry.instance.idForKey(entry.category),
        ),
    ];
  }

  List<AppCard> _atpCards() {
    final block = _backend.atp.block;
    if (block == null ||
        !apiServesDevice(built: block.api, deviceApi: _backend.deviceApi)) {
      return const [];
    }
    return [
      for (final entry in block.entries)
        AppCard.fromAtp(
          entry,
          api: block.api,
          categoryId: CategoryRegistry.instance.idForKey(entry.folder),
        ),
    ];
  }

  /// The card for [alias] in the merged list, if it is there.
  AppCard? cardFor(String alias) => _merged[alias];

  /// The detail of [alias]: from the official catalog for its own apps, made
  /// up from the card for the two sources that have no detail endpoint.
  Future<AppDetail> fetchDetail(String alias) async {
    final card = _merged[alias];
    if (card == null || (!card.isDonny && !card.isAtp)) {
      return api.fetchApp(alias);
    }
    final repository = _backend.donny.entryFor(alias)?.repository ?? '';
    return AppDetail(
      card: card,
      description: '',
      changelog: '',
      links: card.isDonny && repository.isNotEmpty
          ? AppLinks(
              sourceCode: AppSourceCode(uri: 'https://github.com/$repository'),
            )
          : null,
    );
  }

  @override
  void dispose() {
    _backend.manifests.removeListener(notifyListeners);
    _backend.engine.removeListener(notifyListeners);
    _backend.mode.removeListener(_onModeChanged);
    AssemblerController.instance.removeListener(notifyListeners);
    super.dispose();
  }
}
