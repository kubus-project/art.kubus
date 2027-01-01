import 'dart:async';
import 'dart:io';

import 'package:art_kubus/services/spatial_web_delivery.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/services/ar_splat_placement.dart';
import 'package:art_kubus/services/ar_splat_cache_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('Android AR scan choice', () {
    test('chooses the phone preview before mobile variants', () {
      final history = _history(<SpatialVariant>[
        _variant('spatial_archive', 'spz', 'archive'),
        _variant('spatial_mobile', 'ply', 'mobile'),
        _variant('spatial_preview', 'splat', 'preview'),
      ]);

      final selected = ArSplatPlacementRules.preferredVariant(
        history,
        isAndroid: true,
        isWeb: false,
        hasModel: false,
      );

      expect(selected?.cid, 'preview');
    });

    test(
      'skips unsupported variants and leaves archive for explicit choice',
      () {
        final history = _history(<SpatialVariant>[
          _variant('spatial_preview', 'ksplat', 'ksplat'),
          _variant('spatial_mobile', 'sog', 'sog'),
          _variant('spatial_archive', 'ply', 'archive'),
        ]);

        final selected = ArSplatPlacementRules.preferredVariant(
          history,
          isAndroid: true,
          isWeb: false,
          hasModel: false,
        );
        expect(selected, isNull);
        expect(
          ArSplatPlacementRules.preferredContentVariant(
            SpatialContent(
              id: 'invalid-cid',
              type: 'gaussianSplat',
              artworkId: 'art-1',
              captureId: 'capture-1',
              capturedAt: DateTime.utc(2026),
              variants: <SpatialVariant>[
                _variant('spatial_preview', 'splat', '../private'),
              ],
            ),
            constrained: true,
          ),
          isNull,
        );
        expect(
          ArSplatPlacementRules.preferredContentVariant(
            SpatialContent(
              id: 'unsupported',
              type: 'gaussianSplat',
              artworkId: 'art-1',
              captureId: 'capture-1',
              capturedAt: DateTime.utc(2026),
              variants: <SpatialVariant>[
                _variant('spatial_preview', 'ksplat', 'ksplat'),
                _variant('spatial_archive', 'sog', 'sog'),
              ],
            ),
            constrained: true,
          ),
          isNull,
        );
      },
    );

    test(
      'keeps a model ahead of a scan and never offers scans on iPhone or web',
      () {
        final history = _history(<SpatialVariant>[
          _variant('spatial_preview', 'splat', 'preview'),
        ]);

        expect(
          ArSplatPlacementRules.preferredVariant(
            history,
            isAndroid: true,
            isWeb: false,
            hasModel: true,
          ),
          isNull,
        );
        for (final platform in <({bool android, bool web})>[
          (android: false, web: false),
          (android: false, web: true),
        ]) {
          expect(
            ArSplatPlacementRules.preferredVariant(
              history,
              isAndroid: platform.android,
              isWeb: platform.web,
              hasModel: false,
            ),
            isNull,
          );
        }
      },
    );

    test('a withdrawn or unpublished history cannot offer its old scan', () {
      expect(
        ArSplatPlacementRules.preferredVariant(
          const ArtworkSpatialHistory(history: <ArtworkSpatialCapture>[]),
          isAndroid: true,
          isWeb: false,
          hasModel: false,
        ),
        isNull,
      );
      final withdrawn = _history(<SpatialVariant>[
        _variant('spatial_preview', 'splat', 'withdrawn'),
      ]);
      expect(
        ArSplatPlacementRules.preferredVariant(
          ArtworkSpatialHistory(
            history: <ArtworkSpatialCapture>[
              ArtworkSpatialCapture(
                id: 'capture-1',
                artworkId: 'art-1',
                capturedAt: DateTime.utc(2026),
                publishedAt: DateTime.utc(2026),
                version: 1,
                variants: withdrawn.history.single.variants,
                isCurrent: false,
              ),
            ],
          ),
          isAndroid: true,
          isWeb: false,
          hasModel: false,
        ),
        isNull,
      );
      final unpublished = SpatialContent(
        id: 'draft',
        type: 'gaussianSplat',
        artworkId: 'art-1',
        captureId: 'capture-1',
        capturedAt: DateTime.utc(2026),
        unpublished: true,
        variants: <SpatialVariant>[
          _variant('spatial_preview', 'splat', 'private'),
        ],
      );
      expect(
        ArSplatPlacementRules.preferredContentVariant(
          unpublished,
          constrained: true,
        ),
        isNull,
      );
    });
  });

  test('the camera enforces its file and point budgets before rendering', () {
    expect(
      ArSplatPlacementRules.acceptsByteCounts(
        declaredBytes: ArSplatPlacementRules.maxBytes,
        receivedBytes: ArSplatPlacementRules.maxBytes,
      ),
      isTrue,
    );
    expect(
      ArSplatPlacementRules.acceptsByteCounts(
        declaredBytes: ArSplatPlacementRules.maxBytes + 1,
        receivedBytes: 0,
      ),
      isFalse,
    );
    expect(
      ArSplatPlacementRules.acceptsByteCounts(
        declaredBytes: null,
        receivedBytes: ArSplatPlacementRules.maxBytes + 1,
      ),
      isFalse,
    );
    expect(
      ArSplatPlacementRules.acceptsPointCount(
        ArSplatPlacementRules.maxPoints,
      ),
      isTrue,
    );
    expect(
      ArSplatPlacementRules.acceptsPointCount(
        ArSplatPlacementRules.maxPoints + 1,
      ),
      isFalse,
    );
  });

  test(
    'uses the recorded scale and Euler orientation with a floor default',
    () {
      final metadata = ArSplatPlacementMetadata.fromViewerTransform(
        <String, dynamic>{
          'position': <double>[0.1, 0.2, 0.3],
          'rotation': <double>[0, 0, 1.5707963267948966],
          'scale': <double>[0.5, 0.75, 1.0],
        },
      );

      expect(metadata.position, <double>[0.1, 0.2, 0.3]);
      expect(metadata.recordedScale, <double>[0.5, 0.75, 1.0]);
      expect(metadata.orientation[2], closeTo(0.70710678, 1e-6));
      expect(metadata.orientation[3], closeTo(0.70710678, 1e-6));
      expect(metadata.floorOrigin, <double>[0, 1, 0]);
    },
  );

  test(
      'a scan without recorded orientation turns upright around its floor base',
      () {
    final metadata = ArSplatPlacementMetadata.fromViewerTransform(
      <String, dynamic>{'scaleMetres': 1.2},
    );

    expect(metadata.orientation, <double>[1, 0, 0, 0]);
    expect(metadata.floorOrigin, <double>[0, 1, 0]);
  });

  test('keeps a recorded floor origin when transform is a matrix', () {
    final metadata = ArSplatPlacementMetadata.fromViewerTransform(
      <String, dynamic>{
        'matrix': <double>[
          1,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          1,
        ],
        'floorOrigin': <double>[0, -1, 0],
      },
    );

    expect(metadata.floorOrigin, <double>[0, -1, 0]);
  });

  test(
    'the cache writer refuses declared and streamed oversize files',
    () async {
      final directory =
          await Directory.systemTemp.createTemp('ar-splat-limit-');
      addTearDown(() => directory.delete(recursive: true));

      final declaredDestination = File('${directory.path}/declared.splat');
      await expectLater(
        ArSplatCacheWriter(maxBytes: 4).write(
          Stream<List<int>>.empty(),
          declaredDestination,
          declaredBytes: 5,
        ),
        throwsA(isA<ArSplatLoadLimitException>()),
      );
      expect(await File('${declaredDestination.path}.part').exists(), isFalse);

      final streamedDestination = File('${directory.path}/streamed.splat');
      await expectLater(
        ArSplatCacheWriter(maxBytes: 4).write(
          Stream<List<int>>.fromIterable(<List<int>>[
            <int>[1, 2, 3],
            <int>[4, 5],
          ]),
          streamedDestination,
          declaredBytes: null,
        ),
        throwsA(isA<ArSplatLoadLimitException>()),
      );
      expect(await File('${streamedDestination.path}.part').exists(), isFalse);
      expect(await streamedDestination.exists(), isFalse);
    },
  );

  test('the gated loader sweeps only its own leftovers and keeps one scan',
      () async {
    final root = await Directory.systemTemp.createTemp('ar-splat-cache-');
    addTearDown(() => root.delete(recursive: true));
    final cache = Directory('${root.path}${Platform.pathSeparator}ar-splats');
    await cache.create();
    final stale = File('${cache.path}${Platform.pathSeparator}scan-123.splat');
    final partial =
        File('${cache.path}${Platform.pathSeparator}scan-124.ply.part');
    final unrelated = File('${cache.path}${Platform.pathSeparator}keep.txt');
    final parentFile =
        File('${root.path}${Platform.pathSeparator}scan-125.splat');
    await stale.writeAsBytes(<int>[1]);
    await partial.writeAsBytes(<int>[2]);
    await unrelated.writeAsBytes(<int>[3]);
    await parentFile.writeAsBytes(<int>[4]);

    final requested = <Uri>[];
    final loader = ArSplatCacheLoader(
      cacheDirectory: () async => root,
      backendBase: 'https://backend.example.test',
      clientFactory: () => MockClient((request) async {
        requested.add(request.url);
        return http.Response.bytes(<int>[7, 8, 9], 200);
      }),
    );
    addTearDown(loader.dispose);

    final firstPath =
        await loader.download(_variant('spatial_preview', 'splat', 'scan-a'));
    expect(
      requested.single.toString(),
      SpatialWebDelivery.candidateUrls(
        'scan-a',
        backendBase: 'https://backend.example.test',
      ).single,
    );
    expect(await stale.exists(), isFalse);
    expect(await partial.exists(), isFalse);
    expect(await unrelated.exists(), isTrue);
    expect(await parentFile.exists(), isTrue);

    final secondPath =
        await loader.download(_variant('spatial_preview', 'splat', 'scan-b'));
    expect(requested, hasLength(2));
    expect(File(firstPath).existsSync(), isFalse,
        reason:
            'SceneView already decoded the previous file into its live node');
    expect(await File(secondPath).exists(), isTrue);
    final generated = await cache.list().where((entity) {
      return entity is File &&
          RegExp(r'^scan-\d+\.(splat|spz|ply)(\.part)?$')
              .hasMatch(entity.uri.pathSegments.last);
    }).toList();
    expect(generated, hasLength(1));
  });

  test('a scan nobody waits for any more ends and lets the next one start',
      () async {
    final root = await Directory.systemTemp.createTemp('ar-splat-cancel-');
    final first = StreamController<List<int>>();
    addTearDown(first.close);
    final loader = ArSplatCacheLoader(
      cacheDirectory: () async => root,
      backendBase: 'https://backend.example.test',
      clientFactory: () => MockClient.streaming((request, _) async {
        final slow = request.url.toString().contains('scan-slow');
        return http.StreamedResponse(
          slow ? first.stream : Stream<List<int>>.value(<int>[7, 8, 9]),
          200,
        );
      }),
    );
    addTearDown(() async {
      await loader.dispose();
      await root.delete(recursive: true);
    });

    final slow =
        loader.download(_variant('spatial_preview', 'splat', 'scan-slow'));
    final slowEnds = expectLater(slow, throwsA(isA<ArSplatLoadCancelled>()));
    first.add(<int>[1, 2]);
    // The first bytes stand in a partial file.
    await _until(() => _generatedScans(root).length == 1);
    final wanted =
        loader.download(_variant('spatial_preview', 'splat', 'scan-behind'));
    final wantedEnds =
        expectLater(wanted, throwsA(isA<ArSplatLoadCancelled>()));

    loader.cancelPending();
    await slowEnds.timeout(const Duration(seconds: 5));
    await wantedEnds.timeout(const Duration(seconds: 5));
    expect(_generatedScans(root), isEmpty);

    final next = await loader
        .download(_variant('spatial_preview', 'splat', 'scan-next'))
        .timeout(const Duration(seconds: 5));
    expect(await File(next).readAsBytes(), <int>[7, 8, 9]);
  });

  test('a scan whose request is never answered can be left', () async {
    final root = await Directory.systemTemp.createTemp('ar-splat-silent-');
    final silent = Completer<http.StreamedResponse>();
    final loader = ArSplatCacheLoader(
      cacheDirectory: () async => root,
      backendBase: 'https://backend.example.test',
      clientFactory: () => MockClient.streaming((request, _) => silent.future),
    );
    addTearDown(() async {
      await loader.dispose();
      await root.delete(recursive: true);
    });
    final ends = expectLater(
      loader.download(_variant('spatial_preview', 'splat', 'scan-silent')),
      throwsA(isA<ArSplatLoadCancelled>()),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    loader.cancelPending();
    await ends.timeout(const Duration(seconds: 5));
  });

  test('a scan that only drips ends after the time for the whole download',
      () async {
    SpatialWebDelivery.loadTimeoutOverride = const Duration(milliseconds: 300);
    addTearDown(() => SpatialWebDelivery.loadTimeoutOverride = null);
    final root = await Directory.systemTemp.createTemp('ar-splat-drip-');
    final loader = ArSplatCacheLoader(
      cacheDirectory: () async => root,
      backendBase: 'https://backend.example.test',
      clientFactory: () => MockClient.streaming(
        (request, _) async => http.StreamedResponse(
          Stream<List<int>>.periodic(
            const Duration(milliseconds: 40),
            (_) => <int>[1],
          ),
          200,
        ),
      ),
    );
    addTearDown(() async {
      await loader.dispose();
      await root.delete(recursive: true);
    });
    await expectLater(
      loader
          .download(_variant('spatial_preview', 'splat', 'scan-drip'))
          .timeout(const Duration(seconds: 5)),
      throwsA(
        isA<TimeoutException>().having(
          (error) => error.message,
          'message',
          'The scan took too long to load.',
        ),
      ),
    );
    expect(_generatedScans(root), isEmpty);
  });

  test('404 and 503 on the publication gate write no fallback scan', () async {
    for (final status in <int>[404, 503]) {
      final root = await Directory.systemTemp.createTemp('ar-splat-gate-');
      addTearDown(() => root.delete(recursive: true));
      final localCopy = File(
        '${root.path}${Platform.pathSeparator}same-variant-local.splat',
      );
      await localCopy.writeAsBytes(<int>[1, 2, 3]);
      final requested = <Uri>[];
      final loader = ArSplatCacheLoader(
        cacheDirectory: () async => root,
        backendBase: 'https://backend.example.test',
        clientFactory: () => MockClient((request) async {
          requested.add(request.url);
          return http.Response.bytes(const <int>[], status);
        }),
      );
      addTearDown(loader.dispose);
      final variant = SpatialVariant(
        role: 'spatial_preview',
        cid: 'same-$status',
        sizeBytes: 3,
        mimeType: 'application/octet-stream',
        format: 'splat',
        storageClass: 'ipfs',
        localPath: localCopy.path,
      );

      await expectLater(loader.download(variant), throwsA(isA<StateError>()));

      expect(requested, <Uri>[
        Uri.parse(SpatialWebDelivery.candidateUrls(
          variant.cid,
          backendBase: 'https://backend.example.test',
        ).single),
      ]);
      expect(await localCopy.exists(), isTrue);
      final cache = Directory('${root.path}${Platform.pathSeparator}ar-splats');
      if (await cache.exists()) {
        expect(
          await cache
              .list()
              .where((entity) =>
                  entity is File &&
                  entity.uri.pathSegments.last.startsWith('scan-'))
              .toList(),
          isEmpty,
        );
      }
    }
  });

  test('a cache read cancelled before its first byte ends too', () async {
    final directory = await Directory.systemTemp.createTemp('ar-splat-early-');
    final source = StreamController<List<int>>();
    final destination =
        File('${directory.path}${Platform.pathSeparator}scan.splat');
    final writer = ArSplatCacheWriter();
    final ends = expectLater(
      writer.write(source.stream, destination, declaredBytes: null),
      throwsA(isA<ArSplatLoadCancelled>()),
    );
    // The folder is still being made: there is nothing to end yet.
    await writer.cancel();
    await ends.timeout(const Duration(seconds: 5));
    expect(await File('${destination.path}.part').exists(), isFalse);
    expect(await destination.exists(), isFalse);
    await directory.delete(recursive: true);
  });

  test(
    'leaving an in-flight cache read cancels it and removes the partial file',
    () async {
      final directory = await Directory.systemTemp.createTemp('ar-splat-test-');
      addTearDown(() => directory.delete(recursive: true));
      final source = StreamController<List<int>>();
      final destination =
          File('${directory.path}${Platform.pathSeparator}scan.splat');
      final partial = File('${destination.path}.part');
      final writer = ArSplatCacheWriter();
      final loading = writer.write(
        source.stream,
        destination,
        declaredBytes: null,
      );
      source.add(<int>[1, 2]);
      await _until(partial.existsSync);

      await writer.cancel();

      await expectLater(loading, throwsA(isA<ArSplatLoadCancelled>()));
      expect(await partial.exists(), isFalse);
      expect(await destination.exists(), isFalse);
      await source.close();
    },
  );
}

List<String> _generatedScans(Directory root) {
  final cache = Directory('${root.path}${Platform.pathSeparator}ar-splats');
  if (!cache.existsSync()) return const <String>[];
  return [
    for (final entity in cache.listSync())
      if (entity.uri.pathSegments.last.startsWith('scan-')) entity.path,
  ];
}

Future<void> _until(bool Function() ready) async {
  for (var i = 0; i < 200 && !ready(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ready(), isTrue);
}

SpatialVariant _variant(String role, String format, String cid) =>
    SpatialVariant(
      role: role,
      cid: cid,
      sizeBytes: 1024,
      mimeType: 'application/octet-stream',
      format: format,
      storageClass: 'ipfs',
    );

ArtworkSpatialHistory _history(List<SpatialVariant> variants) =>
    ArtworkSpatialHistory(
      history: <ArtworkSpatialCapture>[
        ArtworkSpatialCapture(
          id: 'capture-1',
          artworkId: 'art-1',
          capturedAt: DateTime.utc(2026),
          publishedAt: DateTime.utc(2026),
          version: 1,
          variants: variants,
          isCurrent: true,
        ),
      ],
    );
