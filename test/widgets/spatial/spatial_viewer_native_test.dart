import 'dart:async';

import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/spatial_content_proxy.dart';
import 'package:art_kubus/services/spatial_device_class.dart';
import 'package:art_kubus/services/spatial_web_delivery.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/spatial/spatial_viewer_native.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _mib = 1024 * 1024;
const _poster = 'https://example.test/cover.jpg';

SpatialVariant _variant(String role, String cid, int bytes) => SpatialVariant(
      role: role,
      cid: cid,
      sizeBytes: bytes,
      mimeType: 'application/octet-stream',
      format: 'ply',
      storageClass: 'warm',
    );

SpatialContent _content(
  List<SpatialVariant> variants, {
  bool unpublished = false,
}) =>
    SpatialContent(
      id: 'spatial-1',
      type: 'gaussianSplat',
      artworkId: 'art-1',
      captureId: 'capture-1',
      capturedAt: DateTime.utc(2026, 11, 27),
      variants: variants,
      unpublished: unpublished,
    );

/// Records which content the viewer asked a route for. It offers none unless
/// told otherwise, so a load that starts ends in the error state without a
/// WebView.
class _RecordingNode extends KubusNodeService {
  _RecordingNode({this.candidates = const <KubusContentCandidate>[]})
      : super(isWeb: false);

  final List<KubusContentCandidate> candidates;
  final List<String> asked = <String>[];
  final List<bool> allowPublicCalls = <bool>[];

  @override
  Future<List<KubusContentCandidate>> resolveContentCandidates(
    String raw, {
    String? localPath,
    bool allowPublic = true,
  }) async {
    asked.add(raw);
    allowPublicCalls.add(allowPublic);
    return candidates;
  }
}

final List<KubusContentCandidate> _oneRoute = <KubusContentCandidate>[
  KubusContentCandidate(
    uri: Uri.parse('https://content.example.test/x'),
    source: 'test',
  ),
];

/// Only remembers whether it was closed.
class _Proxy implements SpatialContentProxy {
  bool closed = false;

  @override
  Uri get uri => Uri.parse('http://127.0.0.1:1/token/spatial');

  @override
  Future<void> close() async => closed = true;
}

Widget _host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SizedBox(width: 400, height: 400, child: child)),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump();
  }
}

