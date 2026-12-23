import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:art_kubus/widgets/common/kubus_focus_ring.dart';
import 'package:art_kubus/widgets/messaging/thread_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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
    Brightness brightness = Brightness.light}) async {
  addTearDown(chat.dispose);
  final previous = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: child,
    size: size,
    brightness: brightness,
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

Widget _thread({bool group = false}) =>
    ConversationScreen(conversation: threadConversation(group: group));

ChatMessage _own(String id,
        {Map<String, dynamic>? data,
        List<Map<String, dynamic>> readers = const []}) =>
    ChatMessage(
      id: id,
      conversationId: 't',
      senderWallet: _mine,
      message: 'On my way',
      data: data,
      readers: readers,
      createdAt: DateTime.now(),
    );

Finder _words(String id, String text) =>
    find.descendant(of: _key('thread_bubble_$id'), matching: find.text(text));

/// The members list a row seeded: the walletless member is missing until the
/// server is asked again.
class _Members extends ThreadChat {
  final List<bool> forced = <bool>[];

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
      {bool force = false}) async {
    forced.add(force);
    return <Map<String, dynamic>>[
      <String, dynamic>{'wallet_address': threadOther, 'displayName': 'Ana'},
      if (force)
        <String, dynamic>{'user_id': 'u-9', 'displayName': 'Walletless Vera'},
    ];
  }
}

class _RoleMembers extends ThreadChat {
  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'user_id': 'u-8',
          'displayName': 'Luka',
        },
        <String, dynamic>{
          'user_id': 'u-9',
          'displayName': 'Vera',
        },
      ];
}

/// A delete that drops the row before the list is read again, as the provider
/// does.
class _Deleting extends InboxChat {
  _Deleting({required List<Conversation> rows}) : super(rows: rows);

  final Completer<void> reread = Completer<void>();

  @override
  Future<void> deleteConversation(String conversationId) async {
    rows.removeWhere((c) => c.id == conversationId);
    notifyListeners();
    await reread.future;
  }

  void drop() {
    rows.clear();
    notifyListeners();
  }
}

/// The real provider with its socket and reads cut off.
class _Live extends ChatProvider {
  bool _gone = false;

  /// Its monitor timer must end inside the test body.
  @override
  void dispose() {
    if (_gone) return;
    _gone = true;
    super.dispose();
  }

  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async =>
      messages[conversationId] ?? <ChatMessage>[];

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[];

  @override
  Future<void> openConversation(String conversationId) async =>
      setOpenConversationForTesting(conversationId);

  @override
  Future<void> closeConversation([String? conversationId]) async =>
      setOpenConversationForTesting(null);

