import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../../support/messages_inbox_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  for (final width in <double>[390, 1440]) {
    testWidgets('$width: a new message starts as one to one', (tester) async {
      final semantics = tester.ensureSemantics();
      final chat = InboxChat(rows: inboxRows());
      addTearDown(chat.dispose);
      final previous = FlutterError.onError;
      await pumpProductSurface(
        tester,
        child: const MessagesScreen(),
        size: Size(width, 900),
        signedInProfile: qa.qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: const Duration(milliseconds: 300),
      );
      FlutterError.onError = previous;
      final l10n =
          AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!;
      await tester.tap(find.byKey(const Key('inbox_new')));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(CreatorLabel, l10n.messagesToLabel),
          findsOneWidget);
      expect(find.text(l10n.messagesToHint), findsOneWidget);
      expect(find.textContaining(RegExp('[Ww]allet')), findsNothing);
      expect(find.text(l10n.messagesCreateConversationTitleOptionalLabel),
          findsNothing);
      expect(find.text(l10n.messagesCreateConversationGroupAvatarOptionalLabel),
          findsNothing);
      // The desktop dialog is titled as the phone page is.
      if (width >= 600) {
        expect(find.text(l10n.messagesNewTitle), findsOneWidget);
      }
      if (width < 600) {
        final titles = tester
            .widgetList<KubusSquareTitle>(find.byType(KubusSquareTitle))
            .map((t) => t.title);
        expect(titles,
            contains(anyOf(l10n.messagesNewTitle, l10n.messagesNewTitleShort)));
      }

      // The phone page ends in a wide button, the window in its own row.
      Finder button(String label) => find.ancestor(
          of: find.text(label),
          matching: find.byType(width < 600 ? TextButton : FilledButton));
      expect(
          tester
              .widget<ButtonStyleButton>(button(l10n.messagesStartConversation))
              .onPressed,
          isNull);
      expect(find.bySemanticsLabel(RegExp(l10n.messagesStartConversation)),
          findsWidgets);
      expect(tester.getSemantics(find.byKey(const Key('new_submit'))).hint,
          l10n.messagesNeedsMember);

      await tester.enterText(find.byKey(const Key('new_members')), 'ana');
      await tester.pump();
      expect(
          tester
              .widget<ButtonStyleButton>(button(l10n.messagesStartConversation))
              .onPressed,
          isNotNull);

      await tester.ensureVisible(find.byKey(const Key('new_group_box')));
      await tester.tap(find.byKey(const Key('new_group_box')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.messagesCreateConversationTitleOptionalLabel),
          findsOneWidget);
      expect(find.text(l10n.messagesCreateConversationGroupAvatarOptionalLabel),
          findsOneWidget);
      expect(find.text(l10n.messagesCreateGroup), findsOneWidget);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('the new group toggle uses the shared check square',
      (tester) async {
    final chat = InboxChat(rows: inboxRows());
    addTearDown(chat.dispose);
    final previous = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const MessagesScreen(),
      size: const Size(390, 900),
      signedInProfile: qa.qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      settle: const Duration(milliseconds: 300),
    );
    FlutterError.onError = previous;
    await tester.tap(find.byKey(const Key('inbox_new')));
    await tester.pumpAndSettle();

    final square = find.byType(KubusCheckSquare);
    expect(square, findsOneWidget);
    expect(tester.widget<KubusCheckSquare>(square).value, isFalse);
    await tester.tap(find.byKey(const Key('new_group_box')));
    await tester.pump();
    expect(tester.widget<KubusCheckSquare>(square).value, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}