bool _hasPoster(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .any((image) => image.image is NetworkImage);

void main() {
  tearDown(() => SpatialDeviceClass.debugSignals = null);

  final full = _content([
    _variant('spatial_archive', 'cid-archive', 300 * _mib),
    _variant('spatial_mobile', 'cid-mobile', 120 * _mib),
    _variant('spatial_preview', 'cid-preview', 10 * _mib),
  ]);

  group('which variant opens by itself', () {
    test('a constrained device opens the preview first', () {
      expect(nativePreferredVariant(full, constrained: true)?.role,
          'spatial_preview');
    });

    test('an unconstrained device opens the optimised model first', () {
      expect(nativePreferredVariant(full, constrained: false)?.role,
          'spatial_mobile');
    });

    test('the order is the shared one, with the archive last', () {
      for (final constrained in [false, true]) {
        final roles = SpatialWebDelivery.defaultRoles(constrained: constrained);
        // Dropping each role in turn walks the shared order, then the archive.
        for (var i = 0; i < roles.length; i++) {
          final without = _content([
            for (final v in full.variants)
              if (!roles.take(i + 1).contains(v.role)) v,
          ]);
          final expected =
              i + 1 < roles.length ? roles[i + 1] : 'spatial_archive';
          expect(
              nativePreferredVariant(without, constrained: constrained)?.role,
              expected);
        }
      }
    });

    test('nothing viewable gives no variant', () {
      expect(
          nativePreferredVariant(
            _content([
              SpatialVariant(
                role: 'spatial_mobile',
                cid: 'c',
                sizeBytes: 1,
                mimeType: 'model/gltf-binary',
                format: 'glb',
                storageClass: 'warm',
              ),
            ]),
            constrained: true,
          ),
          isNull);
    });
  });

  group('consent', () {
    testWidgets(
        'a constrained phone with only a large optimised model waits for '
        'the visitor and shows the poster', (tester) async {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(nativeMobile: true);
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content:
            _content([_variant('spatial_mobile', 'cid-mobile', 90 * _mib)]),
        nodeService: node,
        posterUrl: _poster,
      )));
      await _settle(tester);
      expect(find.textContaining('Load full quality'), findsOneWidget);
      expect(node.asked, isEmpty);
      expect(_hasPoster(tester), isTrue);
    });

    testWidgets('an optimised model of unknown size waits as well',
        (tester) async {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(nativeMobile: true);
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: _content([_variant('spatial_mobile', 'cid-mobile', 0)]),
        nodeService: node,
      )));
      await _settle(tester);
      expect(find.text('Load full quality'), findsOneWidget);
      expect(node.asked, isEmpty);
    });

    testWidgets('the preview opens without asking', (tester) async {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(nativeMobile: true);
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: full,
        nodeService: node,
      )));
      await _settle(tester);
      expect(node.asked, ['ipfs://cid-preview']);
      expect(find.textContaining('Load full quality'), findsNothing);
    });
  });

  group('poster fallback', () {
    testWidgets('a failed load keeps the poster behind the message',
        (tester) async {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(nativeMobile: true);
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: full,
        nodeService: node,
        posterUrl: _poster,
      )));
      await _settle(tester);
      expect(find.text('This did not load.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(_hasPoster(tester), isTrue);
    });

    testWidgets('a record with no viewable variant shows the poster',
        (tester) async {
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: _content(const <SpatialVariant>[]),
        nodeService: node,
        posterUrl: _poster,
      )));
      await _settle(tester);
      expect(find.text('This did not load.'), findsOneWidget);
      expect(_hasPoster(tester), isTrue);
    });

    testWidgets('no poster given draws no image', (tester) async {
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: _content(const <SpatialVariant>[]),
        nodeService: _RecordingNode(),
      )));
      await _settle(tester);
      expect(_hasPoster(tester), isFalse);
    });
  });

  testWidgets('unpublished spatial work requests no public content route',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(nativeMobile: true);
    final node = _RecordingNode();
    await tester.pumpWidget(_host(debugNativeSpatialViewer(
      content: _content(
        [_variant('spatial_preview', 'private-cid', 10 * _mib)],
        unpublished: true,
      ),
      nodeService: node,
    )));
    await _settle(tester);

    expect(node.allowPublicCalls, [false]);
  });

  group('choosing a quality from the menu', () {
    Future<void> openMenuAndPickOptimised(WidgetTester tester) async {
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Optimised'));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'a large optimised model is offered while the preview stays, and '
        'declining returns to the preview', (tester) async {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(nativeMobile: true);
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: full,
        nodeService: node,
        loaded: true,
      )));
      await tester.pump();
      await openMenuAndPickOptimised(tester);
      // R55 presents the offer in a flat family dialog; the viewer controls
      // stay behind it and nothing is downloaded before Continue.
      expect(find.byType(KubusAlertDialog), findsOneWidget);
      expect(find.text('Load the full-quality model?'), findsOneWidget,
          reason: 'the size question still names the offered quality');
      expect(find.byTooltip('Reset view'), findsOneWidget);
      expect(find.text('Preview'), findsWidgets);
      expect(node.asked, isEmpty);

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.byType(KubusAlertDialog), findsNothing);
      expect(find.byTooltip('Reset view'), findsOneWidget);
      expect(node.asked, isEmpty);
    });

    testWidgets('accepting the offer loads the chosen variant', (tester) async {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(nativeMobile: true);
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: full,
        nodeService: node,
        loaded: true,
      )));
      await tester.pump();
      await openMenuAndPickOptimised(tester);
      // The dialog's filled action accepts the exact same quality offer.
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await _settle(tester);
      expect(node.asked, ['ipfs://cid-mobile']);
    });
  });

  group('choosing the archive from the menu', () {
    Future<void> openMenuAndPickArchive(WidgetTester tester) async {
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archival'));
      await tester.pumpAndSettle();
    }

    for (final bytes in [300 * _mib, 0]) {
      testWidgets(
          'an archive of ${bytes == 0 ? 'unknown size' : '300 MiB'} is '
          'offered, not downloaded, and loads once accepted', (tester) async {
        SpatialDeviceClass.debugSignals =
            const SpatialDeviceSignals(nativeMobile: true);
        final node = _RecordingNode();
        await tester.pumpWidget(_host(debugNativeSpatialViewer(
          content: _content([
            _variant('spatial_archive', 'cid-archive', bytes),
            _variant('spatial_preview', 'cid-preview', 10 * _mib),
          ]),
          nodeService: node,
          loaded: true,
        )));
        await tester.pump();
        await openMenuAndPickArchive(tester);
        // R55 uses the flat confirmation dialog for the archive size question.
        expect(find.byType(KubusAlertDialog), findsOneWidget);
        expect(find.text('Load a large archive?'), findsOneWidget);
        expect(
          find.textContaining(bytes == 0
              ? 'This download is large and its size is not known.'
              : 'This download is about'),
          findsOneWidget,
          reason: 'the dialog still presents the offered size question',
        );
        expect(find.byTooltip('Reset view'), findsOneWidget);
        expect(node.asked, isEmpty);

        await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
        await _settle(tester);
        expect(node.asked, ['ipfs://cid-archive']);
      });
    }

    testWidgets('a small archive of known size loads on one tap, as on the web',
        (tester) async {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(nativeMobile: true);
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: _content([
          _variant('spatial_archive', 'cid-archive', 20 * _mib),
          _variant('spatial_preview', 'cid-preview', 10 * _mib),
        ]),
        nodeService: node,
        loaded: true,
      )));
      await tester.pump();
      await openMenuAndPickArchive(tester);
      await _settle(tester);
      expect(node.asked, ['ipfs://cid-archive']);
    });
  });

  group('fullscreen', () {
    testWidgets('the fullscreen route has the family back control',
        (tester) async {
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: full,
        nodeService: _RecordingNode(),
        loaded: true,
      )));
      await tester.pump();

      final l10n = AppLocalizationsEn();
      await tester.tap(find.byTooltip(l10n.spatialViewerFullscreen));
      await tester.pumpAndSettle();

      expect(find.byTooltip(l10n.commonBack), findsOneWidget);
      expect(
        tester
            .widgetList<KubusIcon>(find.byType(KubusIcon))
            .any((icon) => icon.glyph == KubusGlyph.back),
        isTrue,
      );
    });

    testWidgets(
        'opens the variant the visitor already has, without asking again '
        'and without falling back to the preview', (tester) async {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(nativeMobile: true);
      final node = _RecordingNode();
      await tester.pumpWidget(_host(debugNativeSpatialViewer(
        content: full,
        nodeService: node,
        fullscreen: true,
        initialVariant: full.variants.firstWhere(
          (v) => v.role == 'spatial_mobile',
        ),
      )));
      await _settle(tester);
      expect(node.asked, ['ipfs://cid-mobile']);
      expect(find.textContaining('Load full quality'), findsNothing);
    });
  });

  testWidgets('a proxy that is ready after the viewer has left is closed',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(nativeMobile: true);
    final started = Completer<SpatialContentProxy>();
    var starts = 0;

    await tester.pumpWidget(_host(debugNativeSpatialViewer(
      content: _content([_variant('spatial_preview', 'cid-preview', 10)]),
      nodeService: _RecordingNode(candidates: _oneRoute),
      proxyStarter: (_) {
        starts++;
        return started.future;
      },
    )));
    await _settle(tester);
    expect(starts, 1);

    await tester.pumpWidget(_host(const SizedBox.shrink()));
    final proxy = _Proxy();
    started.complete(proxy);
    await _settle(tester);

    expect(proxy.closed, isTrue);
  });

  testWidgets('switching archive jobs closes a late proxy for the old job',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(nativeMobile: true);
    final oldStarted = Completer<SpatialContentProxy>();
    final oldNode = _RecordingNode(candidates: _oneRoute);
    final newNode = _RecordingNode(candidates: _oneRoute);
    final oldProxy = _Proxy();
    final newProxy = _Proxy();
    final oldContent = _content(
      [_variant('spatial_preview', 'job-a', 10)],
    );
    final newContent = _content(
      [_variant('spatial_preview', 'job-b', 10)],
    );

    await tester.pumpWidget(_host(debugNativeSpatialViewer(
      key: const ValueKey<String>('job-a'),
      content: oldContent,
      nodeService: oldNode,
      proxyStarter: (_) => oldStarted.future,
    )));
    await _settle(tester);
    expect(oldNode.asked, ['ipfs://job-a']);

    await tester.pumpWidget(_host(debugNativeSpatialViewer(
      key: const ValueKey<String>('job-b'),
      content: newContent,
      nodeService: newNode,
      proxyStarter: (_) async => newProxy,
    )));
    await _settle(tester);
    expect(newNode.asked, ['ipfs://job-b']);

    oldStarted.complete(oldProxy);
    await _settle(tester);
    expect(oldProxy.closed, isTrue);
    expect(newProxy.closed, isFalse);
  });

  testWidgets('switching archive jobs closes the proxy for a ready old job',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(nativeMobile: true);
    final oldProxy = _Proxy();
    final newProxy = _Proxy();
    final oldNode = _RecordingNode(candidates: _oneRoute);
    final newNode = _RecordingNode(candidates: _oneRoute);

    await tester.pumpWidget(_host(debugNativeSpatialViewer(
      key: const ValueKey<String>('job-a-ready'),
      content: _content([_variant('spatial_preview', 'ready-a', 10)]),
      nodeService: oldNode,
      loaded: true,
      existingProxy: oldProxy,
    )));
    await tester.pump();

    await tester.pumpWidget(_host(debugNativeSpatialViewer(
      key: const ValueKey<String>('job-b-ready'),
      content: _content([_variant('spatial_preview', 'ready-b', 10)]),
      nodeService: newNode,
      proxyStarter: (_) async => newProxy,
    )));
    await _settle(tester);

    expect(oldProxy.closed, isTrue);
    expect(newNode.asked, ['ipfs://ready-b']);
    expect(newProxy.closed, isFalse);
  });
}
