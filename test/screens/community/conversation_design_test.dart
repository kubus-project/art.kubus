import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/messaging/thread_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../../support/messages_thread_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

final _mine = qa.qaOwner().walletAddress;

Finder _key(String key) => find.byKey(Key(key));

Future<List<String>> _pump(
  WidgetTester tester,
  ThreadChat chat, {
  Size size = const Size(390, 844),
  bool embedded = false,
  bool group = false,
  double textScale = 1,
  bool reduceMotion = false,
  Locale locale = const Locale('en'),
}) async {
  addTearDown(chat.dispose);
  final previous = FlutterError.onError;
  Widget child = ConversationScreen(
    conversation: threadConversation(group: group),
    presentation: embedded
        ? ConversationPresentation.embedded
        : ConversationPresentation.fullscreen,
  );
  if (reduceMotion) {
    final inner = child;
    child = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: inner,
      ),
    );
  }
  final errors = await pumpProductSurface(
    tester,
    child: child,
    size: size,
    textScale: textScale,
    locale: locale,
    signedInProfile: qa.qaOwner(),
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<ChatProvider>.value(value: chat),
    ],
    settle: const Duration(milliseconds: 400),
  );
  FlutterError.onError = previous;
  return errors;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(ConversationScreen)))!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('the phone head, exchange and dock stand as the board draws them',
      (tester) async {
    final chat = ThreadChat(thread: threadExchange(_mine));
    final errors = await _pump(tester, chat);
    final l10n = _l10n(tester);
    final context = tester.element(find.byType(ConversationScreen));
    final colors = KubusFamilyColors.of(context);

    // Head: Back, the shared 48 px portrait, the name; no monogram tile.
    final avatar = tester.getRect(_key('thread_avatar'));
    expect(avatar.size, const Size(48, 48));
    expect(avatar.left, 69);
    expect(avatar.top, 8);
    expect(find.byType(KubusIdentityAvatar), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Gallery Sample'), findsOneWidget);

    expect(find.text(l10n.messagesDayYesterday), findsOneWidget);
    expect(find.text(l10n.homeBoardToday), findsOneWidget);

    // Own messages are ink on the right, the other's the neutral panel.
    final mine = tester.getRect(_key('thread_bubble_m3'));
    final other = tester.getRect(_key('thread_bubble_m4'));
    // V3 point 9: a bubble hugs its words, up to 268.
    expect(mine.width, lessThan(268));
    expect(other.width, lessThan(268));
    expect(mine.right, 369);
    expect(other.left, 21);
    Color fill(String id) => (tester
            .widget<Container>(find.descendant(
                of: _key('thread_bubble_$id'),
                matching: find.byType(Container)))
            .decoration as BoxDecoration)
        .color!;
    expect(fill('m3'), colors.ink);
    expect(fill('m4'), colors.panel);

    // The time stands under its bubble, ending on its right edge.
    final time = tester.getRect(find.descendant(
        of: _key('thread_meta_m4'), matching: find.byType(Text)));
    expect(time.top, moreOrLessEquals(other.bottom + 5, epsilon: 1));
    expect(time.right, moreOrLessEquals(other.right, epsilon: 1));

    // Dock: one row of 48 px targets, 13 px apart.
    final attach = tester.getRect(_key('thread_attach'));
    final field = tester.getRect(_key('thread_field'));
    final send = tester.getRect(_key('thread_send'));
    expect(attach.size, const Size(48, 48));
    expect(send.size, const Size(48, 48));
    expect(field.height, 48);
    expect(field.left, 69);
    expect(send.left - field.right, 13);
    expect(send.right, 369);
    expect(send.bottom, 844 - 13);
    final decoration =
        tester.widget<TextField>(_key('thread_field')).decoration!;
    expect((decoration.enabledBorder! as OutlineInputBorder).borderSide.color,
        colors.ink);
    expect(errors, isEmpty);
    await _close(tester);
  });

  testWidgets('beside the list the head stands 40 px down, bubbles are 440',
      (tester) async {
    final chat = ThreadChat(thread: threadExchange(_mine));
    await _pump(tester, chat, size: const Size(1440, 900), embedded: true);
    expect(tester.getRect(_key('thread_avatar')).top, 40);
    expect(tester.getRect(_key('thread_avatar')).left, 0);
    expect(tester.getRect(_key('thread_bubble_m4')).left, 0);
    // V3 point 9: 'Friday at 19:30 works.' takes its own width, not 440.
    expect(tester.getRect(_key('thread_bubble_m4')).width, lessThan(300));
    expect(tester.getRect(_key('thread_send')).bottom, 900 - 40);
    expect(find.byTooltip('Back'), findsNothing);
    await _close(tester);
  });

  testWidgets('a long message stops at the column width, a short one hugs',
      (tester) async {
    final chat = ThreadChat(thread: <ChatMessage>[
      threadMessage('m1', 'Ok.', wallet: threadOther, minute: 1),
      threadMessage(
          'm2',
          'I bring the two large sheets, the paste, the short ladder and '
              'something to drink for everyone at the wall.',
          wallet: threadOther,
          minute: 20),
    ]);
    await _pump(tester, chat);
    expect(tester.getRect(_key('thread_bubble_m2')).width, 268);
    expect(tester.getRect(_key('thread_bubble_m1')).width, lessThan(90));
    await _close(tester);
  });

  testWidgets('a group names the sender over their message; a direct does not',
      (tester) async {
    final chat = ThreadChat(thread: threadExchange(_mine));
    await _pump(tester, chat, group: true);
    expect(_key('thread_sender_m4'), findsOneWidget);
    expect(_key('thread_sender_m3'), findsNothing);
    expect(find.text(_l10n(tester).commonMembersCount(4)), findsOneWidget);
    await _close(tester);
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('message times are spoken once with shown receipts $locale',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final chat = ThreadChat(thread: <ChatMessage>[
        threadMessage(
          'plain',
          'Room booked.',
          wallet: _mine,
          minute: 7,
          readers: const <Map<String, dynamic>>[
            <String, dynamic>{'wallet_address': threadOther},
          ],
        ),
        threadMessage('other-plain', 'All right.',
            wallet: threadOther, minute: 8),
        threadMessage(
          'reply',
          'Yes, Friday.',
          wallet: _mine,
          minute: 9,
          replyTo: const MessageReply(
            messageId: 'original',
            senderWallet: threadOther,
            senderDisplayName: 'Gallery Sample',
            message: 'Can we meet on Friday?',
          ),
        ),
        threadMessage('other-reply', 'That works.',
            wallet: threadOther, minute: 10),
        threadMessage(
          'attachment',
          '',
          wallet: _mine,
          minute: 11,
          data: const <String, dynamic>{
            'attachment': <String, dynamic>{
              'url': 'https://example.test/plan.pdf',
              'filename': 'plan.pdf',
              'mimeType': 'application/pdf',
            },
          },
        ),
        threadMessage('other-attachment', 'I will look.',
            wallet: threadOther, minute: 12),
        threadMessage(
          'temp-sending',
          'Still sending.',
          wallet: _mine,
          minute: 13,
          data: const <String, dynamic>{'sendStatus': 'sending'},
        ),
        threadMessage('other-sending', 'Received.',
            wallet: threadOther, minute: 14),
        threadMessage(
          'temp-failed',
          'Needs a retry.',
          wallet: _mine,
          minute: 15,
          data: const <String, dynamic>{'sendStatus': 'failed'},
        ),
      ]);
      // Tall enough that every message of the list stands at once.
      await _pump(tester, chat, locale: locale, size: const Size(390, 1800));
      final l10n = _l10n(tester);

      final plainLabel = tester.getSemantics(_key('thread_bubble_plain')).label;
      String shownTime(String id) => tester
          .widget<Text>(find.descendant(
              of: _key('thread_meta_$id'), matching: find.byType(Text)))
          .data!;
      final plainTime = shownTime('plain');
      expect(plainLabel, contains('Room booked.'));
      expect(plainLabel.split(plainTime), hasLength(2));
      final plainMeta = tester.getSemantics(_key('thread_meta_plain')).label;
      expect(plainMeta, isNot(contains(plainTime)),
          reason: 'the visible time is hidden from semantics after the bubble');
      expect(find.bySemanticsLabel(l10n.messagesReceiptRead), findsOneWidget);

      final replyMeta = tester.getSemantics(_key('thread_meta_reply')).label;
      final attachmentMeta =
          tester.getSemantics(_key('thread_meta_attachment')).label;
      expect(replyMeta, contains(shownTime('reply')));
      expect(attachmentMeta, contains(shownTime('attachment')));
      // The tick is a spoken element of its own.
      Finder tick(String id, String label) => find.descendant(
          of: _key('thread_meta_$id'), matching: find.bySemanticsLabel(label));
      expect(tick('reply', l10n.messagesReceiptSent), findsOneWidget);
      expect(tick('attachment', l10n.messagesReceiptSent), findsOneWidget);
      expect(tick('temp-sending', l10n.messageStateSending), findsOneWidget,
          reason: 'N21 the reserved 14 px slot speaks while sending');
      expect(
        tester.getSize(tick('temp-sending', l10n.messageStateSending)).width,
        14,
        reason: 'N21 keeps the 14 px slot',
      );
      expect(tick('temp-sending', l10n.messagesReceiptSent), findsNothing,
          reason: 'N21 pending is not Sent');
      expect(tick('temp-sending', l10n.messagesReceiptRead), findsNothing);
      expect(find.text(l10n.messageStateSending), findsNothing,
          reason: 'N21 sending adds no visible text');
      expect(_key('thread_meta_temp-failed'), findsNothing,
          reason: 'a failed message has no sent mark');
      expect(find.text(l10n.messagesNotSentRetry), findsOneWidget);
      semantics.dispose();
      await _close(tester);
    });
  }

  testWidgets('reply, reactions and a failed send keep their actions',
      (tester) async {
    final chat = ThreadChat(
      thread: <ChatMessage>[
        threadMessage('m1', 'Room booked.',
            wallet: threadOther,
            reactions: const [
              MessageReaction(emoji: '👍', count: 2, reactors: <String>[])
            ]),
      ],
      failSend: true,
    );
    await _pump(tester, chat);
    final l10n = _l10n(tester);

    final chip = find.byType(ThreadReaction);
    expect(tester.getSize(chip).height, greaterThanOrEqualTo(44));
    expect(tester.getSize(chip).width, greaterThanOrEqualTo(44));
    await tester.tap(chip);
    expect(chat.reactions, <String>['m1 👍']);

    await tester.longPress(find.descendant(
        of: _key('thread_bubble_m1'),
        matching: find.textContaining(RegExp(r'\S'))));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonCopy), findsOneWidget);
    for (final emoji in ThreadMessageOptions.emojis) {
      expect(
          find.descendant(
              of: find.byType(ThreadMessageOptions),
              matching: find.text(emoji)),
          findsOneWidget);
    }
    await tester.tap(find.text(l10n.commonReply));
    await tester.pumpAndSettle();
    expect(_key('thread_reply_preview'), findsOneWidget);

    await tester.enterText(_key('thread_field'), 'On my way');
    await tester.tap(find.byTooltip(l10n.commonSend));
    await tester.pump();
    await tester.pump();
    expect(chat.repliedTo, 'm1');
    await _close(tester);
  });

  testWidgets('a message that arrives rises 8 px and settles in 180 ms',
      (tester) async {
    final chat = ThreadChat(thread: threadExchange(_mine));
    await _pump(tester, chat);
    chat.arrive(
        threadMessage('m5', 'Of course.', wallet: threadOther, minute: 30));
    await tester.pump();
    final start = tester.getTopLeft(_key('thread_bubble_m5')).dy;
    await tester.pump(const Duration(milliseconds: 90));
    final half = tester.getTopLeft(_key('thread_bubble_m5')).dy;
    await tester.pump(const Duration(milliseconds: 100));
    final end = tester.getTopLeft(_key('thread_bubble_m5')).dy;
    expect(half, lessThan(start));
    expect(start - end, moreOrLessEquals(8, epsilon: 0.5));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(_key('thread_bubble_m5')).dy, end);
    await _close(tester);
  });

  testWidgets('with reduced motion nothing rises and nothing pops',
      (tester) async {
    final chat = ThreadChat(thread: threadExchange(_mine));
    await _pump(tester, chat, reduceMotion: true);
    chat.arrive(
        threadMessage('m5', 'Of course.', wallet: threadOther, minute: 30));
    await tester.pump();
    final start = tester.getTopLeft(_key('thread_bubble_m5')).dy;
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getTopLeft(_key('thread_bubble_m5')).dy, start);

    chat.replace(threadMessage('m5', 'Of course.',
        wallet: threadOther,
        minute: 30,
        reactions: const [
          MessageReaction(emoji: '👍', count: 1, reactors: <String>[])
        ]));
    await tester.pump();
    final chip = tester.getRect(find.byType(ThreadReaction));
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getRect(find.byType(ThreadReaction)), chip);
    await _close(tester);
  });

  testWidgets('the reactions of a short message stand in one row',
      (tester) async {
    for (final wallet in [threadOther, _mine]) {
      await _pump(
          tester,
          ThreadChat(thread: <ChatMessage>[
            threadMessage('m1', 'Ok.', wallet: wallet, reactions: const [
              MessageReaction(emoji: '👍', count: 2, reactors: <String>[]),
              MessageReaction(emoji: '🎨', count: 1, reactors: <String>[]),
              MessageReaction(emoji: '👀', count: 1, reactors: <String>[]),
            ]),
          ]));
      final chips = find.byType(ThreadReaction);
      expect(chips, findsNWidgets(3));
      final rects = [for (var i = 0; i < 3; i++) tester.getRect(chips.at(i))];
      expect({for (final rect in rects) rect.top}, hasLength(1));
      for (var i = 1; i < 3; i++) {
        expect(rects[i].left - rects[i - 1].right,
            moreOrLessEquals(KubusSpace.s8, epsilon: .5));
      }
      final bubble = tester.getRect(_key('thread_bubble_m1'));
      wallet == _mine
          ? expect(
              rects.last.right, moreOrLessEquals(bubble.right, epsilon: .5))
          : expect(
              rects.first.left, moreOrLessEquals(bubble.left, epsilon: .5));
      await _close(tester);
    }
  });

  testWidgets('a new reaction pops once', (tester) async {
    final chat = ThreadChat(thread: threadExchange(_mine));
    await _pump(tester, chat);
    chat.replace(threadMessage('m4', 'Friday at 19:30 works.',
        wallet: threadOther,
        minute: 10,
        reactions: const [
          MessageReaction(emoji: '👍', count: 1, reactors: <String>[])
        ]));
    await tester.pump();
    final chipBox = find.descendant(
        of: find.byType(ThreadReaction), matching: find.byType(InkWell));
    final small = tester.getRect(chipBox).width;
    await tester.pumpAndSettle();
    final settled = tester.getRect(chipBox).width;
    expect(small, lessThan(settled));
    await _close(tester);
  });

  testWidgets('text at 2.0 on a 320 px phone stays in its column',
      (tester) async {
    final chat = ThreadChat(thread: threadExchange(_mine));
    final errors = await _pump(tester, chat,
        size: const Size(320, 700), textScale: 2, group: true);
    expect(errors, isEmpty);
    expect(tester.takeException(), isNull);
    // The hint stays on one line, so the dock does not take the thread.
    expect(tester.getSize(_key('thread_field')).height, lessThan(80));
    await _close(tester);
  });

  testWidgets('a failed send stays in the thread and is sent once more, once',
      (tester) async {
    final chat = ThreadChat(thread: threadExchange(_mine), failSend: true);
    await _pump(tester, chat);
    final l10n = _l10n(tester);
    await tester.enterText(_key('thread_field'), 'On my way');
    await tester.tap(find.byTooltip(l10n.commonSend));
    await tester.pumpAndSettle();

    // The bubble holds the words; the field is free and no toast covers it.
    expect(find.text('On my way'), findsOneWidget);
    expect(tester.widget<TextField>(_key('thread_field')).controller!.text, '');
    expect(find.byType(SnackBar), findsNothing);
    final retry = find.text(l10n.messagesNotSentRetry);
    expect(retry, findsOneWidget);
    expect(
        tester
            .getSize(
                find.ancestor(of: retry, matching: find.byType(TextButton)))
            .height,
        greaterThanOrEqualTo(44));

    chat.sendGate = Completer<void>();
    await tester.tap(retry);
    await tester.pump();
    // While it is on its way there is nothing to press a second time.
    expect(find.text(l10n.messagesNotSentRetry), findsNothing);
    await tester.enterText(_key('thread_field'), 'On my way');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(chat.sendCalls, 2);
    chat.sendGate!.complete();
    await tester.pumpAndSettle();
    expect(chat.sendCalls, 2);
    expect(find.text(l10n.messagesNotSentRetry), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a sender without a profile is never a piece of an address',
      (tester) async {
    for (final group in <bool>[false, true]) {
      final chat = ThreadChat(thread: <ChatMessage>[
        threadMessage('m1', 'Room booked.', wallet: threadOther, named: false),
      ]);
      await _pump(tester, chat, group: group);
      final l10n = _l10n(tester);
      final name = group ? l10n.messagesMemberLabel : l10n.collabUnknownSender;
      if (group) expect(find.text(name), findsOneWidget);
      await tester.longPress(find.descendant(
          of: _key('thread_bubble_m1'),
          matching: find.textContaining(RegExp(r'\S'))));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonReply));
      await tester.pumpAndSettle();
      expect(find.text(l10n.messagesReplyingToLabel(name)), findsOneWidget);
      expect(find.textContaining('OtherW'), findsNothing);
      await _close(tester);
    }
  });

  testWidgets('the field hint is never cut at 320 with text 2.0',
      (tester) async {
    for (final language in <String>['en', 'sl']) {
      final semantics = tester.ensureSemantics();
      final chat = ThreadChat(thread: threadExchange(_mine));
      await _pump(tester, chat,
          size: const Size(320, 844), textScale: 2, locale: Locale(language));
      final l10n = _l10n(tester);
      final shown = find.descendant(
          of: _key('thread_field'),
          matching: find.text(l10n.messagesTypeMessageShort));
      expect(shown, findsWidgets);
      for (final element in shown.evaluate()) {
        final paragraph = element.findRenderObject()! as RenderParagraph;
        expect(paragraph.didExceedMaxLines, isFalse, reason: language);
      }
      expect(find.bySemanticsLabel(RegExp(l10n.messagesTypeMessageHint)),
          findsWidgets,
          reason: 'the whole label is still read out');
      semantics.dispose();
      await _close(tester);
    }
  });

  testWidgets('the profile placeholder is not a name', (tester) async {
    final chat = ThreadChat(thread: <ChatMessage>[
      threadMessage('m1', 'Room booked.',
          wallet: threadOther, senderName: 'Unknown artist'),
    ]);
    await _pump(tester, chat, group: true);
    expect(find.text(_l10n(tester).messagesMemberLabel), findsOneWidget);
    expect(find.text('Unknown artist'), findsNothing);
    await _close(tester);
  });

  testWidgets('an empty conversation asks for the first message',
      (tester) async {
    final chat = ThreadChat();
    await _pump(tester, chat);
    final line = find.text(_l10n(tester).messagesWriteFirst);
    expect(line, findsOneWidget);
    expect(tester.getBottomLeft(line).dy,
        lessThan(tester.getTopLeft(_key('thread_field')).dy));
    expect(tester.getBottomLeft(line).dy,
        greaterThan(tester.getTopLeft(_key('thread_field')).dy - 60));
    await _close(tester);
  });
}
