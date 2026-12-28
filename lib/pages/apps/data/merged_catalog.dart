import 'models/card.dart';

/// Joins the three sources into one catalog, one card per app.
///
/// The same app is often in more than one of them - most of all-the-plugins
/// is also in the official catalog, and the build server compiles from both.
/// One card per alias decides which install it gets:
///
/// * a Czech translation from the build server always, because nothing else has
///   one. It borrows the pictures of the official card it stands in for;
/// * then, with [preferOfficial], the official catalog first: it serves this exact
///   firmware API, and its cards carry screenshots and descriptions;
/// * otherwise the build server first, because the official catalog is only
///   standing in with its nearest API, and the build server compiled against
///   the DONNY BOY SDK itself;
/// * all-the-plugins last, for what neither of the others has.
List<AppCard> mergeCatalogSources({
  required List<AppCard> official,
  required List<AppCard> donny,
  required List<AppCard> atp,
  required bool preferOfficial,
}) {
  final officialByAlias = {for (final card in official) card.alias: card};
  final czech = [
    for (final card in donny)
      if (card.isCzech)
        switch (officialByAlias[card.alias]) {
          final AppCard twin => card.withPicturesOf(twin),
          null => card,
        },
  ];
  final ordered = preferOfficial
      ? [czech, official, donny, atp]
      : [czech, donny, official, atp];
  final seen = <String>{};
  return [
    for (final source in ordered)
      for (final card in source)
        if (card.alias.isNotEmpty && seen.add(card.alias)) card,
  ];
}

/// The cards of [categoryId] whose name, alias, author or description has
/// every word of [query] in it.
List<AppCard> filterCatalog(
  List<AppCard> cards, {
  String? categoryId,
  String query = '',
}) {
  final words = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  return [
    for (final card in cards)
      if ((categoryId == null || card.categoryId == categoryId) &&
          _matches(card, words))
        card,
  ];
}

bool _matches(AppCard card, List<String> words) {
  if (words.isEmpty) return true;
  final haystack = [
    card.name,
    card.alias,
    card.author,
    card.shortDescription,
  ].join(' ').toLowerCase();
  return words.every(haystack.contains);
}