  void deliver(String id) => handleIncomingMessageForTesting(<String, dynamic>{
        'id': id,
        'conversation_id': 't',
        'sender_wallet': threadOther,
        'message': 'Are you there?',
        'content': 'Are you there?',
        'created_at': DateTime.now().toIso8601String(),
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('a message with a server id that carries sending shows as sent',
      (tester) async {
    final chat = ThreadChat(thread: <ChatMessage>[
      _own('m1', data: <String, dynamic>{'sendStatus': 'sending'}),
    ]);
    await _pump(tester, chat, _thread());
    Finder mark(IconData icon) => find.descendant(
        of: _key('thread_meta_m1'), matching: find.byIcon(icon));
    expect(mark(Icons.done), findsOneWidget);
    chat.replace(_own('m1', data: <String, dynamic>{
      'sendStatus': 'sending'
    }, readers: <Map<String, dynamic>>[
      <String, dynamic>{'wallet_address': threadOther},
    ]));
    await _settle(tester);
    expect(mark(Icons.done_all), findsOneWidget);
    await _close(tester);
  });

  testWidgets('the Members dialog asks the server again', (tester) async {
    final chat = _Members();
    await _pump(tester, chat, _thread(group: true));
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await _settle(tester);
    await tester.tap(find.text(l10n.commonMembers));
    await _settle(tester);
    expect(chat.forced, contains(true));
    expect(find.text('Walletless Vera'), findsOneWidget);
    await _close(tester);
  });

  testWidgets(
      'the Members dialog names a role in words, and only when it says something',
      (tester) async {
    // The server names no role: the owner is the conversation's creator.
    await _pump(
        tester,
        _RoleMembers(),
        ConversationScreen(
            conversation: Conversation(
                id: 't',
                title: 'Atelier',
                isGroup: true,
                createdByUserId: 'u-8')));
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await _settle(tester);
    await tester.tap(find.text(l10n.commonMembers));
    await _settle(tester);
    expect(find.text('Vera'), findsOneWidget);
    expect(find.text('member'), findsNothing);
    expect(find.text('owner'), findsNothing);
    expect(find.text(l10n.commonOwner), findsOneWidget);
    expect(find.text(l10n.messagesMemberLabel), findsNothing);
    await _close(tester);
  });

  group('a message that arrives in the open thread', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    late List<MethodCall> alerts;
    late List<String> reads;

    setUp(() {
      installEmptySecureStorage();
      alerts = <MethodCall>[];
      reads = <String>[];
      BackendApiService().setAuthTokenForTesting('test-token');
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.method != 'GET' && request.url.path.contains('read')) {
          reads.add(request.url.path);
        }
        return http.Response('{"success":true,"data":[]}', 200,
            headers: const <String, String>{
              'content-type': 'application/json'
            });
      }));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'show') alerts.add(call);
        return null;
      });
      PushNotificationService().permissionGrantedForTesting = true;
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      PushNotificationService().permissionGrantedForTesting = false;
      BackendApiService().setHttpClient(createPlatformHttpClient());
      BackendApiService().setAuthTokenForTesting(null);
    });

    Future<(_Live, AppRefreshProvider, BuildContext)> open(
        WidgetTester tester) async {
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final chat = _Live()..setCurrentWalletForTesting(_mine);
      final refresh = AppRefreshProvider();
      chat.bindToRefresh(refresh);
      await _pump(tester, chat, _thread());
      await _settle(tester);
      return (
        chat,
        refresh,
        tester.element(find.byType(ConversationScreen)) as BuildContext
      );
    }

    Future<void> done(WidgetTester tester, ChatProvider chat) async {
      await _close(tester);
      chat.dispose();
      debugDefaultTargetPlatformOverride = null;
    }

    testWidgets('on screen: read once, no alert', (tester) async {
      final (chat, _, _) = await open(tester);
      chat.deliver('in-1');
      await _settle(tester);
      await _settle(tester);
      expect(reads.where((p) => p.contains('in-1')), hasLength(1));
      expect(alerts, isEmpty);
      expect(chat.unreadCounts['t'] ?? 0, 0);
      await done(tester, chat);
    });

    testWidgets('under a pushed page: alert, unread, read on return',
        (tester) async {
      final (chat, _, context) = await open(tester);
      unawaited(Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('profile')))));
      await _settle(tester);
      chat.deliver('in-2');
      await _settle(tester);
      expect(reads.where((p) => p.contains('in-2')), isEmpty);
      expect(alerts, hasLength(1));
      expect(chat.unreadCounts['t'], 1);
      Navigator.of(tester.element(find.text('profile'))).pop();
      await _settle(tester);
      await _settle(tester);
      expect(reads.where((p) => p.contains('in-2')), hasLength(1));
      expect(chat.unreadCounts['t'] ?? 0, 0);
      await done(tester, chat);
    });

    testWidgets('app in the background: alert, unread, read on return',
        (tester) async {
      final (chat, refresh, _) = await open(tester);
      refresh.setAppForeground(false);
      chat.deliver('in-3');
      await _settle(tester);
      expect(reads.where((p) => p.contains('in-3')), isEmpty);
      expect(alerts, hasLength(1));
      expect(chat.unreadCounts['t'], 1);
      refresh.setAppForeground(true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _settle(tester);
      await _settle(tester);
      expect(reads.where((p) => p.contains('in-3')), hasLength(1));
      await done(tester, chat);
    });
  });

  group('the words of a message', () {
    Future<ThreadChat> open(WidgetTester tester) async {
      final chat = ThreadChat(thread: threadExchange(_mine));
      await _pump(tester, chat, _thread());
      return chat;
    }

    const said = 'Friday at 19:30 works.';

    testWidgets('can be selected with a mouse, and right click still opens',
        (tester) async {
      await open(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(_key('thread_bubble_m4')));
      await tester.pump();
      final words = _words('m4', said);
      final box = tester.getRect(words);
      await mouse.down(box.centerLeft + const Offset(1, 0));
      await tester.pump();
      await mouse.moveTo(box.center);
      await tester.pump();
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 500));
      final selected = tester
          .widget<EditableText>(find.descendant(
              of: _key('thread_bubble_m4'),
              matching: find.byType(EditableText)))
          .controller
          .selection;
      expect(selected.isValid && !selected.isCollapsed, isTrue);
      await mouse.removePointer();

      await tester.tap(words,
          buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
      await _settle(tester);
      expect(find.byType(ThreadMessageOptions), findsOneWidget);
      await _close(tester);
    });

    testWidgets('a long press by touch opens the options, also after a mouse',
        (tester) async {
      await open(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(_key('thread_bubble_m4')));
      await tester.pump();
      await mouse.removePointer();
      // A frame follows the touch down, as on a device, before the press is
      // long enough.
      final touch =
          await tester.startGesture(tester.getCenter(_words('m4', said)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await touch.up();
      await _settle(tester);
      expect(find.byType(ThreadMessageOptions), findsOneWidget);
      await _close(tester);
    });
  });

  testWidgets('1440: deleting a conversation is confirmed', (tester) async {
    final chat = _Deleting(rows: inboxRows());
    await _pump(tester, chat, const MessagesScreen(),
        size: const Size(1440, 900));
    final l10n = _l10n(tester, MessagesScreen);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await _settle(tester);
    await tester.tap(find.text(l10n.messagesDeleteConversationTitle));
    await _settle(tester);
    await tester.tap(find.text(l10n.commonDelete));
    await _settle(tester);
    chat.reread.complete();
    await _settle(tester);
    expect(
        find.text(l10n.messagesDeleteConversationSuccessToast), findsOneWidget);
    await _close(tester);
  });

  testWidgets('1024: removing the only conversation closes its thread',
      (tester) async {
    final rows = inboxRows().take(1).toList();
    final only = rows.single;
    final chat = _Deleting(rows: rows);
    await _pump(tester, chat, const MessagesScreen(),
        size: const Size(1024, 900));
    await tester.tap(_key('inbox_row_c1'));
    await _settle(tester);
    ModalRoute<Object?> route() =>
        ModalRoute.of(tester.element(find.byType(MessagesScreen)))!;
    expect(route().willHandlePopInternally, isTrue);
    chat.drop();
    await _settle(tester);
    expect(route().willHandlePopInternally, isFalse);
    chat.rows.add(only);
    chat.notifyListeners();
    await _settle(tester);
    expect(
        find.byKey(const ValueKey<String>('desktop-thread-c1')), findsNothing);
    await _close(tester);
  });

  testWidgets('a message still on its way offers only Copy', (tester) async {
    final chat = ThreadChat(thread: <ChatMessage>[
      _own('temp-1', data: <String, dynamic>{'sendStatus': 'sending'}),
    ]);
    await _pump(tester, chat, _thread());
    final l10n = _l10n(tester, ConversationScreen);
    await tester.longPress(_words('temp-1', 'On my way'));
    await _settle(tester);
    expect(find.text(l10n.commonCopy), findsOneWidget);
    expect(find.text(l10n.commonReply), findsNothing);
    expect(find.text(l10n.commonDelete), findsNothing);
    expect(find.text(ThreadMessageOptions.emojis.first), findsNothing);
    await _close(tester);
  });

  for (final press in <String>['long press', 'right click']) {
    testWidgets('an unsent message can be copied or deleted by $press',
        (tester) async {
      final chat = ThreadChat(thread: <ChatMessage>[
        _own('temp-1', data: <String, dynamic>{'sendStatus': 'failed'}),
      ]);
      await _pump(tester, chat, _thread());
      final l10n = _l10n(tester, ConversationScreen);
      final words = _words('temp-1', 'On my way');
      if (press == 'long press') {
        await tester.longPress(words);
      } else {
        await tester.tap(words,
            buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
      }
      await _settle(tester);
      expect(find.text(l10n.commonCopy), findsOneWidget);
      expect(find.text(l10n.commonReply), findsNothing);
      expect(find.text(ThreadMessageOptions.emojis.first), findsNothing);
      await tester.tap(find.text(l10n.commonDelete));
      await _settle(tester);
      expect(chat.thread, isEmpty);
      expect(chat.sendCalls, 0);
      await _close(tester);
    });
  }

  for (final title in <String>[threadOther, 'Othe...1111']) {
    testWidgets('the thread head never shows an address ($title)',
        (tester) async {
      await _pump(
          tester,
          ThreadChat(),
          ConversationScreen(
              conversation: Conversation(
                  id: 't',
                  title: title,
                  memberWallets: const <String>[threadOther])));
      final l10n = _l10n(tester, ConversationScreen);
      expect(find.text(title), findsNothing);
      expect(find.text(l10n.collabUnknownSender), findsOneWidget);
      await _close(tester);
    });
  }

  test('the Slovene reply line fits any name', () {
    final sl = lookupAppLocalizations(const Locale('sl'));
    expect(sl.messagesReplyingToLabel('Nekdo'), 'Odgovor: Nekdo');
    expect(sl.messagesReplyingToLabel('Član'), 'Odgovor: Član');
  });

  for (final mode in Brightness.values) {
    testWidgets('keyboard focus shows on my own reaction (${mode.name})',
        (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      final chat = ThreadChat(thread: <ChatMessage>[
        threadMessage('m1', 'Room booked.', wallet: threadOther, reactions: [
          MessageReaction(emoji: '👍', count: 1, reactors: <String>[_mine]),
        ]),
      ]);
      await _pump(tester, chat, _thread(), brightness: mode);
      final chip = find.byType(ThreadReaction);
      final ring = find.descendant(
          of: chip,
          matching: find.byWidgetPredicate((w) =>
              w is CustomPaint &&
              '${w.painter.runtimeType}'.contains('KubusFocusRing')));
      expect(ring, findsNothing);
      Focus.of(tester.element(
              find.descendant(of: chip, matching: find.textContaining('👍'))))
          .requestFocus();
      await _settle(tester);
      expect(find.descendant(of: chip, matching: find.byType(KubusFocusRing)),
          findsOneWidget);
      expect(ring, findsOneWidget);
      await _close(tester);
    });
  }
}
