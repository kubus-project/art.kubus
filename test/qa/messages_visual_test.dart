import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/messaging/thread_widgets.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/messages_inbox_fixture.dart';
import '../support/messages_thread_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart' as qa;
import '../support/qa_font_loader.dart';

/// Opt-in pictures of the inbox, with synthetic data and the family fonts.
///
/// `KUBUS_VISUAL_OUT=<folder> flutter test test/qa/messages_visual_test.dart`
///
/// From 900 px the page stands in the desktop frame with the upright rail, as
/// in the shell; no shell navigation is running.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final out = Platform.environment['KUBUS_VISUAL_OUT'];
  if (out == null || out.trim().isEmpty) {
    test('inbox pictures are opt-in', () {},
        skip: 'Set KUBUS_VISUAL_OUT to a folder to write pictures.');
    return;
  }

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(out).createSync(recursive: true);
  });
  setUp(() {
    BackendApiService().setAuthTokenForTesting(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  InboxChat chatFor(String state) => switch (state) {
        'new-message-refused' => _RefusingInbox(),
        'list' => InboxChat(rows: inboxRows(), unread: {'c1': 1, 'c2': 1}),
        'search' => InboxChat(rows: <Conversation>[
            Conversation(
              id: 'w',
              title: '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU',
              lastMessage: 'See you there.',
              memberWallets: <String>[
                '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU'
              ],
            ),
            ...inboxRows(),
          ]),
        'deleted' => _DeletingInbox(inboxRows()),
        'removed-only' => _DeletingInbox(inboxRows().take(1).toList()),
        'offline' =>
          InboxChat(rows: inboxRows(), failure: ChatInboxFailure.offline),
        'failed-rows' =>
          InboxChat(rows: inboxRows(), failure: ChatInboxFailure.failed),
        'failed' => InboxChat(failure: ChatInboxFailure.failed),
        'no-connection' => InboxChat(failure: ChatInboxFailure.offline),
        'loading' => InboxChat(loading: true),
        _ => InboxChat(),
      };

  final shots = <(String, double, Brightness, String, double)>[
    for (final width in <double>[390, 900, 1440])
      for (final state in <String>[
        'list',
        'empty',
        'loading',
        'failed',
        'no-connection',
        'offline',
        'failed-rows',
        'guest',
      ])
        (state, width, Brightness.light, 'en', 1),
    ('list', 390, Brightness.dark, 'en', 1),
    ('list', 1440, Brightness.dark, 'en', 1),
    ('empty', 1440, Brightness.dark, 'sl', 1),
    ('list', 390, Brightness.light, 'sl', 1),
    ('list', 390, Brightness.dark, 'sl', 1),
    ('list', 1440, Brightness.light, 'sl', 1),
    ('list', 320, Brightness.light, 'sl', 1.3),
    ('list', 320, Brightness.light, 'sl', 2),
    ('list', 1199, Brightness.light, 'en', 1),
    ('list', 1200, Brightness.light, 'en', 1),
    ('list', 2400, Brightness.light, 'en', 1),
    ('list', 1440, Brightness.dark, 'sl', 1),
    for (final state in <String>[
      'thread',
      'thread-long',
      'thread-group',
      'thread-reply',
      'thread-attach',
      'thread-failed',
      'thread-empty',
      'thread-unnamed',
    ])
      for (final width in <double>[390, 1440])
        (state, width, Brightness.light, 'en', 1),
    ('thread', 900, Brightness.light, 'en', 1),
    ('thread', 2400, Brightness.light, 'en', 1),
    ('thread-group', 390, Brightness.dark, 'en', 1),
    ('thread-group', 1440, Brightness.dark, 'sl', 1),
    ('thread-reply', 390, Brightness.dark, 'sl', 1),
    ('thread', 1440, Brightness.dark, 'sl', 1),
    ('thread-keyboard', 390, Brightness.light, 'en', 1),
    ('thread-group', 320, Brightness.light, 'sl', 2),
    ('thread-reply', 320, Brightness.light, 'en', 2),
    ('new-message', 390, Brightness.light, 'en', 1),
    ('thread-accent', 390, Brightness.light, 'en', 1),
    ('thread-accent', 390, Brightness.dark, 'en', 1),
    ('new-message-group', 390, Brightness.light, 'en', 1),
    ('new-message', 390, Brightness.dark, 'sl', 1),
    ('new-message', 1440, Brightness.light, 'en', 1),
    ('new-message', 320, Brightness.light, 'sl', 2),
    // A send on its way, and a refused action said inside its dialog.
    for (final state in <String>[
      'thread-waiting',
      'thread-members-refused',
      'new-message-refused',
    ]) ...[
      (state, 390, Brightness.light, 'en', 1),
      (state, 390, Brightness.dark, 'sl', 1),
      (state, 1440, Brightness.light, 'en', 1),
      (state, 1440, Brightness.dark, 'sl', 1),
      (state, 320, Brightness.light, 'sl', 2),
    ],
    // The states that the fourth review changed.
    for (final state in <String>[
      'thread-options',
      'thread-unsent-options',
      'thread-waiting-options',
      'thread-focus',
      'thread-reply-unnamed',
    ]) ...[
      (state, 390, Brightness.light, 'en', 1),
      (state, 390, Brightness.dark, 'sl', 1),
      (state, 1440, Brightness.light, 'en', 1),
    ],
    ('thread-unsent-options', 320, Brightness.light, 'sl', 2),
    ('thread-selected', 1440, Brightness.light, 'en', 1),
    ('thread-selected', 1440, Brightness.dark, 'sl', 1),
    ('search', 1440, Brightness.light, 'en', 1),
    ('search', 900, Brightness.dark, 'sl', 1),
    ('deleted', 1440, Brightness.light, 'en', 1),
    ('deleted', 1440, Brightness.dark, 'sl', 1),
    ('removed-only', 1024, Brightness.light, 'en', 1),
    ('removed-only', 1024, Brightness.dark, 'sl', 1),
    // The states that the fifth review changed.
    for (final state in <String>['thread-members', 'thread']) ...[
      if (state == 'thread-members') ...[
        (state, 390, Brightness.light, 'en', 1),
        (state, 1440, Brightness.light, 'en', 1),
        (state, 390, Brightness.dark, 'sl', 1),
        (state, 1440, Brightness.dark, 'sl', 1),
      ],
      (state, 320, Brightness.light, 'sl', 2),
    ],
    for (final state in <String>['thread-loading', 'thread-load-error'])
      for (final width in <double>[390, 1440])
        (state, width, Brightness.light, 'en', 1),
    ('thread-message-focus', 1440, Brightness.light, 'en', 1),
    // The states that the sixth review changed.
    for (final state in <String>[
      'thread-read-failed',
      'thread-menu',
      'thread-group-menu',
      'thread-delete',
      'thread-leave',
      'thread-member-remove',
    ]) ...[
      (state, 390, Brightness.light, 'en', 1),
      (state, 390, Brightness.dark, 'sl', 1),
      (state, 1440, Brightness.light, 'en', 1),
    ],
    ('thread-read-failed', 320, Brightness.light, 'sl', 2),
    ('thread-group-menu', 320, Brightness.light, 'sl', 2),
    ('thread-leave', 320, Brightness.light, 'sl', 2),
    ('removed-only', 390, Brightness.light, 'en', 1),
  ];

  for (final (state, width, brightness, language, scale) in shots) {
    final name = '$state-${width.toInt()}-$language-${brightness.name}'
        '${scale == 1 ? '' : '-x$scale'}';
    testWidgets(name, (tester) async {
      final thread = state.startsWith('thread');
      final chat = thread
          ? _ThreadInbox(_threadFor(state),
              waiting: state.startsWith('thread-waiting'))
          : chatFor(state == 'new-message' || state == 'new-message-group'
              ? 'list'
              : state);
      addTearDown(chat.dispose);
      if (chat is _ThreadInbox) chat.read = state;
      final height = width < 700 ? 844.0 : 900.0;
      // Sheets and dialogs are routes of their own: they read the text size
      // from the platform, not from the harness's page.
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // A choice made in Settings: its own theme stands around the thread.
      final accented = state == 'thread-accent' ? ThemeProvider() : null;
      if (accented != null) {
        addTearDown(accented.dispose);
        await accented.setAccentColor(ThemeProvider.availableAccentColors[2]);
      }
      final previous = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: accented == null
            ? thread && width < 1200
                ? _Keyboard(
                    height: state == 'thread-keyboard' ? 320 : 0,
                    child: ConversationScreen(
                        conversation: threadConversation(
                            group: state == 'thread-group' ||
                                _groupStates.contains(state))),
                  )
                : width >= KubusIslandMetrics.uprightFrom
                    ? const _Framed()
                    : const MessagesScreen()
            : Theme(
                data: brightness == Brightness.dark
                    ? accented.darkTheme
                    : accented.lightTheme,
                child: ConversationScreen(conversation: threadConversation()),
              ),
        size: Size(width, height),
        locale: Locale(language),
        brightness: brightness,
        textScale: scale,
        signedInProfile: state == 'guest' ? null : qa.qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: const Duration(milliseconds: 600),
      );
      // A failing step below must fail the test, not hang it.
      FlutterError.onError = previous;
      await tester.pump(const Duration(milliseconds: 600));
      if (state == 'thread-reply' || state == 'thread-reply-unnamed') {
        await tester.longPressAt(
            tester.getTopLeft(find.byKey(const Key('thread_bubble_m4'))) +
                const Offset(3, 3));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.reply));
        await tester.pump(const Duration(seconds: 1));
      }
      if (state == 'thread-failed' || state == 'thread-unsent-options') {
        await tester.enterText(
            find.byKey(const Key('thread_field')), 'On my way');
        await tester.tap(find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.send));
        await tester.pump(const Duration(seconds: 1));
      }
      if (state.startsWith('thread-waiting')) {
        await tester.enterText(
            find.byKey(const Key('thread_field')), 'On my way');
        await tester.tap(find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.send));
        await tester.pump(const Duration(seconds: 1));
      }
      if (state == 'thread-unsent-options' ||
          state == 'thread-waiting-options' ||
          state == 'thread-options') {
        final id = state == 'thread-options' ? 'm4' : 'temp-1';
        await tester.longPressAt(
            tester.getTopLeft(find.byKey(Key('thread_bubble_$id'))) +
                const Offset(3, 3));
      }
      if (state == 'thread-focus') {
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic);
        Focus.of(tester.element(find.descendant(
                of: find.byType(ThreadReaction),
                matching: find.textContaining('👍'))))
            .requestFocus();
      }
      if (state == 'thread-selected') {
        final words = find.descendant(
            of: find.byKey(const Key('thread_bubble_m4')),
            matching: find.text('Friday at 19:30 works.'));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(words));
        await tester.pump();
        final box = tester.getRect(words);
        await mouse.down(box.centerLeft + const Offset(1, 0));
        await tester.pump();
        await mouse.moveTo(box.center);
        await tester.pump();
        await mouse.up();
      }
      if (state == 'search') {
        await tester.enterText(find.byKey(const Key('inbox_search')), '7xKX');
      }
      if (state == 'deleted') {
        final l10n =
            AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!;
        for (final target in <Finder>[
          find.byType(PopupMenuButton<String>),
          find.text(l10n.messagesDeleteConversationTitle),
          find.text(l10n.commonDelete),
        ]) {
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await tester.tap(target.last);
        }
      }
      if (state == 'removed-only') {
        await tester.tap(find.byKey(const Key('inbox_row_c1')));
        await tester.pump(const Duration(seconds: 1));
        (chat as _DeletingInbox).drop();
      }
      if (state == 'thread-members-refused') {
        final context = tester.element(find.byType(ConversationScreen));
        final l10n = AppLocalizations.of(context)!;
        showKubusDialog<void>(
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
          ),
        ).ignore();
        for (final target in <Finder>[
          find.byIcon(Icons.more_vert).last,
          find.text(l10n.messagesManageMemberAction),
          find.text(l10n.messagesTransferOwnershipAction),
          find.text(l10n.messagesTransferOwnershipAction),
        ]) {
          // One pump starts a menu or dialog, the next one ends its entry.
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await tester.tap(target.last);
        }
      }
      if (width >= 1200 && _groupStates.contains(state)) {
        await tester.tap(find.byKey(const Key('inbox_row_c4')));
        await tester.pump(const Duration(seconds: 1));
      }
      if (state == 'thread-menu' ||
          state == 'thread-group-menu' ||
          state == 'thread-delete' ||
          state == 'thread-leave') {
        final l10n = AppLocalizations.of(
            tester.element(find.byType(ConversationScreen)))!;
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        if (state == 'thread-delete' || state == 'thread-leave') {
          await tester.tap(find.text(state == 'thread-delete'
              ? l10n.messagesMenuDeleteConversation
              : l10n.messagesLeaveGroup));
        }
      }
      if (state == 'thread-member-remove') {
        final context = tester.element(find.byType(ConversationScreen));
        final l10n = AppLocalizations.of(context)!;
        showKubusDialog<void>(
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
          ),
        ).ignore();
        for (final target in <Finder>[
          find.byIcon(Icons.more_vert).last,
          find.text(l10n.messagesManageMemberAction),
        ]) {
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await tester.tap(target.last);
        }
      }
      if (state == 'thread-members') {
        showKubusDialog<void>(
          context: tester.element(find.byType(ConversationScreen)),
          builder: (_) => const MembersDialog(
            conversationId: 't',
            isOwner: true,
            members: <Map<String, dynamic>>[
              <String, dynamic>{
                'displayName': 'Gallery Sample',
                'username': 'gallery',
                'userId': 'u1',
                'owner': true,
                'self': true,
              },
              <String, dynamic>{
                'displayName': 'Ana Example',
                'username': 'ana',
                'userId': 'u2',
              },
              <String, dynamic>{
                'displayName': 'Maja Example',
                'userId': 'u3',
              },
            ],
          ),
        ).ignore();
      }
      if (state == 'thread-message-focus') {
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic);
        Focus.of(tester.element(find.byKey(const Key('thread_bubble_m4'))))
            .requestFocus();
      }
      if (state == 'thread-keyboard') {
        await tester.tap(find.byKey(const Key('thread_field')));
      }
      if (state.startsWith('new-message')) {
        await tester.tap(find.byKey(const Key('inbox_new')));
        if (state == 'new-message-refused') {
          await tester.pump(const Duration(seconds: 1));
          await tester.enterText(find.byKey(const Key('new_members')), 'ana');
          await tester.pump();
          await tester.ensureVisible(find.byKey(const Key('new_submit')));
          await tester.tap(find.byKey(const Key('new_submit')));
        }
        if (state == 'new-message-group') {
          await tester.pump(const Duration(seconds: 1));
          await tester.enterText(find.byKey(const Key('new_members')), 'ana');
          await tester.ensureVisible(find.byKey(const Key('new_group_box')));
          await tester.tap(find.byKey(const Key('new_group_box')));
        }
      }
      // Let sheets close and labels fade before the picture.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      final boundary = tester.binding.rootElement!.renderObject!;
      final layer = boundary.debugLayer! as OffsetLayer;
      await tester.runAsync(() async {
        final image = await layer.toImage(boundary.paintBounds);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
      expect(errors, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}

class _Framed extends StatelessWidget {
  const _Framed();

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return DesktopShellFrame(
      fullWidth: true,
      island: KubusUprightIslands(
        selected: const {KubusPlace.community},
        onBack: null,
        onPressed: (_) {},
        onOpen: () {},
      ),
      child: KubusIslandScope(
        uprightInset: KubusIslandMetrics.uprightInset(width),
        openPlaces: () {},
        child: const MessagesScreen(),
      ),
    );
  }
}

class _RefusingInbox extends InboxChat {
  _RefusingInbox() : super(rows: inboxRows());

  @override
  Future<ConversationCreateOutcome> createConversationOutcome(
    String title,
    bool isGroup,
    List<String> members, {
    bool openConversationOnCreate = true,
  }) async =>
      throw StateError('refused');
}

/// A delete or removal that drops the row, as the provider does.
class _DeletingInbox extends InboxChat {
  _DeletingInbox(List<Conversation> rows) : super(rows: rows);

  @override
  Future<void> deleteConversation(String conversationId) async => drop();

  String? _removed;

  @override
  bool takeRemovalNotice(String conversationId) {
    if (_removed != conversationId) return false;
    _removed = null;
    return true;
  }

  void drop() {
    _removed = rows.first.id;
    rows.removeAt(0);
    notifyListeners();
  }
}

/// The inbox with the first conversation's messages.
class _ThreadInbox extends InboxChat {
  _ThreadInbox(this.thread, {this.waiting = false})
      : super(rows: inboxRows(), unread: {'c1': 1, 'c2': 1});

  final List<ChatMessage> thread;
  final bool waiting;

  @override
  Future<Map<String, dynamic>> transferOwnership(
    String conversationId,
    String newOwnerWallet, {
    String? userId,
  }) async =>
      throw ChatMemberFailure(null);

  /// Which read the thread is in: 'thread-loading' or 'thread-load-error'.
  String? read;

  @override
  Map<String, List<ChatMessage>> get messages =>
      {'t': thread, 'c1': thread, 'c4': thread};

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async =>
      read == 'thread-loading'
          ? Completer<List<ChatMessage>>().future
          : <ChatMessage>[];

  @override
  ChatInboxFailure? threadFailure(String conversationId) =>
      read == 'thread-load-error' || read == 'thread-read-failed'
          ? ChatInboxFailure.failed
          : null;

  @override
  Future<void> markMessageRead(String conversationId, String messageId) async {}

  @override
  void markMessageReadLocal(String conversationId, String messageId) {}

  @override
  Future<void> sendMessage(
    String conversationId,
    String message, {
    Map<String, dynamic>? data,
    String? replyToId,
  }) async {
    thread.add(ChatMessage(
      id: 'temp-1',
      conversationId: conversationId,
      senderWallet: '',
      message: message,
      data: <String, dynamic>{'sendStatus': waiting ? 'sending' : 'failed'},
      createdAt: DateTime.now(),
    ));
    notifyListeners();
    // Never answered: the picture is of the wait.
    if (waiting) return Completer<void>().future;
    throw StateError('delivery could not be confirmed');
  }
}

List<ChatMessage> _threadFor(String state) {
  final mine = qa.qaOwner().walletAddress;
  final base = threadExchange(mine);
  return switch (state) {
    'thread-accent' => [
        ...base,
        threadMessage('m5', 'See you there.',
            wallet: mine,
            minute: 30,
            replyTo: MessageReply(
                messageId: 'm4',
                senderWallet: threadOther,
                senderDisplayName: 'Gallery Sample',
                message: 'Friday at 19:30 works.')),
      ],
    'thread-empty' ||
    'thread-loading' ||
    'thread-load-error' =>
      <ChatMessage>[],
    'thread-unnamed' || 'thread-reply-unnamed' => [
        threadMessage('m4', 'Room booked.', wallet: threadOther, named: false),
      ],
    'thread-long' => [
        ...base,
        threadMessage(
            'm5',
            'A much longer message that runs over several lines, so that the '
                'bubble grows downwards and its time stays under it. '
                'https://example.org/a/very/long/address/that/cannot/break',
            wallet: mine,
            minute: 20),
        threadMessage('m6', 'Vem, hvala. Se vidimo v petek ob sedmih.',
            wallet: threadOther, minute: 40),
      ],
    'thread-group' => [
        ...base,
        threadMessage('m5', 'Room booked.',
            wallet: threadOther,
            minute: 30,
            replyTo: MessageReply(
                messageId: 'm3',
                senderWallet: mine,
                senderDisplayName: 'Me',
                message: 'What time should I arrive?'),
            reactions: const [
              MessageReaction(emoji: '👍', count: 2, reactors: <String>[]),
              MessageReaction(emoji: '❤️', count: 1, reactors: <String>[]),
            ]),
      ],
    'thread-attach' => [
        ...base,
        threadMessage('m5', '', wallet: threadOther, minute: 30, data: {
          'attachment': {
            'url': 'https://example.org/programme.pdf',
            'filename': 'programme-of-the-evening.pdf',
            'size': '240 KB',
          }
        }),
        threadMessage('m6', 'The poster', wallet: mine, minute: 40, data: {
          'attachment': {
            'url': 'https://example.org/poster.png',
            'filename': 'poster.png',
            'contentType': 'image/png',
          }
        }),
      ],
    'thread-focus' => [
        threadMessage('m1', 'Room booked.',
            wallet: threadOther,
            reactions: <MessageReaction>[
              MessageReaction(emoji: '👍', count: 1, reactors: <String>[mine]),
            ]),
      ],
    _ => base,
  };
}

const _groupStates = <String>{
  'thread-group-menu',
  'thread-leave',
  'thread-member-remove',
};

/// Stands in for an open keyboard.
class _Keyboard extends StatelessWidget {
  const _Keyboard({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(viewInsets: EdgeInsets.only(bottom: height)),
        child: child,
      );
}
