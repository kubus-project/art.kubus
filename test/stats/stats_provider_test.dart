import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _FakeStatsApiService extends StatsApiService {
  int snapshotCalls = 0;
  Completer<StatsSnapshot>? snapshotCompleter;
  StatsSnapshot? snapshotCache;

  _FakeStatsApiService();

  @override
  Future<StatsSnapshot> fetchSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    final cached = snapshotCache;
    if (!forceRefresh && cached != null) return cached;
    snapshotCalls += 1;
    final completer = snapshotCompleter;
    if (completer != null) {
      final snapshot = await completer.future;
      snapshotCache = snapshot;
      return snapshot;
    }
    final snapshot = StatsSnapshot(
      entityType: entityType,
      entityId: entityId,
      scope: scope,
      metrics: metrics,
      counters: const <String, int>{},
      generatedAt: DateTime.utc(2025, 1, 1),
    );
    snapshotCache = snapshot;
    return snapshot;
  }
}

class _TrackedAppRefreshProvider extends AppRefreshProvider {
  final List<VoidCallback> registeredListeners = <VoidCallback>[];

  int get listenerCount => registeredListeners.length;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    registeredListeners.add(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    final index = registeredListeners.indexOf(listener);
    if (index >= 0) registeredListeners.removeAt(index);
  }
}

http.Response _snapshotResponse(int followers) => http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'data': <String, Object?>{
          'entityType': 'user',
          'entityId': 'entity-7',
          'scope': 'public',
          'metrics': <String>['followers'],
          'counters': <String, int>{'followers': followers},
          'generatedAt': '2027-01-02T00:00:00Z',
        },
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

http.Response _seriesResponse(int value) => http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'data': <String, Object?>{
          'entityType': 'user',
          'entityId': 'entity-7',
          'scope': 'public',
          'metric': 'views',
          'bucket': 'day',
          'series': <Map<String, Object>>[
            <String, Object>{'t': '2027-01-01T00:00:00Z', 'v': value},
          ],
        },
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

({StatsApiService service, List<Completer<http.Response>> responses})
    _heldStatsService() {
  final responses = <Completer<http.Response>>[];
  final backend = BackendApiService.forBrowserTabTest()
    ..setHttpClient(MockClient((_) {
      final response = Completer<http.Response>();
      responses.add(response);
      return response.future;
    }));
  return (service: StatsApiService(api: backend), responses: responses);
}

