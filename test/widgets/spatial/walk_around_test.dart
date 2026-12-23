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
// Ruling L2 of review 3: a finer file that fails says so, the scan stays.
final _finerFailed = find.text('The finest version could not be loaded.');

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
  double? pictureWidth,
  double pictureRatio = 2 / 3,
  Widget? below,
  bool pushed = false,
  _Fake? fake,
}) async {
  fake ??= _Fake();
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
        home: _Page(
          pushed: pushed,
          child: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  Center(
                    child: SizedBox(
                      width: pictureWidth ?? (size.width - 32).clamp(0, 520),
                      child: WalkAroundHost(
                        artwork: _artwork(),
                        child: AspectRatio(
                          aspectRatio: pictureRatio,
                          child: const ColoredBox(
                              key: _picture, color: Colors.pink),
                        ),
                      ),
                    ),
                  ),
                  if (section)
                    ArtworkSpatialArchiveSection(artwork: _artwork()),
                  if (below != null) below,
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  if (pushed) await tester.pump(const Duration(milliseconds: 400));
  return fake;
}

/// The page itself, or the page pushed over an empty first one.
class _Page extends StatefulWidget {
  const _Page({required this.pushed, required this.child});
  final bool pushed;
  final Widget child;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    if (!widget.pushed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => widget.child)));
  }

  @override
  Widget build(BuildContext context) =>
      widget.pushed ? const SizedBox.expand() : widget.child;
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
    expect(_finerFailed, findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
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

  group('the independent review of the walk', () {
    Future<void> toFinestLoading(WidgetTester tester, _Fake fake) async {
      await _tap(tester, _open);
      await _ready(tester, fake);
      await _tap(tester, _finest);
      await tester.tap(find.text('Load'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets(
        'giving up on the finest file cancels it, and it never swaps in',
        (tester) async {
      final fake = await _pump(tester);
      await _tap(tester, _open);
      var cancels = 0;
      fake.request!.commands.cancel = () => cancels++;
      await _ready(tester, fake);
      await _tap(tester, _finest);
      await tester.tap(find.text('Load'));
      await tester.pump();
      final load = fake.request!.load;
      await tester.pump(const Duration(minutes: 11));
      expect(cancels, 1);
      expect(_finerFailed, findsOneWidget);
      expect(fake.request!.variant.role, 'spatial_mobile');
      // The late answer of the file that was given up.
      fake.request!.onReady(load);
      await tester.pump();
      expect(_finerFailed, findsOneWidget);
      expect(_finest, findsOneWidget, reason: 'it is not on screen');
    });

    testWidgets('a lost context fails the whole stage, also during the finest',
        (tester) async {
      LargeCanvasHold.debugApplies = true;
      addTearDown(() => LargeCanvasHold.debugApplies = null);
      final fake = await _pump(tester);
      await toFinestLoading(tester, fake);
      expect(fake.request!.variant.role, 'spatial_archive');
      final load = fake.request!.load;
      fake.request!.onContextLost!(load);
      await tester.pump();
      expect(_failed, findsOneWidget);
      expect(find.byKey(const Key('fake-viewport')), findsNothing);
      expect(_finest, findsNothing);
      expect(LargeCanvasHold.holders.value, 0);
      await _tap(tester, find.text('Retry'));
      expect(fake.request!.variant.role, 'spatial_mobile');
      expect(fake.request!.keepView, isFalse);
      expect(fake.request!.load, greaterThan(load));
      expect(LargeCanvasHold.holders.value, 1);
    });

    testWidgets('one stage at a time: opening a second closes the first',
        (tester) async {
      final fake = _Fake();
      WalkAroundHost.debugViewport = fake.build;
      addTearDown(() => WalkAroundHost.debugViewport = null);
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final artworks = ArtworkProvider();
      for (final id in ['art-1', 'art-2']) {
        artworks.seedSpatialHistoryForTesting(
            id, ArtworkSpatialHistory(history: [_capture(variants: _all)]));
      }
      await tester.pumpWidget(
        ChangeNotifierProvider<ArtworkProvider>.value(
          value: artworks,
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: Row(children: [
                for (final id in ['art-1', 'art-2'])
                  SizedBox(
                    width: 400,
                    child: WalkAroundHost(
                      artwork: _artwork().copyWith(id: id),
                      child: const AspectRatio(
                          aspectRatio: 2 / 3,
                          child: ColoredBox(color: Colors.pink)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );
      await tester.pump();
      await _tap(tester, _open.first);
      expect(find.byKey(const Key('fake-viewport')), findsOneWidget);
      await _tap(tester, _open);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('fake-viewport')), findsOneWidget);
      expect(_close, findsOneWidget);
      expect(_open, findsOneWidget, reason: 'the first can be opened again');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the control stands on a picture narrower than its room',
        (tester) async {
      tester.view
        ..physicalSize = const Size(900, 700)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final artworks = ArtworkProvider()
        ..seedSpatialHistoryForTesting('art-1',
            ArtworkSpatialHistory(history: [_capture(variants: _all)]));
      await tester.pumpWidget(
        ChangeNotifierProvider<ArtworkProvider>.value(
          value: artworks,
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: WalkAroundHost(
                artwork: _artwork().copyWith(id: 'art-1'),
                beside: 600,
                child: const Align(
                  alignment: Alignment.topLeft,
                  heightFactor: 1,
                  child: SizedBox(width: 300, height: 375, key: _picture),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final picture = tester.getRect(find.byKey(_picture));
      final control = tester.getRect(_open);
      expect(control.right, picture.right - 13);
      expect(control.bottom, picture.bottom - 13);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('controls stay clear of Close on a short picture, x$scale',
          (tester) async {
        final fake = await _pump(tester,
            size: const Size(320, 700),
            textScale: scale,
            pictureWidth: 240,
            pictureRatio: 4 / 5);
        await _tap(tester, _open);
        await _ready(tester, fake);
        final close = tester.getRect(_close);
        final rects = [
          for (final key in ['walk-closer', 'walk-further', 'walk-again'])
            tester.getRect(find.byKey(Key(key))),
        ];
        final picture = tester.getRect(find.byKey(_picture));
        for (final rect in rects) {
          expect(rect.overlaps(close), isFalse);
          expect(rect.top, greaterThanOrEqualTo(picture.top));
          expect(rect.left, greaterThanOrEqualTo(picture.left));
          expect(rect.right, lessThanOrEqualTo(picture.right));
          expect(rect.size, const Size(48, 48));
          for (final other in rects) {
            if (other != rect) expect(rect.overlaps(other), isFalse);
          }
        }
      });
    }

    testWidgets('every line under the stage is a 48 px target', (tester) async {
      final fake = await _pump(tester, history: [
        _capture(variants: _all, version: 2),
        _capture(variants: _all, version: 1, current: false),
      ]);
      await _tap(tester, _open);
      await _ready(tester, fake);
      for (final key in ['walk-finest', 'walk-version-capture-1']) {
        expect(tester.getSize(find.byKey(Key(key))).height,
            greaterThanOrEqualTo(48));
      }
    });

    testWidgets('a version with no file this device can show is not offered',
        (tester) async {
      await _pump(tester, history: [
        _capture(variants: _all, version: 3),
        _capture(
            variants: [_variant('spatial_mobile', _mb, format: 'sog')],
            version: 2,
            current: false),
        _capture(variants: _all, version: 1, current: false),
      ]);
      await _tap(tester, _open);
      expect(find.byKey(const Key('walk-version-capture-3')), findsOneWidget);
      expect(find.byKey(const Key('walk-version-capture-2')), findsNothing);
      expect(find.byKey(const Key('walk-version-capture-1')), findsOneWidget);
    });

    testWidgets('a scan that arrives does not take focus from a text field',
        (tester) async {
      final field = FocusNode();
      addTearDown(field.dispose);
      final fake = await _pump(tester,
          below: TextField(focusNode: field, key: const Key('comment')));
      await _tap(tester, _open);
      expect(fake.request!.mayTakeFocus, isTrue);
      field.requestFocus();
      await tester.pump();
      await _ready(tester, fake);
      expect(fake.request!.visible, isTrue);
      expect(fake.request!.mayTakeFocus, isFalse);
      expect(field.hasFocus, isTrue);
    });

    testWidgets('the history leaving and returning does not reopen the stage',
        (tester) async {
      final artworks = ArtworkProvider();
      await _pump(tester, provider: artworks);
      await _tap(tester, _open);
      void seed(List<ArtworkSpatialCapture> history) {
        artworks.seedSpatialHistoryForTesting(
            'art-1', ArtworkSpatialHistory(history: history));
        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        artworks.notifyListeners();
      }

      seed(const []);
      await tester.pump();
      expect(_close, findsNothing);
      seed([_capture(variants: _all)]);
      await tester.pump();
      expect(_close, findsNothing);
      expect(find.byKey(const Key('fake-viewport')), findsNothing);
      expect(_open, findsOneWidget);
    });

    testWidgets('Back closes the stage first, then leaves the page',
        (tester) async {
      await _pump(tester, pushed: true);
      await _tap(tester, _open);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await navigator.maybePop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(_close, findsNothing);
      expect(find.byKey(_picture), findsOneWidget);
      await navigator.maybePop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byKey(_picture), findsNothing);
    });

    testWidgets('a change of language is sent to the open viewer',
        (tester) async {
      final artworks = ArtworkProvider();
      final fake = await _pump(tester, provider: artworks);
      await _tap(tester, _open);
      await _ready(tester, fake);
      final before = fake.request!.look;
      await _pump(tester,
          provider: artworks,
          locale: const Locale('sl'),
          reducedMotion: true,
          fake: fake);
      await tester.pump(const Duration(milliseconds: 300));
      final after = fake.request!.look;
      expect(after == before, isFalse);
      expect(after.left, isNot(before.left));
      expect(after.reducedMotion, isTrue);
    });
  });

  group('the stage and the window', () {
    Rect rect(WidgetTester tester, String key) =>
        tester.getRect(find.byKey(Key(key)));

    for (final size in const [Size(844, 390), Size(840, 360)]) {
      testWidgets(
          'a low window of ${size.width.round()}x${size.height.round()} '
          'is the stage, all of it in view', (tester) async {
        // Opened from the foot of a tall picture, as on the page.
        final fake =
            await _pump(tester, size: size, below: const SizedBox(height: 600));
        await _tap(tester, _open);
        await _ready(tester, fake);
        await tester.pump(const Duration(milliseconds: 300));
        final window = Offset.zero & size;
        final stage = rect(tester, 'fake-viewport')
            .expandToInclude(rect(tester, 'walk-hint'));
        final controls = [
          for (final key in [
            'walk-close',
            'walk-closer',
            'walk-further',
            'walk-again'
          ])
            rect(tester, key),
        ];
        // The viewer page draws the model above and the ring in the lowest 64.
        final canvas = rect(tester, 'fake-viewport');
        final ring = Rect.fromLTRB(
            canvas.left, canvas.bottom - 64, canvas.right, canvas.bottom);
        for (final r in [stage, ring, rect(tester, 'walk-hint'), ...controls]) {
          expect(window.expandToInclude(r), window, reason: '$r');
        }
        for (var i = 0; i < controls.length; i++) {
          expect(controls[i].overlaps(ring), isFalse);
          expect(controls[i].overlaps(rect(tester, 'walk-hint')), isFalse);
          for (var j = i + 1; j < controls.length; j++) {
            expect(controls[i].overlaps(controls[j]), isFalse);
          }
        }
        // One column under Close, close under it.
        for (final r in controls.skip(1)) {
          expect(r.left, controls.first.left);
        }
        expect(controls[1].top - controls.first.bottom, lessThanOrEqualTo(21));
        expect(fake.request!.look.sideInset, 72);
      });
    }

    testWidgets('turning the phone brings the stage into view', (tester) async {
      final artworks = ArtworkProvider();
      final fake = await _pump(tester,
          provider: artworks, below: const SizedBox(height: 600));
      await _tap(tester, _open);
      await _ready(tester, fake);
      await _pump(tester,
          provider: artworks,
          size: const Size(844, 390),
          below: const SizedBox(height: 600),
          fake: fake);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final canvas = rect(tester, 'fake-viewport');
      expect(canvas.top, greaterThanOrEqualTo(0));
      expect(rect(tester, 'walk-hint').bottom, lessThanOrEqualTo(390));
    });

    testWidgets('a short picture gets at least 55 % of the window',
        (tester) async {
      final fake = await _pump(tester,
          size: const Size(320, 800),
          textScale: 2,
          pictureWidth: 240,
          pictureRatio: 4 / 5);
      await _tap(tester, _open);
      await _ready(tester, fake);
      final height =
          rect(tester, 'walk-hint').bottom - rect(tester, 'fake-viewport').top;
      expect(height, greaterThanOrEqualTo(0.55 * 800 - 4));
      // With that height the squares stand in their column again.
      expect(rect(tester, 'walk-closer').left, rect(tester, 'walk-again').left);
    });

    testWidgets('also on a page too short to scroll', (tester) async {
      final fake = await _pump(tester,
          size: const Size(320, 700), pictureWidth: 240, pictureRatio: 4 / 5);
      await _tap(tester, _open);
      await _ready(tester, fake);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
          rect(tester, 'walk-hint').bottom - rect(tester, 'fake-viewport').top,
          greaterThanOrEqualTo(0.55 * 700 - 8));
    });

    testWidgets('a wide window keeps the picture\'s place and no inset',
        (tester) async {
      final fake = await _pump(tester, size: const Size(1440, 900));
      await _tap(tester, _open);
      await _ready(tester, fake);
      expect(rect(tester, 'fake-viewport').width, 520);
      expect(rect(tester, 'walk-hint').bottom, closeTo(780, 8));
      expect(fake.request!.look.sideInset, 0);
    });
  });
}
