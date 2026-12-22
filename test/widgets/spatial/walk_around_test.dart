import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/services/large_canvas_hold.dart';
import 'package:art_kubus/services/spatial_device_class.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/spatial/artwork_spatial_archive_section.dart';
import 'package:art_kubus/widgets/spatial/walk/walk_around_mount.dart';
import 'package:art_kubus/widgets/spatial/walk/walk_viewport.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

const _mb = 1024 * 1024;
const _picture = Key('picture');
final _open = find.byKey(const Key('walk-open'));
final _close = find.byKey(const Key('walk-close'));
final _finest = find.byKey(const Key('walk-finest'));
final _failed = find.text('The 3D view could not be opened.');

/// The last request the stage made of its renderer, and what it was told.
class _Fake {
  WalkViewportRequest? request;
  final commands = <Map<String, Object?>>[];
  Widget build(WalkViewportRequest next) {
    request = next;
    next.commands.send = commands.add;
    return const SizedBox.expand(key: Key('fake-viewport'));
  }
}

SpatialVariant _variant(String role, int bytes, {String format = 'spz'}) =>
    SpatialVariant(
      role: role,
      cid: 'bafy-$role',
      sizeBytes: bytes,
      mimeType: 'application/octet-stream',
      format: format,
      storageClass: 'warm',
    );

ArtworkSpatialCapture _capture({
  required List<SpatialVariant> variants,
  int version = 1,
  bool current = true,
  DateTime? captured,
}) =>
    ArtworkSpatialCapture(
      id: 'capture-$version',
      artworkId: 'art-1',
      capturedAt: captured ?? DateTime.utc(2026, 8, 17, 12),
      publishedAt: DateTime.utc(2026, 8, 18),
      version: version,
      variants: variants,
      isCurrent: current,
    );

final _all = <SpatialVariant>[
  _variant('spatial_preview', 2 * _mb),
  _variant('spatial_mobile', 13 * _mb),
  _variant('spatial_archive', 128 * _mb, format: 'ply'),
];

Artwork _artwork() => Artwork(
      id: 'art-1',
      title: 'Head of Flowers',
      artist: 'Artist',
      description: '',
      position: const LatLng(44.8, 20.46),
      rewards: 0,
      createdAt: DateTime.utc(2026),
      category: 'Mural',
      spatialCaptureCount: 1,
    );

