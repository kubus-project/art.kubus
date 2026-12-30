import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/share/share_message_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late http.Client client;

  void useSearchClient(Future<http.Response> Function(http.Request) handler) {
    client = MockClient(handler);
    BackendApiService().setHttpClient(client);
  }

  setUp(() {
    useSearchClient((_) async => _searchResponse(const []));
  });

  tearDown(() => client.close());

  Future<void> openSheet(
    WidgetTester tester, {
    double width = 390,
    double height = 844,
    bool dark = false,
    TextScaler textScaler = const TextScaler.linear(1),
    double keyboardInset = 0,
    Future<void> Function({
      required String recipientName,
      required String recipientWallet,
      required String message,
    })? onSend,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboardInset);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => tester.view.viewInsets = const FakeViewPadding());

    Future<void> showModal(BuildContext context) {
      final l10n = AppLocalizations.of(context)!;
      return showKubusSheet<void>(
        context: context,
        title: l10n.shareMessageTitle,
        builder: (_) => ShareMessageSheet(
          target: ShareTarget.artwork(artworkId: 'work-1'),
          initialMessage: 'A piece to look at',
          onSend: onSend ??
              (
                  {required recipientName,
                  required recipientWallet,
                  required message}) async {},
        ),
      );
    }

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            key: const Key('open-message-sheet'),
            onPressed: () => unawaited(showModal(context)),
            child: const Text('Open message sheet'),
          ),
        ),
      ),
    ));

    await tester.tap(find.byKey(const Key('open-message-sheet')));
    await tester.pumpAndSettle();
  }

  Future<void> pumpSearch(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a failed search says it did not load and can be retried',
      (tester) async {
    var requests = 0;
    useSearchClient((_) async {
      requests++;
      if (requests == 1) {
        return http.Response(
          jsonEncode({'success': false, 'results': {}}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return _searchResponse(const []);
    });
    await openSheet(tester);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(ShareMessageSheet)))!;
    await tester.enterText(find.byType(TextFormField).first, 'someone');
    await pumpSearch(tester);

    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text(l10n.postDetailNoProfilesFoundTitle), findsNothing);

    await tester.tap(find.text(l10n.commonRetry));
    await pumpSearch(tester);

    expect(requests, 2);
    expect(find.text(l10n.postDetailNoProfilesFoundTitle), findsOneWidget);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
  });

  testWidgets('a search that finds nobody says what to try next',
      (tester) async {
    await openSheet(tester);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ShareMessageSheet)))!;

    await tester.enterText(find.byType(TextFormField).first, 'nobody');
    await pumpSearch(tester);

    expect(find.text(l10n.postDetailNoProfilesFoundTitle), findsOneWidget);
    expect(
      find.text(l10n.postDetailNoProfilesFoundDescription),
      findsOneWidget,
    );
  });

  testWidgets('people of the same name without a handle can be told apart',
      (tester) async {
    useSearchClient((_) async => _searchResponse([
          {
            'id': 'first',
            'displayName': 'Same name',
            'walletAddress': 'FirstWa11etAddressForTheSearchRow1111111AAAA',
          },
          {
            'id': 'second',
            'displayName': 'Same name',
            'walletAddress': 'SecondWa11etAddressForTheSearchRow111111BBBB',
          },
        ]));
    await openSheet(tester);

    await tester.enterText(find.byType(TextFormField).first, 'same');
    await pumpSearch(tester);

    expect(find.text('Same name'), findsNWidgets(2));
    expect(find.text('Firs...AAAA'), findsOneWidget);
    expect(find.text('Seco...BBBB'), findsOneWidget);

    // The portraits wait a moment before they ask for a picture.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('send callback separates the recipient name from its address',
      (tester) async {
    String? sentName;
    String? sentWallet;
    useSearchClient((_) async => _searchResponse([
          {
            'id': 'recipient-id',
            'displayName': 'Visible name',
            'walletAddress': 'RecipientWallet111111111111111111111111111',
          },
        ]));
    await openSheet(
      tester,
      onSend: (
          {required recipientName,
          required recipientWallet,
          required message}) async {
        sentName = recipientName;
        sentWallet = recipientWallet;
      },
    );

    await tester.enterText(find.byType(TextFormField).first, 'visible');
    await pumpSearch(tester);
    await tester.tap(find.text('Visible name'));
    await tester.pumpAndSettle();

    expect(sentName, 'Visible name');
    expect(sentWallet, 'RecipientWallet111111111111111111111111111');
  });

  testWidgets('a touch on the portrait sends like the rest of the row',
      (tester) async {
    String? sentName;
    String? sentWallet;
    useSearchClient((_) async => _searchResponse([
          {
            'id': 'recipient-id',
            'displayName': 'Visible name',
            'walletAddress': 'RecipientWallet111111111111111111111111111',
          },
        ]));
    await openSheet(
      tester,
      onSend: (
          {required recipientName,
          required recipientWallet,
          required message}) async {
        sentName = recipientName;
        sentWallet = recipientWallet;
      },
    );

    await tester.enterText(find.byType(TextFormField).first, 'visible');
    await pumpSearch(tester);
    await tester.tap(find.byType(KubusIdentityAvatar));
    await tester.pumpAndSettle();

    expect(sentName, 'Visible name');
    expect(sentWallet, 'RecipientWallet111111111111111111111111111');
  });

  testWidgets('a late answer for an older search cannot replace newer rows',
      (tester) async {
    final olderStarted = Completer<void>();
    final olderResponse = Completer<http.Response>();
    useSearchClient((request) {
      final query = request.url.queryParameters['q'];
      if (query == 'older') {
        olderStarted.complete();
        return olderResponse.future;
      }
      return Future.value(_searchResponse([
        {
          'id': 'new-person',
          'displayName': 'New person',
          'username': 'new-person',
        },
      ]));
    });
    await openSheet(tester);

    await tester.enterText(find.byType(TextFormField).first, 'older');
    await pumpSearch(tester);
    await olderStarted.future;

    await tester.enterText(find.byType(TextFormField).first, 'newer');
    await pumpSearch(tester);
    expect(find.text('New person'), findsOneWidget);

    olderResponse.complete(_searchResponse([
      {
        'id': 'old-person',
        'displayName': 'Old person',
        'username': 'old-person',
      },
    ]));
    await tester.pump();
    await tester.pump();

    expect(find.text('New person'), findsOneWidget);
    expect(find.text('Old person'), findsNothing);
  });

  testWidgets(
      'sending keeps the note still and restores it after a failed send',
      (tester) async {
    useSearchClient((_) async => _searchResponse([
          {
            'id': 'first-person',
            'displayName': 'First person',
            'username': 'first-person',
          },
          {
            'id': 'second-person',
            'displayName': 'Second person',
            'username': 'second-person',
          },
        ]));
    final sendStarted = Completer<void>();
    final finishSend = Completer<void>();
    var sendCalls = 0;
    String? sentMessage;
    await openSheet(
      tester,
      onSend: (
          {required recipientName,
          required recipientWallet,
          required message}) async {
        sendCalls++;
        sentMessage = message;
        sendStarted.complete();
        await finishSend.future;
      },
    );

    final l10n =
        AppLocalizations.of(tester.element(find.byType(ShareMessageSheet)))!;
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'person');
    await tester.enterText(fields.last, 'The note before sending.');
    await pumpSearch(tester);
    await tester.tap(find.text('First person'));
    await sendStarted.future;
    await tester.pump();

    expect(find.text(l10n.supportFormSending), findsOneWidget);
    await tester.tap(fields.last, warnIfMissed: false);
    await tester.enterText(fields.last, 'A late note edit.');
    await tester.tap(find.text('Second person'));
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    expect(sendCalls, 1);
    expect(find.text(l10n.shareMessageTitle), findsOneWidget);
    expect(sentMessage, 'The note before sending.');
    expect(tester.widget<TextFormField>(fields.last).controller!.text,
        'The note before sending.');

    finishSend.completeError(StateError('send failed'));
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(l10n.supportFormSending), findsNothing);
    expect(find.byType(ShareMessageSheet), findsOneWidget);
    expect(tester.widget<TextFormField>(fields.last).controller!.text,
        'The note before sending.');
    await tester.tap(fields.last);
    await tester.pump();
    await tester.enterText(fields.last, 'Editable after failure.');
    expect(tester.widget<TextFormField>(fields.last).controller!.text,
        'Editable after failure.');
  });

  testWidgets('320 px at 200 percent keeps the note above the keyboard',
      (tester) async {
    await openSheet(
      tester,
      width: 320,
      height: 844,
      textScaler: const TextScaler.linear(2),
      keyboardInset: 280,
    );

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));
    await tester.tap(fields.first);
    await tester.pump();

    // Writing in the note brings it above the keyboard.
    await tester.showKeyboard(fields.last);
    await tester.pumpAndSettle();

    final note = tester.getRect(fields.last);
    expect(note.bottom, lessThanOrEqualTo(844 - 280));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the family sheet uses its dark ground', (tester) async {
    await openSheet(tester, dark: true);

    final sheet = tester.widget<Material>(
      find.byKey(const ValueKey('kubus_sheet')),
    );
    expect(sheet.color, KubusFamilyColors.dark.ground);
  });
}

http.Response _searchResponse(List<Map<String, Object?>> profiles) =>
    http.Response(
      jsonEncode({
        'success': true,
        'results': {'profiles': profiles},
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
