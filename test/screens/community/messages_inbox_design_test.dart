import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/providers/app_mode_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/messaging/inbox_widgets.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/home/home_parts.dart' show HomeLink;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/messages_inbox_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

const _plus = Key('inbox_new');
Finder _row(String id) => find.byKey(Key('inbox_row_$id'));

/// Pumps the inbox and hands back the framework's error hook before any expect,
/// so a failing one fails instead of hanging.
Future<List<String>> _pump(
  WidgetTester tester,
  InboxChat chat, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool guest = false,
  Locale locale = const Locale('en'),
  bool rail = false,
  AppModeProvider? appModeProvider,
  Widget child = const MessagesScreen(),
}) async {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    chat.dispose();
  });
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: rail
        ? KubusIslandScope(
            uprightInset: KubusIslandMetrics.uprightInset(size.width),
            openPlaces: () {},
            child: child,
          )
        : child,
    size: size,
    textScale: textScale,
    locale: locale,
    signedInProfile: guest ? null : qa.qaOwner(),
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<ChatProvider>.value(value: chat),
      if (appModeProvider != null)
        ChangeNotifierProvider<AppModeProvider>.value(value: appModeProvider),
    ],
    settle: const Duration(milliseconds: 300),
  );
  FlutterError.onError = previous;
  return errors;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!;

double _baseline(WidgetTester tester, Finder text) {
  final box = tester.renderObject<RenderBox>(text);
  return tester.getTopLeft(text).dy +
      box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
}

/// The count and the "+" stand in the corner under the word's high end: their
/// right edge is the content's, and they are as high as 13 px of clearance to
/// the word's squares allows.
void _expectHeadInCorner(WidgetTester tester, {required double gutter}) {
  final box = tester.getRect(find.byType(KubusSquareTitle));
  final title = tester
      .renderObject<RenderKubusSquareTitle>(find.byType(KubusSquareTitle));
  final head = tester.getRect(find.byType(InboxHeadActions));
  // On a wide column the content edge is far from the word: the row stays by
  // the high end, at most 89 px past the word.
  expect(
      head.right,
      moreOrLessEquals(
          math.min(
              box.right - gutter, box.left + gutter + title.ramp!.width + 89),
          epsilon: 0.5));
  expect(
    head.top,
    moreOrLessEquals(
      box.top +
          title.wordTop +
          title.inkBottomFrom(
              head.left - box.left - gutter - KubusTitleRamp.clearance) +
          KubusTitleRamp.clearance,
      epsilon: 0.5,
    ),
  );
}

/// The list starts 55 px under the word's lowest square: from 900 px with the
/// search field, which the old desktop panel had, else with the first row.
void _expectListUnderWord(WidgetTester tester) {
  final box = tester.getRect(find.byType(KubusSquareTitle));
  final title = tester
      .renderObject<RenderKubusSquareTitle>(find.byType(KubusSquareTitle));
  final search = find.byKey(const Key('inbox_search'));
  expect(
    tester.getRect(search.evaluate().isEmpty ? _row('c1') : search).top,
    moreOrLessEquals(box.top + title.wordTop + title.inkBottomFrom(0) + 55,
        epsilon: 0.5),
  );
}

