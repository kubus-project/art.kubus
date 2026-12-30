import 'dart:io';
import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart' as qa;
import '../support/settings_navigation.dart';

/// Review 4 of the shared parts.
class _RefusingChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<ConversationCreateOutcome> createConversationOutcome(
    String title,
    bool isGroup,
    List<String> members, {
    bool openConversationOnCreate = true,
  }) async =>
      const ConversationCreateOutcome(recipientUnavailable: true);
}

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
  @override
  Future<bool> hasPin() async => false;
  @override
  Future<bool> hasPinOrThrow() async => false;
  @override
  Future<bool> canUseBiometrics() async => false;
}

final _l10n = lookupAppLocalizations(const Locale('en'));

class _RunnerPathEventTakeover extends PublicEntityTakeoverProvider {
  @override
  bool matchesCanonicalPath({
    required String type,
    required String id,
    required String pathname,
  }) =>
      type == 'event' && id == 'gone' && pathname == Uri.base.path;
}

Future<void> _frames(WidgetTester tester, [int count = 12]) async {
  for (var i = 0; i < count; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 250));
  }
}

double _ratio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The colour the words are drawn in.
Color _drawn(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
        find.descendant(of: text, matching: find.byType(RichText)).first)
    .text
    .style!
    .color!;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(MockClient((_) async => http.Response(
          '{"success":false,"error":"not available"}', 404,
          headers: const {'content-type': 'application/json'})));
  });

  tearDown(() => BackendApiService().setHttpClient(http.Client()));

  // The shell route stays beneath the unavailable page, so Back remains available.
  for (final (name, page, extra, publicView) in <(String, Widget, bool, bool)>[
    ('post', const PostDetailScreen(postId: 'gone'), true, false),
    (
      'collection',
      const CollectionDetailScreen(collectionId: 'gone'),
      true,
      false
    ),
    (
      'exhibition',
      const ExhibitionDetailScreen(exhibitionId: 'gone'),
      true,
      false
    ),
    ('ordinary event', const EventDetailScreen(eventId: 'gone'), true, false),
    (
      'profile, event or exhibition',
      UnavailableEntityScaffold(
        entityLabel: 'Event',
        reason: UnavailableEntityReason.notFound,
        onRetry: () {},
      ),
      false,
      false,
    ),
  ]) {
    for (final width in <double>[390, 1440]) {
      testWidgets('a gone $name has one Back at $width and opens the map',
          (tester) async {
        final places = <KubusPlace>[];
        var wentBack = 0;
        late BuildContext shell;
        final prior = FlutterError.onError;
        await pumpProductSurface(
          tester,
          size: Size(width, 900),
          extraProviders: <SingleChildWidget>[
            if (extra)
              ChangeNotifierProvider(
                  create: (_) => PublicEntityTakeoverProvider()),
          ],
          child: DesktopShellScope(
            pushScreen: (_) {},
            popScreen: () {},
            navigateToRoute: (_) {},
            openPlace: places.add,
            openNotifications: () {},
            openFunctionsPanel: (_, {content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: true,
            isPublicEntityView: publicView,
            child: Builder(builder: (context) {
              shell = context;
              DesktopShellRegistry.instance.register(context);
              return const Scaffold(body: Text('shell'));
            }),
          ),
        );
        FlutterError.onError = prior;
        addTearDown(() => DesktopShellRegistry.instance.unregister(shell));
        // Opening the map preserves the route history beneath this page.
        ModalRoute.of(shell)!.addLocalHistoryEntry(
            LocalHistoryEntry(onRemove: () => wentBack++));
        Navigator.of(shell).push(MaterialPageRoute<void>(builder: (_) => page));
        await _frames(tester);
        expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
        expect(find.byTooltip('Back'), findsOneWidget);
        expect(find.text('Back'), findsNothing);
        await tester.tap(find.text(_l10n.commonOpenMap));
        await _frames(tester);
        expect(places, [KubusPlace.map]);
        expect(wentBack, 0, reason: 'the shell keeps its own pages');
        expect(find.byType(PublicEntityNotFoundBody), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 30));
      });
    }
  }

  for (final width in <double>[390, 1440]) {
    testWidgets('a canonical public event has one page Back at $width',
        (tester) async {
      final takeover = PublicEntityTakeoverProvider();
      takeover.seed(
        initialUri: Uri.parse('/en/events/gone'),
        target: const ShareDeepLinkTarget(
          type: ShareEntityType.event,
          id: 'gone',
          localeCode: 'en',
        ),
      );
      final navigator = GlobalKey<NavigatorState>();
      await pumpProductSurface(
        tester,
        size: Size(width, 900),
        navigatorKey: navigator,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
            value: takeover,
          ),
        ],
        builder: (context, child) => DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {Widget? content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: true,
          isPublicEntityView: true,
          child: child!,
        ),
        child: const Scaffold(body: Text('origin')),
      );

      navigator.currentState!.push<void>(MaterialPageRoute<void>(
        builder: (_) => const EventDetailScreen(eventId: 'gone'),
      ));
      await _frames(tester);

      final unavailable = find.byType(UnavailableEntityScaffold);
      expect(unavailable, findsOneWidget);
      expect(tester.widget<UnavailableEntityScaffold>(unavailable).showAppBar,
          isFalse);
      expect(tester.widget<UnavailableEntityScaffold>(unavailable).showBack,
          isFalse);
      expect(
        find.ancestor(of: unavailable, matching: find.byType(KubusPage)),
        findsOneWidget,
      );
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.text('Back'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await _frames(tester, 3);
      expect(find.byType(EventDetailScreen), findsNothing);
      expect(find.text('origin'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
      takeover.dispose();
    });
  }

  testWidgets('a compact public event owns no second Back outside a shell',
      (tester) async {
    final takeover = _RunnerPathEventTakeover();
    final navigator = GlobalKey<NavigatorState>();
    await pumpProductSurface(
      tester,
      size: const Size(390, 900),
      navigatorKey: navigator,
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
          value: takeover,
        ),
      ],
      child: const Scaffold(body: Text('origin')),
    );
    navigator.currentState!.push<void>(MaterialPageRoute<void>(
      builder: (_) => const EventDetailScreen(eventId: 'gone'),
    ));
    await _frames(tester);

    final unavailable = find.byType(UnavailableEntityScaffold);
    expect(unavailable, findsOneWidget);
    expect(
        tester.widget<UnavailableEntityScaffold>(unavailable).publicEntityView,
        isTrue);
    expect(tester.widget<UnavailableEntityScaffold>(unavailable).showAppBar,
        isFalse);
    expect(tester.widget<UnavailableEntityScaffold>(unavailable).showBack,
        isFalse);
    expect(
      find.ancestor(of: unavailable, matching: find.byType(KubusPage)),
      findsOneWidget,
    );
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await _frames(tester, 3);
    expect(find.byType(EventDetailScreen), findsNothing);
    expect(find.text('origin'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
    takeover.dispose();
  });

  // A refused recipient stays visible with the error colour.
  for (final (size, scale, brightness) in <(Size, double, Brightness)>[
    (const Size(390, 844), 1, Brightness.light),
    (const Size(390, 844), 1, Brightness.dark),
    (const Size(320, 700), 2, Brightness.light),
    (const Size(320, 700), 2, Brightness.dark),
  ]) {
    testWidgets(
        'an unavailable recipient is shown at ${size.width.toInt()} '
        'x$scale ${brightness.name} with the keyboard open', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final chat = _RefusingChat();
      final prior = FlutterError.onError;
      await pumpProductSurface(
        tester,
        child: const MessagesScreen(),
        size: size,
        brightness: brightness,
        signedInProfile: qa.qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: const Duration(milliseconds: 500),
      );
      FlutterError.onError = prior;
      await _frames(tester);
      await tester.tap(find.byKey(const Key('inbox_new')));
      await _frames(tester, 5);
      await tester.enterText(find.byKey(const Key('new_members')), 'ana');
      tester.view.viewInsets = const FakeViewPadding(bottom: 420);
      await _frames(tester, 3);
      final create = find.byKey(const Key('new_submit'));
      await tester.ensureVisible(create);
      await tester.pump();
      await tester.tap(create);
      await _frames(tester, 5);
      final said = find.text(_l10n.messagingRecipientUnavailableToast);
      expect(said.hitTestable(), findsOneWidget,
          reason: 'the message is in view');
      final context = tester.element(said);
      final colour = _drawn(tester, said);
      expect(colour, KubusColorRoles.of(context).error);
      expect(_ratio(colour, KubusFamilyColors.of(context).ground),
          greaterThanOrEqualTo(4.5));
      tester.view.viewInsets = FakeViewPadding.zero;
      SocketService().disconnect();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
      chat.dispose();
    });
  }

  // 4 and the older rulings: the PIN dialog.
  for (final brightness in Brightness.values) {
    testWidgets(
        'Set PIN has one ink button and a plain ink Cancel, '
        '${brightness.name}', (tester) async {
      final prior = FlutterError.onError;
      await pumpProductSurface(
        tester,
        child: const SettingsScreen(),
        brightness: brightness,
        signedInProfile: qa.qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<WalletProvider>(create: (_) => _Wallet()),
          ChangeNotifierProvider<SecurityGateProvider>(
              create: (_) => SecurityGateProvider()),
        ],
      );
      FlutterError.onError = prior;
      await _frames(tester);
      await openSetting(tester, 'settings_row_security');
      await _frames(tester);
      final row = find.text(_l10n.settingsSetPinTileTitle);
      await tester.scrollUntilVisible(row, 300,
          scrollable: find.byType(Scrollable).last);
      await tester.tap(row);
      await _frames(tester, 4);
      final dialog = find.byType(KubusAlertDialog);
      final colors = KubusFamilyColors.of(tester.element(dialog));
      final save =
          find.descendant(of: dialog, matching: find.text(_l10n.commonSave));
      final button = find.ancestor(of: save, matching: find.byType(Material));
      expect(tester.widget<Material>(button.first).color, colors.ink);
      expect(_drawn(tester, save), colors.ground);
      final cancel =
          find.descendant(of: dialog, matching: find.text(_l10n.commonCancel));
      expect(_drawn(tester, cancel), colors.ink);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
    });
  }

  // Shared dialog actions use family colours, so callers cannot repaint them.
  test('a shared dialog leaves its buttons to the family, unless destructive',
      () {
    final local = RegExp(r'accentColor|scheme\.primary|colorScheme\.primary|'
        r'scheme\.onPrimary|colorScheme\.onPrimary|achievementGold|'
        r'Colors\.green|KubusButtonVariant\.accent|'
        r'backgroundColor:(?!\s*KubusColorRoles\s*\.of\(\s*\w+\s*\)\s*\.destructive)');
    final found = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      if (path == 'lib/config/api_keys.dart') continue;
      final source = entity.readAsStringSync();
      for (final dialog in RegExp(r'\bKubusAlertDialog\(').allMatches(source)) {
        var depth = 0;
        var end = dialog.end - 1;
        for (; end < source.length; end++) {
          if (source[end] == '(') depth++;
          if (source[end] == ')' && --depth == 0) break;
        }
        // A notice raised by a button is not the button.
        final call = source.substring(dialog.start, end).replaceAllMapped(
            RegExp(r'\bSnackBar\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)'),
            (m) => m[0]!.replaceAll(RegExp(r'[^\n]'), ' '));
        final actions = call.indexOf('actions:');
        if (actions < 0) continue;
        for (final match in local.allMatches(call.substring(actions))) {
          final line = '\n'
                  .allMatches(
                      source.substring(0, dialog.start + actions + match.start))
                  .length +
              1;
          found.add('$path:$line ${match[0]}');
        }
      }
    }
    expect(found, isEmpty);
  });

  // Notice tone follows the semantic colour supplied by its caller.
  testWidgets('Colors.red is an error notice and Colors.green a success',
      (tester) async {
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        page = context;
        return const Scaffold();
      }),
    ));
    for (final (color, tone) in [
      (Colors.red, KubusSnackBarTone.error),
      (Colors.green, KubusSnackBarTone.success),
    ]) {
      expect(
        KubusSnackBars.toneFromSnackBar(
            page, SnackBar(content: const Text('x'), backgroundColor: color)),
        tone,
      );
    }
  });
}
