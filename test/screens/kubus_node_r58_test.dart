import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/node/add_node_screen.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/node/node_pairing_screen.dart';
import 'package:art_kubus/widgets/common/kubus_labs_adornment.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/utils/node_state_presentation.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/node/node_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/node_fixtures.dart';
import '../support/qa_font_loader.dart';

class _AnsweredOperator extends AvailabilityOperatorProvider {
  @override
  final AvailabilityNodeStatusSnapshot nodeStatus =
      AvailabilityNodeStatusSnapshot.fromJson(
    statusJson: const <String, dynamic>{'status': 'online'},
    rewardsJson: const <String, dynamic>{},
  );
}

Future<void> _pump(
  WidgetTester tester,
  KubusNodeProvider node, {
  Size size = const Size(1440, 2400),
  String locale = 'en',
  Widget page = const KubusNodeScreen(embedded: true),
  AvailabilityOperatorProvider? operator,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<KubusNodeProvider>.value(value: node),
        ChangeNotifierProvider<AvailabilityOperatorProvider>(
            create: (_) => operator ?? AvailabilityOperatorProvider()),
        // The phone's island reads these.
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
        ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
        ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
        ChangeNotifierProvider(create: (_) => MainTabProvider()),
      ],
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: page,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

FakeNode _healthy() => FakeNode(
      snapshot: fullSnapshot,
      settings: fullSettings,
      jobs: runningJobs,
    );

Finder _cube(String label) => find.byKey(ValueKey<String>('cube:$label'));

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('R58.1 the desktop has the stair, and Pair goes to the code',
      (tester) async {
    await _pump(tester, _healthy(), size: const Size(1440, 1500));
    for (final label in const ['Jobs', 'Archive', 'Nodes', 'Pair']) {
      expect(_cube(label), findsOneWidget, reason: label);
    }
    await tester.tap(_cube('Pair'));
    await tester.pump(const Duration(milliseconds: 400));
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode!.hasFocus, isTrue);
    expect(find.byType(NodePairingScreen), findsNothing);
  });

  testWidgets('R58.2 the switch is short and the long words are in the notes',
      (tester) async {
    await _pump(tester, _healthy());
    expect(find.text('Offer your graphics card to others'), findsOneWidget);
    expect(find.text('Optional. Your own jobs come first.'), findsOneWidget);
    expect(find.textContaining('archive is still required'), findsNothing);
    expect(find.textContaining('reward record'), findsNothing);

    await tester.tap(find.byTooltip('About the node'));
    await tester.pump(const Duration(milliseconds: 400));
    // With the hardware and compute-reward facts the operator page used to
    // open with.
    final paragraphs = AppConfig.web3Enabled ? 7 : 5;
    for (var i = 0; i < paragraphs; i++) {
      expect(find.byKey(ValueKey<String>('node_about_$i')), findsOneWidget);
    }
    expect(
        find.byKey(ValueKey<String>('node_about_$paragraphs')), findsNothing);
    expect(find.textContaining('Your captures. ', findRichText: true),
        findsOneWidget);
    expect(find.textContaining('KUB8', findRichText: true),
        AppConfig.web3Enabled ? findsWidgets : findsNothing);
  });

  testWidgets('R58.2 a job is one row, with a bar only while it runs',
      (tester) async {
    await _pump(tester, _healthy());
    final names = find.text('3D capture');
    expect(names, findsNWidgets(2));
    expect(tester.getCenter(find.text('Running')).dy,
        closeTo(tester.getCenter(names.first).dy, 1));
    expect(tester.getCenter(find.text('Queued')).dy,
        closeTo(tester.getCenter(names.last).dy, 1));
    // The running job and the storage measure.
    expect(find.byType(NodeSquareBar), findsNWidgets(2));
  });

  testWidgets('R58.3 the explanation stands under the word on the Add page',
      (tester) async {
    await _pump(tester, _healthy(),
        size: const Size(390, 900), page: const AddNodeScreen());
    expect(
      find.descendant(
        of: find.byType(KubusSquareTitle),
        matching: find.textContaining('enter the code it shows'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('R58.4 a node that cannot be reached has no Connect',
      (tester) async {
    await _pump(
      tester,
      FakeNode(snapshot: fullSnapshot, owned: const [
        {'label': 'Studio laptop'},
      ]),
    );
    expect(find.text('Studio laptop'), findsOneWidget);
    expect(find.text('Connect'), findsNothing);
    final square = tester.widget<ColoredBox>(
      find.descendant(
        of: find.ancestor(
            of: find.text('Offline'), matching: find.byType(NodeStatusLabel)),
        matching: find.byType(ColoredBox),
      ),
    );
    final context = tester.element(find.text('Offline'));
    expect(square.color, nodeSeverityColor(context, NodeSeverity.neutral));
    expect(square.color, const Color(0xFF465357));
  });

  test('R58.5 and .6 Node words: ti, no dashes, and the captures truth', () {
    Map<String, dynamic> arb(String code) =>
        jsonDecode(File('lib/l10n/app_$code.arb').readAsStringSync())
            as Map<String, dynamic>;
    final node = RegExp(
        r'^kubus(Node|AddNode|MyNodes|Permission|Compute|Connection|NetworkStaging)');
    final formal = RegExp(
        r'(Vaš|vaš|Vam\b|\bvam\b|Namestite|odprite|Vnesite|pooblastite|posodobite|Pooblastite|Preverite|Poskusite|Poskenirajte)');
    for (final code in const ['en', 'sl']) {
      final words = arb(code);
      for (final entry in words.entries.where((e) => node.hasMatch(e.key))) {
        expect('${entry.value}', isNot(contains('—')),
            reason: '$code ${entry.key}');
        if (code == 'sl') {
          expect(formal.hasMatch('${entry.value}'), isFalse,
              reason: '${entry.key}: ${entry.value}');
        }
      }
      expect(words['kubusAddNodeGrants'], isNot(contains('stay on the Node')));
    }
    expect(arb('en')['kubusAddNodeGrants'],
        contains('only if you choose network processing'));
    expect(arb('sl')['kubusAddNodeGrants'],
        contains('samo, če izbereš obdelavo v omrežju'));
  });

  testWidgets('R58.7 the Lab mark has no ground and no border', (tester) async {
    await _pump(tester, _healthy());
    final mark = find.byType(KubusLabsAdornment);
    expect(mark, findsOneWidget);
    expect(find.descendant(of: mark, matching: find.byType(DecoratedBox)),
        findsNothing);
    expect(find.descendant(of: mark, matching: find.byType(Container)),
        findsNothing);
  });

  testWidgets('the camera page has flat square controls', (tester) async {
    var manual = 0;
    var back = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: NodeScannerChrome(
            message: 'Not a code',
            onBack: () => back++,
            onManual: () => manual++,
          ),
        ),
      ),
    );
    expect(find.byType(GlassSurface), findsNothing);
    expect(find.byType(FrostedContainer), findsNothing);
    expect(find.text('Not a code'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.tap(find.text('Enter code manually'));
    expect((back, manual), (1, 1));
  });

  testWidgets('an unreachable node has the grey square', (tester) async {
    await _pump(
      tester,
      FakeNode(
        state: KubusNodeConnectionState.unavailable,
        detail: KubusNodeConnectionDetail.pairedOffline,
      ),
    );
    final label = tester.widget<NodeStatusLabel>(
        find.widgetWithText(NodeStatusLabel, 'Node unavailable'));
    expect(label.severity, NodeSeverity.neutral);
  });

  testWidgets('the end of the page stands 34 px above the island',
      (tester) async {
    for (final (size, scale, locale) in const [
      (Size(390, 844), 1.0, 'en'),
      (Size(390, 844), 1.0, 'sl'),
      (Size(390, 844), 1.3, 'en'),
      (Size(390, 844), 1.3, 'sl'),
      (Size(320, 700), 2.0, 'sl'),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _pump(tester, _healthy(),
          size: size,
          locale: locale,
          operator: _AnsweredOperator(),
          page: const KubusNodeScreen());
      final scroll =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      for (var i = 0; i < 4; i++) {
        scroll.position.jumpTo(scroll.position.maxScrollExtent);
        await tester.pump();
      }
      var end = 0.0;
      for (final element in find
          .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(RichText))
          .evaluate()) {
        final box = element.renderObject! as RenderBox;
        final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        if (bottom > end) end = bottom;
      }
      final island = tester.getRect(find.byType(KubusIsland)).top;
      expect(island - end, greaterThanOrEqualTo(34 - 0.01),
          reason: '$size $scale $locale');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the desktop icons start on the word\'s left edge',
      (tester) async {
    await _pump(tester, _healthy(), size: const Size(1440, 1500));
    final icon = tester.getRect(find.descendant(
      of: find.byKey(const ValueKey<String>('node_refresh_action')),
      matching: find.byType(KubusIcon),
    ));
    expect(icon.left,
        closeTo(tester.getRect(find.byType(KubusSquareTitle)).left + 12, 0.6));
    expect(tester.getSize(find.byKey(const ValueKey('node_refresh_action'))),
        const Size(48, 48));
  });

  testWidgets('every page entered from Node has one Back at one place',
      (tester) async {
    // The pairing page keeps the screen awake; there is no screen here.
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.'
      'WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
    final places = <Offset>[];
    Future<void> read() async {
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      final back = find.byType(KubusBackSquare);
      expect(back, findsOneWidget);
      places.add(tester.getTopLeft(back));
    }

    await _pump(
      tester,
      FakeNode(paired: false),
      size: const Size(1440, 1200),
      page: KubusIslandScope(
        uprightInset: KubusIslandMetrics.uprightInset(1440),
        openPlaces: () {},
        child: const KubusNodeScreen(embedded: true),
      ),
    );
    await tester
        .tap(find.byKey(const ValueKey<String>('node_home_connect_action')));
    await read();
    await tester.tap(find.text('Add a Node'));
    await read();
    await tester.tap(find.byType(KubusBackSquare));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('node_connect_primary_action')));
    await read();
    expect(places.toSet(), hasLength(1));
  });

  testWidgets('a store build has no reward or KUB8 sentence anywhere',
      (tester) async {
    Future<void> none() async {
      for (final word in const ['KUB8', 'reward', 'Settlement']) {
        final found = find.textContaining(word, findRichText: true);
        expect(found, AppConfig.web3Enabled ? anything : findsNothing,
            reason: word);
      }
    }

    await _pump(tester, FakeNode(paired: false));
    await none();
    await _pump(tester, _healthy());
    await none();
    await tester.tap(find.byTooltip('About the node'));
    await tester.pump(const Duration(milliseconds: 400));
    await none();
  });

  testWidgets('R58.1 between 900 and 1199 three cubes and a pair link',
      (tester) async {
    for (final (width, cubes) in const [(900.0, 3), (1100.0, 3), (1200.0, 4)]) {
      await _pump(tester, _healthy(), size: Size(width, 1500));
      expect(find.byType(KubusCube), findsNWidgets(cubes), reason: '$width');
      expect(find.byKey(const ValueKey<String>('node_pair_link')),
          cubes == 3 ? findsOneWidget : findsNothing,
          reason: '$width');
      // The head icons stand on one line.
      final tops = [
        for (final tip in const ['About the node', 'Node settings'])
          tester.getCenter(find.byTooltip(tip)).dy,
        tester
            .getCenter(
                find.byKey(const ValueKey<String>('node_refresh_action')))
            .dy,
      ];
      expect(tops.toSet(), hasLength(1), reason: '$width');
      expect(tester.takeException(), isNull, reason: '$width');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
