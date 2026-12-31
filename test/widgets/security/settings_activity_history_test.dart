import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/activity/view_history_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_security_answers.dart';
import '../../support/settings_fixture.dart';
import '../../support/settings_navigation.dart';

class _Server {
  _Server({this.days, this.effectiveFrom, this.fail});
  int? days;
  String? effectiveFrom;
  int? fail;
  bool down = false;
  final sent = <int?>[];

  AccountSecurityProvider provider() => AccountSecurityProvider(
        fetch: () async {
          if (down) throw const AccountSecurityHttpException(500);
          return accountSecurityAnswer(
              activityRetention:
                  retentionBlock(days: days, effectiveFrom: effectiveFrom));
        },
        updateActivityRetention: (value) async {
          final status = fail;
          if (status != null) throw AccountSecurityHttpException(status);
          sent.add(value);
          days = value;
          return null;
        },
      )..bindAccount(
          accountId: 'sample', isSignedIn: true, hasAccountToken: true);
}

Future<AppLocalizations> _open(
  WidgetTester tester,
  AccountSecurityProvider provider, {
  Size size = const Size(390, 844),
  bool verified = true,
  String language = 'en',
  double scale = 1,
}) async {
  addTearDown(provider.dispose);
  await settingsFixture(tester, size,
      verified: verified,
      language: language,
      scale: scale,
      accountSecurityProvider: provider);
  await openSetting(
      tester,
      size.width >= 1024
          ? 'desktop_settings_sidebar_item_4'
          : 'settings_tile_privacy_settings');
  return AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
}

