import 'package:art_kubus/config/app_destination.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/messages_inbox_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;

const _search = Key('inbox_search');
Finder _row(String id) => find.byKey(Key('inbox_row_$id'));
Finder _thread(String id) => find.byKey(ValueKey<String>('desktop-thread-$id'));

Future<List<String>> _pump(
  WidgetTester tester,
  Widget child, {
  InboxChat? chat,
  Size size = const Size(1440, 900),
}) async {
  final provider = chat ?? InboxChat(rows: inboxRows());
  addTearDown(provider.dispose);
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child,
    size: size,
    signedInProfile: qa.qaOwner(),
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<ChatProvider>.value(value: provider),
    ],
    settle: const Duration(milliseconds: 500),
  );
  FlutterError.onError = previous;
  return errors;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

Widget _shell(Widget child, void Function(Widget) onPush) => DesktopShellScope(
      pushScreen: onPush,
      popScreen: () {},
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {Widget? content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: false,
      child: child,
    );

void main() {
  setUp(() {
    BackendApiService().setAuthTokenForTesting(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final width in <double>[900, 1440]) {
    testWidgets('$width: a messages destination is the Messages page itself',
        (tester) async {
      final pushed = <Widget>[];
      late BuildContext context;
      await _pump(
        tester,
        _shell(
          Builder(builder: (c) {
            context = c;
            return const SizedBox.shrink();
          }),
          pushed.add,
        ),
        size: Size(width, 900),
      );
      final destination =
          AppDestination.resolve(Uri.parse('/messages?conversationId=c2'));
      expect(await ActivityNavigation.openDestination(context, destination),
          isTrue);
      expect(pushed, hasLength(1));
      expect(pushed.single, isA<MessagesScreen>());
      expect((pushed.single as MessagesScreen).initialConversationId, 'c2');
      await _close(tester);
    });
  }

  testWidgets('wide: the asked conversation is selected, not opened on top',
      (tester) async {
    final errors =
        await _pump(tester, const MessagesScreen(initialConversationId: 'c3'));
    expect(errors, isEmpty);
    expect(_thread('c3'), findsOneWidget);
    expect(find.byType(ConversationScreen), findsOneWidget);
    await _close(tester);
  });

  testWidgets('desktop community opens the Messages page', (tester) async {
    final pushed = <Widget>[];
    await _pump(tester, _shell(const DesktopCommunityScreen(), pushed.add));
    final l10n = AppLocalizations.of(
        tester.element(find.byType(DesktopCommunityScreen)))!;
    await tester.tap(find.byTooltip(l10n.messagesTitle));
    await tester.pump();
    expect(pushed, hasLength(1));
    expect(pushed.single, isA<MessagesScreen>());
    await _close(tester);
  });

  testWidgets('wide: search filters the conversations and can be cleared',
      (tester) async {
    await _pump(tester, const MessagesScreen());
    final l10n =
        AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!;
    expect(find.byKey(_search), findsOneWidget);

    await tester.enterText(find.byKey(_search), 'luka');
    await tester.pump();
    expect(_row('c3'), findsOneWidget);
    expect(_row('c1'), findsNothing);
    expect(
        find.text(l10n.desktopCommunityMessagesSearchResultsLabel(1, 'luka')),
        findsOneWidget);

    // A word of a last message finds its conversation and shows it.
    await tester.enterText(find.byKey(_search), 'booked');
    await tester.pump();
    expect(_row('c4'), findsOneWidget);
    expect(_row('c3'), findsNothing);
    expect(
        find.descendant(
            of: _row('c4'), matching: find.textContaining('Room booked')),
        findsOneWidget);

    await tester.enterText(find.byKey(_search), 'zzzz');
    await tester.pump();
    expect(
        find.text(l10n.desktopCommunityMessagesNoMatchesTitle), findsOneWidget);

    await tester.tap(find.byTooltip(l10n.commonClear).first);
    await tester.pump();
    expect(_row('c1'), findsOneWidget);
    expect(_row('c3'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a phone inbox keeps the board without a search field',
      (tester) async {
    await _pump(tester, const MessagesScreen(), size: const Size(390, 844));
    expect(find.byKey(_search), findsNothing);
    await _close(tester);
  });
}
