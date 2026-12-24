import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/messages_thread_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

double _contrast(Color ink, Color ground) {
  final values = [
    Color.alphaBlend(ink, ground).computeLuminance(),
    ground.computeLuminance(),
  ]..sort();
  return (values.last + 0.05) / (values.first + 0.05);
}

/// Until a person chooses an accent their bubble is ink. A chosen accent tints
/// it; the words never take the accent and stay readable for every choice.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  for (final brightness in Brightness.values) {
    testWidgets(
        'my bubble reads for no choice and every accent in ${brightness.name}',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      final mine = qa.qaOwner().walletAddress;
      final fills = <Color>{};
      var untouched = 0;

      // Null first: the provider as it stands before anybody chooses.
      for (final choice in <Color?>[
        null,
        ...ThemeProvider.availableAccentColors
      ]) {
        if (choice != null) await theme.setAccentColor(choice);
        final chat = ThreadChat(thread: <ChatMessage>[
          threadMessage('m1', 'Room booked.', wallet: threadOther),
          threadMessage('m2', 'My own words.',
              wallet: mine,
              minute: 30,
              replyTo: MessageReply(
                  messageId: 'm1',
                  senderWallet: threadOther,
                  senderDisplayName: 'Gallery Sample',
                  message: 'Room booked.')),
        ]);
        final previous = FlutterError.onError;
        await pumpProductSurface(
          tester,
          child: Theme(
            data: brightness == Brightness.dark
                ? theme.darkTheme
                : theme.lightTheme,
            child: ConversationScreen(
                key: ValueKey(choice), conversation: threadConversation()),
          ),
          brightness: brightness,
          signedInProfile: qa.qaOwner(),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ],
          settle: const Duration(milliseconds: 400),
        );
        FlutterError.onError = previous;

        final own = find.byKey(const Key('thread_bubble_m2'));
        final context = tester.element(own);
        final roles = KubusColorRoles.of(context);
        final colors = KubusFamilyColors.of(context);
        Color fillOf(Finder bubble) => (tester
                .widget<Container>(find
                    .descendant(of: bubble, matching: find.byType(Container))
                    .first)
                .decoration! as BoxDecoration)
            .color!;
        final fill = fillOf(own);
        final chosen = roles.chosenAccentSurface != null;
        if (choice == null) expect(chosen, isFalse);
        if (chosen) {
          expect(fill, conversationMessageBubbleColor(roles, isMine: true),
              reason: '$choice');
          fills.add(fill);
        } else {
          untouched++;
          expect(fill, colors.ink, reason: '$choice');
        }

        final inks = <String, Color>{
          for (final text in tester.widgetList<Text>(
              find.descendant(of: own, matching: find.byType(Text))))
            if (text.data != null) text.data!: text.style!.color!,
          for (final text in tester.widgetList<Text>(
              find.descendant(of: own, matching: find.byType(Text))))
            text.data!: text.style!.color!,
        };
        expect(inks.keys,
            containsAll(['Gallery Sample', 'Room booked.', 'My own words.']));
        for (final entry in inks.entries) {
          expect(entry.value, chosen ? colors.ink : colors.ground);
          expect(_contrast(entry.value, fill), greaterThanOrEqualTo(4.5),
              reason: '"${entry.key}" on $choice');
        }

        final other = find.byKey(const Key('thread_bubble_m1'));
        expect(fillOf(other), colors.panel);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        chat.dispose();
      }
      expect(untouched, greaterThan(0));
      expect(fills.length, greaterThan(1), reason: 'the bubble follows');
    });
  }
}