Future<void> _openChoice(WidgetTester tester, AppLocalizations l) async {
  final row = find.text(l.settingsActivityHistoryTitle);
  await tester.ensureVisible(row);
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String label) async {
  final option = find.descendant(
      of: find.byKey(const Key('settings_choice')), matching: find.text(label));
  await tester.ensureVisible(option);
  await tester.tap(option);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the card explains, and a shorter time asks first',
      (tester) async {
    final server = _Server();
    final l = await _open(tester, server.provider());
    expect(find.text(l.settingsActivityHistoryKeep), findsOneWidget);

    await _openChoice(tester, l);
    for (final text in [
      l.settingsActivityHistoryCovers,
      l.settingsActivityHistoryNotCovers,
      l.settingsActivityHistoryCountsNote,
      l.settingsActivityHistoryBackups,
      '${l.settingsActivityHistoryDelayNote} '
          '${l.settingsActivityHistoryMailNote}',
    ]) {
      final note = find.text(text);
      expect(note, findsOneWidget, reason: text);
      expect(
          tester.widget<Text>(note).style!.fontSize, greaterThanOrEqualTo(15));
    }
    await _pick(tester, l.settingsActivityHistory3Months);
    expect(find.byKey(const Key('settings_confirmation')), findsOneWidget);
    expect(
        find.text(l.settingsActivityHistoryConfirmDelayBody), findsOneWidget);
    expect(find.text(l.settingsActivityHistoryConfirmBody), findsNothing);
    expect(server.sent, isEmpty);
    await tester.tap(find.text(l.settingsActivityHistoryConfirmAction));
    await tester.pumpAndSettle();

    expect(server.sent, [90]);
    expect(find.text(l.settingsActivityHistory3Months), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
        'the explanation follows the name, the value stands '
        '${scale == 1 ? 'beside' : 'under'} both', (tester) async {
      for (final (width, language) in [
        for (final width in [360.0, 390.0, 1366.0])
          for (final language in ['en', 'sl']) (width, language)
      ]) {
        final l = await _open(
          tester,
          _Server().provider(),
          size: Size(width, 1200),
          language: language,
          scale: scale,
        );
        final row = find.byKey(const Key('settings_row_activityHistory'));
        await tester.ensureVisible(row);
        final title = find.descendant(
            of: row, matching: find.text(l.settingsActivityHistoryTitle));
        final help = find.descendant(
            of: row, matching: find.text(l.settingsActivityHistorySubtitle));
        final value = find.descendant(
            of: row, matching: find.text(l.settingsActivityHistoryKeep));
        expect(title, findsOneWidget);
        expect(help, findsOneWidget);
        expect(value, findsOneWidget);
        final titleRect = tester.getRect(title);
        final helpRect = tester.getRect(help);
        final valueRect = tester.getRect(value);
        final rowRect = tester.getRect(row);
        expect(helpRect.left, closeTo(titleRect.left, 1));
        expect(helpRect.top - titleRect.bottom, lessThanOrEqualTo(10));
        if (scale == 1) {
          expect(helpRect.right, lessThanOrEqualTo(valueRect.left));
          expect(valueRect.top, lessThan(helpRect.top));
        } else {
          expect(valueRect.top, greaterThanOrEqualTo(helpRect.bottom));
          expect(valueRect.left, closeTo(titleRect.left, 1));
        }
        expect(valueRect.right, lessThanOrEqualTo(rowRect.right));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  }

  testWidgets('the question compares with the value at the tap',
      (tester) async {
    final server = _Server(days: 90);
    final provider = server.provider();
    final l = await _open(tester, provider);
    expect(find.text(l.settingsActivityHistoryGroup), findsOneWidget);
    await _openChoice(tester, l);

    // Another device makes it longer while the card is open.
    server.days = 730;
    await provider.reread();
    await tester.pumpAndSettle();
    await _pick(tester, l.settingsActivityHistory1Year);

    expect(find.byKey(const Key('settings_confirmation')), findsOneWidget);
    expect(server.sent, isEmpty);
  });

  testWidgets('a longer time and keeping everything do not ask',
      (tester) async {
    final server = _Server(days: 90);
    final l = await _open(tester, server.provider());

    for (final label in [
      l.settingsActivityHistory1Year,
      l.settingsActivityHistoryKeep,
    ]) {
      await _openChoice(tester, l);
      await _pick(tester, label);
      expect(find.byKey(const Key('settings_confirmation')), findsNothing);
    }

    expect(server.sent, [365, null]);
  });

  testWidgets('a waiting choice names the day, and no mail without an email',
      (tester) async {
    final from = DateTime.utc(2026, 12, 23, 10);
    final server = _Server(days: 90, effectiveFrom: from.toIso8601String());
    final l = await _open(tester, server.provider(), verified: false);

    expect(
        find.text(l.settingsActivityHistoryStartsAt(KubusDateFormat.range(
            from.toLocal(), null,
            locale: l.localeName)!)),
        findsOneWidget);
    await _openChoice(tester, l);
    expect(find.text(l.settingsActivityHistoryDelayNote), findsOneWidget);
    expect(
        find.textContaining(l.settingsActivityHistoryMailNote), findsNothing);
  });

  testWidgets('the fourth refusal has its own sentence', (tester) async {
    final server = _Server(days: 365, fail: 429);
    final l =
        await _open(tester, server.provider(), size: const Size(1440, 900));

    await _openChoice(tester, l);
    await _pick(tester, l.settingsActivityHistory3Months);
    await tester.tap(find.text(l.settingsActivityHistoryConfirmAction));
    await tester.pumpAndSettle();

    expect(find.text(l.settingsActivityHistoryTooMany), findsOneWidget);
    expect(find.text(l.settingsActivityHistory1Year), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the row and its Retry stay after two failed reads',
      (tester) async {
    final server = _Server(days: 365);
    final provider = server.provider();
    final l = await _open(tester, provider);

    server.down = true;
    await provider.reread();
    await tester.pumpAndSettle();
    for (var tries = 0; tries < 2; tries++) {
      final retry = find.text(l.commonRetry);
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text(l.settingsActivityHistoryTitle), findsOneWidget);
      // R69: the failed read stands alone, without the earlier value.
      expect(find.text(l.settingsActivityHistory1Year), findsNothing);
      expect(find.text(l.commonDidNotLoad), findsOneWidget);
    }

    server.down = false;
    await tester.ensureVisible(find.text(l.commonRetry));
    await tester.tap(find.text(l.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(l.commonDidNotLoad), findsNothing);
    expect(find.text(l.settingsActivityHistory1Year), findsOneWidget);
  });

  testWidgets('the card scrolls to Cancel on a small phone', (tester) async {
    final l =
        await _open(tester, _Server().provider(), size: const Size(320, 568));
    await _openChoice(tester, l);

    final cancel = find.text(l.commonCancel);
    await tester.ensureVisible(cancel);
    await tester.pumpAndSettle();
    await tester.tap(cancel);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings_choice')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('is absent without the capability', (tester) async {
    final provider = AccountSecurityProvider(
        fetch: () async => accountSecurityAnswer(sessions: sessionsBlock()))
      ..bindAccount(
          accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    final l = await _open(tester, provider);

    expect(find.text(l.settingsActivityHistoryTitle), findsNothing);
  });

  testWidgets('history on this device is cleared after the question',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'artwork_view_history_v1.guest.local': [
        jsonEncode(
            {'artworkId': 'a', 'viewedAt': DateTime.now().toIso8601String()})
      ],
    });
    final artworks = ArtworkProvider();
    addTearDown(artworks.dispose);
    // The read answers (the work is gone): a failed read offers no Clear
    // (lead ruling on finding 17).
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
        '{"success":true,"data":[]}', 200,
        headers: const {'content-type': 'application/json'})));
    await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ViewHistoryScreen())));
    await tester.pumpAndSettle();
    final l =
        AppLocalizations.of(tester.element(find.byType(ViewHistoryScreen)))!;

    await tester.ensureVisible(find.text(l.viewHistoryClearOnDevice));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.viewHistoryClearOnDevice));
    await tester.pumpAndSettle();
    expect(find.text(l.viewHistoryClearOnDeviceConfirmTitle), findsOneWidget);
    expect(artworks.viewHistoryEntries, hasLength(1));
    await tester.tap(find.descendant(
        of: find.byKey(const Key('settings_confirmation')),
        matching: find.text(l.viewHistoryClearOnDevice)));
    await tester.pumpAndSettle();

    expect(artworks.viewHistoryEntries, isEmpty);
    expect(find.text(l.viewHistoryClearOnDevice), findsNothing);
  });
}
