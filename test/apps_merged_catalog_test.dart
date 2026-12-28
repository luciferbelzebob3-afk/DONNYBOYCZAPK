import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qunleashed/pages/apps/data/atp/atp_index.dart';
import 'package:qunleashed/pages/apps/data/binary_sources.dart';
import 'package:qunleashed/pages/apps/data/categories.dart';
import 'package:qunleashed/pages/apps/data/donny_apps_source.dart';
import 'package:qunleashed/pages/apps/data/merged_catalog.dart';
import 'package:qunleashed/pages/apps/data/models/card.dart';

const _hash =
    '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';

Map<String, Object?> _row(
  String id, {
  String category = 'games',
  String url = 'https://github.com/luciferbelzebob3-afk/DONNYBOYCZ-BUILD-SERVER/releases/download/apps-1.0.7/snake.fap',
  String hash = _hash,
  String? language,
}) => {
  'id': id,
  'name': 'App $id',
  'version': '1.0',
  'category': category,
  'repository': 'owner/repo',
  'license': 'MIT',
  'source': 'unleashed',
  'download_url': url,
  'sha256': hash,
  'size': 4,
  'language': ?language,
};

AppCard _official(String alias) => AppCard(
  id: 'uid-$alias',
  alias: alias,
  categoryId: kCategoryIdsByKey['tools']!,
  author: '',
  createdAt: 1,
  updatedAt: 1,
);

