import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/messages_inbox_fixture.dart';

void _signIn(ProfileProvider profile, String accountId) {
  AccountSessionFixture.start(accountId: accountId);
  profile.setCurrentUser(UserProfile(
    id: accountId,
    userId: accountId,
    walletAddress: '',
    username: 'fixture',
    displayName: 'Fixture',
    bio: '',
    avatar: '',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ChatProvider chat;
  late CacheProvider cache;
  late ProfileProvider profile;
  late ThemeProvider theme;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('test-token');
    BackendApiService().setHttpClient(
      MockClient(
        (_) async => http.Response(
          jsonEncode(<String, Object?>{'success': true, 'data': <Object?>[]}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        ),
      ),
    );
    chat = ChatProvider();
    cache = CacheProvider();
    profile = ProfileProvider();
    theme = ThemeProvider();
  });

  tearDown(() {
    chat.dispose();
    cache.dispose();
    profile.dispose();
    theme.dispose();
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
  });

  Widget app(Widget home, {Locale? locale, bool reduceMotion = false}) =>
      MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ChangeNotifierProvider<CacheProvider>.value(value: cache),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reduceMotion),
            child: child!,
          ),
          home: home,
        ),
      );

  testWidgets('cold message tap opens the requested conversation',
      (tester) async {
    chat.conversations.addAll(<Conversation>[
      Conversation(id: 'conversation-a', title: 'A'),
      Conversation(id: 'conversation-b', title: 'B'),
    ]);
    await tester.pumpWidget(
      app(const MessagesScreen(
        key: ValueKey<String>('notification-messages-route'),
        initialConversationId: 'conversation-a',
      )),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    var conversationScreens = tester
        .widgetList<ConversationScreen>(find.byType(ConversationScreen))
        .toList();
    expect(conversationScreens, hasLength(1));
    expect(conversationScreens.single.conversation.id, 'conversation-a');
  });

  testWidgets('messages heading uses the family title and new-message action',
      (tester) async {
    _signIn(profile, 'messages-heading-account');
    // A list that was read and is empty; one never read is still loading.
    chat.dispose();
    chat = InboxChat(rows: <Conversation>[]);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(const MessagesScreen(), reduceMotion: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final context = tester.element(find.byType(MessagesScreen));
    final l10n = AppLocalizations.of(context)!;
    expect(
      find.byType(KubusSquareTitle),
      findsOneWidget,
    );
    // Nothing listed: the text action is the only way in (R52.3, on phones
    // too).
    expect(find.text(l10n.desktopCommunityNewMessageTitle), findsOneWidget);
    expect(find.byKey(const Key('inbox_new')), findsNothing);
  });

  testWidgets('desktop messages opens the selected thread in the inbox pane',
      (tester) async {
    AccountSessionFixture.start(accountId: 'messages-desktop-account');
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    chat.conversations.addAll(<Conversation>[
      Conversation(
        id: 'desktop-conversation',
        title: 'Studio group',
        lastMessageAt: DateTime.utc(2026, 12, 11),
      ),
      Conversation(
        id: 'desktop-exchange',
        title: 'Thread with exchange',
        lastMessageAt: DateTime.utc(2026, 12, 8),
      ),
    ]);
    await tester.pumpWidget(app(const MessagesScreen(), reduceMotion: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      MediaQuery.sizeOf(tester.element(find.byType(MessagesScreen))).width,
      1440,
    );
    final thread = tester.widget<ConversationScreen>(
      find.byKey(const ValueKey<String>(
        'desktop-thread-desktop-conversation',
      )),
    );
    expect(thread.conversation.id, 'desktop-conversation');
    expect(thread.presentation, ConversationPresentation.embedded);
    final threadPane = find.byKey(
      const ValueKey<String>('desktop-thread-desktop-conversation'),
    );
    final draftField = find.descendant(
      of: threadPane,
      matching: find.byType(TextField),
    );
    await tester.enterText(draftField, 'unsent message draft');

    chat.handleIncomingMessageForTesting(<String, dynamic>{
      'id': 'desktop-exchange-sent',
      'conversation_id': 'desktop-exchange',
      'sender_wallet': 'desktop-review-account',
      'sender_user_id': 'desktop-review-account',
      'sender_display_name': 'You',
      'message': 'Synthetic sent exchange message',
      'created_at': '2026-12-10T10:10:00Z',
    });
    chat.handleIncomingMessageForTesting(<String, dynamic>{
      'id': 'desktop-exchange-received',
      'conversation_id': 'desktop-exchange',
      'sender_wallet': 'synthetic-contact-wallet',
      'sender_user_id': 'synthetic-contact-account',
      'sender_display_name': 'Synthetic contact',
      'message': 'Synthetic received exchange message',
      'created_at': '2026-12-10T10:24:00Z',
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final stillSelectedThread = tester.widget<ConversationScreen>(
      find.byKey(const ValueKey<String>('desktop-thread-desktop-conversation')),
    );
    expect(stillSelectedThread.conversation.id, 'desktop-conversation');
    expect(stillSelectedThread.presentation, ConversationPresentation.embedded);
    expect(
      find.descendant(
        of: threadPane,
        matching: find.text('unsent message draft'),
      ),
      findsOneWidget,
    );
    final exchangeThread = find.byKey(
      const ValueKey<String>('desktop-thread-desktop-exchange'),
    );
    expect(
      find.descendant(
        of: exchangeThread,
        matching: find.text('Synthetic received exchange message'),
      ),
      findsNothing,
    );
  });

  testWidgets('phone inbox controls stay below the status safe area',
      (tester) async {
    _signIn(profile, 'messages-safe-area-account');
    chat.dispose();
    chat = InboxChat(
        rows: <Conversation>[Conversation(id: 'conversation-a', title: 'A')]);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 18);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    await tester.pumpWidget(app(const MessagesScreen(), reduceMotion: true));
    await tester.pumpAndSettle();

    // The family's Back drawing replaced the Material arrow.
    final back = find.byKey(const Key('page_back'));
    final newMessage = find.byTooltip(
      AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!
          .desktopCommunityNewMessageTitle,
    );
    expect(tester.getTopLeft(back).dy, greaterThanOrEqualTo(32));
    expect(tester.getTopLeft(newMessage).dy, greaterThanOrEqualTo(32));
  });

  for (final language in ['en', 'sl']) {
    testWidgets(
        'phone messages keeps privacy copy and navigates Back in $language',
        (tester) async {
      _signIn(profile, 'messages-review-account');
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      chat.dispose();
      chat = InboxChat(
          rows: <Conversation>[Conversation(id: 'conversation-a', title: 'A')]);

      const originKey = ValueKey<String>('community-origin');
      await tester.pumpWidget(app(
        const Scaffold(key: originKey),
        locale: Locale(language),
        reduceMotion: true,
      ));
      Navigator.of(tester.element(find.byKey(originKey))).push<void>(
        MaterialPageRoute<void>(builder: (_) => const MessagesScreen()),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(MessagesScreen));
      final l10n = AppLocalizations.of(context)!;
      expect(Localizations.localeOf(context).languageCode, language);
      expect(MediaQuery.of(context).disableAnimations, isTrue);
      // R52: with conversations there is no explaining sentence and no second
      // way to a new message beside the plus.
      expect(find.text(l10n.messagesEmptyStartChatAction), findsNothing);
      expect(
          find.byTooltip(l10n.desktopCommunityNewMessageTitle), findsOneWidget);

      final back = find.byKey(const Key('page_back'));
      expect(back, findsOneWidget);
      expect(
        find.byTooltip(MaterialLocalizations.of(context).backButtonTooltip),
        findsOneWidget,
      );
      await tester.tap(back);
      await tester.pumpAndSettle();

      expect(find.byKey(originKey), findsOneWidget);
      expect(find.byType(MessagesScreen), findsNothing);
    });
  }
}
