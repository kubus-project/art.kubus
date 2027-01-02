import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBackendApiService implements BackendApiService {
  _FakeBackendApiService(this.suggestions);

  final List<Map<String, dynamic>> suggestions;
  List<Map<String, dynamic>> posts = const <Map<String, dynamic>>[];
  bool? lastIncludeCollections;

  @override
  Future<Map<String, dynamic>> search({
    required String query,
    String type = 'all',
    int limit = 20,
    int page = 1,
  }) async {
    return <String, dynamic>{
      'data': <String, dynamic>{'posts': posts},
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getSearchSuggestions({
    required String query,
    int limit = 10,
    bool includeCollections = false,
    bool throwOnFailure = false,
  }) async {
    lastIncludeCollections = includeCollections;
    return suggestions;
  }

  @override
  List<Map<String, dynamic>> normalizeSearchSuggestions(dynamic raw) {
    return List<Map<String, dynamic>>.from(raw as List<dynamic>);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoSuggestions extends _FakeBackendApiService {
  _NoSuggestions() : super(const <Map<String, dynamic>>[]);
  @override
  Future<List<Map<String, dynamic>>> getSearchSuggestions({
    required String query,
    int limit = 10,
    bool includeCollections = false,
    bool throwOnFailure = false,
  }) async =>
      throw Exception('Rate limit exceeded');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('a repeated event is one result with its next date', () async {
    await initializeDateFormatting('en');
    final now = DateTime.now();
    final noon = DateTime(now.year, now.month, now.day, 12);
    KubusEvent event(String id, String title, int? days) =>
        KubusEvent.fromJson({
          'id': id,
          'title': title,
          'locationName': 'Villa',
          'lat': 46.0,
          'lng': 14.5,
          if (days != null)
            'startsAt':
                noon.add(Duration(days: days)).toUtc().toIso8601String(),
        });
    final results = await SearchService(
      backendApi: _FakeBackendApiService(const []),
    ).fetchResults(
      snapshot: SearchContextSnapshot(events: [
        event('tour-past', 'Tour', -7),
        event('tour-later', 'Tour', 9),
        event('tour-next', 'Tour', 2),
        event('old-1', 'Old tour', -20),
        event('old-2', 'Old tour', -6),
        event('undated', 'Undated tour', null),
        event('tour-undated', 'Tour', null),
      ]),
      query: 'tour',
      config: const KubusSearchConfig(scope: KubusSearchScope.map),
    );
    expect(results.map((r) => r.id), ['tour-next', 'old-2', 'undated']);

    final l10n = AppLocalizationsEn();
    final next = noon.add(const Duration(days: 2));
    expect(results.first.eventDetailText(l10n),
        '${KubusDateFormat.dMMMy('en').format(next)} · Villa');
    expect(results.last.eventDetailText(l10n), 'Villa');
  });

  test('an event is dated by its own schedule, also from the saved copy',
      () async {
    await initializeDateFormatting('en');
    final today = DateTime.now();
    String day(int offset) => DateTime(today.year, today.month, today.day)
        .add(Duration(days: offset, hours: 12))
        .toIso8601String()
        .split('T')
        .first;
    KubusEvent event(String id, String title, String startsAt,
            {String? zone}) =>
        KubusEvent.fromJson({
          'id': id,
          'title': title,
          'locationName': 'Villa',
          'startsAt': startsAt,
          if (zone != null) 'timeZone': zone,
        });
    final events = [
      event('tokyo', 'Tour abroad', '2027-05-01T16:00:00Z', zone: 'Asia/Tokyo'),
      event('today', 'Tour', day(0)),
      event('next-week', 'Tour', day(7)),
    ];
    for (final held in [
      events,
      [for (final e in events) KubusEvent.fromJson(e.toJson())],
    ]) {
      final results = await SearchService(
        backendApi: _FakeBackendApiService(const []),
      ).fetchResults(
        snapshot: SearchContextSnapshot(events: held),
        query: 'tour',
        config: const KubusSearchConfig(scope: KubusSearchScope.map),
      );
      // A day without an hour is over with that day, not at three in the night.
      expect(results.map((r) => r.id), unorderedEquals(['tokyo', 'today']));
      // Four in the afternoon in Greenwich is the next day in Tokyo.
      expect(
          results
              .firstWhere((r) => r.id == 'tokyo')
              .eventDetailText(AppLocalizationsEn()),
          '2 May 2027 · Villa');
    }
  });

  test('an event stands at its city without a place, only with a safe picture',
      () async {
    final results = await SearchService(
      backendApi: _FakeBackendApiService(const []),
    ).fetchResults(
      snapshot: SearchContextSnapshot(events: [
        for (final (id, cover) in [
          ('safe', '/uploads/events/cover.png'),
          ('unsafe', 'javascript:alert(1)'),
        ])
          KubusEvent.fromJson({
            'id': id,
            'title': 'Walk $id',
            'locationName': ' ',
            'city': 'Ljubljana',
            'country': 'Slovenia',
            'coverUrl': cover,
          }),
      ]),
      query: 'ljubljana',
      config: const KubusSearchConfig(scope: KubusSearchScope.map),
    );
    expect(results.map((r) => (r.id, r.detail, r.previewImageUrl)), [
      ('safe', 'Ljubljana, Slovenia', '/uploads/events/cover.png'),
      ('unsafe', 'Ljubljana, Slovenia', null),
    ]);
  });

  test('search propagates request failure and accepts an empty success',
      () async {
    SharedPreferences.setMockInitialValues({});
    var fail = true;
    final api = BackendApiService()..setAuthTokenForTesting(null);
    api.setHttpClient(MockClient((request) async => fail
        ? http.Response('{}', 400)
        : http.Response('{"suggestions":[]}', 200)));
    addTearDown(() => api.setHttpClient(http.Client()));
    final service = SearchService(backendApi: api);
    Future<List<KubusSearchResult>> fetch(KubusSearchScope scope) =>
        service.fetchResults(
            snapshot: const SearchContextSnapshot(),
            query: 'synthetic',
            config: KubusSearchConfig(scope: scope));
    // R61.1: every scope says "nothing" only after a successful, empty answer.
    for (final scope in [KubusSearchScope.home, KubusSearchScope.map]) {
      await expectLater(fetch(scope), throwsA(isA<MapSearchFailure>()));
    }
    fail = false;
    for (final scope in [KubusSearchScope.home, KubusSearchScope.map]) {
      expect(await fetch(scope), isEmpty);
    }
  });
  test('a failed suggestions call keeps the posts that arrived', () async {
    final backend = _NoSuggestions()
      ..posts = <Map<String, dynamic>>[
        <String, dynamic>{'id': 'p1', 'content': 'clip'},
      ];
    await expectLater(
      SearchService(backendApi: backend).fetchResults(
        snapshot: const SearchContextSnapshot(),
        query: 'cl',
        config: const KubusSearchConfig(scope: KubusSearchScope.community),
      ),
      throwsA(isA<MapSearchFailure>().having(
          (failure) => failure.localResults.map((hit) => hit.id),
          'hits',
          contains('p1'))),
    );
  });

  group('community post rows', () {
    const video = 'https://cdn.kubus.site/uploads/clip.mp4';
    const poster = 'https://cdn.kubus.site/uploads/clip-still.jpg';
    final hinted =
        '$video#kubus-media=video&kubus-poster=${Uri.encodeComponent(poster)}';

    Future<Map<String, dynamic>> rowData(Map<String, dynamic> post) async {
      final backend = _FakeBackendApiService(const <Map<String, dynamic>>[])
        ..posts = <Map<String, dynamic>>[
          <String, dynamic>{'id': 'p1', 'content': 'clip', ...post},
        ];
      final results = await SearchService(backendApi: backend).fetchResults(
        snapshot: const SearchContextSnapshot(),
        query: 'cl',
        config: const KubusSearchConfig(scope: KubusSearchScope.community),
      );
      return results.single.data;
    }

    test('a video-first row shows the poster, not the clip', () async {
      final data = await rowData(<String, dynamic>{
        'imageUrl': hinted,
        'mediaUrls': <String>[hinted],
      });
      expect(data['imageUrl'], poster);
    });

    test('a video-only row without a poster has no still', () async {
      final data = await rowData(<String, dynamic>{
        'imageUrl': video,
        'mediaUrls': <String>[video],
      });
      expect(data['imageUrl'], isNull);
    });

    test('an image-first row keeps its image', () async {
      final data = await rowData(<String, dynamic>{
        'imageUrl': 'https://cdn.kubus.site/uploads/one.jpg',
        'mediaUrls': <String>[hinted],
      });
      expect(data['imageUrl'], 'https://cdn.kubus.site/uploads/one.jpg');
    });

    test('a post keeps its first available author avatar', () async {
      final data = await rowData(<String, dynamic>{
        'avatarUrl': 'https://cdn.kubus.site/uploads/author.jpg',
        'author': <String, dynamic>{
          'avatarUrl': 'https://cdn.kubus.site/uploads/profile.jpg',
        },
      });
      expect(data['avatarUrl'], 'https://cdn.kubus.site/uploads/author.jpg');
    });
  });

  test(
      'home scope filters out unsupported non-art/profile suggestions without coordinates',
      () async {
    final service = SearchService(
      backendApi: _FakeBackendApiService(
        <Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'institution',
            'id': 'institution-1',
            'label': 'Museum without coordinates',
          },
        ],
      ),
    );

    final results = await service.fetchResults(
      snapshot: const SearchContextSnapshot(),
      query: 'mu',
      config: const KubusSearchConfig(scope: KubusSearchScope.home),
    );

    expect(results, isEmpty);
  });

  test(
      'community scope filters out institution suggestions without coordinates',
      () async {
    final service = SearchService(
      backendApi: _FakeBackendApiService(
        <Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'institution',
            'id': 'institution-1',
            'label': 'Museum without coordinates',
          },
        ],
      ),
    );

    final results = await service.fetchResults(
      snapshot: const SearchContextSnapshot(),
      query: 'mu',
      config: const KubusSearchConfig(scope: KubusSearchScope.community),
    );

    expect(results, isEmpty);
  });

  group('collection suggestions', () {
    final payload = <Map<String, dynamic>>[
      <String, dynamic>{
        'type': 'collection',
        'id': 'col-1',
        'label': 'Ljubljana fountains',
        'artworkCount': 4,
      },
      <String, dynamic>{
        'type': 'artwork',
        'id': 'art-1',
        'label': 'Robba Fountain',
      },
    ];

    for (final scope in <KubusSearchScope>[
      KubusSearchScope.home,
      KubusSearchScope.community,
      KubusSearchScope.map,
    ]) {
      test('${scope.name} scope asks for collections and keeps them', () async {
        final backend = _FakeBackendApiService(payload);
        final results = await SearchService(backendApi: backend).fetchResults(
          snapshot: const SearchContextSnapshot(),
          query: 'fo',
          config: KubusSearchConfig(scope: scope),
        );

        expect(backend.lastIncludeCollections, isTrue);
        final collection = results.singleWhere(
          (r) => r.kind == KubusSearchResultKind.collection,
        );
        expect(collection.collectionId, 'col-1');
        expect(collection.collectionArtworkCount, 4);
      });
    }

    test('a result type this client does not know is dropped, not an artwork',
        () async {
      final results = await SearchService(
        backendApi: _FakeBackendApiService(<Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'hologram',
            'id': 'x-1',
            'label': 'Unknown kind',
          },
        ]),
      ).fetchResults(
        snapshot: const SearchContextSnapshot(),
        query: 'un',
        config: const KubusSearchConfig(scope: KubusSearchScope.home),
      );

      expect(results, isEmpty);
    });
  });
}
