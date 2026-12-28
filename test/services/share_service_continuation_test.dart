import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/share/share_service.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/share/share_message_sheet.dart';
import 'package:art_kubus/widgets/share/share_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendApiService api;
  final requestPaths = <String>[];
  setUp(() {
    requestPaths.clear();
    api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      requestPaths.add(request.url.path);
      if (request.url.path == '/api/search') {
        return http.Response(
          jsonEncode({
            'success': true,
            'results': {
              'profiles': [
                {
                  'id': 'recipient-wallet',
                  'username': 'recipient',
                  'displayName': 'Recipient',
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 201);
    }));
  });

  Future<void> openShare(
    WidgetTester tester, {
    required ValueNotifier<bool> canContinue,
    required ValueNotifier<int> rejected,
    Future<void> Function()? onCreatePostRequested,
    ShareMessageSheetFactory? messageSheetFactory,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            key: const Key('open-share'),
            onPressed: () => unawaited(
              ShareService(
                api: api,
                messageSheetFactory: messageSheetFactory,
              ).showShareSheet(
                context,
                target: ShareTarget.artwork(artworkId: 'work-1'),
                sourceScreen: 'share-continuation-test',
                canContinue: () => canContinue.value,
                onContinuationRejected: () => rejected.value++,
                onCreatePostRequested: onCreatePostRequested,
              ),
            ),
            child: const Text('Open share'),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('open-share')));
    await tester.pumpAndSettle();
  }

  testWidgets('copy link checks the current continuation before clipboard',
      (tester) async {
    final clipboardCalls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboardCalls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ));

    final canContinue = ValueNotifier(true);
    final rejected = ValueNotifier(0);
    await openShare(tester, canContinue: canContinue, rejected: rejected);
    canContinue.value = false;

    final l10n = AppLocalizations.of(tester.element(find.byType(ShareSheet)))!;
    await tester.tap(find.text(l10n.postDetailCopyLink));
    await tester.pumpAndSettle();

    expect(clipboardCalls, isEmpty);
    expect(rejected.value, 1);
    expect(find.byType(ShareSheet), findsNothing);
  });

  testWidgets('external share checks before opening the platform share UI',
      (tester) async {
    final canContinue = ValueNotifier(true);
    final rejected = ValueNotifier(0);
    await openShare(tester, canContinue: canContinue, rejected: rejected);
    canContinue.value = false;

    final l10n = AppLocalizations.of(tester.element(find.byType(ShareSheet)))!;
    await tester.tap(find.text(l10n.shareOptionShareExternal));
    await tester.pumpAndSettle();

    expect(rejected.value, 1);
    expect(find.byType(ShareSheet), findsNothing);
  });

  testWidgets('message sheet is not opened after the work becomes private',
      (tester) async {
    final canContinue = ValueNotifier(true);
    final rejected = ValueNotifier(0);
    await openShare(tester, canContinue: canContinue, rejected: rejected);
    canContinue.value = false;

    final l10n = AppLocalizations.of(tester.element(find.byType(ShareSheet)))!;
    await tester.tap(find.text(l10n.shareOptionSendMessage));
    await tester.pumpAndSettle();

    expect(rejected.value, 1);
    expect(find.text(l10n.shareMessageTitle), findsNothing);
    expect(
      requestPaths.where((path) => path == '/api/community/messages/share'),
      isEmpty,
    );
  });

  testWidgets('message send checks again after the message sheet opens',
      (tester) async {
    final canContinue = ValueNotifier(true);
    final rejected = ValueNotifier(0);
    await openShare(
      tester,
      canContinue: canContinue,
      rejected: rejected,
      messageSheetFactory: (_, __, onSend) => TextButton(
        key: const Key('send-message'),
        onPressed: () => unawaited(
          onSend(recipientWallet: 'recipient-wallet', message: 'Hello'),
        ),
        child: const Text('Send direct message'),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(ShareSheet)))!;
    await tester.tap(find.text(l10n.shareOptionSendMessage));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('send-message')), findsOneWidget);
    canContinue.value = false;

    await tester.tap(find.byKey(const Key('send-message')));
    await tester.pumpAndSettle();

    expect(rejected.value, 1);
    expect(
      requestPaths.where((path) => path == '/api/community/messages/share'),
      isEmpty,
    );
  });

  testWidgets('message sheet opens as a titled family sheet', (tester) async {
    final canContinue = ValueNotifier(true);
    final rejected = ValueNotifier(0);
    await openShare(tester, canContinue: canContinue, rejected: rejected);

    final l10n = AppLocalizations.of(tester.element(find.byType(ShareSheet)))!;
    await tester.tap(find.text(l10n.shareOptionSendMessage));
    await tester.pumpAndSettle();

    expect(find.text(l10n.shareMessageTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('kubus_sheet')), findsOneWidget);
    expect(find.byType(ShareMessageSheet), findsOneWidget);
  });

  testWidgets('create post checks before starting the composer',
      (tester) async {
    final canContinue = ValueNotifier(true);
    final rejected = ValueNotifier(0);
    var postStarts = 0;
    await openShare(
      tester,
      canContinue: canContinue,
      rejected: rejected,
      onCreatePostRequested: () async {
        postStarts++;
      },
    );
    canContinue.value = false;

    final l10n = AppLocalizations.of(tester.element(find.byType(ShareSheet)))!;
    await tester.tap(find.text(l10n.shareOptionCreatePost));
    await tester.pumpAndSettle();

    expect(postStarts, 0);
    expect(rejected.value, 1);
    expect(find.byType(ShareSheet), findsNothing);
  });
}
