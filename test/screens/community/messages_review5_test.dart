import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_focus_ring.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/messaging/inbox_widgets.dart';
import 'package:art_kubus/widgets/messaging/thread_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/messages_inbox_fixture.dart';
import '../../support/messages_thread_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

final _mine = qa.qaOwner().walletAddress;

Finder _key(String key) => find.byKey(Key(key));

Future<void> _pump(WidgetTester tester, ChatProvider chat, Widget child,
    {Size size = const Size(390, 844),
    double textScale = 1,
    Locale locale = const Locale('en')}) async {
  addTearDown(chat.dispose);
  final previous = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: child,
    size: size,
    locale: locale,
    textScale: textScale,
    signedInProfile: qa.qaOwner(),
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<ChatProvider>.value(value: chat),
    ],
    settle: const Duration(milliseconds: 400),
  );
  FlutterError.onError = previous;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

AppLocalizations _l10n(WidgetTester tester, Type type) =>
    AppLocalizations.of(tester.element(find.byType(type).first))!;

Widget _thread() => ConversationScreen(conversation: threadConversation());

/// The members list in the server's shape: no role, and the name under the
/// column name the database gives an unquoted alias.
class _Members extends ThreadChat {
  Map<String, dynamic> _row(String id, String name, String? username,
          {String? wallet}) =>
      <String, dynamic>{
        'wallet_address': wallet,
        'wallet': wallet,
        'walletAddress': wallet,
        'user_id': id,
        'userId': id,
        'displayname': name,
        'username': username,
        'avatar_url': null,
        'avatar': null,
      };

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[
        _row('u-8', 'Vera Example', 'vera'),
        _row('u-9', 'Luka Sample', 'luka'),
        _row('u-10', 'Maja Sample', null),
      ];
}

/// The real reads of a thread, with its socket side cut off.
class _Reading extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[];

  @override
  Future<void> openConversation(String conversationId) async {}

  @override
  Future<void> closeConversation([String? conversationId]) async {}
}

class _Nameless extends InboxChat {
  _Nameless()
      : super(rows: <Conversation>[
          Conversation(id: 'n', memberWallets: <String>[threadOther]),
        ]);

  @override
  Map<String, dynamic> getPreloadedProfileMapsForConversation(
          String conversationId) =>
      <String, dynamic>{
        'members': <String>[threadOther],
        'avatars': <String, String?>{},
        'names': <String, String?>{},
      };

  @override
  User? getCachedUser(String wallet) => wallet == threadOther
      ? User(
          id: threadOther,
          name: 'Unknown artist',
          username: '',
          bio: '',
          followersCount: 0,
          followingCount: 0,
          postsCount: 0,
          isFollowing: false,
          isVerified: false,
          joinedDate: 'x',
        )
      : null;
}

/// The page under the text button theme that dev sets (R64).
Widget _underDevTheme(Widget child) => Builder(builder: (context) {
      final base = Theme.of(context);
      return Theme(
        data: base.copyWith(
          textButtonTheme: TextButtonThemeData(
            style: ButtonStyle(
              textStyle: WidgetStateProperty.resolveWith<TextStyle?>(
                (states) => base.textTheme.labelLarge?.copyWith(
                  decoration: states.contains(WidgetState.disabled)
                      ? TextDecoration.none
                      : TextDecoration.underline,
                ),
              ),
            ),
          ),
        ),
        child: child,
      );
    });

