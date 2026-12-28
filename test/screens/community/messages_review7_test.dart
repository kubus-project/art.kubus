import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/messages_thread_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

final _mine = qa.qaOwner().walletAddress;

Finder _key(String key) => find.byKey(Key(key));

Future<void> _pump(WidgetTester tester, ChatProvider chat, Widget child,
    {Size size = const Size(390, 844), bool reduceMotion = false}) async {
  addTearDown(chat.dispose);
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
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

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(find
        .descendant(
            of: find.byType(ConversationScreen),
            matching: find.byWidgetPredicate((w) =>
                w is Scrollable && axisDirectionIsReversed(w.axisDirection)))
        .first)
    .position;

/// Forty lines of the other person, oldest first, one a minute.
List<ChatMessage> _history() => <ChatMessage>[
      for (var i = 0; i < 40; i++)
        threadMessage('h$i', 'Line $i of the history',
            wallet: threadOther, daysAgo: 1, minute: i),
    ];

ChatMessage _fresh(String id, String text, {int minute = 0}) =>
    threadMessage(id, text, wallet: threadOther, minute: minute);

/// Reads further up: well away from the newest end.
Future<void> _readUp(WidgetTester tester) async {
  _position(tester).jumpTo(600);
  await _settle(tester);
}

/// A history line that stands in the middle of the thread right now.
Finder _inSight(WidgetTester tester) {
  for (var i = 39; i >= 0; i--) {
    final finder = find.text('Line $i of the history');
    if (finder.evaluate().isEmpty) continue;
    final y = tester.getTopLeft(finder).dy;
    if (y > 250 && y < 550) return finder;
  }
  throw StateError('no line in sight');
}

class _Uploads extends ThreadChat {
  _Uploads() : super(thread: _history());

  int uploads = 0;

  @override
  Future<Map<String, dynamic>> uploadAttachment(String conversationId,
      List<int> bytes, String filename, String contentType) async {
    uploads++;
    arrive(threadMessage('up', 'note.txt', wallet: _mine, minute: 1));
    return <String, dynamic>{'success': true};
  }
}

class _Picked extends FilePicker {
  _Picked(this.path);
  final String path;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult(<PlatformFile>[
        PlatformFile(name: 'note.txt', size: 2, path: path),
      ]);
}

/// The real reads; the list is what the test says it is.
class _Listed extends ChatProvider {
  List<Conversation> rows = <Conversation>[
    threadConversation(group: true),
    Conversation(id: 'o', title: 'Someone Else'),
  ];

  @override
  List<Conversation> get conversations => rows;

  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<void> refreshConversations() async {}

  @override
  Future<void> openConversation(String conversationId) async {}

  @override
  Future<void> closeConversation([String? conversationId]) async {}

  void ping() => notifyListeners();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  var refused = false;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
    refused = false;
    BackendApiService().setAuthTokenForTesting('test-token');
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (refused && path.endsWith('/messages') && path.contains('/t/')) {
        return http.Response(jsonEncode({'success': false}), 403,
            headers: const {'content-type': 'application/json'});
      }
      return http.Response(
          jsonEncode({'success': true, 'data': <Object?>[]}), 200,
          headers: const {'content-type': 'application/json'});
    }));
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
  });

  Widget thread() => ConversationScreen(conversation: threadConversation());

  for (final still in <bool>[false, true]) {
    testWidgets(
        'a failed send from further up is in sight with its Retry '
        '(reduced motion: $still)', (tester) async {
      final chat = ThreadChat(thread: _history(), failSend: true);
      await _pump(tester, chat, thread(), reduceMotion: still);
      await _readUp(tester);
      await tester.enterText(_key('thread_field'), 'On my way');
      await tester.pump();
      await tester.tap(find.byTooltip(
          AppLocalizations.of(tester.element(find.byType(ConversationScreen)))!
              .commonSend));
      await tester.pump();
      await tester.pump();
      if (still) expect(_position(tester).extentBefore, 0);
      await _settle(tester);
      expect(_position(tester).extentBefore, 0);
      expect(_key('thread_retry_temp-1').hitTestable(), findsOneWidget);
      await _close(tester);
    });
  }

  testWidgets('a sent message takes the list to the newest end',
      (tester) async {
    final chat = ThreadChat(thread: _history());
    await _pump(tester, chat, thread());
    await _readUp(tester);
    // Something arrived meanwhile and waits below.
    chat.arrive(_fresh('n1', 'Arrived below'));
    await _settle(tester);
    await tester.enterText(_key('thread_field'), 'On my way');
    await tester.pump();
    await tester.tap(find.byTooltip(
        AppLocalizations.of(tester.element(find.byType(ConversationScreen)))!
            .commonSend));
    await _settle(tester);
    expect(_position(tester).extentBefore, 0);
    expect(find.text('Arrived below').hitTestable(), findsOneWidget);
    await _close(tester);
  });

  testWidgets('an own upload takes the list to the newest end', (tester) async {
    final file = File('${Directory.systemTemp.path}/kubus_msg_review7.txt')
      ..writeAsStringSync('hi');
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });
    FilePicker.platform = _Picked(file.path);
    final chat = _Uploads();
    await _pump(tester, chat, thread());
    await _readUp(tester);
    await tester.tap(_key('thread_attach'));
    for (var i = 0; i < 20 && chat.uploads == 0; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await _settle(tester);
    expect(chat.uploads, 1);
    expect(_position(tester).extentBefore, 0);
    expect(find.text('note.txt').hitTestable(), findsOneWidget);
    await _close(tester);
  });

  testWidgets('messages that arrive do not move what is being read',
      (tester) async {
    final chat = ThreadChat(thread: _history());
    await _pump(tester, chat, thread());
    await _readUp(tester);
    final line = _inSight(tester);
    final before = tester.getTopLeft(line).dy;

    chat.arrive(_fresh('n1', 'First new line'));
    await _settle(tester);
    expect(tester.getTopLeft(line).dy, closeTo(before, 0.5), reason: 'one');

    // Several between two frames.
    for (var i = 2; i < 5; i++) {
      chat.arrive(_fresh('n$i', 'New line $i', minute: i));
    }
    await _settle(tester);
    expect(tester.getTopLeft(line).dy, closeTo(before, 0.5), reason: 'some');

    // One of them gets its height late, as a picture does.
    chat.replace(_fresh('n2', 'Tall\n\n\n\n\n\n\n\nnow', minute: 2));
    await _settle(tester);
    expect(tester.getTopLeft(line).dy, closeTo(before, 0.5), reason: 'late');

    // An older page.
    chat.thread.insert(0,
        threadMessage('o1', 'An older line', wallet: threadOther, daysAgo: 2));
    chat.replace(chat.thread.first);
    await _settle(tester);
    expect(tester.getTopLeft(line).dy, closeTo(before, 0.5), reason: 'older');
    await _close(tester);
  });

  testWidgets('a message that joins the newest group does not move the line',
      (tester) async {
    final chat = ThreadChat(thread: _history());
    await _pump(tester, chat, thread());
    await _readUp(tester);
    final line = _inSight(tester);
    final before = tester.getTopLeft(line).dy;
    // Same sender, the next minute: the former newest loses its time line.
    chat.arrive(threadMessage('n1', 'And one more thing',
        wallet: threadOther, daysAgo: 1, minute: 40));
    await _settle(tester);
    expect(tester.getTopLeft(line).dy, closeTo(before, 0.5));
    await _close(tester);
  });

  testWidgets('back at the newest end everything is there and is followed',
      (tester) async {
    final chat = ThreadChat(thread: _history());
    await _pump(tester, chat, thread());
    await _readUp(tester);
    chat.arrive(_fresh('n1', 'First new line'));
    await _settle(tester);
    await tester.fling(
        find.byType(CustomScrollView), const Offset(0, -900), 3000);
    await _settle(tester);
    await _settle(tester);
    expect(_position(tester).extentBefore, 0);
    expect(_position(tester).pixels, 0);
    expect(find.text('First new line').hitTestable(), findsOneWidget);
    chat.arrive(_fresh('n2', 'Second new line', minute: 1));
    await _settle(tester);
    expect(_position(tester).pixels, 0);
    expect(find.text('Second new line').hitTestable(), findsOneWidget);
    await _close(tester);
  });

  for (final width in <double>[1440, 1000]) {
    testWidgets('a removal the list finds first is said at $width',
        (tester) async {
      final chat = _Listed();
      await _pump(tester, chat, const MessagesScreen(), size: Size(width, 900));
      await _settle(tester);
      if (width < 1200) {
        await tester.tap(_key('inbox_row_t'));
        await _settle(tester);
      }
      expect(find.byType(ConversationScreen), findsOneWidget);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!;
      // The list answers without the group; the thread's read is still out.
      chat.rows = <Conversation>[chat.rows.last];
      chat.ping();
      await _settle(tester);
      expect(find.text(l10n.messagesConversationRemoved), findsNothing);
      refused = true;
      await chat.loadMessages('t').then<void>((_) {}).catchError((_) {});
      await _settle(tester);
      expect(find.text(l10n.messagesConversationRemoved), findsOneWidget);
      await _close(tester);
    });
  }
}
