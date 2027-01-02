import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/messaging/messaging_composer.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RejectingConversationChat extends ChatProvider {
  int sendCalls = 0;
  int renameCalls = 0;

  @override
  Future<void> sendMessage(
    String conversationId,
    String message, {
    Map<String, dynamic>? data,
    String? replyToId,
  }) async {
    sendCalls++;
    throw StateError('delivery could not be confirmed');
  }

  @override
  Future<void> renameConversation(
      String conversationId, String newTitle) async {
    renameCalls++;
    throw StateError('rename was rejected');
  }

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async =>
      <ChatMessage>[];

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[];

  @override
  Future<void> openConversation(String conversationId) async {}

  @override
  Future<void> closeConversation([String? conversationId]) async {}
}

/// Back is drawn from the family glyph set (R43, R52).
final _back = find.byWidgetPredicate(
  (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.back,
);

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

  Widget app(Widget home, {ChatProvider? chatProvider}) => MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<ChatProvider>.value(
              value: chatProvider ?? chat),
          ChangeNotifierProvider<CacheProvider>.value(value: cache),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );

  // The screen schedules debounced read-marking timers; unmount it and drain
  // them inside the test body so no timer outlives the fake clock.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  final conversation = Conversation(id: 'conversation-a', title: 'Alpha');
  final group =
      Conversation(id: 'conversation-b', title: 'Alpha', isGroup: true);

  testWidgets(
      'embedded presentation has no leading Back and title hugs the left inset',
      (tester) async {
    await tester.pumpWidget(
      app(
        ConversationScreen(
          conversation: conversation,
          presentation: ConversationPresentation.embedded,
          onClose: () {},
        ),
      ),
    );
    await tester.pump();

    expect(_back, findsNothing);
    final titleLeft = tester.getTopLeft(find.text('Alpha')).dx;
    expect(titleLeft, lessThan(100));
    await unmount(tester);
  });

  testWidgets('fullscreen presentation keeps Back and invokes onClose',
      (tester) async {
    var closeCalls = 0;
    await tester.pumpWidget(
      app(
        ConversationScreen(
          conversation: conversation,
          onClose: () => closeCalls++,
        ),
      ),
    );
    await tester.pump();

    expect(_back, findsOneWidget);
    // The icon-only Back control carries a screen-reader label.
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(_back);
    await tester.pump();

    expect(closeCalls, 1);
    await unmount(tester);
  });

  testWidgets('unconfirmed message keeps its draft and is not resent',
      (tester) async {
    final failingChat = _RejectingConversationChat();
    addTearDown(failingChat.dispose);
    await tester.pumpWidget(
      app(
        ConversationScreen(conversation: conversation),
        chatProvider: failingChat,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final context = tester.element(find.byType(ConversationScreen));
    final l10n = AppLocalizations.of(context)!;
    final composerField = find.descendant(
      of: find.byType(MessagingComposer),
      matching: find.byType(TextField),
    );
    await tester.enterText(composerField, 'Keep this message');
    await tester.tap(find.byTooltip(l10n.commonSend));
    await tester.pump();
    await tester.pump();

    expect(failingChat.sendCalls, 1);
    expect(
      tester.widget<TextField>(composerField).controller!.text,
      'Keep this message',
    );
    expect(find.text(l10n.shareMessageFailedToast), findsOneWidget);

    failingChat.notifyListeners();
    await tester.pump();
    expect(failingChat.sendCalls, 1);
    await unmount(tester);
  });

  testWidgets(
      'rejected rename leaves the conversation title and reports failure',
      (tester) async {
    final failingChat = _RejectingConversationChat();
    addTearDown(failingChat.dispose);
    await tester.pumpWidget(
      app(
        ConversationScreen(conversation: group),
        chatProvider: failingChat,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final context = tester.element(find.byType(ConversationScreen));
    final l10n = AppLocalizations.of(context)!;
    await tester.tap(find.byTooltip(l10n.commonMore));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.messagesMenuRenameConversation));
    await tester.pumpAndSettle();

    final renameField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText ==
              l10n.messagesRenameConversationFieldLabel,
    );
    await tester.enterText(renameField, 'Rejected title');
    await tester.tap(find.text(l10n.commonRename));
    await tester.pumpAndSettle();

    expect(failingChat.renameCalls, 1);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Rejected title'), findsNothing);
    expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('only a group offers its own name and picture', (tester) async {
    for (final shared in [false, true]) {
      await tester.pumpWidget(app(
        ConversationScreen(
          key: ValueKey(shared),
          conversation: shared ? group : conversation,
        ),
        chatProvider: _RejectingConversationChat(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final l10n =
          AppLocalizations.of(tester.element(find.byType(ConversationScreen)))!;
      await tester.tap(find.byTooltip(l10n.commonMore));
      await tester.pumpAndSettle();
      expect(find.text(l10n.profileMoreOptionsTitle), findsOneWidget);
      expect(
        find.byType(KubusOptionRow),
        shared ? findsNWidgets(5) : findsNWidgets(3),
      );
      final offered = shared ? findsOneWidget : findsNothing;
      expect(find.text(l10n.messagesMenuRenameConversation), offered);
      expect(find.text(l10n.messagesMenuChangeGroupAvatar), offered);
      expect(find.text(l10n.messagesMenuAddMember), findsOneWidget);
      await tester.tap(find.text(l10n.commonMembers));
      await tester.pumpAndSettle();
      await unmount(tester);
    }
  });

  testWidgets('a conversation option sheet cannot act after its account leaves',
      (tester) async {
    AccountIdentity.setAccountKey('conversation-menu-account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final menuChat = _RejectingConversationChat();
    await tester.pumpWidget(
      app(
        ConversationScreen(conversation: group),
        chatProvider: menuChat,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final context = tester.element(find.byType(ConversationScreen));
    final l10n = AppLocalizations.of(context)!;
    await tester.tap(find.byTooltip(l10n.commonMore));
    await tester.pumpAndSettle();
    expect(find.text(l10n.messagesMenuRenameConversation), findsOneWidget);

    AccountIdentity.setAccountKey('conversation-menu-account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.messagesMenuRenameConversation));
    await tester.pumpAndSettle();
    expect(find.byType(KubusAlertDialog), findsNothing);
    expect(menuChat.renameCalls, 0);
    await unmount(tester);
  });
}
