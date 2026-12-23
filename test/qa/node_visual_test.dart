import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/node/add_node_screen.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/node/my_nodes_screen.dart';
import 'package:art_kubus/screens/node/node_pairing_screen.dart';
import 'package:art_kubus/widgets/node/node_ui.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/node_fixtures.dart';
import '../support/qa_font_loader.dart';

/// Draws the Node page in its states. With `KUBUS_NODE_FRAMES` set to a folder
/// it also writes the pictures.
void main() {
  final folder = Platform.environment['KUBUS_NODE_FRAMES'];

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  const owned = <Map<String, dynamic>>[
    {'label': 'Studio tower', 'remoteAttachAvailable': true},
    {'label': 'Studio laptop'},
  ];
  FakeNode healthy() => FakeNode(
        snapshot: fullSnapshot,
        settings: fullSettings,
        jobs: runningJobs,
        owned: owned,
      );

  void frame(
    String name,
    KubusNodeProvider Function() node, {
    Size size = const Size(390, 1900),
    Brightness brightness = Brightness.light,
    String locale = 'en',
    double textScale = 1,
    Widget? page,
    Future<void> Function(WidgetTester tester)? open,
  }) {
    testWidgets(name, (tester) async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      // The pairing page keeps the screen awake; there is no screen here.
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.'
        'WakelockPlusApi.toggle',
        (_) async =>
            const StandardMessageCodec().encodeMessage(<Object?>[null]),
      );
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final theme = ThemeProvider();
      final key = GlobalKey();
      final desktop = size.width >= 1024;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<ThemeProvider>.value(value: theme),
              ChangeNotifierProvider(create: (_) => ProfileProvider()),
              ChangeNotifierProvider(create: (_) => NotificationProvider()),
              ChangeNotifierProvider(create: (_) => CollabProvider()),
              ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
              ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
              ChangeNotifierProvider(create: (_) => MainTabProvider()),
              ChangeNotifierProvider(
                  create: (_) => AvailabilityOperatorProvider()),
              ChangeNotifierProvider<KubusNodeProvider>.value(value: node()),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: brightness == Brightness.dark
                  ? theme.darkTheme
                  : theme.lightTheme,
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              // The desktop shell hosts the page across the whole window.
              // A page opened from Node is pushed outside the shell's scope
              // and carries its own Back.
              home: desktop && page == null
                  ? KubusIslandScope(
                      uprightInset: KubusIslandMetrics.uprightInset(size.width),
                      openPlaces: () {},
                      child: page ?? const KubusNodeScreen(embedded: true),
                    )
                  : page ?? const KubusNodeScreen(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      if (open != null) {
        await open(tester);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(tester.takeException(), isNull);
      if (folder == null) return;
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    });
  }

  const desk = Size(1440, 1500);
  for (final brightness in Brightness.values) {
    for (final locale in ['en', 'sl']) {
      final suffix = '$locale-${brightness.name}';
      frame('paired-390-$suffix', healthy,
          brightness: brightness, locale: locale);
      frame('paired-1440-$suffix', healthy,
          size: desk, brightness: brightness, locale: locale);
    }
  }
  frame('paired-900-en-light', healthy, size: const Size(900, 1900));
  frame('paired-320-text2-sl', healthy,
      size: const Size(320, 4200), locale: 'sl', textScale: 2);
  frame('unpaired-390-en-light', () => FakeNode(paired: false),
      size: const Size(390, 844));
  frame('unpaired-1440-sl-dark', () => FakeNode(paired: false),
      size: const Size(1440, 900), locale: 'sl', brightness: Brightness.dark);
  frame(
    'loading-390-en-light',
    () => FakeNode(
      state: KubusNodeConnectionState.connecting,
      detail: KubusNodeConnectionDetail.attaching,
    ),
    size: const Size(390, 844),
  );
  frame(
    'offline-390-en-light',
    () => FakeNode(
      state: KubusNodeConnectionState.unavailable,
      detail: KubusNodeConnectionDetail.pairedOffline,
    ),
    size: const Size(390, 1100),
  );
  frame(
    'failed-390-en-light',
    () => FakeNode(
      paired: false,
      state: KubusNodeConnectionState.error,
      detail: KubusNodeConnectionDetail.error,
      error: 'never shown',
    ),
    size: const Size(390, 844),
  );
  for (final (suffix, locale, brightness) in [
    ('en-light', 'en', Brightness.light),
    ('sl-dark', 'sl', Brightness.dark),
  ]) {
    for (final (name, page) in <(String, Widget)>[
      ('mynodes', const MyNodesScreen()),
      ('addnode', const AddNodeScreen()),
    ]) {
      frame('$name-390-$suffix', healthy,
          size: const Size(390, 1100),
          locale: locale,
          brightness: brightness,
          page: page);
      frame('$name-1440-$suffix', healthy,
          size: const Size(1440, 900),
          locale: locale,
          brightness: brightness,
          page: page);
    }
  }
  frame(
    'empty-390-en-light',
    () => FakeNode(
      snapshot: const KubusNodeSnapshot(
        status: {'captures': 0},
        capabilities: [],
      ),
    ),
  );

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.tap(finder.first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  const payload = '{"endpoint":"http://node.local:4280","sessionId":"s",'
      '"secret":"k","node":{"label":"Studio tower",'
      '"fingerprint":"4f2a9c1e77b0aa10"}}';
  // Where the camera does not answer, its own way out leads to the field.
  Future<void> toCode(WidgetTester tester) async {
    if (find.byType(TextField).evaluate().isEmpty) {
      await press(tester, find.byType(TextButton));
    }
  }

  Future<void> toConfirm(WidgetTester tester) async {
    await toCode(tester);
    await tester.enterText(find.byType(TextField), payload);
    await press(
        tester,
        find.widgetWithText(
            TextButton,
            lookupAppLocalizations(Localizations.localeOf(
                    tester.element(find.byType(TextField))))
                .kubusNodePairAction));
  }

  AppLocalizations words(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(KubusPage).last))!;

  for (final (suffix, locale, brightness) in [
    ('en-light', 'en', Brightness.light),
    ('sl-dark', 'sl', Brightness.dark),
  ]) {
    for (final (width, size) in [
      ('390', const Size(390, 1000)),
      ('900', const Size(900, 1000)),
      ('1440', const Size(1440, 900)),
    ]) {
      void state(String name,
          {KubusNodeProvider Function()? node,
          Widget? page,
          Future<void> Function(WidgetTester)? open}) {
        frame('$name-$width-$suffix', node ?? healthy,
            size: size,
            locale: locale,
            brightness: brightness,
            page: page,
            open: open);
      }

      state('code', page: const NodePairingScreen(), open: toCode);
      state('confirm', page: const NodePairingScreen(), open: toConfirm);
      state('connected', page: const NodePairingScreen(), open: (tester) async {
        await toConfirm(tester);
        await press(
            tester,
            find.widgetWithText(
                TextButton, words(tester).kubusNodeConfirmAction));
      });
      state('review', page: const AddNodeScreen(), open: (tester) async {
        await tester.enterText(find.byType(TextField), 'K7Q2M9XA');
        await tester.pump();
        await press(tester,
            find.widgetWithText(TextButton, words(tester).kubusAddNodeLookup));
      });
      state('settings', open: (tester) async {
        await press(tester, find.byTooltip(words(tester).kubusNodeSettings));
      });
      state('about', open: (tester) async {
        await press(tester, find.byTooltip(words(tester).kubusNodeAbout));
      });
      state('unpair', open: (tester) async {
        await press(tester, find.byTooltip(words(tester).kubusNodeSettings));
        await press(
            tester,
            find.widgetWithText(
                TextButton, words(tester).kubusNodeUnpairAction));
      });
    }
    // The camera cannot run here: its chrome over a dark ground.
    for (final size in const [Size(390, 844), Size(900, 800)]) {
      frame('camera-${size.width.toInt()}-$suffix', healthy,
          size: size,
          locale: locale,
          brightness: brightness,
          page: Scaffold(
            backgroundColor: const Color(0xFF000000),
            body: NodeScannerChrome(onBack: () {}, onManual: () {}),
          ));
    }
  }
  // The review states: three job types (training reports no progress), a
  // paired node never read, and the code page reached from the pair link.
  FakeNode mixed() => FakeNode(
        snapshot: fullSnapshot,
        settings: fullSettings,
        owned: owned,
        jobs: const [
          KubusNodeJob(
              id: 'a',
              type: 'spatial.reconstruct',
              state: 'running',
              progress: null),
          KubusNodeJob(
              id: 'b',
              type: 'spatial.optimize',
              state: 'running',
              progress: 0.62),
          KubusNodeJob(
              id: 'c',
              type: 'spatial.generate_preview',
              state: 'queued',
              progress: null),
        ],
      );
  FakeNode unread() => FakeNode(
        state: KubusNodeConnectionState.error,
        detail: KubusNodeConnectionDetail.pairedOffline,
      );
  for (final (suffix, size, locale, brightness) in [
    ('390-en-light', const Size(390, 1900), 'en', Brightness.light),
    ('390-sl-dark', const Size(390, 1900), 'sl', Brightness.dark),
    ('1100-en-light', const Size(1100, 1500), 'en', Brightness.light),
    ('1440-en-light', desk, 'en', Brightness.light),
  ]) {
    frame('jobs-$suffix', mixed,
        size: size, locale: locale, brightness: brightness);
    frame('unread-$suffix', unread,
        size: size, locale: locale, brightness: brightness);
    frame('addfocus-$suffix', healthy,
        size: Size(size.width, size.width < 500 ? 844 : 900),
        locale: locale,
        brightness: brightness,
        page: const AddNodeScreen(focusSetupCode: true));
  }
  frame('paired-320-text2-en', healthy,
      size: const Size(320, 4200), textScale: 2);
  frame('paired-1100-en-light', healthy, size: const Size(1100, 1500));
  frame('paired-1100-sl-dark', healthy,
      size: const Size(1100, 1500), locale: 'sl', brightness: Brightness.dark);
  frame('addnode-320-text2-sl', healthy,
      size: const Size(320, 1800),
      locale: 'sl',
      textScale: 2,
      page: const AddNodeScreen());
  frame(
      'offline-1440-sl-dark',
      () => FakeNode(
            state: KubusNodeConnectionState.unavailable,
            detail: KubusNodeConnectionDetail.pairedOffline,
            owned: const [
              {'label': 'Studio laptop'},
            ],
          ),
      size: desk,
      locale: 'sl',
      brightness: Brightness.dark);
}