void main() {
  // Real fonts: whether a count breaks depends on how wide its letters are.
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    BackendApiService().setAuthTokenForTesting(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('390: one title, one plus, flat rows on the content edges',
      (tester) async {
    final chat = InboxChat(rows: inboxRows(), unread: {'c1': 1, 'c2': 1});
    final errors = await _pump(tester, chat);
    final l10n = _l10n(tester);

    expect(errors, isEmpty);
    expect(find.byType(KubusSquareTitle), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(find.byKey(_plus), findsOneWidget);
    expect(
        find.byTooltip(l10n.desktopCommunityNewMessageTitle), findsOneWidget);
    expect(find.text(l10n.messagesEmptyStartChatAction), findsNothing);
    expect(find.text('2 unread'), findsOneWidget);
    expect(tester.getSize(find.byKey(_plus)).shortestSide,
        greaterThanOrEqualTo(48));

    final row = tester.getRect(_row('c1'));
    expect(row.left, 21);
    expect(row.right, 369);
    expect(row.height, greaterThanOrEqualTo(77));
    expect(tester.getRect(_row('c2')).top, row.bottom);
    final avatar = tester.getRect(find.descendant(
        of: _row('c1'), matching: find.byType(KubusIdentityAvatar)));
    expect(avatar.size, const Size(55, 55));
    expect(avatar.left, 21);

    final name =
        find.descendant(of: _row('c1'), matching: find.text('Gallery Sample'));
    final time = find.byKey(const Key('inbox_time_c1'));
    expect(tester.getTopRight(time).dx, 369);
    expect(_baseline(tester, time),
        moreOrLessEquals(_baseline(tester, name), epsilon: 0.5));
    expect(find.byKey(const Key('inbox_unread_c1')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('inbox_unread_c1'))),
        const Size(8, 8));
    expect(find.byKey(const Key('inbox_unread_c3')), findsNothing);
    await _close(tester);
  });

  for (final (width, gutter, rail) in <(double, double, bool)>[
    (390, 21, false),
    (900, 40, true),
    (1200, 0, false),
    (1440, 0, false),
  ]) {
    testWidgets('$width: count and plus lock into the corner under the word',
        (tester) async {
      final chat = InboxChat(rows: inboxRows(), unread: {'c1': 1, 'c2': 1});
      await _pump(tester, chat, size: Size(width, 900), rail: rail);
      _expectHeadInCorner(tester, gutter: gutter);
      _expectListUnderWord(tester);
      await _close(tester);
    });
  }

  // Beside the rail the reading edge is still the window's (R53).
  for (final (width, left) in <(double, double)>[
    (761, 274),
    (900, 320.3),
    (1024, 361.7),
    (1199, 420),
  ]) {
    testWidgets('$width in the shell: rows on the window reading edge',
        (tester) async {
      final chat = InboxChat(rows: inboxRows());
      final errors =
          await _pump(tester, chat, size: Size(width, 900), rail: width >= 900);
      expect(errors, isEmpty);
      expect(tester.getRect(_row('c1')).left,
          moreOrLessEquals(left, epsilon: 0.5));
      await _close(tester);
    });
  }

  // The board at 390: the row's middle stands 94 px above the word's lowest
  // square. The "g" in the middle of the word is not under the row.
  testWidgets('390: the row stands as high as on the board', (tester) async {
    final chat = InboxChat(rows: inboxRows(), unread: {'c1': 1, 'c2': 1});
    await _pump(tester, chat);
    final box = tester.getRect(find.byType(KubusSquareTitle));
    final title = tester
        .renderObject<RenderKubusSquareTitle>(find.byType(KubusSquareTitle));
    final lowest = box.top + title.wordTop + title.inkBottomFrom(0);
    expect(title.inkBottomFrom(0), lessThan(title.ramp!.lowest - 15));
    expect(lowest - tester.getCenter(find.byKey(_plus)).dy,
        moreOrLessEquals(94, epsilon: 8));
    await _close(tester);
  });

  testWidgets('a person without a wallet has the same portrait as elsewhere',
      (tester) async {
    const account = '5b1f3a52-6f0e-4a57-9d6f-2f6d1f0a7c11';
    String? drawnFrom(String row) => tester
        .widget<DefaultPortrait>(find.descendant(
            of: _row(row), matching: find.byType(DefaultPortrait)))
        .subjectId;
    final chat = InboxChat(rows: <Conversation>[
      Conversation(
        id: 'c1',
        title: 'Ana',
        lastMessage: 'Tomorrow?',
        counterpartProfile: const ConversationMemberProfile(
            wallet: '', userId: account, displayName: 'Ana'),
      ),
      Conversation(id: 'c2', title: 'Somebody', lastMessage: 'Hello'),
    ]);
    await _pump(tester, chat);
    expect(drawnFrom('c1'), account);
    // Nothing is known of the person: the conversation stands in.
    expect(drawnFrom('c2'), 'c2');
    await _close(tester);
  });

  testWidgets('the count of a row is spoken', (tester) async {
    final semantics = tester.ensureSemantics();
    final chat = InboxChat(rows: inboxRows(), unread: {'c1': 3});
    await _pump(tester, chat);
    expect(tester.getSemantics(_row('c1')).value, '3 unread');
    semantics.dispose();
    await _close(tester);
  });

  for (final width in <double>[320, 390]) {
    for (final scale in <double>[1.3, 2.0]) {
      testWidgets('$width at text $scale does not overflow', (tester) async {
        final chat = InboxChat(rows: inboxRows(), unread: {'c1': 128});
        final errors = await _pump(tester, chat,
            size: Size(width, 844),
            textScale: scale,
            locale: const Locale('sl'));
        expect(errors, isEmpty);
        expect(find.byKey(_plus), findsOneWidget);
        expect(tester.getRect(_row('c1')).right, width - 21);
        // The count keeps its word whole: one line.
        final count = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.byKey(const Key('inbox_count')),
            matching: find.byType(RichText)));
        expect(count.size.height,
            lessThanOrEqualTo(count.text.style!.fontSize! * scale * 1.5));
        await _close(tester);
      });
    }
  }

  // Tablet: rows from one third; narrow desktop: from the reading column.
  for (final (width, left, right) in <(double, double, double)>[
    (900, 320.3, 860),
    (1199, 420, 1159),
  ]) {
    testWidgets('$width: one column on the reading edge', (tester) async {
      final chat = InboxChat(rows: inboxRows());
      final errors = await _pump(tester, chat, size: Size(width, 900));
      expect(errors, isEmpty);
      final row = tester.getRect(_row('c1'));
      expect(row.left, moreOrLessEquals(left, epsilon: 0.5));
      expect(row.right, moreOrLessEquals(right, epsilon: 0.5));
      expect(find.byType(ConversationScreen), findsNothing);
      await _close(tester);
    });
  }

  // From 1200 the list is the title's column and the thread starts where
  // reading starts.
  for (final (width, left, reading) in <(double, double, double)>[
    (1200, 135.1, 420.3),
    (1440, 155.1, 500.3),
  ]) {
    testWidgets('$width: list beside the open conversation', (tester) async {
      final chat = InboxChat(rows: inboxRows());
      final errors = await _pump(tester, chat, size: Size(width, 900));
      expect(errors, isEmpty);
      final row = tester.getRect(_row('c1'));
      expect(row.left, moreOrLessEquals(left, epsilon: 0.5));
      expect(row.right, moreOrLessEquals(reading - 21, epsilon: 0.5));
      final thread = find.byKey(const ValueKey<String>('desktop-thread-c1'));
      expect(thread, findsOneWidget);
      expect(
          tester.getRect(thread).left, moreOrLessEquals(reading, epsilon: 0.5));
      expect(find.byKey(_plus), findsOneWidget);
      await _close(tester);
    });
  }

  testWidgets('a row says the hour today, the day this week, then the date',
      (tester) async {
    final now = DateTime.now();
    final chat = InboxChat(rows: <Conversation>[
      Conversation(
          id: 'today',
          title: 'A',
          lastMessageAt: DateTime(now.year, now.month, now.day, 0, 1)),
      Conversation(
          id: 'week',
          title: 'B',
          lastMessageAt: now.subtract(const Duration(days: 3))),
      Conversation(
          id: 'old', title: 'C', lastMessageAt: DateTime(2024, 3, 5, 12)),
    ]);
    await _pump(tester, chat);
    String stamp(String id) =>
        tester.widget<Text>(find.byKey(Key('inbox_time_$id'))).data!;
    expect(stamp('today'), matches(RegExp(r'^(00|12):01')));
    expect(stamp('week'), matches(RegExp(r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)$')));
    expect(stamp('old'), contains('2024'));
    await _close(tester);
  });

  for (final (locale, expected) in <(String, List<String>)>[
    ('en', ['00:00', 'Thu', 'Sat', '25 Dec 2026', '1 Jan 2027', '5 Mar 2024']),
    (
      'sl',
      ['00:00', 'čet.', 'sob.', '25. dec. 2026', '1. jan. 2027', '5. mar. 2024']
    ),
  ]) {
    testWidgets('$locale: dates around midnight and the turn of the year',
        (tester) async {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: const MediaQueryData(alwaysUse24HourFormat: true),
          child: Builder(builder: (c) {
            context = c;
            return const SizedBox.shrink();
          }),
        ),
      ));
      await tester.pump();
      final justAfter = DateTime(2027, 1, 1, 0, 5);
      expect([
        inboxTime(context, DateTime(2027, 1, 1), now: justAfter),
        inboxTime(context, DateTime(2026, 12, 31, 23, 59), now: justAfter),
        inboxTime(context, DateTime(2026, 12, 26, 12), now: justAfter),
        inboxTime(context, DateTime(2026, 12, 25, 12), now: justAfter),
        // The same year, seven or more days back: no year.
        inboxTime(context, DateTime(2027, 1, 1, 12), now: DateTime(2027, 2, 1)),
        inboxTime(context, DateTime(2024, 3, 5), now: justAfter),
      ], [
        ...expected.take(4),
        expected[4].replaceAll(RegExp(r',? 2027$'), ''),
        expected[5],
      ]);
    });
  }

  testWidgets('loading shows the family squares and no rows', (tester) async {
    final chat = InboxChat(loading: true);
    final errors = await _pump(tester, chat);
    expect(errors, isEmpty);
    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.text(_l10n(tester).desktopCommunityMessagesEmptyTitle),
        findsNothing);
    await _close(tester);
  });

  testWidgets('a failed read says so and Retry asks again', (tester) async {
    final chat = InboxChat(failure: ChatInboxFailure.failed);
    final errors = await _pump(tester, chat);
    expect(errors, isEmpty);
    final l10n = _l10n(tester);
    expect(find.text(l10n.messagesLoadFailed), findsOneWidget);
    expect(find.text(l10n.desktopCommunityMessagesEmptyTitle), findsNothing);
    final before = chat.refreshCalls;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    expect(chat.refreshCalls, before + 1);
    await _close(tester);
  });

  for (final failure in ChatInboxFailure.values) {
    testWidgets('$failure keeps the listed rows under one line',
        (tester) async {
      final chat = InboxChat(rows: inboxRows(), failure: failure);
      final errors = await _pump(tester, chat);
      expect(errors, isEmpty);
      final l10n = _l10n(tester);
      final line = find.text(failure == ChatInboxFailure.offline
          ? l10n.stateNetworkTitle
          : l10n.messagesLoadFailed);
      expect(line, findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      expect(_row('c1'), findsOneWidget);
      expect(tester.getRect(line).bottom,
          lessThanOrEqualTo(tester.getRect(_row('c1')).top));
      await _close(tester);
    });
  }

  for (final width in <double>[390, 900, 1199]) {
    testWidgets('$width empty: the text action is the only way in',
        (tester) async {
      final chat = InboxChat();
      final errors =
          await _pump(tester, chat, size: Size(width, 900), rail: width >= 900);
      expect(errors, isEmpty);
      final l10n = _l10n(tester);
      expect(find.byType(KubusEmptyState), findsOneWidget);
      expect(find.text(l10n.messagesEmptyNoConversationsDescription),
          findsOneWidget);
      expect(find.text(l10n.desktopCommunityNewMessageTitle), findsOneWidget);
      expect(find.byKey(_plus), findsNothing);
      await _close(tester);
    });
  }

  for (final scale in const <double>[1, 1.3, 2]) {
    testWidgets(
        'empty Messages keeps its real action above the island at x$scale',
        (tester) async {
      final chat = InboxChat();
      final errors = await _pump(
        tester,
        chat,
        size: const Size(360, 669),
        textScale: scale,
      );
      expect(errors, isEmpty);
      final l10n = _l10n(tester);
      final action = find.text(l10n.desktopCommunityNewMessageTitle);
      final island = find.byType(KubusPhoneIsland);
      expect(find.byType(KubusEmptyState), findsOneWidget);
      await tester.scrollUntilVisible(
        action,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(action.hitTestable(), findsOneWidget);
      expect(island, findsOneWidget);
      expect(
          tester.getRect(action).bottom, lessThan(tester.getRect(island).top));
      await tester.tap(action);
      await tester.pump();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(MessagesScreen), findsOneWidget);
      await _close(tester);
    });
  }

  testWidgets('empty on a wide page: the words stand beside the cube',
      (tester) async {
    final chat = InboxChat();
    final errors = await _pump(tester, chat, size: const Size(1440, 900));
    expect(errors, isEmpty);
    final l10n = _l10n(tester);
    expect(find.byType(KubusEmptyState), findsOneWidget);
    final message = find.text(l10n.messagesEmptyNoConversationsDescription);
    final cube = find.byKey(const ValueKey<String>('kubus-empty-open-cube'));
    // As on every empty page (screens-1): the sentence on the side column, the
    // action's foot level with the cube's.
    expect(tester.getTopLeft(message).dx, closeTo(920, 2));
    final action =
        find.widgetWithText(HomeLink, l10n.desktopCommunityNewMessageTitle);
    expect(tester.getBottomLeft(action).dy,
        closeTo(tester.getRect(cube).bottom, 1));
    expect(find.byKey(_plus), findsNothing);
    expect(find.text(l10n.desktopCommunityNewMessageTitle), findsOneWidget);
    expect(
        tester
            .getSize(find.widgetWithText(
                HomeLink, l10n.desktopCommunityNewMessageTitle))
            .height,
        greaterThanOrEqualTo(48));
    await _close(tester);
  });

  for (final (width, lang, body, action) in <(double, String, String, String)>[
    (
      390,
      'en',
      'You can write to artists, institutions and other members once you are '
          'signed in.',
      'Sign in'
    ),
    (
      1440,
      'sl',
      'Ko se prijaviš, lahko pišeš umetnikom, institucijam in drugim članom.',
      'Prijava'
    ),
  ]) {
    testWidgets('$width $lang: a guest is asked to sign in, with no plus',
        (tester) async {
      final chat = InboxChat();
      final errors = await _pump(tester, chat,
          size: Size(width, 900), guest: true, locale: Locale(lang));
      expect(errors, isEmpty);
      final l10n = _l10n(tester);
      expect(find.byType(KubusEmptyState), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(find.text(l10n.desktopCommunityMessagesEmptyTitle), findsNothing);
      expect(find.byKey(_plus), findsNothing);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      // The same gate as before; it returns to Messages.
      expect(find.text(l10n.activationGateNotNow), findsOneWidget);
      await tester.tap(find.text(l10n.activationGateNotNow));
      await tester.pumpAndSettle();
      await _close(tester);
    });
  }

  for (final width in const <double>[390, 1440]) {
    testWidgets(
        'snapshot Messages keeps one square title and a working map exit at $width',
        (tester) async {
      final fallback = PublicFallbackService();
      await fallback.resetForTesting();
      for (var index = 0;
          index < AppConfig.backendOutageFailureThreshold;
          index++) {
        fallback.recordBackendFailure();
      }
      final mode = AppModeProvider(fallbackService: fallback);
      final places = <KubusPlace>[];
      final chat = InboxChat(rows: inboxRows());
      try {
        await _pump(
          tester,
          chat,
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
            child: Builder(
              builder: (context) {
                DesktopShellRegistry.instance.register(context);
                return const MessagesScreen();
              },
            ),
          ),
          size: Size(width, 900),
          appModeProvider: mode,
        );
        final l10n = _l10n(tester);
        expect(find.byType(KubusSquareTitle), findsOneWidget);
        expect(
          tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title,
          l10n.messagesTitle,
        );
        expect(find.text(l10n.modeUnavailableSnapshotBody), findsOneWidget);
        expect(find.byKey(_plus), findsNothing);
        expect(_row('c1'), findsNothing);
        expect(find.byKey(const Key('thread_field')), findsNothing);
        // Asking again is the page's action, the map the second way on.
        KubusStateAction action(String label) =>
            tester.widget(find.widgetWithText(KubusStateAction, label));
        expect(action(l10n.commonRetry).primary, isTrue);
        expect(action(l10n.commonOpenMap).primary, isFalse);
        await tester.tap(find.text(l10n.commonOpenMap));
        await tester.pump();
        expect(places, <KubusPlace>[KubusPlace.map]);
        // kubus answers again: the messages come back by themselves.
        fallback.bindHttpClient(MockClient((request) async {
          expect(request.url.path, endsWith('/health/writable'));
          return http.Response(
              '{"writable":true,"databaseRole":"primary"}', 200);
        }));
        await tester.tap(find.text(l10n.commonRetry));
        await tester.pumpAndSettle();
        expect(find.text(l10n.modeUnavailableSnapshotBody), findsNothing);
        expect(_row('c1'), findsOneWidget);
        await _close(tester);
      } finally {
        if (DesktopShellRegistry.instance.context case final context?) {
          DesktopShellRegistry.instance.unregister(context);
        }
        mode.dispose();
        await fallback.resetForTesting();
      }
    });
  }
}