Future<void> _waitForResponses(
  List<Completer<http.Response>> responses,
  int count,
) async {
  for (var attempt = 0; attempt < 20 && responses.length < count; attempt++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('StatsProvider dedupes in-flight snapshot fetches', () async {
    final api = _FakeStatsApiService();
    api.snapshotCompleter = Completer<StatsSnapshot>();

    final provider = StatsProvider(api: api);
    const params = (
      entityType: 'user',
      entityId: 'wallet_test_1',
      metrics: <String>['followers'],
      scope: 'public',
    );

    final future1 = provider.ensureSnapshot(
      entityType: params.entityType,
      entityId: params.entityId,
      metrics: params.metrics,
      scope: params.scope,
    );
    final future2 = provider.ensureSnapshot(
      entityType: params.entityType,
      entityId: params.entityId,
      metrics: params.metrics,
      scope: params.scope,
    );

    expect(api.snapshotCalls, 1);

    final resolved = StatsSnapshot(
      entityType: params.entityType,
      entityId: params.entityId,
      scope: params.scope,
      metrics: params.metrics,
      counters: const {'followers': 1},
      generatedAt: DateTime.utc(2025, 1, 1),
    );
    api.snapshotCompleter!.complete(resolved);

    final s1 = await future1;
    final s2 = await future2;

    expect(s1, isNotNull);
    expect(s2, isNotNull);
    expect(s1!.counters['followers'], 1);
    expect(s2!.counters['followers'], 1);
    expect(api.snapshotCalls, 1);
  });

  test('StatsProvider returns cached snapshot within TTL', () async {
    final api = _FakeStatsApiService();
    final provider = StatsProvider(api: api);

    final first = await provider.ensureSnapshot(
      entityType: 'user',
      entityId: 'wallet_test_1',
      metrics: const ['followers'],
      scope: 'public',
    );
    expect(first, isNotNull);
    expect(api.snapshotCalls, 1);

    final second = await provider.ensureSnapshot(
      entityType: 'user',
      entityId: 'wallet_test_1',
      metrics: const ['followers'],
      scope: 'public',
    );
    expect(second, isNotNull);
    expect(api.snapshotCalls, 1);
  });

  test('snapshot lookup shares canonical keys but keeps entity and scope',
      () async {
    final api = _FakeStatsApiService();
    api.snapshotCompleter = Completer<StatsSnapshot>();
    final provider = StatsProvider(api: api);
    const firstArgs = (
      entityType: 'user',
      entityId: 'entity-a',
      metrics: <String>[' views ', 'posts'],
      scope: 'Private',
      groupBy: 'Region',
    );

    final first = provider.ensureSnapshot(
      entityType: firstArgs.entityType,
      entityId: firstArgs.entityId,
      metrics: firstArgs.metrics,
      scope: firstArgs.scope,
    );
    final sameQuery = provider.ensureSnapshot(
      entityType: 'USER',
      entityId: 'entity-a',
      metrics: const <String>['posts', 'views'],
      scope: 'private',
    );

    expect(api.snapshotCalls, 1);
    expect(
      provider
          .snapshot(
            entityType: 'user',
            entityId: 'entity-a',
            metrics: const <String>['posts', 'views'],
            scope: 'private',
          )
          .isLoading,
      isTrue,
    );

    api.snapshotCompleter!.complete(
      const StatsSnapshot(
        entityType: 'user',
        entityId: 'entity-a',
        scope: 'Private',
        metrics: <String>[' views ', 'posts'],
        counters: <String, int>{'views': 4},
        generatedAt: null,
      ),
    );
    expect(await first, isNotNull);
    expect(await sameQuery, isNotNull);
    expect(
      provider
          .snapshot(
            entityType: 'user',
            entityId: 'entity-a',
            metrics: const <String>['posts', 'views'],
            scope: 'private',
          )
          .value
          ?.counters['views'],
      4,
    );
    expect(
      provider
          .snapshot(
            entityType: 'user',
            entityId: 'entity-b',
            metrics: const <String>['posts', 'views'],
            scope: 'private',
          )
          .value,
      isNull,
    );
    expect(
      provider
          .snapshot(
            entityType: 'user',
            entityId: 'entity-a',
            metrics: const <String>['posts', 'views'],
            scope: 'public',
          )
          .value,
      isNull,
    );
  });

  test('series keys preserve their query filters and normalize dimensions', () {
    final key = StatsQuery.seriesKey(
      entityType: ' User ',
      entityId: ' viewer-a ',
      metric: 'views',
      bucket: ' DAY ',
      timeframe: '30D',
      from: ' 2026-12-01 ',
      to: '2026-12-31',
      scope: ' Private ',
      groupBy: ' City ',
    );

    expect(
      key,
      'series|user|viewer-a|private|views|day|30d|2026-12-01|2026-12-31|city',
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'user',
        entityId: 'viewer-a',
        metric: 'views',
        bucket: 'week',
        timeframe: '30d',
        from: '2026-12-01',
        to: '2026-12-31',
        scope: 'private',
        groupBy: 'city',
      ),
      isNot(key),
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'artwork',
        entityId: 'viewer-a',
        metric: 'views',
        bucket: 'day',
        timeframe: '30d',
        from: '2026-12-01',
        to: '2026-12-31',
        scope: 'private',
        groupBy: 'city',
      ),
      isNot(key),
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'user',
        entityId: 'viewer-b',
        metric: 'views',
        bucket: 'day',
        timeframe: '30d',
        from: '2026-12-01',
        to: '2026-12-31',
        scope: 'private',
        groupBy: 'city',
      ),
      isNot(key),
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'user',
        entityId: 'viewer-a',
        metric: 'posts',
        bucket: 'day',
        timeframe: '30d',
        from: '2026-12-01',
        to: '2026-12-31',
        scope: 'private',
        groupBy: 'city',
      ),
      isNot(key),
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'user',
        entityId: 'viewer-a',
        metric: 'views',
        bucket: 'day',
        timeframe: '7d',
        from: '2026-12-01',
        to: '2026-12-31',
        scope: 'private',
        groupBy: 'city',
      ),
      isNot(key),
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'user',
        entityId: 'viewer-a',
        metric: 'views',
        bucket: 'day',
        timeframe: '30d',
        from: '2026-12-01',
        to: '2026-12-31',
        scope: 'public',
        groupBy: 'city',
      ),
      isNot(key),
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'user',
        entityId: 'viewer-a',
        metric: 'views',
        bucket: 'day',
        timeframe: '30d',
        from: '2026-12-02',
        to: '2026-12-31',
        scope: 'private',
        groupBy: 'city',
      ),
      isNot(key),
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'user',
        entityId: 'viewer-a',
        metric: 'views',
        bucket: 'day',
        timeframe: '30d',
        from: '2026-12-01',
        to: '2027-01-01',
        scope: 'private',
        groupBy: 'city',
      ),
      isNot(key),
    );
    expect(
      StatsQuery.seriesKey(
        entityType: 'user',
        entityId: 'viewer-a',
        metric: 'views',
        bucket: 'day',
        timeframe: '30d',
        from: '2026-12-01',
        to: '2026-12-31',
        scope: 'private',
        groupBy: 'country',
      ),
      isNot(key),
    );
  });

  test('snapshot retry after a failed request clears the error', () async {
    final api = _FakeStatsApiService();
    api.snapshotCompleter = Completer<StatsSnapshot>();
    final provider = StatsProvider(api: api);

    final failed = provider.ensureSnapshot(
      entityType: 'user',
      entityId: 'viewer-a',
      metrics: const <String>['views'],
      scope: 'private',
    );
    api.snapshotCompleter!.completeError(StateError('fixture failure'));
    expect(await failed, isNull);
    expect(
      provider
          .snapshot(
            entityType: 'user',
            entityId: 'viewer-a',
            metrics: const <String>['views'],
            scope: 'private',
          )
          .error,
      isA<StateError>(),
    );

    api.snapshotCompleter = null;
    final retried = await provider.ensureSnapshot(
      entityType: 'user',
      entityId: 'viewer-a',
      metrics: const <String>['views'],
      scope: 'private',
      forceRefresh: true,
    );
    expect(retried, isNotNull);
    expect(api.snapshotCalls, 2);
    expect(
      provider
          .snapshot(
            entityType: 'user',
            entityId: 'viewer-a',
            metrics: const <String>['views'],
            scope: 'private',
          )
          .error,
      isNull,
    );
  });

  test('refresh binding detaches old and disposed refresh providers', () {
    final first = _TrackedAppRefreshProvider();
    final second = _TrackedAppRefreshProvider();
    final provider = StatsProvider(api: _FakeStatsApiService());
    var notifications = 0;
    provider.addListener(() => notifications++);

    provider.bindToRefresh(first);
    provider.bindToRefresh(first);
    expect(first.listenerCount, 1);
    provider.bindToRefresh(second);
    expect(first.listenerCount, 0);
    expect(second.listenerCount, 1);

    first.triggerAll();
    expect(notifications, 0);
    second.triggerAll();
    expect(notifications, 1);

    provider.dispose();
    expect(first.listenerCount, 0);
    expect(second.listenerCount, 0);
    first.dispose();
    second.dispose();
  });

  for (final late in const <String>['value', 'failure', 'none']) {
    test('a forced snapshot does not join an older read, late $late', () async {
      StatsApiService.resetCacheForTesting();
      addTearDown(StatsApiService.resetCacheForTesting);
      final held = _heldStatsService();
      final provider = StatsProvider(api: held.service);
      Future<StatsSnapshot?> read({bool force = false}) =>
          provider.ensureSnapshot(
            entityType: 'user',
            entityId: 'entity-7',
            metrics: const <String>['followers'],
            forceRefresh: force,
          );

      final first = read();
      await _waitForResponses(held.responses, 1);
      final second = read(force: true);
      await _waitForResponses(held.responses, 2);
      expect(held.responses, hasLength(2));

      if (late != 'none') {
        held.responses[1].complete(_snapshotResponse(9));
        await second;
        if (late == 'value') {
          held.responses[0].complete(_snapshotResponse(2));
        } else {
          held.responses[0].completeError(StateError('late failure'));
        }
      } else {
        held.responses[0].complete(_snapshotResponse(2));
        await pumpEventQueue();
        expect(
          provider.snapshot(
            entityType: 'user',
            entityId: 'entity-7',
            metrics: const <String>['followers'],
          ).isLoading,
          isTrue,
        );
        held.responses[1].complete(_snapshotResponse(9));
      }

      expect((await first)?.countFor('followers'), 9);
      expect((await second)?.countFor('followers'), 9);
      expect((await read())?.countFor('followers'), 9);
      expect(
        provider.snapshot(
          entityType: 'user',
          entityId: 'entity-7',
          metrics: const <String>['followers'],
        ).error,
        isNull,
      );
    });
  }

  for (final newerFirst in const <bool>[true, false]) {
    test(
      'a forced series does not join an older read, newerFirst=$newerFirst',
      () async {
        StatsApiService.resetCacheForTesting();
        addTearDown(StatsApiService.resetCacheForTesting);
        final held = _heldStatsService();
        final provider = StatsProvider(api: held.service);
        Future<StatsSeries?> read({bool force = false}) =>
            provider.ensureSeries(
              entityType: 'user',
              entityId: 'entity-7',
              metric: 'views',
              forceRefresh: force,
            );

        final first = read();
        await _waitForResponses(held.responses, 1);
        final second = read(force: true);
        await _waitForResponses(held.responses, 2);
        expect(held.responses, hasLength(2));

        if (newerFirst) {
          held.responses[1].complete(_seriesResponse(9));
          await second;
          held.responses[0].completeError(StateError('late failure'));
        } else {
          held.responses[0].complete(_seriesResponse(2));
          await pumpEventQueue();
          held.responses[1].complete(_seriesResponse(9));
        }

        expect((await first)?.series.single.v, 9);
        expect((await second)?.series.single.v, 9);
        expect(
          provider
              .series(
                entityType: 'user',
                entityId: 'entity-7',
                metric: 'views',
              )
              .error,
          isNull,
        );
      },
      skip: !AppConfig.enableAnalytics,
    );
  }

  test('a caller overtaken twice waits for the newest answer', () async {
    StatsApiService.resetCacheForTesting();
    addTearDown(StatsApiService.resetCacheForTesting);
    final held = _heldStatsService();
    final provider = StatsProvider(api: held.service);
    Future<StatsSnapshot?> read({bool force = false}) =>
        provider.ensureSnapshot(
          entityType: 'user',
          entityId: 'entity-8',
          metrics: const <String>['followers'],
          forceRefresh: force,
        );

    final first = read();
    await _waitForResponses(held.responses, 1);
    final second = read(force: true);
    await _waitForResponses(held.responses, 2);
    held.responses[0].complete(_snapshotResponse(1));
    await pumpEventQueue();
    final third = read(force: true);
    await _waitForResponses(held.responses, 3);
    held.responses[1].complete(_snapshotResponse(2));
    await pumpEventQueue();
    held.responses[2].complete(_snapshotResponse(9));

    expect((await first)?.countFor('followers'), 9);
    expect((await second)?.countFor('followers'), 9);
    expect((await third)?.countFor('followers'), 9);
  });

  test('forced snapshot refresh bypasses a warm real service cache', () async {
    StatsApiService.resetCacheForTesting();
    addTearDown(StatsApiService.resetCacheForTesting);
    final backend = BackendApiService.forBrowserTabTest();
    var requestCount = 0;
    backend.setHttpClient(MockClient((_) async {
      requestCount += 1;
      return _snapshotResponse(requestCount == 1 ? 2 : 9);
    }));
    final api = StatsApiService(api: backend);

    final warm = await api.fetchSnapshot(
      entityType: 'user',
      entityId: 'entity-7',
      metrics: const <String>['followers'],
    );
    expect(warm.countFor('followers'), 2);

    final refreshed = await StatsProvider(api: api).ensureSnapshot(
      entityType: 'user',
      entityId: 'entity-7',
      metrics: const <String>['followers'],
      forceRefresh: true,
    );
    expect(refreshed?.countFor('followers'), 9);
    expect(requestCount, 2);
  });

  test(
    'forced series refresh bypasses a warm real service cache',
    () async {
      StatsApiService.resetCacheForTesting();
      addTearDown(StatsApiService.resetCacheForTesting);
      final backend = BackendApiService.forBrowserTabTest();
      var requestCount = 0;
      backend.setHttpClient(MockClient((_) async {
        requestCount += 1;
        return _seriesResponse(requestCount == 1 ? 2 : 9);
      }));
      final api = StatsApiService(api: backend);
      final provider = StatsProvider(api: api);

      final warm = await api.fetchSeries(
        entityType: 'user',
        entityId: 'entity-7',
        metric: 'views',
      );
      expect(warm.series.single.v, 2);

      final refreshed = await provider.ensureSeries(
        entityType: 'user',
        entityId: 'entity-7',
        metric: 'views',
        forceRefresh: true,
      );
      expect(refreshed?.series.single.v, 9);
      expect(requestCount, 2);
    },
    skip: !AppConfig.enableAnalytics,
  );

  for (final newerFirst in const <bool>[true, false]) {
    test('snapshot tokens keep the newest cache, newerFirst=$newerFirst',
        () async {
      StatsApiService.resetCacheForTesting();
      addTearDown(StatsApiService.resetCacheForTesting);
      final held = _heldStatsService();
      final first = held.service.fetchSnapshot(
        entityType: 'user',
        entityId: 'entity-7',
        metrics: const <String>['followers'],
      );
      await _waitForResponses(held.responses, 1);
      expect(held.responses, hasLength(1));
      final second = held.service.fetchSnapshot(
        entityType: 'user',
        entityId: 'entity-7',
        metrics: const <String>['followers'],
        forceRefresh: true,
      );
      await _waitForResponses(held.responses, 2);
      expect(held.responses, hasLength(2));

      if (newerFirst) {
        held.responses[1].complete(_snapshotResponse(9));
        expect((await second).countFor('followers'), 9);
        held.responses[0].complete(_snapshotResponse(2));
        expect((await first).countFor('followers'), 2);
      } else {
        held.responses[0].complete(_snapshotResponse(2));
        expect((await first).countFor('followers'), 2);
        final joined = held.service.fetchSnapshot(
          entityType: 'user',
          entityId: 'entity-7',
          metrics: const <String>['followers'],
        );
        await _waitForResponses(held.responses, 3);
        expect(held.responses, hasLength(2));
        held.responses[1].complete(_snapshotResponse(9));
        expect((await second).countFor('followers'), 9);
        expect((await joined).countFor('followers'), 9);
      }

      final cached = await held.service.fetchSnapshot(
        entityType: 'user',
        entityId: 'entity-7',
        metrics: const <String>['followers'],
      );
      expect(cached.countFor('followers'), 9);
      expect(held.responses, hasLength(2));
    });

    test('series tokens keep the newest cache, newerFirst=$newerFirst',
        () async {
      StatsApiService.resetCacheForTesting();
      addTearDown(StatsApiService.resetCacheForTesting);
      final held = _heldStatsService();
      final first = held.service.fetchSeries(
        entityType: 'user',
        entityId: 'entity-7',
        metric: 'views',
      );
      await _waitForResponses(held.responses, 1);
      expect(held.responses, hasLength(1));
      final second = held.service.fetchSeries(
        entityType: 'user',
        entityId: 'entity-7',
        metric: 'views',
        forceRefresh: true,
      );
      await _waitForResponses(held.responses, 2);
      expect(held.responses, hasLength(2));

      if (newerFirst) {
        held.responses[1].complete(_seriesResponse(9));
        expect((await second).series.single.v, 9);
        held.responses[0].complete(_seriesResponse(2));
        expect((await first).series.single.v, 2);
      } else {
        held.responses[0].complete(_seriesResponse(2));
        expect((await first).series.single.v, 2);
        final joined = held.service.fetchSeries(
          entityType: 'user',
          entityId: 'entity-7',
          metric: 'views',
        );
        await _waitForResponses(held.responses, 3);
        expect(held.responses, hasLength(2));
        held.responses[1].complete(_seriesResponse(9));
        expect((await second).series.single.v, 9);
        expect((await joined).series.single.v, 9);
      }

      final cached = await held.service.fetchSeries(
        entityType: 'user',
        entityId: 'entity-7',
        metric: 'views',
      );
      expect(cached.series.single.v, 9);
      expect(held.responses, hasLength(2));
    });
  }

  testWidgets(
      'StatsProvider does not throw when ensureSnapshot is triggered from build',
      (tester) async {
    final api = _FakeStatsApiService();
    final provider = StatsProvider(api: api);

    await tester.pumpWidget(
      ChangeNotifierProvider<StatsProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: _BuildTimeSnapshotProbe(),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('ok'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _BuildTimeSnapshotProbe extends StatelessWidget {
  const _BuildTimeSnapshotProbe();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StatsProvider>();
    unawaited(provider.ensureSnapshot(
      entityType: 'platform',
      entityId: 'global',
      metrics: const <String>['artworks'],
      scope: 'public',
    ));
    final snapshot = provider
        .snapshot(
          entityType: 'platform',
          entityId: 'global',
          metrics: const <String>['artworks'],
          scope: 'public',
        )
        .value;
    return Text(snapshot == null ? 'loading' : 'ok');
  }
}
