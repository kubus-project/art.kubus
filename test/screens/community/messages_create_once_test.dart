import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/widgets/common/kubus_dialog_plate.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

class _CreateOnceChat extends ChatProvider {
  // The list has been read: it is empty, not loading.
  @override
  bool get isLoadingConversations => false;

  /// The list was read and is empty.
  @override
  ChatInboxFailure? get conversationsFailure => null;

  final Completer<ConversationCreateOutcome> createGate =
      Completer<ConversationCreateOutcome>();
  int createOutcomeCalls = 0;
  int legacyCreateCalls = 0;
  int avatarUploadCalls = 0;
  final List<String> avatarConversationIds = <String>[];
  final List<String> createdTitles = <String>[];
  final List<List<String>> createdMembers = <List<String>>[];
  final List<List<int>> uploadedAvatarBytes = <List<int>>[];
  bool failFirstAvatarUpload = true;

  final Conversation created =
      Conversation(id: 'created-conversation', title: 'Studio visit');

  @override
  Future<ConversationCreateOutcome> createConversationOutcome(
    String title,
    bool isGroup,
    List<String> members, {
    bool openConversationOnCreate = true,
  }) {
    createOutcomeCalls++;
    createdTitles.add(title);
    createdMembers.add(List<String>.from(members));
    return createGate.future;
  }

  @override
  Future<Conversation?> createConversation(
    String title,
    bool isGroup,
    List<String> members,
  ) async {
    legacyCreateCalls++;
    return created;
  }

  @override
  Future<Map<String, dynamic>> uploadConversationAvatar(
    String conversationId,
    List<int> bytes,
    String filename,
    String contentType,
  ) async {
    avatarUploadCalls++;
    avatarConversationIds.add(conversationId);
    uploadedAvatarBytes.add(List<int>.from(bytes));
    if (failFirstAvatarUpload && avatarUploadCalls == 1) {
      throw StateError('temporary upload failure');
    }
    return <String, dynamic>{'success': true};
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

class _ScriptedFilePicker extends FilePicker {
  _ScriptedFilePicker(this.results);

  final List<Future<FilePickerResult?>> results;
  int calls = 0;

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
  }) =>
      results[calls++];
}