void main() {
  group('the build server index', () {
    test('keeps installable rows and drops the rest', () {
      final index = DonnyAppsIndex.parse({
        'firmware': '1.0.7',
        'api': '87.1',
        'target': 'f7',
        'applications': [
          _row('snake'),
          _row('snake'),
          _row('bad id!'),
          _row('elsewhere', url: 'https://example.com/x.fap'),
          _row('nohash', hash: 'abc'),
          'not a row',
        ],
      })!;
      expect(index.entries.map((e) => e.appId), ['snake']);
      expect(index.entries.single.category, 'games');
      expect(index.api, '87.1');
    });

    test('is not a catalog without an application list', () {
      expect(DonnyAppsIndex.parse({'applications': 'x'}), isNull);
      expect(DonnyAppsIndex.parse('nope'), isNull);
    });

    test('serves only a firmware that loads its API', () {
      final index = DonnyAppsIndex.parse({
        'api': '87.1',
        'target': 'f7',
        'applications': const [],
      })!;
      expect(index.servesDevice(deviceApi: '87.1', deviceTarget: 'f7'), isTrue);
      expect(index.servesDevice(deviceApi: '87.4', deviceTarget: 'f7'), isTrue);
      expect(
        index.servesDevice(deviceApi: '87.0', deviceTarget: 'f7'),
        isFalse,
      );
      expect(
        index.servesDevice(deviceApi: '88.1', deviceTarget: 'f7'),
        isFalse,
      );
      expect(
        index.servesDevice(deviceApi: '87.1', deviceTarget: 'f18'),
        isFalse,
      );
      expect(index.servesDevice(), isTrue);
    });

    test('a download that does not match its checksum is refused', () {
      final entry = DonnyAppEntry.tryParse(
        _row('snake', hash: sha256.convert(utf8.encode('test')).toString()),
      )!;
      expect(() => verifyDonnyFap(entry, utf8.encode('test')), returnsNormally);
      expect(
        () => verifyDonnyFap(entry, utf8.encode('tes!')),
        throwsA(isA<StateError>()),
      );
      expect(
        () => verifyDonnyFap(entry, utf8.encode('tests')),
        throwsA(isA<StateError>()),
      );
    });

    test('a failed fetch is told apart from an empty list', () async {
      final failing = DonnyAppsSource(fetch: () async => throw 'offline');
      await failing.ensureLoaded();
      expect(failing.failed, isTrue);
      expect(failing.entries, isEmpty);

      final empty = DonnyAppsSource(
        fetch: () async => {'applications': const []},
      );
      await empty.ensureLoaded();
      expect(empty.failed, isFalse);
      expect(empty.entries, isEmpty);
    });
  });

  group('the merged catalog', () {
    final donny = AppCard.fromDonny(
      DonnyAppEntry.tryParse(_row('snake'))!,
      api: '87.1',
      categoryId: kCategoryIdsByKey['games']!,
    );
    final atp = AppCard.fromAtp(
      const AtpEntry(
        appId: 'snake',
        version: '1',
        folder: 'Games',
        pack: 'p',
        size: 1,
        md5: '',
        iconBase64: '',
        name: 'Snake',
      ),
      api: '87.1',
    );

    test('lists each app once, from the source that fits best', () {
      final withOfficial = mergeCatalogSources(
        official: [_official('snake'), _official('clock')],
        donny: [donny],
        atp: [atp],
        preferOfficial: true,
      );
      expect(withOfficial.map((c) => c.id), ['uid-snake', 'uid-clock']);

      final nearest = mergeCatalogSources(
        official: [_official('snake')],
        donny: [donny],
        atp: [atp],
        preferOfficial: false,
      );
      expect(nearest.single.isDonny, isTrue);

      final atpOnly = mergeCatalogSources(
        official: const [],
        donny: const [],
        atp: [atp],
        preferOfficial: true,
      );
      expect(atpOnly.single.isAtp, isTrue);
    });

    test('a Czech translation wins and keeps the official pictures', () {
      final czech = AppCard.fromDonny(
        DonnyAppEntry.tryParse(_row('snake', language: 'cs'))!,
        api: '87.1',
        categoryId: kCategoryIdsByKey['games']!,
      );
      const official = AppCard(
        id: 'uid-snake',
        alias: 'snake',
        categoryId: '',
        author: '',
        createdAt: 1,
        updatedAt: 1,
        currentVersion: AppCurrentVersion(
          id: 'v',
          name: 'Snake',
          version: '2.0',
          shortDescription: '',
          iconUri: 'https://example.com/icon.png',
          screenshots: ['https://example.com/shot.png'],
        ),
      );
      for (final preferOfficial in [true, false]) {
        final card = mergeCatalogSources(
          official: [official],
          donny: [czech],
          atp: [atp],
          preferOfficial: preferOfficial,
        ).single;
        expect(card.isDonny, isTrue);
        expect(card.isCzech, isTrue);
        expect(card.currentVersion!.id, _hash);
        expect(card.iconUri, 'https://example.com/icon.png');
        expect(card.screenshots, ['https://example.com/shot.png']);
      }
      expect(donny.isCzech, isFalse);
    });

    test('filters by category and every word of the search', () {
      final cards = [donny, _official('clock')];
      expect(filterCatalog(cards, categoryId: kCategoryIdsByKey['games']), [
        donny,
      ]);
      expect(filterCatalog(cards, query: 'app SNAKE'), [donny]);
      expect(filterCatalog(cards, query: 'snake clock'), isEmpty);
      expect(filterCatalog(cards), cards);
    });
  });

  group('categories', () {
    test('every source spelling lands in a bundled category', () {
      expect(categoryKeyFor('Sub-GHz'), 'subghz');
      expect(categoryKeyFor('GPIO'), 'gpio');
      expect(categoryKeyFor('Games'), 'games');
      expect(categoryKeyFor('iButton'), 'ibutton');
      expect(categoryKeyFor('Misc'), 'tools');
      expect(categoryKeyFor(''), 'tools');
    });

    test('the key map matches the bundled asset', () {
      final bundled =
          jsonDecode(File(kCategoriesAsset).readAsStringSync()) as List;
      final fromAsset = {
        for (final c in bundled.cast<Map<String, dynamic>>())
          c['icon'] as String: c['id'] as String,
      };
      expect(kCategoryIdsByKey, fromAsset);
    });
  });
}
