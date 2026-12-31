import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/settings/blocked_people_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/block_server.dart';

const _account = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _person = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';
const _hidden = '2d3e4f5a-6b7c-4d9e-8f1a-2b3c4d5e6f70';

void main() {
  late FakeBlockServer server;

  setUp(() {
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    server = FakeBlockServer()
      ..know(userId: _person)
      ..know(userId: _hidden);
    server.accounts[_person]!.addAll(<String, Object?>{
      'username': 'quick.offer',
      'displayName': 'Quick Offer',
      'blockedAt': '2026-12-21T10:00:00.000Z',
    });
    BackendApiService().setHttpClient(MockClient((request) async =>
        server.answer(request) ??
        http.Response('{"success":true,"data":[]}', 200)));
  });

  tearDown(() {
    AccountSessionFixture.end();
    AccountIdentity.resetForTesting();
    BlockListService().setReadAccountSetOverrideForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  Future<AppLocalizations> pump(WidgetTester tester,
      {String language = 'en', double width = 460}) async {
    AccountSessionFixture.start(accountId: _account);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(width: width, child: const BlockedPeopleSettings()),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return AppLocalizations.of(
        tester.element(find.byType(BlockedPeopleSettings)))!;
  }

  testWidgets('a block can be taken back after its message is gone',
      (tester) async {
    server.entriesOf(_account).addAll(<Map<String, Object?>>[
      server.accounts[_person]!,
      server.accounts[_hidden]!,
    ]);
    final l10n = await pump(tester);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Quick Offer'), findsNothing);

    await tester.tap(find.text(l10n.settingsBlockedPeopleTitle));
    await tester.pumpAndSettle();
    expect(find.text('Quick Offer'), findsOneWidget);
    expect(find.text('Blocked on 21 Dec 2026'), findsOneWidget);
    // The server hides the name of a private profile.
    expect(find.text(l10n.commonUnnamed), findsOneWidget);

    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('blocked_$_person')),
      matching: find.text(l10n.settingsBlockedPeopleUnblock),
    ));
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsBlockedPeopleUnblocked('Quick Offer')),
        findsOneWidget);
    expect(find.text('Quick Offer'), findsNothing);
    expect(find.text(l10n.commonUnnamed), findsOneWidget);
    expect(server.entriesOf(_account), hasLength(1));
    expect(BlockListService().currentlyBlocks(accountId: _person), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unblock the server refuses keeps the person on the list',
      (tester) async {
    server.entriesOf(_account).add(server.accounts[_person]!);
    final l10n = await pump(tester);
    await tester.tap(find.text(l10n.settingsBlockedPeopleTitle));
    await tester.pumpAndSettle();
    server.failing = true;
    await tester.tap(find.text(l10n.settingsBlockedPeopleUnblock));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
    expect(find.text('Quick Offer'), findsOneWidget);
  });

  testWidgets('an unread list is not an empty one, and can be read again',
      (tester) async {
    server.entriesOf(_account).add(server.accounts[_person]!);
    server.failing = true;
    final l10n = await pump(tester);
    // Nobody asked for the list yet: the row stays quiet.
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    await tester.tap(find.text(l10n.settingsBlockedPeopleTitle));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.settingsBlockedPeopleNone), findsNothing);
    server.failing = false;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('nobody blocked, on a narrow phone in Slovene', (tester) async {
    final l10n = await pump(tester, language: 'sl', width: 318);
    expect(find.text('0'), findsOneWidget);
    await tester.tap(find.text('Blokirane osebe'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsBlockedPeopleNone), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