// A real 1 x 1 picture, and another one that differs from it by a byte.
final Uint8List _picture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);
final Uint8List _latePicture = Uint8List.fromList(<int>[..._picture, 0]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() {
    BackendApiService()
        .setHttpClient(MockClient((request) async => http.Response(
              '{"success":true,"data":[]}',
              200,
              headers: const {'content-type': 'application/json'},
            )));
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('the dialog submits once and returns the created conversation',
      (tester) async {
    final chat = _CreateOnceChat();
    addTearDown(chat.dispose);
    await pumpProductSurface(
      tester,
      child: const MessagesScreen(),
      size: const Size(390, 844),
      signedInProfile: qa.qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      settle: const Duration(milliseconds: 300),
    );

    final context = tester.element(find.byType(MessagesScreen));
    final l10n = AppLocalizations.of(context)!;
    await tester.tap(find.text(l10n.desktopCommunityNewMessageTitle).first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('new_members')), 'ana');
    await tester.pump();
    final createButton = find.text(l10n.messagesStartConversation);
    expect(createButton, findsOneWidget);
    await tester.tap(createButton);
    await tester.pump();
    await tester.tap(createButton);
    await tester.pump();
    expect(chat.createOutcomeCalls, 1);

    chat.createGate.complete(
      ConversationCreateOutcome(conversation: chat.created),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(chat.legacyCreateCalls, 0);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ConversationScreen &&
            widget.conversation.id == chat.created.id,
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('wide new message uses the shared form dialog action row',
      (tester) async {
    final chat = _CreateOnceChat();
    addTearDown(chat.dispose);
    final onError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const MessagesScreen(),
      size: const Size(1440, 900),
      signedInProfile: qa.qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      settle: const Duration(milliseconds: 300),
    );
    FlutterError.onError = onError;

    final l10n =
        AppLocalizations.of(tester.element(find.byType(MessagesScreen)))!;
    await tester.tap(find.text(l10n.desktopCommunityNewMessageTitle).first);
    await tester.pumpAndSettle();

    expect(find.byType(KubusAlertDialog), findsOneWidget);
    expect(find.byType(KubusDialogPlate), findsNothing);
    expect(
        tester.getSize(find.byKey(const ValueKey('kubus_dialog_panel'))).width,
        532);
    expect(find.byKey(const Key('new_submit')), findsOneWidget);
    final cancel = tester.getRect(find.text(l10n.commonCancel));
    final submit = tester.getRect(find.text(l10n.messagesStartConversation));
    expect(cancel.top, closeTo(submit.top, 1));
    expect(cancel.left, lessThan(submit.left));
  });

  testWidgets(
      'group creation keeps title, members and the selected picture together',
      (tester) async {
    final latePicture = Completer<FilePickerResult?>();
    final picker = _ScriptedFilePicker(<Future<FilePickerResult?>>[
      Future<FilePickerResult?>.value(
        FilePickerResult(<PlatformFile>[
          PlatformFile(
            name: 'first.png',
            size: _picture.length,
            bytes: _picture,
          ),
        ]),
      ),
      latePicture.future,
    ]);
    FilePicker.platform = picker;

    final chat = _CreateOnceChat()..failFirstAvatarUpload = false;
    addTearDown(chat.dispose);
    final onError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const MessagesScreen(),
      size: const Size(390, 844),
      signedInProfile: qa.qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      settle: const Duration(milliseconds: 300),
    );
    FlutterError.onError = onError;

    final context = tester.element(find.byType(MessagesScreen));
    final l10n = AppLocalizations.of(context)!;
    await tester.tap(find.text(l10n.desktopCommunityNewMessageTitle).first);
    await tester.pumpAndSettle();
    final members = find.byKey(const Key('new_members'));
    await tester.enterText(members, 'first-member');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('new_group_box')));
    await tester.pump();
    final title = find.byKey(const Key('new_title'));
    await tester.enterText(title, 'First group title');
    await tester.pump(const Duration(milliseconds: 300));

    final avatar = find.byKey(const Key('new_avatar'));
    await tester.ensureVisible(avatar);
    await tester.tap(avatar);
    await tester.pump();
    await tester.pump();
    expect(picker.calls, 1);
    expect(find.text('first.png'), findsOneWidget);

    // This picker started before Create and answers only after its route closes.
    await tester.tap(avatar);
    await tester.pump();
    expect(picker.calls, 2);
    await tester.ensureVisible(find.text(l10n.messagesCreateGroup));
    await tester.tap(find.text(l10n.messagesCreateGroup));
    await tester.pump();
    expect(chat.createOutcomeCalls, 1);
    expect(chat.createdTitles.single, 'First group title');
    expect(chat.createdMembers.single, <String>['first-member']);

    await tester.tap(title, warnIfMissed: false);
    await tester.enterText(title, 'Late title edit');
    await tester.pump();
    await tester.tap(members, warnIfMissed: false);
    await tester.enterText(members, 'late-member');
    await tester.pump();
    expect(
        tester.widget<TextField>(title).controller!.text, 'First group title');
    expect(tester.widget<TextField>(members).controller!.text, 'first-member');
    await tester.tap(find.byKey(const Key('new_group_box')),
        warnIfMissed: false);
    await tester.pump();
    expect(find.byKey(const Key('new_title')), findsOneWidget,
        reason: 'group mode cannot change while creation is pending');
    expect(picker.calls, 2,
        reason: 'the avatar input cannot start another picker while creating');

    chat.createGate.complete(
      ConversationCreateOutcome(conversation: chat.created),
    );
    for (var frame = 0; frame < 20 && chat.avatarUploadCalls == 0; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(chat.avatarUploadCalls, 1);
    expect(chat.createdTitles.single, 'First group title');
    expect(chat.createdMembers.single, <String>['first-member']);
    expect(chat.uploadedAvatarBytes, <List<int>>[_picture]);

    latePicture.complete(
      FilePickerResult(<PlatformFile>[
        PlatformFile(
          name: 'late.png',
          size: _latePicture.length,
          bytes: _latePicture,
        ),
      ]),
    );
    await tester.pump();
    expect(find.byType(MessagesScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(chat.uploadedAvatarBytes, <List<int>>[_picture]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });

  test('a failed avatar upload retries the same created conversation id',
      () async {
    final chat = _CreateOnceChat();
    addTearDown(chat.dispose);

    final uploaded = await uploadCreatedConversationAvatarWithRetry(
      chatProvider: chat,
      conversationId: chat.created.id,
      bytes: <int>[1, 2, 3],
      filename: 'group.png',
      contentType: 'image/png',
    );

    expect(uploaded, isTrue);
    expect(chat.avatarUploadCalls, 2);
    expect(chat.avatarConversationIds, <String>[
      chat.created.id,
      chat.created.id,
    ]);
    expect(chat.createOutcomeCalls, 0);
    expect(chat.legacyCreateCalls, 0);
  });
}