Future<_Fake> _pump(
  WidgetTester tester, {
  List<ArtworkSpatialCapture>? history,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool reducedMotion = false,
  bool section = false,
  ArtworkProvider? provider,
}) async {
  final fake = _Fake();
  WalkAroundHost.debugViewport = fake.build;
  addTearDown(() => WalkAroundHost.debugViewport = null);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final artworks = provider ?? ArtworkProvider();
  artworks.seedSpatialHistoryForTesting(
    'art-1',
    ArtworkSpatialHistory(history: history ?? [_capture(variants: _all)]),
  );
  await tester.pumpWidget(
    ChangeNotifierProvider<ArtworkProvider>.value(
      value: artworks,
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reducedMotion,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                Center(
                  child: SizedBox(
                    width: (size.width - 32).clamp(0, 520),
                    child: WalkAroundHost(
                      artwork: _artwork(),
                      child: const AspectRatio(
                        aspectRatio: 2 / 3,
                        child: ColoredBox(key: _picture, color: Colors.pink),
                      ),
                    ),
                  ),
                ),
                if (section) ArtworkSpatialArchiveSection(artwork: _artwork()),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return fake;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _ready(WidgetTester tester, _Fake fake) async {
  fake.request!.onReady(fake.request!.load);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() => initializeDateFormatting());
  setUp(() {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440);
    WalkAroundHost.debugForgetMovement();
    LargeCanvasHold.holders.value = 0;
  });
  tearDown(() => SpatialDeviceClass.debugSignals = null);

  test('a day in full, with the Slovene month in the genitive', () async {
    await initializeDateFormatting();
    final day = DateTime(2026, 8, 17);
    expect(KubusDateFormat.long(day, locale: 'en'), '17 August 2026');
    expect(KubusDateFormat.long(day, locale: 'sl'), '17. avgusta 2026');
  });

  testWidgets('no control without a variant this device can show',
      (tester) async {
    await _pump(tester, history: const []);
    expect(_open, findsNothing);
    expect(find.byKey(_picture), findsOneWidget);
    await _pump(tester, history: [
      _capture(variants: [_variant('spatial_mobile', _mb, format: 'sog')]),
    ]);
    expect(_open, findsNothing);
  });

  for (final (locale, words) in const [
    (Locale('en'), 'Walk around it'),
    (Locale('sl'), 'Sprehodi se okoli'),
  ]) {
    testWidgets('the picture carries "$words" with a 44 px target',
        (tester) async {
      await _pump(tester, locale: locale);
      expect(find.text(words), findsOneWidget);
      final size = tester.getSize(_open);
      expect(size.height, greaterThanOrEqualTo(44));
      expect(size.width, greaterThanOrEqualTo(44));
      final picture = tester.getRect(find.byKey(_picture));
      expect(picture.contains(tester.getCenter(_open)), isTrue);
      expect(tester.getRect(_open).right, picture.right - 13);
      expect(tester.getCenter(_open).dy, greaterThan(picture.center.dy));
    });
  }

  testWidgets('pressing loads the light file first while the picture stays',
      (tester) async {
    final fake = await _pump(tester);
    expect(fake.request, isNull);
    await _tap(tester, _open);
    expect(fake.request!.variant.role, 'spatial_mobile');
    expect(fake.request!.visible, isFalse);
    expect(find.byKey(_picture), findsOneWidget);
    expect(_close, findsOneWidget);
    fake.request!.onProgress(fake.request!.load, 4 * _mb, 13 * _mb);
    await tester.pump();
    expect(find.text('4 of 13 MB'), findsOneWidget);
    expect(find.byKey(const Key('walk-progress')), findsOneWidget);
    expect(find.text('Start again'), findsNothing);
    // A report for a load that has been replaced changes nothing.
    fake.request!.onProgress(fake.request!.load - 1, 13 * _mb, 13 * _mb);
    await tester.pump();
    expect(find.text('4 of 13 MB'), findsOneWidget);
  });

  testWidgets('a constrained device opens the preview first; SL progress',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(coarsePointer: true);
    final fake = await _pump(tester, locale: const Locale('sl'));
    await _tap(tester, _open);
    expect(fake.request!.variant.role, 'spatial_preview');
    expect(fake.request!.look.constrained, isTrue);
    fake.request!.onProgress(fake.request!.load, _mb, 2 * _mb);
    await tester.pump();
    expect(find.text('1 od 2 MB'), findsOneWidget);
  });

  testWidgets('close cancels the download and returns focus to the control',
      (tester) async {
    final fake = await _pump(tester);
    await _tap(tester, _open);
    expect(find.byKey(const Key('fake-viewport')), findsOneWidget);
    await _tap(tester, _close);
    expect(find.byKey(const Key('fake-viewport')), findsNothing);
    expect(_open, findsOneWidget);
    expect(
        Focus.of(tester.element(find.text('Walk around it'))).hasFocus, isTrue);
    // Late answers of the cancelled load are ignored.
    fake.request!.onReady(fake.request!.load);
    await tester.pump();
    expect(find.byKey(const Key('fake-viewport')), findsNothing);
  });

  testWidgets('a failed tier falls back, then says so with Retry',
      (tester) async {
    final fake = await _pump(tester);
    await _tap(tester, _open);
    fake.request!.onError(fake.request!.load);
    await tester.pump();
    expect(fake.request!.variant.role, 'spatial_preview');
    expect(_failed, findsNothing);
    final load = fake.request!.load;
    fake.request!.onError(load);
    await tester.pump();
    expect(_failed, findsOneWidget);
    expect(find.byKey(_picture), findsOneWidget);
    expect(find.byKey(const Key('fake-viewport')), findsNothing);
    await _tap(tester, find.text('Retry'));
    expect(_failed, findsNothing);
    expect(fake.request!.load, greaterThan(load));
    expect(fake.request!.variant.role, 'spatial_mobile');
  });

  testWidgets('a load that never answers ends in the failure line',
      (tester) async {
    await _pump(tester, history: [
      _capture(variants: [_variant('spatial_mobile', 13 * _mb)]),
    ]);
    await _tap(tester, _open);
    await tester.pump(const Duration(seconds: 121));
    expect(_failed, findsOneWidget);
  });

  testWidgets('the hint leaves after the first own movement and stays away',
      (tester) async {
    final fake = await _pump(tester);
    await _tap(tester, _open);
    await _ready(tester, fake);
    expect(fake.request!.visible, isTrue);
    expect(find.text('Drag to walk around').hitTestable(), findsOneWidget);
    fake.request!.onMoved();
    await tester.pump();
    expect(find.text('Drag to walk around').hitTestable(), findsNothing);
    await _tap(tester, _close);
    await _tap(tester, _open);
    await _ready(tester, fake);
    expect(find.text('Drag to walk around').hitTestable(), findsNothing);
  });

  testWidgets('the finest version states its size, asks, and keeps the camera',
      (tester) async {
    final fake = await _pump(tester);
    await _tap(tester, _open);
    expect(_finest, findsNothing);
    await _ready(tester, fake);
    expect(find.text('Load the finest version, 128 MB'), findsOneWidget);
    final first = fake.request!.load;
    await _tap(tester, _finest);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fake.request!.load, first, reason: 'a large file is asked about');
    // Coordinator ruling: the finest version has its own question.
    expect(find.text('Load the finest version?'), findsOneWidget);
    expect(find.text('It is about 128 MB. Best on Wi-Fi.'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Load'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(fake.request!.variant.role, 'spatial_archive');
    expect(fake.request!.keepView, isTrue);
    expect(fake.request!.visible, isTrue, reason: 'the scan stays on screen');
    await _ready(tester, fake);
    expect(_finest, findsNothing);
  });

  testWidgets('the finest version question in Slovene', (tester) async {
    final fake = await _pump(tester, locale: const Locale('sl'));
    await _tap(tester, _open);
    await _ready(tester, fake);
    await _tap(tester, _finest);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Naložim najboljšo različico?'), findsOneWidget);
    expect(find.text('Velika je približno 128 MB. Najbolje prek Wi-Fi.'),
        findsOneWidget);
    expect(find.text('Prekliči'), findsOneWidget);
    expect(find.text('Naloži'), findsOneWidget);
  });

  group('on a phone browser the stage holds the large canvas', () {
    setUp(() => LargeCanvasHold.debugApplies = true);
    tearDown(() => LargeCanvasHold.debugApplies = null);

    testWidgets('from opening until Close', (tester) async {
      final fake = await _pump(tester);
      expect(LargeCanvasHold.holders.value, 0);
      await _tap(tester, _open);
      expect(LargeCanvasHold.holders.value, 1);
      await _ready(tester, fake);
      expect(LargeCanvasHold.holders.value, 1);
      await _tap(tester, _close);
      expect(LargeCanvasHold.holders.value, 0);
    });

    testWidgets('and lets go when the page is left', (tester) async {
      await _pump(tester);
      await _tap(tester, _open);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(LargeCanvasHold.holders.value, 0);
    });

    testWidgets('lets go on failure and takes it again on Retry',
        (tester) async {
      final fake = await _pump(tester);
      await _tap(tester, _open);
      fake.request!.onError(fake.request!.load);
      await tester.pump();
      expect(LargeCanvasHold.holders.value, 1, reason: 'a fallback is loading');
      fake.request!.onError(fake.request!.load);
      await tester.pump();
      expect(LargeCanvasHold.holders.value, 0);
      await _tap(tester, find.text('Retry'));
      expect(LargeCanvasHold.holders.value, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(LargeCanvasHold.holders.value, 0);
    });

    testWidgets('a second holder keeps it', (tester) async {
      final other = LargeCanvasHold.acquire();
      await _pump(tester);
      await _tap(tester, _open);
      expect(LargeCanvasHold.holders.value, 2);
      await _tap(tester, _close);
      expect(LargeCanvasHold.holders.value, 1);
      other();
      other();
      expect(LargeCanvasHold.holders.value, 0);
    });
  });

  testWidgets('a roomy desktop browser or an app holds nothing',
      (tester) async {
    await _pump(tester);
    await _tap(tester, _open);
    expect(LargeCanvasHold.holders.value, 0);
  });

  test('phones and tablets in a browser, nothing else', () {
    bool at(bool web, TargetPlatform platform) =>
        LargeCanvasHold.isMobileWeb(isWeb: web, platform: platform);
    expect(at(true, TargetPlatform.iOS), isTrue);
    expect(at(true, TargetPlatform.android), isTrue);
    expect(at(true, TargetPlatform.windows), isFalse);
    expect(at(true, TargetPlatform.macOS), isFalse);
    expect(at(false, TargetPlatform.iOS), isFalse);
  });

  testWidgets('a finer file that fails leaves the scan on screen',
      (tester) async {
    final fake = await _pump(tester, history: [
      _capture(variants: [
        _variant('spatial_mobile', 13 * _mb),
        _variant('spatial_archive', 20 * _mb),
      ]),
    ]);
    await _tap(tester, _open);
    await _ready(tester, fake);
    await _tap(tester, _finest);
    fake.request!.onError(fake.request!.load);
    await tester.pump();
    expect(fake.request!.visible, isTrue);
    expect(fake.request!.variant.role, 'spatial_mobile');
    expect(_failed, findsOneWidget);
    expect(_finest, findsOneWidget);
  });

  for (final (locale, line) in const [
    (Locale('en'), 'Scanned on 17 August 2026'),
    (Locale('sl'), 'Posneto 17. avgusta 2026'),
  ]) {
    testWidgets('facts line: $line', (tester) async {
      await _pump(tester, locale: locale);
      await _tap(tester, _open);
      expect(find.text(line), findsOneWidget);
    });
  }

  testWidgets('no date, no facts line', (tester) async {
    await _pump(tester, history: [
      _capture(
          variants: _all,
          captured: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
    ]);
    await _tap(tester, _open);
    expect(find.byKey(const Key('walk-date')), findsNothing);
  });

  testWidgets('squares and keys drive the viewer; Escape closes',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final fake = await _pump(tester);
    await _tap(tester, _open);
    await _ready(tester, fake);
    await _tap(tester, find.byKey(const Key('walk-closer')));
    await _tap(tester, find.byKey(const Key('walk-further')));
    await _tap(tester, find.byKey(const Key('walk-again')));
    expect(fake.commands.map((c) => c['type']), ['zoom', 'zoom', 'reset']);
    expect(fake.commands[0]['factor'] as double, lessThan(1));
    expect(fake.commands[1]['factor'] as double, greaterThan(1));
    for (final key in ['walk-closer', 'walk-further', 'walk-close']) {
      expect(tester.getSize(find.byKey(Key(key))), const Size(48, 48));
    }
    expect(find.bySemanticsLabel(RegExp('3D view of Head of Flowers')),
        findsOneWidget);
    fake.commands.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    expect(fake.commands.map((c) => c['key']), ['ArrowLeft', 'Home']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const Key('fake-viewport')), findsNothing);
    expect(
        Focus.of(tester.element(find.text('Walk around it'))).hasFocus, isTrue);
    semantics.dispose();
  });

  testWidgets('the theme changes in place, without a new load', (tester) async {
    final provider = ArtworkProvider();
    final fake = await _pump(tester, provider: provider);
    await _tap(tester, _open);
    await _ready(tester, fake);
    final load = fake.request!.load;
    expect(WalkLook.hex(fake.request!.look.ground), '#f4f5f2');
    await _pump(tester, provider: provider, brightness: Brightness.dark);
    await tester.pump(const Duration(milliseconds: 300));
    final next = WalkAroundHost.debugLastRequest!;
    expect(next.load, load);
    expect(WalkLook.hex(next.look.ground), '#11181b');
  });

  testWidgets('an older version can still be chosen', (tester) async {
    final fake = await _pump(tester, history: [
      _capture(variants: _all, version: 2),
      _capture(variants: _all, version: 1, current: false),
    ]);
    await _tap(tester, _open);
    await _ready(tester, fake);
    final load = fake.request!.load;
    await _tap(tester, find.byKey(const Key('walk-version-capture-1')));
    expect(fake.request!.content.id, 'capture-1');
    expect(fake.request!.load, greaterThan(load));
    expect(fake.request!.keepView, isFalse);
  });

  testWidgets('the archive section opens the same stage', (tester) async {
    final fake = await _pump(tester, section: true);
    expect(fake.request, isNull);
    await _tap(tester, find.text('View in 3D'));
    expect(find.byKey(const Key('fake-viewport')), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
  });

  for (final brightness in Brightness.values) {
    for (final (width, scale) in const [
      (320.0, 2.0),
      (390.0, 1.0),
      (761.0, 1.0),
      (1024.0, 1.0),
      (1440.0, 1.0),
      (2400.0, 1.0),
    ]) {
      testWidgets('fits at $width, text $scale, ${brightness.name}',
          (tester) async {
        final fake = await _pump(tester,
            size: Size(width, 900),
            textScale: scale,
            brightness: brightness,
            locale: const Locale('sl'),
            reducedMotion: brightness == Brightness.dark);
        expect(tester.takeException(), isNull);
        await _tap(tester, _open);
        await _ready(tester, fake);
        expect(tester.takeException(), isNull);
        expect(fake.request!.look.reducedMotion, brightness == Brightness.dark);
        final close = tester.getRect(_close);
        final closer = tester.getRect(find.byKey(const Key('walk-closer')));
        expect(close.overlaps(closer), isFalse);
      });
    }
  }
}
