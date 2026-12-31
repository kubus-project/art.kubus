import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart' as qa;

/// The two Messages dialogs that stay open after a failure say it themselves: a
/// notice of the page would be behind them.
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

  @override
  Future<Map<String, dynamic>> transferOwnership(
          String conversationId, String newOwnerWallet,
          {String? userId}) async =>
      throw Exception('refused');
}

Future<void> _frames(WidgetTester tester, [int count = 20]) async {
  for (var i = 0; i < count; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(MockClient((_) async => http.Response('{}', 404)));
  });

  tearDown(() => BackendApiService().setHttpClient(http.Client()));

  testWidgets('a refused new conversation is said in its dialog',
      (tester) async {
    final chat = _RefusingChat();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const MessagesScreen(),
      signedInProfile: qa.qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      settle: const Duration(milliseconds: 500),
    );
    FlutterError.onError = prior;
    await _frames(tester);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!;
    await tester.tap(find.byKey(const Key('inbox_new')));
    await _frames(tester, 5);
    await tester.enterText(find.byKey(const Key('new_members')), 'ana');
    await tester.pump();
    final submit = find.byKey(const Key('new_submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await _frames(tester, 5);
    expect(
      find.descendant(
          of: find.byType(Dialog),
          matching: find.text(l10n.messagingRecipientUnavailableToast)),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
    SocketService().disconnect();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
    chat.dispose();
  });

  testWidgets('a low window still shows why a group was refused',
      (tester) async {
    final chat = _RefusingChat();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const MessagesScreen(),
      size: const Size(1000, 480),
      signedInProfile: qa.qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      settle: const Duration(milliseconds: 500),
    );
    FlutterError.onError = prior;
    await _frames(tester);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!;
    await tester.tap(find.byKey(const Key('inbox_new')));
    await _frames(tester, 5);
    await tester.tap(find.byKey(const Key('new_group_box')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('new_members')), 'ana');
    await tester.pump();
    final submit = find.byKey(const Key('new_submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await _frames(tester, 5);
    // The fields fill the dialog, and the reason is brought into view.
    final reason = find.text(l10n.messagingRecipientUnavailableToast);
    expect(reason, findsOneWidget);
    expect(reason.hitTestable(), findsOneWidget);
    expect(tester.getRect(reason).bottom,
        lessThanOrEqualTo(tester.getRect(submit).top));
    expect(find.byType(SnackBar), findsNothing);
    SocketService().disconnect();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
    chat.dispose();
  });

  testWidgets('a refused ownership transfer is said in the members dialog',
      (tester) async {
    final chat = _RefusingChat();
    late BuildContext page;
    await tester.pumpWidget(ChangeNotifierProvider<ChatProvider>.value(
      value: chat,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (context) {
          page = context;
          return const Scaffold();
        }),
      ),
    ));
    showKubusDialog<String?>(
      context: page,
      builder: (_) => const MembersDialog(
        members: [
          {'wallet': 'w1', 'displayName': 'Ana', 'role': 'member'}
        ],
        conversationId: 'c1',
        isOwner: true,
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(page)!;
    await tester.tap(find.byTooltip(l10n.commonMore));
    await tester.pumpAndSettle();
    final transfer = find.text(l10n.messagesTransferOwnershipAction).last;
    await tester.tap(transfer);
    await tester.pumpAndSettle();
    await tester.tap(transfer);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
          of: find.byType(MembersDialog),
          matching: find.text(l10n.messagesTransferFailedToast)),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
    chat.dispose();
  });
}
