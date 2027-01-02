import 'dart:async';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/account_data_export_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/widgets/account_data_export_dialog.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/security/recent_sign_in_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/two_factor_answers.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';

class _FakeExport extends AccountDataExportService {
  _FakeExport(this.outcome, {this.gate}) : super(fetch: () async => [1]);

  final AccountDataExportOutcome outcome;
  final Completer<void>? gate;
  int runs = 0;
  Rect? lastShareOrigin;

  @override
  Future<AccountDataExportOutcome> run({Rect? shareOrigin}) async {
    runs += 1;
    lastShareOrigin = shareOrigin;
    await gate?.future;
    return outcome;
  }
}

Future<void> _open(
  WidgetTester tester,
  AccountDataExportService service, {
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => showAccountDataExportDialog(
              context,
              service: service,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  late AppLocalizations en;
  late AppLocalizations sl;

  setUp(() async {
    en = await AppLocalizations.delegate.load(const Locale('en'));
    sl = await AppLocalizations.delegate.load(const Locale('sl'));
  });

  testWidgets('the dialog says what the file contains and what it leaves out',
      (tester) async {
    await _open(tester, _FakeExport(AccountDataExportOutcome.saved));

    expect(find.text(en.settingsExportDataDialogTitle), findsOneWidget);
    expect(find.text(en.settingsExportDataDialogBody), findsOneWidget);
    expect(en.settingsExportDataDialogBody, contains('Passwords'));
    expect(find.text(en.settingsExportDownloadButton), findsOneWidget);
    expect(find.text(en.commonCancel), findsOneWidget);
  });

  testWidgets('Download runs the export once and then reports the file ready',
      (tester) async {
    final service = _FakeExport(AccountDataExportOutcome.saved);
    await _open(tester, service);

    await tester.tap(find.text(en.settingsExportDownloadButton));
    await tester.pumpAndSettle();

    expect(service.runs, 1);
    expect(find.text(en.settingsExportReady), findsOneWidget);
    expect(find.text(en.commonClose), findsOneWidget);
  });

  testWidgets('Back drops a successful export before delivery', (tester) async {
    AccountSessionFixture.start(accountId: 'sample');
    addTearDown(AccountSessionFixture.end);
    final response = Completer<List<int>>();
    var delivered = 0;
    await _open(
        tester,
        AccountDataExportService(
          fetch: () => response.future,
          deliver: (_, __) async => delivered++,
        ));
    await tester.tap(find.text(en.settingsExportDownloadButton));
    await tester.pump();
    expect(find.text(en.settingsExportPreparing), findsOneWidget);
    await tester.binding.handlePopRoute();
    response.complete([1]);
    await tester.pumpAndSettle();
    expect(find.text(en.settingsExportDataDialogTitle), findsNothing);
    expect(delivered, 0);
  });

  testWidgets('closing the share sheet leaves Download on offer',
      (tester) async {
    AccountSessionFixture.start(accountId: 'sample');
    addTearDown(AccountSessionFixture.end);
    await _open(
        tester,
        AccountDataExportService(
          fetch: () async => [1],
          share: (_) async =>
              const ShareResult('', ShareResultStatus.dismissed),
        ));
    await tester.tap(find.text(en.settingsExportDownloadButton));
    await tester.pumpAndSettle();

    expect(find.text(en.settingsExportReady), findsNothing);
    expect(find.text(en.settingsExportDownloadButton), findsOneWidget);
  });

  testWidgets('while the export runs the buttons are off and progress shows',
      (tester) async {
    final gate = Completer<void>();
    final service = _FakeExport(AccountDataExportOutcome.saved, gate: gate);
    await _open(tester, service);

    await tester.tap(find.text(en.settingsExportDownloadButton));
    await tester.pump();

    expect(find.text(en.settingsExportPreparing), findsOneWidget);
    expect(find.byType(InlineLoading), findsOneWidget);
    await tester.tap(find.text(en.settingsExportDownloadButton),
        warnIfMissed: false);
    await tester.pump();
    expect(service.runs, 1, reason: 'a second tap must not start another');

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text(en.settingsExportReady), findsOneWidget);
  });

  testWidgets('each failure shows its own message and keeps the dialog open',
      (tester) async {
    final cases = <AccountDataExportOutcome, String Function(AppLocalizations)>{
      AccountDataExportOutcome.signInRequired: (l) =>
          l.settingsExportSignInRequired,
      AccountDataExportOutcome.tooManyRequests: (l) =>
          l.settingsExportTooManyRequests,
      AccountDataExportOutcome.failed: (l) => l.settingsExportFailed,
    };
    for (final entry in cases.entries) {
      await _open(tester, _FakeExport(entry.key));
      await tester.tap(find.text(en.settingsExportDownloadButton));
      await tester.pumpAndSettle();

      expect(find.text(entry.value(en)), findsOneWidget,
          reason: '${entry.key}');
      expect(find.text(en.settingsExportReady), findsNothing);
      // R68: the shared inline error, directly above the actions.
      expect(
          find.ancestor(
              of: find.text(entry.value(en)),
              matching: find.byType(KubusProblemLine)),
          findsOneWidget,
          reason: '${entry.key}');
      // The user can try again.
      expect(find.text(en.settingsExportDownloadButton), findsOneWidget);

      await tester.tap(find.text(en.commonCancel));
      await tester.pumpAndSettle();
    }
  });

  for (final confirmed in [true, false]) {
    testWidgets(
        'an old sign-in is confirmed before the file is made '
        '(confirmed: $confirmed)', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'secure_account_email': 'person@example.test',
        'secure_account_status_cache_v1': confirmationStatus(),
      });
      installEmptySecureStorage();
      DeviceIdentityService.instance = DeviceIdentityService();
      AccountSessionFixture.start(accountId: 'sample');
      addTearDown(AccountSessionFixture.end);
      final api = BackendApiService();
      var reads = 0;
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/account/data-export') {
          return ++reads == 1
              ? reauthRequired()
              : jsonAnswer(200, {'success': true});
        }
        if (request.url.path == '/api/auth/login/email') {
          return jsonAnswer(200, {
            'success': true,
            'data': {
              'token': AccountSessionFixture.jwt(accountId: 'sample'),
              'user': {'id': 'sample'},
            },
          });
        }
        return jsonAnswer(404, {'success': false});
      }));
      var delivered = 0;
      await _open(
          tester,
          AccountDataExportService(
              fetch: api.fetchAccountDataExport,
              deliver: (_, __) async => delivered++));
      await tester.tap(find.text(en.settingsExportDownloadButton));

      if (confirmed) {
        await confirmWithPassword(tester);
        expect(delivered, 1);
        expect(find.text(en.settingsExportReady), findsOneWidget);
        return;
      }
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final sheet = find.byType(RecentSignInSheet);
      final cancel =
          find.descendant(of: sheet, matching: find.text(en.commonCancel));
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(sheet, findsNothing);
      expect(reads, 1);
      expect(delivered, 0);
      // Ready to try again, with no false alarm.
      expect(find.byType(KubusProblemLine), findsNothing);
      expect(find.byType(InlineLoading), findsNothing);
    });
  }

  testWidgets('an account that leaves during the confirmed retry gets no file',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'secure_account_email': 'person@example.test',
      'secure_account_status_cache_v1': confirmationStatus(),
    });
    installEmptySecureStorage();
    DeviceIdentityService.instance = DeviceIdentityService();
    AccountSessionFixture.start(accountId: 'sample');
    addTearDown(AccountSessionFixture.end);
    final api = BackendApiService();
    // A write left by an earlier test belongs to that test's fake clock.
    api.resetCredentialStoreForTesting();
    final second = Completer<List<int>>();
    var reads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/auth/login/email') {
        return jsonAnswer(200, {
          'success': true,
          'data': {
            'token': AccountSessionFixture.jwt(accountId: 'sample'),
            'user': {'id': 'sample'},
          },
        });
      }
      return jsonAnswer(404, {'success': false});
    }));
    var delivered = 0;
    await _open(
        tester,
        AccountDataExportService(
            fetch: () async {
              if (++reads == 1) {
                throw const BackendApiRequestException(
                    statusCode: 401,
                    path: '/api/account/data-export',
                    body: '{"errorCode":"REAUTH_REQUIRED"}');
              }
              return second.future;
            },
            deliver: (_, __) async => delivered++));
    await tester.tap(find.text(en.settingsExportDownloadButton));
    await confirmWithPassword(tester);
    expect(reads, 2);

    AccountSessionFixture.end();
    AccountIdentity.notifyListenersChanged();
    second.complete([123, 125]);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(delivered, 0);
    expect(find.text(en.settingsExportDataDialogTitle), findsNothing);
  });

  for (final language in ['en', 'sl']) {
    testWidgets(
        'a too large export names support and offers no retry '
        '($language)', (tester) async {
      final l = language == 'en' ? en : sl;
      await _open(tester, _FakeExport(AccountDataExportOutcome.tooLarge),
          locale: Locale(language));
      await tester.tap(find.text(l.settingsExportDownloadButton));
      await tester.pumpAndSettle();

      expect(find.text(l.settingsExportTooLarge), findsOneWidget);
      expect(l.settingsExportTooLarge, contains('support@kubus.site'));
      expect(find.text(l.settingsExportDownloadButton), findsNothing);
      expect(find.text(l.settingsExportButton), findsOneWidget);
      expect(find.text(l.commonClose), findsOneWidget);
    });
  }

  testWidgets('the Slovenian dialog uses the Slovenian strings',
      (tester) async {
    await _open(tester, _FakeExport(AccountDataExportOutcome.saved),
        locale: const Locale('sl'));

    expect(find.text(sl.settingsExportDataDialogTitle), findsOneWidget);
    expect(find.text(sl.settingsExportDownloadButton), findsOneWidget);
    expect(sl.settingsExportDataDialogTitle,
        isNot(en.settingsExportDataDialogTitle));
    expect(sl.settingsExportFailed, contains('support@kubus.site'));
  });

  testWidgets('opening the dialog fetches nothing', (tester) async {
    final service = _FakeExport(AccountDataExportOutcome.saved);
    await _open(tester, service);
    expect(service.runs, 0);
  });

  test('the delivered bytes are not altered on the way to the platform',
      () async {
    Uint8List? seen;
    final service = AccountDataExportService(
      fetch: () async => [123, 125],
      deliver: (bytes, _) async => seen = bytes,
      clock: () => DateTime.utc(2026, 1, 2),
    );
    expect(await service.run(), AccountDataExportOutcome.saved);
    expect(seen, orderedEquals([123, 125]));
  });
  testWidgets('Download anchors the share popover on the button (iPad)',
      (tester) async {
    final service = _FakeExport(AccountDataExportOutcome.saved);
    await _open(tester, service);

    final button = tester.getRect(find
        .ancestor(
            of: find.text(en.settingsExportDownloadButton),
            matching: find.byType(ElevatedButton))
        .first);
    await tester.tap(find.text(en.settingsExportDownloadButton));
    await tester.pumpAndSettle();

    expect(service.lastShareOrigin, isNotNull);
    expect(service.lastShareOrigin, button);
    expect(service.lastShareOrigin!.isEmpty, isFalse);
  });
}
