import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PublicFallbackService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    service = PublicFallbackService();
    await service.resetForTesting();
  });

  test(
    'refreshBackendMode enters snapshot fallback after primary outages and recovers after two primary successes',
    () async {
      var isHealthy = false;
      final requestedHosts = <String>[];

      service.bindHttpClient(
        MockClient((request) async {
          requestedHosts.add(request.url.host);
          if (request.url.path != '/health/writable') {
            return http.Response('Not Found', 404);
          }

          if (request.url.host == Uri.parse(AppConfig.baseApiUrl).host &&
              isHealthy) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'writable': true,
                'databaseRole': 'primary',
              }),
              200,
            );
          }
          throw Exception('offline');
        }),
      );

      await service.refreshBackendMode();
      await service.refreshBackendMode();
      expect(service.mode, AppRuntimeMode.live);

      await service.refreshBackendMode();
      expect(service.mode, AppRuntimeMode.ipfsFallback);
      expect(service.consecutiveBackendFailures, 3);

      isHealthy = true;

      await service.refreshBackendMode();
      expect(service.mode, AppRuntimeMode.ipfsFallback);
      expect(service.consecutiveRecoverySuccesses, 1);

      await service.refreshBackendMode();
      expect(service.mode, AppRuntimeMode.live);
      expect(
        requestedHosts,
        List<String>.filled(5, Uri.parse(AppConfig.baseApiUrl).host),
      );
    },
  );

  test(
      'loadRegistry and loadDatasetArray cache DNSLink registry data for offline reuse',
      () async {
    const artworksCid =
        'bafybeigdyrzt5bq2dp2i5m2h3x2p6g7c6f3s4n5m6p7q8r9s0t1u2v3w4';
    const placeholderCid =
        'bafybeihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku';
    final requestPaths = <String>[];
    final registryJson = jsonEncode(<String, dynamic>{
      'version': '2026-03-28',
      'generatedAt': '2026-03-28T12:00:00Z',
      'datasets': <String, dynamic>{
        'artworks': <String, dynamic>{
          'cid': artworksCid,
          'generatedAt': '2026-03-28T12:00:00Z',
        },
        for (final key in PublicFallbackService.requiredDatasetKeys
            .where((entry) => entry != 'artworks'))
          key: <String, dynamic>{
            'cid': placeholderCid,
            'generatedAt': '2026-03-28T12:00:00Z',
          },
      },
    });
    final artworksJson = jsonEncode(<Map<String, dynamic>>[
      <String, dynamic>{'id': 'art-1', 'title': 'Snapshot Artwork'},
    ]);

    service.bindHttpClient(
      MockClient((request) async {
        requestPaths.add(request.url.path);
        if (request.url.path
            .contains('/ipns/public.kubus.site/public-index.json')) {
          return http.Response(registryJson, 200);
        }
        if (request.url.path.contains('/ipfs/$artworksCid')) {
          return http.Response(artworksJson, 200);
        }
        return http.Response('Not Found', 404);
      }),
    );

    final registry = await service.loadRegistry(forceRefresh: true);
    final artworks = await service.loadDatasetArray(
      'artworks',
      forceRefresh: true,
    );

    expect(registry, isNotNull);
    expect(registry!.datasets['artworks']?.cid, artworksCid);
    expect(artworks, hasLength(1));
    expect(artworks.first['id'], 'art-1');
    expect(
      requestPaths,
      contains(contains('/ipns/public.kubus.site/public-index.json')),
    );
    expect(requestPaths, contains(contains('/ipfs/$artworksCid')));

    await service.resetForTesting();
    service.bindHttpClient(
      MockClient((_) async => throw Exception('offline')),
    );

    final cachedRegistry = await service.loadRegistry();
    final cachedArtworks = await service.loadDatasetArray('artworks');

    expect(cachedRegistry, isNotNull);
    expect(cachedRegistry!.datasets['artworks']?.cid, artworksCid);
    expect(cachedArtworks, hasLength(1));
    expect(cachedArtworks.first['title'], 'Snapshot Artwork');
  });

  test('snapshot reads withhold markers and cached exhibition marker links',
      () async {
    const markerCid =
        'bafybeigdyrzt5bq2dp2i5m2h3x2p6g7c6f3s4n5m6p7q8r9s0t1u2v3w4';
    const exhibitionCid =
        'bafybeihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku';
    const placeholderCid =
        'bafybeibwzif3usj2hej4gkd5xwhkq6xrj2a6o3ilol4w6a7fdj3lvz2xsi';
    final registryJson = jsonEncode(<String, dynamic>{
      'version': '2026-10-23',
      'generatedAt': '2026-10-23T00:00:00Z',
      'datasets': <String, dynamic>{
        for (final key in PublicFallbackService.requiredDatasetKeys)
          key: <String, dynamic>{
            'cid': key == 'markers'
                ? markerCid
                : key == 'exhibitions'
                    ? exhibitionCid
                    : placeholderCid,
            'generatedAt': '2026-10-23T00:00:00Z',
          },
      },
    });

    service.bindHttpClient(
      MockClient((request) async {
        if (request.url.path
            .contains('/ipns/public.kubus.site/public-index.json')) {
          return http.Response(registryJson, 200);
        }
        if (request.url.path.contains('/ipfs/$exhibitionCid')) {
          return http.Response(
            jsonEncode(<Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'exhibition-1',
                'title': 'Snapshot Exhibition',
                'markerIds': <String>['marker-public'],
                'marker_ids': <String>['marker-legacy'],
              },
            ]),
            200,
          );
        }
        if (request.url.path.contains('/ipfs/$markerCid')) {
          return http.Response(
            jsonEncode(<Map<String, dynamic>>[
              <String, dynamic>{'id': 'marker-public'},
            ]),
            200,
          );
        }
        return http.Response('Not Found', 404);
      }),
    );

    final initialExhibitions = await service.loadDatasetArray(
      'exhibitions',
      forceRefresh: true,
    );
    expect(initialExhibitions, hasLength(1));
    expect(initialExhibitions.single['title'], 'Snapshot Exhibition');
    expect(initialExhibitions.single.containsKey('markerIds'), isFalse);
    expect(initialExhibitions.single.containsKey('marker_ids'), isFalse);

    await service.resetForTesting();
    for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i++) {
      service.recordBackendFailure();
    }
    expect(service.mode, AppRuntimeMode.ipfsFallback);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'public_snapshot_dataset_raw_cache_v1_markers',
      jsonEncode(<Map<String, dynamic>>[
        <String, dynamic>{'id': 'stale-cached-marker'},
      ]),
    );
    await prefs.setString(
      'public_snapshot_dataset_cid_cache_v1_markers',
      markerCid,
    );
    service.bindHttpClient(
      MockClient((_) async => throw Exception('offline')),
    );

    final cachedExhibitions = await service.loadDatasetArray('exhibitions');
    final cachedMarkers = await service.loadDatasetArray('markers');
    expect(cachedExhibitions, hasLength(1));
    expect(cachedExhibitions.single['title'], 'Snapshot Exhibition');
    expect(cachedExhibitions.single.containsKey('markerIds'), isFalse);
    expect(cachedExhibitions.single.containsKey('marker_ids'), isFalse);
    expect(cachedMarkers, isEmpty);
  });

  test(
    'refreshBackendMode continues probing only the configured API during prolonged snapshot outages',
    () async {
      final requestedHosts = <String>[];

      service.bindHttpClient(
        MockClient((request) async {
          requestedHosts.add(request.url.host);
          if (request.url.path != '/health/writable') {
            return http.Response('Not Found', 404);
          }

          throw Exception('offline');
        }),
      );

      for (var i = 0; i < 9; i++) {
        await service.refreshBackendMode();
      }

      expect(service.mode, AppRuntimeMode.ipfsFallback);
      expect(service.consecutiveBackendFailures, 9);
      expect(requestedHosts,
          List<String>.filled(9, Uri.parse(AppConfig.baseApiUrl).host));
    },
  );

  test(
    'refreshBackendMode never probes a host named by a health response',
    () async {
      final requestedHosts = <String>[];

      service.bindHttpClient(
        MockClient((request) async {
          requestedHosts.add(request.url.host);
          if (request.url.path != '/health/writable') {
            return http.Response('Not Found', 404);
          }
          return http.Response(
            jsonEncode(<String, dynamic>{
              'writable': false,
              'databaseRole': 'replica',
              'switchRecommended': true,
              'preferredWriteBaseUrl': 'https://other.example.test',
              'preferredReadBaseUrl': 'https://other.example.test',
              'nodeApiBaseUrl': 'https://other.example.test',
            }),
            503,
          );
        }),
      );

      for (var i = 0; i < 3; i++) {
        await service.refreshBackendMode();
      }

      expect(
        requestedHosts,
        List<String>.filled(3, Uri.parse(AppConfig.baseApiUrl).host),
      );
    },
  );
}