TextDecoration? _decoration(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
        find.descendant(of: text, matching: find.byType(RichText)))
    .text
    .style
    ?.decoration;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final byWallet in <bool>[false, true]) {
    testWidgets(
        'the owner is named beside the handle'
        '${byWallet ? ' by address where no id is known' : ''}',
        (tester) async {
      final chat = byWallet ? _WalletMembers(_mine) : _Members();
      await _pump(
          tester,
          chat,
          ConversationScreen(
              conversation: Conversation(
            id: 't',
            title: 'Atelier',
            isGroup: true,
            memberCount: 3,
            createdByUserId: byWallet ? null : 'u-8',
            createdBy: byWallet ? _mine : null,
          )));
      final l10n = _l10n(tester, ConversationScreen);
      await tester.tap(find.byTooltip(l10n.commonMore));
      await _settle(tester);
      await tester.tap(find.text(l10n.commonMembers));
      await _settle(tester);
      expect(find.text('Vera Example'), findsOneWidget);
      expect(find.text('@vera · ${l10n.commonOwner}'), findsOneWidget);
      expect(find.text('@luka'), findsOneWidget);
      // Nothing under the name of an ordinary member without a handle.
      final words = find
          .ancestor(of: find.text('Maja Sample'), matching: find.byType(Column))
          .first;
      expect(find.descendant(of: words, matching: find.byType(Text)),
          findsOneWidget);
      await _close(tester);
    });
  }

  group('a thread that was never read', () {
    var status = 200;
    Completer<void>? gate;

    setUp(() {
      installEmptySecureStorage();
      BackendApiService().setAuthTokenForTesting('test-token');
      status = 200;
      gate = null;
      BackendApiService().setHttpClient(MockClient((request) async {
        await gate?.future;
        if (status == 0) throw http.ClientException('Connection refused');
        return http.Response(
            jsonEncode(<String, Object?>{
              'success': status == 200,
              'data': <Object?>[],
            }),
            status,
            headers: const <String, String>{
              'content-type': 'application/json'
            });
      }));
    });

    tearDown(() {
      BackendApiService().setHttpClient(createPlatformHttpClient());
      BackendApiService().setAuthTokenForTesting(null);
    });

    testWidgets('shows that it is loading', (tester) async {
      final answer = gate = Completer<void>();
      await _pump(tester, _Reading(), _thread());
      final l10n = _l10n(tester, ConversationScreen);
      expect(find.byType(InboxLoading), findsOneWidget);
      final loading = tester.widget<InlineLoading>(find.descendant(
        of: find.byType(InboxLoading),
        matching: find.byType(InlineLoading),
      ));
      expect(
          loading.color,
          KubusFamilyColors.of(tester.element(find.byType(InboxLoading)))
              .active);
      expect(find.text(l10n.messagesWriteFirst), findsNothing);
      answer.complete();
      await _settle(tester);
      expect(find.byType(InboxLoading), findsNothing);
      expect(find.text(l10n.messagesWriteFirst), findsOneWidget);
      await _close(tester);
    });

    for (final failure in <int>[500, 0]) {
      testWidgets(
          'says it ${failure == 0 ? 'is offline' : 'failed'} and reads again',
          (tester) async {
        status = failure;
        await _pump(tester, _Reading(), _thread());
        await _settle(tester);
        final l10n = _l10n(tester, ConversationScreen);
        expect(
            find.text(failure == 0
                ? l10n.stateNetworkTitle
                : l10n.messagesLoadFailed),
            findsOneWidget);
        expect(find.text(l10n.messagesWriteFirst), findsNothing);
        status = 200;
        await tester.tap(find.text(l10n.commonRetry));
        await _settle(tester);
        expect(find.text(l10n.commonRetry), findsNothing);
        expect(find.text(l10n.messagesWriteFirst), findsOneWidget);
        await _close(tester);
      });
    }
  });

  testWidgets('a direct name is whole at 320 with double text', (tester) async {
    await _pump(
        tester,
        ThreadChat(),
        ConversationScreen(
            conversation: threadConversation(),
            preloadedMembers: const <String>[threadOther]),
        size: const Size(320, 844),
        textScale: 2);
    await _settle(tester);
    final name = find.text('Gallery Sample');
    final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: name, matching: find.byType(RichText)));
    expect(paragraph.didExceedMaxLines, isFalse);
    // No word is broken: the widest one fits.
    expect(paragraph.size.width,
        greaterThanOrEqualTo(paragraph.getMinIntrinsicWidth(double.infinity)));
    // The way to the profile stays without the picture.
    expect(_key('thread_head_profile'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('a nameless person is not called an artist in the inbox',
      (tester) async {
    await _pump(tester, _Nameless(), const MessagesScreen(),
        locale: const Locale('sl'));
    await _settle(tester);
    final l10n = _l10n(tester, MessagesScreen);
    expect(find.text('Unknown artist'), findsNothing);
    expect(find.text(l10n.collabUnknownSender), findsOneWidget);
    await _close(tester);
  });

  testWidgets('the inbox text action is underlined under the dev theme',
      (tester) async {
    await _pump(tester, InboxChat(failure: ChatInboxFailure.failed),
        _underDevTheme(const MessagesScreen()));
    await _settle(tester);
    final l10n = _l10n(tester, MessagesScreen);
    expect(_decoration(tester, find.text(l10n.commonRetry)),
        TextDecoration.underline);
    await _close(tester);
  });

  testWidgets('the filled create button is not underlined, the box is 24',
      (tester) async {
    await _pump(tester, InboxChat(rows: inboxRows()),
        _underDevTheme(const MessagesScreen()),
        size: const Size(900, 900));
    await _settle(tester);
    await tester.tap(_key('inbox_new'));
    await _settle(tester);
    expect(tester.getSize(_key('new_group_box')), const Size(24, 24));
    await tester.enterText(_key('new_members'), 'ana');
    await _settle(tester);
    final l10n = _l10n(tester, MessagesScreen);
    final label = find.descendant(
        of: _key('new_submit'),
        matching: find.text(l10n.messagesStartConversation));
    // The app underlines what a text button says; this one is filled.
    expect(find.ancestor(of: label, matching: find.byType(FilledButton)),
        findsOneWidget);
    expect(_decoration(tester, label), isNot(TextDecoration.underline));
    await _close(tester);
  });

  for (final key in <LogicalKeyboardKey>[
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.contextMenu,
  ]) {
    testWidgets('a message takes focus and ${key.keyLabel} opens its options',
        (tester) async {
      final chat = ThreadChat(thread: <ChatMessage>[
        ChatMessage(
          id: 'temp-1',
          conversationId: 't',
          senderWallet: _mine,
          message: 'On my way',
          data: <String, dynamic>{'sendStatus': 'failed'},
          createdAt: DateTime.now(),
        ),
      ]);
      await _pump(tester, chat, _thread());
      await _settle(tester);
      bool onMessage() {
        final context = FocusManager.instance.primaryFocus?.context;
        if (context == null) return false;
        // Not a scope around the whole page: a node inside the list.
        if (find
            .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byElementPredicate((e) => e == context))
            .evaluate()
            .isEmpty) {
          return false;
        }
        return find
            .descendant(
                of: find.byElementPredicate((e) => e == context),
                matching: _key('thread_bubble_temp-1'))
            .evaluate()
            .isNotEmpty;
      }

      for (var i = 0; i < 30 && !onMessage(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(onMessage(), isTrue, reason: 'Tab reaches the message');
      expect(
          find.ancestor(
              of: _key('thread_bubble_temp-1'),
              matching: find.byType(KubusFocusRing)),
          findsOneWidget);
      await tester.sendKeyEvent(key);
      await _settle(tester);
      expect(find.byType(ThreadMessageOptions), findsOneWidget);
      final l10n = _l10n(tester, ConversationScreen);
      await tester.tap(find.descendant(
          of: find.byType(ThreadMessageOptions),
          matching: find.text(l10n.commonDelete)));
      await _settle(tester);
      expect(chat.thread, isEmpty);
      await _close(tester);
    });
  }

  test('Slovene counts its search results', () {
    final sl = lookupAppLocalizations(const Locale('sl'));
    String said(int count) =>
        sl.desktopCommunityMessagesSearchResultsLabel(count, 'a');
    expect(said(1), contains('1 rezultat za'));
    expect(said(2), contains('2 rezultata '));
    expect(said(3), contains('3 rezultate '));
    expect(said(4), contains('4 rezultate '));
    expect(said(5), contains('5 rezultatov '));
    expect(said(101), contains('101 rezultat za'));
  });
}

class _WalletMembers extends _Members {
  _WalletMembers(this.wallet);

  final String wallet;

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[
        _row('u-8', 'Vera Example', 'vera', wallet: wallet),
        _row('u-9', 'Luka Sample', 'luka', wallet: threadOther),
        _row('u-10', 'Maja Sample', null),
      ];
}
