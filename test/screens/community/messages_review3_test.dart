import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/messages_inbox_fixture.dart';
import '../../support/messages_thread_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

Finder _key(String key) => find.byKey(Key(key));
Finder _thread(String id) => find.byKey(ValueKey<String>('desktop-thread-$id'));

TextEditingController _field(WidgetTester tester) =>
    tester.widget<TextField>(_key('thread_field')).controller!;

Future<void> _pump(WidgetTester tester, ChatProvider chat, Widget child,
    {Size size = const Size(390, 844)}) async {
  addTearDown(chat.dispose);
  final previous = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: child,
    size: size,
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

AppLocalizations _l10n(WidgetTester tester, Type type) =>
    AppLocalizations.of(tester.element(find.byType(type).first))!;

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

/// A button that pushes [page] over it.
Widget _opener(Widget Function() page) => Builder(
    builder: (context) => TextButton(
          onPressed: () => Navigator.of(context)
              .push<void>(MaterialPageRoute<void>(builder: (_) => page())),
          child: const Text('open'),
        ));

/// The send fails before any row holds the words.
class _NoRow extends ThreadChat {
  @override
  Future<void> sendMessage(
    String conversationId,
    String message, {
    Map<String, dynamic>? data,
    String? replyToId,
  }) async {
    await sendGate?.future;
    throw StateError('no row');
  }
}

class _Removed extends ThreadChat {
  bool removed = false;

  @override
  bool takeRemovalNotice(String conversationId) {
    final told = removed;
    removed = false;
    return told;
  }

  void take() {
    removed = true;
    notifyListeners();
  }
}

/// Holds a refused new conversation and a refused hand-over open.
class _Refusing extends InboxChat {
  _Refusing() : super(rows: inboxRows());

  Completer<void> gate = Completer<void>();

  @override
  Future<ConversationCreateOutcome> createConversationOutcome(
    String title,
    bool isGroup,
    List<String> members, {
    bool openConversationOnCreate = true,
  }) async {
    await gate.future;
    throw StateError('refused');
  }

  @override
  Future<Map<String, dynamic>> transferOwnership(
    String conversationId,
    String newOwnerWallet, {
    String? userId,
  }) async {
    await gate.future;
    throw ChatMemberFailure(null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('1440: one Back after a row tap leaves Messages', (tester) async {
    await _pump(tester, InboxChat(rows: inboxRows()),
        _opener(() => const MessagesScreen()),
        size: const Size(1440, 900));
    await tester.tap(find.text('open'));
    await _settle(tester);
    await tester.tap(_key('inbox_row_c3'));
    await _settle(tester);
    await Navigator.of(tester.element(find.byType(MessagesScreen))).maybePop();
    await _settle(tester);
    expect(find.byType(MessagesScreen), findsNothing);
    await _close(tester);
  });

  testWidgets(
      'a thread opened in one column stays when the page widens and '
      'narrows, and two columns hold no Back step', (tester) async {
    await _pump(tester, InboxChat(rows: inboxRows()), const MessagesScreen(),
        size: const Size(1024, 900));
    await tester.tap(_key('inbox_row_c3'));
    await _settle(tester);
    ModalRoute<Object?> route() =>
        ModalRoute.of(tester.element(find.byType(MessagesScreen)))!;
    expect(route().willHandlePopInternally, isTrue);
    tester.view.physicalSize = const Size(1440, 900);
    await _settle(tester);
    expect(route().willHandlePopInternally, isFalse);
    tester.view.physicalSize = const Size(1024, 900);
    await _settle(tester);
    expect(_thread('c3'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('the field empties at Send and the words do not come back',
      (tester) async {
    final chat = ThreadChat()..sendGate = Completer<void>();
    final shown = ValueNotifier<bool>(true);
    await _pump(
        tester,
        chat,
        ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (_, on, __) => on
                ? ConversationScreen(conversation: threadConversation())
                : const SizedBox()));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ConversationScreen)))!;
    await tester.enterText(_key('thread_field'), 'On my way');
    await tester.tap(find.byTooltip(l10n.commonSend));
    await tester.pump();
    expect(_field(tester).text, isEmpty);
    shown.value = false;
    await _settle(tester);
    shown.value = true;
    await _settle(tester);
    expect(_field(tester).text, isEmpty);
    expect(chat.draftFor('t'), isEmpty);
    chat.sendGate!.complete();
    await _settle(tester);
    expect(_field(tester).text, isEmpty);
    await _close(tester);
  });

  testWidgets('a message on its way has no sent mark until it is sent',
      (tester) async {
    ChatMessage own({Map<String, dynamic>? data}) => ChatMessage(
          id: 'temp-1',
          conversationId: 't',
          senderWallet: qa.qaOwner().walletAddress,
          message: 'On my way',
          data: data,
          createdAt: DateTime.now(),
        );
    final chat = ThreadChat()
      ..thread.add(own(data: const <String, dynamic>{'sendStatus': 'sending'}));
    await _pump(
        tester, chat, ConversationScreen(conversation: threadConversation()));
    expect(find.text('On my way'), findsOneWidget);
    expect(find.byIcon(Icons.done), findsNothing);
    chat.replace(own());
    await _settle(tester);
    expect(find.byIcon(Icons.done), findsOneWidget);
    await _close(tester);
  });

  for (final left in <bool>[false, true]) {
    testWidgets(
        'a failed send that no row holds gives the words back'
        '${left ? ' to the draft' : ''}', (tester) async {
      final chat = _NoRow()..sendGate = Completer<void>();
      await _pump(
          tester, chat, ConversationScreen(conversation: threadConversation()));
      final l10n =
          AppLocalizations.of(tester.element(find.byType(ConversationScreen)))!;
      await tester.enterText(_key('thread_field'), 'On my way');
      await tester.tap(find.byTooltip(l10n.commonSend));
      await tester.pump();
      if (left) {
        await _close(tester);
        chat.sendGate!.complete();
        await tester.pump();
        expect(chat.draftFor('t'), 'On my way');
      } else {
        chat.sendGate!.complete();
        await _settle(tester);
        expect(_field(tester).text, 'On my way');
        expect(chat.draftFor('t'), 'On my way');
        await _close(tester);
      }
    });
  }

  {
    testWidgets('1024: Back from a thread returns to the row', (tester) async {
      final rows = <Conversation>[
        for (var i = 0; i < 40; i++)
          Conversation(id: 'r$i', title: 'Person $i'),
      ];
      await _pump(
          tester, InboxChat(rows: rows), _opener(() => const MessagesScreen()),
          size: const Size(1024, 800));
      await tester.tap(find.text('open'));
      await _settle(tester);
      ScrollPosition list() =>
          Scrollable.of(tester.element(_key('inbox_row_r20')),
                  axis: Axis.vertical)
              .position;
      await tester.scrollUntilVisible(_key('inbox_row_r20'), 300,
          scrollable: find.byType(Scrollable).first);
      await _settle(tester);
      final before = list().pixels;
      expect(before, greaterThan(200));
      await tester.tap(_key('inbox_row_r20'));
      await _settle(tester);
      expect(_thread('r20'), findsOneWidget);
      await Navigator.of(tester.element(find.byType(MessagesScreen)))
          .maybePop();
      await _settle(tester);
      expect(list().pixels, closeTo(before, 1));
      await _close(tester);
    });
  }

  for (final width in const <double>[1024, 1199]) {
    testWidgets('$width: the real desktop rail owns the only thread Back',
        (tester) async {
      final rows = <Conversation>[
        for (var index = 0; index < 40; index++)
          Conversation(id: 'rail-$index', title: 'Rail person $index'),
      ];
      final chat = InboxChat(rows: rows);
      addTearDown(chat.dispose);
      final errors = await pumpProductSurface(
        tester,
        child: const DesktopShell(initialIndex: 2),
        size: Size(width, 800),
        signedInProfile: qa.qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: const Duration(milliseconds: 400),
      );
      expect(errors, isEmpty);
      tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope).first)
          .pushScreen(const MessagesScreen());
      await _settle(tester);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(MessagesScreen)),
      )!;
      final row = _key('inbox_row_rail-20');
      ScrollPosition listPosition() =>
          Scrollable.of(tester.element(row), axis: Axis.vertical).position;
      await tester.scrollUntilVisible(
        row,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _settle(tester);
      final before = listPosition().pixels;
      expect(before, greaterThan(200));
      await tester.tap(row);
      await _settle(tester);
      expect(_thread('rail-20'), findsOneWidget);

      final back = find.byTooltip(l10n.commonBack);
      expect(back, findsOneWidget);
      expect(
        tester
            .getSemantics(back)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      await tester.tap(back);
      await _settle(tester);
      expect(_thread('rail-20'), findsNothing);
      expect(row, findsOneWidget);
      expect(listPosition().pixels, closeTo(before, 1));
      await _close(tester);
    });
  }

  testWidgets('a thread taken away leaves from under the page over it',
      (tester) async {
    final chat = _Removed();
    await _pump(tester, chat,
        _opener(() => ConversationScreen(conversation: threadConversation())));
    await tester.tap(find.text('open'));
    await _settle(tester);
    final navigator =
        Navigator.of(tester.element(find.byType(ConversationScreen)));
    unawaited(navigator.push<void>(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('above')))));
    await _settle(tester);
    chat.take();
    await _settle(tester);
    expect(find.text('above'), findsOneWidget);
    expect(find.byType(ConversationScreen, skipOffstage: false), findsNothing);
    navigator.pop();
    await _settle(tester);
    expect(find.text('open'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a reader without a name is not shown by address',
      (tester) async {
    final chat = ThreadChat(thread: <ChatMessage>[
      ChatMessage(
        id: 'm1',
        conversationId: 't',
        senderWallet: qa.qaOwner().walletAddress,
        message: 'Read me',
        createdAt: DateTime.now(),
        readersCount: 1,
        readers: const <Map<String, dynamic>>[
          <String, dynamic>{'wallet_address': threadOther},
        ],
      ),
    ]);
    await _pump(
        tester, chat, ConversationScreen(conversation: threadConversation()));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ConversationScreen)))!;
    final said = tester
        .widgetList<Tooltip>(find.byType(Tooltip))
        .map((t) => t.message ?? '')
        .toList();
    expect(said.where((m) => m.contains(threadOther)), isEmpty);
    expect(said, contains(l10n.collabUnknownSender));
    await _close(tester);
  });

  testWidgets('a refused new conversation is said inside its dialog',
      (tester) async {
    final chat = _Refusing();
    await _pump(tester, chat, const MessagesScreen());
    final l10n = _l10n(tester, MessagesScreen);
    Future<void> submit() async {
      await tester.tap(_key('inbox_new'));
      await _settle(tester);
      await tester.enterText(_key('new_members'), 'ana');
      await tester.pump();
      await tester.ensureVisible(_key('new_submit'));
      await tester.tap(_key('new_submit'));
      await tester.pump();
    }

    await submit();
    chat.gate.complete();
    await _settle(tester);
    expect(
        find.descendant(
            of: find.byType(Dialog),
            matching: find.text(l10n.commonActionFailedToast)),
        findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(
        tester.widget<TextField>(_key('new_members')).controller!.text, 'ana');

    // Closed before the answer: the normal notice.
    Navigator.of(tester.element(_key('new_members'))).pop();
    await _settle(tester);
    chat.gate = Completer<void>();
    await submit();
    Navigator.of(tester.element(_key('new_members'))).pop();
    await _settle(tester);
    chat.gate.complete();
    await _settle(tester);
    expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a refused hand-over is said inside the members dialog',
      (tester) async {
    final chat = _Refusing();
    await _pump(
        tester,
        chat,
        Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                      onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => const MembersDialog(
                                conversationId: 't',
                                isOwner: true,
                                members: <Map<String, dynamic>>[
                                  <String, dynamic>{
                                    'displayName': 'Gallery Sample',
                                    'userId': 'u2',
                                  },
                                ],
                              )),
                      child: const Text('open'),
                    ))),
        size: const Size(1440, 900));
    await tester.tap(find.text('open'));
    await _settle(tester);
    final l10n = _l10n(tester, MembersDialog);
    Future<void> handOver() async {
      await tester.tap(find.byIcon(Icons.more_vert));
      await _settle(tester);
      await tester.tap(find.text(l10n.messagesManageMemberAction));
      await _settle(tester);
      await tester.tap(find.text(l10n.messagesTransferOwnershipAction).last);
      await _settle(tester);
      await tester.tap(find.text(l10n.messagesTransferOwnershipAction).last);
      await tester.pump();
    }

    await handOver();
    chat.gate.complete();
    await _settle(tester);
    expect(
        find.descendant(
            of: find.byType(MembersDialog),
            matching: find.text(l10n.messagesMemberActionUnavailable)),
        findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    // The line starts where the title starts.
    expect(
        tester
            .getTopLeft(find.widgetWithText(
                CreatorProblem, l10n.messagesMemberActionUnavailable))
            .dx,
        tester.getTopLeft(find.text(l10n.messagesConversationMembersTitle)).dx);

    chat.gate = Completer<void>();
    await handOver();
    await tester.tap(find.text(l10n.commonClose));
    await _settle(tester);
    chat.gate.complete();
    await _settle(tester);
    expect(find.text(l10n.messagesMemberActionUnavailable), findsOneWidget);
    await _close(tester);
  });

  testWidgets('320 with text 2.0: a member name is not broken inside a word',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(
        tester,
        _Refusing(),
        Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                      onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => const MembersDialog(
                                conversationId: 't',
                                isOwner: true,
                                members: <Map<String, dynamic>>[
                                  <String, dynamic>{
                                    'displayName': 'Gallery Sample',
                                    'userId': 'u2',
                                  },
                                ],
                              )),
                      child: const Text('open'),
                    ))),
        size: const Size(320, 844));
    await tester.tap(find.text('open'));
    await _settle(tester);
    final name = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.text('Gallery Sample'), matching: find.byType(RichText)));
    expect(name.getMinIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(name.size.width));
    await _close(tester);
  });
}
