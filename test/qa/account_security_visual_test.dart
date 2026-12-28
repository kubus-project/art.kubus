import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/providers/account_passkey_provider.dart';
import 'package:art_kubus/services/account_passkey_management.dart';
import 'package:art_kubus/services/passkey_protection_service.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/config/config.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/account_security_answers.dart';
import '../support/qa_font_loader.dart';
import '../support/settings_fixture.dart';
import '../support/settings_navigation.dart';

Map<String, dynamic> _response({
  String lifetime = 'standard',
  String? pendingFrom,
}) =>
    <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'capabilities': <String, dynamic>{'sessionControls': true},
        'sessions': <String, dynamic>{
          'lifetime': lifetime,
          'options': <String>['standard', '1d'],
          'pendingLifetime': pendingFrom == null ? null : 'standard',
          'pendingFrom': pendingFrom,
          'signedOutEverywhereAt': null,
        },
      },
    };

Future<void> _pumpPage(
  WidgetTester tester, {
  required Size size,
  required String language,
  required bool dark,
  required String state,
}) async {
  final security = AccountSecurityProvider(
    fetch: () async {
      if (state == 'failure') {
        throw const AccountSecurityHttpException(503);
      }
      if (state == 'waiting') {
        return _response(
          lifetime: '1d',
          pendingFrom: DateTime.utc(2026, 12, 24).toIso8601String(),
        );
      }
      if (state == 'choice') return _response(lifetime: '1d');
      return _response();
    },
    updateLifetime: (_) async {},
    signOutEverywhere: () async {},
  )..bindAccount(accountId: 'sample', isSignedIn: true, hasAccountToken: true);
  addTearDown(security.dispose);

  AccountPasskeyProvider? passkeys;
  if (state == 'passkeys-none' || state == 'passkeys-two' || state == 'store') {
    final list = state == 'passkeys-two'
        ? <AccountPasskey>[
            AccountPasskey(
              id: 'key-1',
              credentialId: 'credential-1',
              deviceLabel: 'This phone',
              purpose: 'account_sign_in',
              createdAt: DateTime.utc(2026, 12, 10),
            ),
            AccountPasskey(
              id: 'key-2',
              credentialId: 'credential-2',
              deviceLabel: 'Laptop',
              purpose: 'account_sign_in',
              createdAt: DateTime.utc(2026, 11, 20),
            ),
          ]
        : <AccountPasskey>[];
    passkeys = AccountPasskeyProvider(
      management: AccountPasskeyManagement(
        supportedOverride: true,
        statusOverride: () async => AccountPasskeyStatus(
          passkeys: list,
          accountSignInReady: list.isNotEmpty,
        ),
      ),
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(passkeys.dispose);
  }

  await settingsFixture(
    tester,
    size,
    language: language,
    dark: dark,
    walletOnly: state == 'store',
    email: state != 'store',
    accountSecurityProvider: security,
    accountPasskeyProvider: passkeys,
  );
  await openSetting(
    tester,
    size.width >= 1024
        ? 'desktop_settings_sidebar_item_3'
        : 'settings_row_security',
  );
  await tester.pump(const Duration(milliseconds: 400));
}

/// The rows the account security answer brings besides the session controls.
const _dataStates = <String>[
  'emails-on',
  'emails-off',
  'emails-stopping',
  'emails-no-email',
  'activity-row',
  'activity-choice',
  'activity-choice-end',
  'activity-question',
  'activity-waiting',
  'activity-too-many',
];

Future<void> _pumpData(
  WidgetTester tester, {
  required Size size,
  required String language,
  required bool dark,
  required String state,
}) async {
  final emails = state.startsWith('emails');
  final noEmail = state == 'emails-no-email';
  final waiting = state == 'activity-waiting';
  final security = AccountSecurityProvider(
    fetch: () async => accountSecurityAnswer(
      sessions: sessionsBlock(),
      signInNotices: noticesBlock(
        enabled: state == 'emails-on' || !emails,
        available: !noEmail,
        stopsAt: state == 'emails-stopping'
            ? DateTime.utc(2026, 12, 24, 12).toIso8601String()
            : null,
      ),
      activityRetention: retentionBlock(
        days: waiting ? 90 : 365,
        effectiveFrom:
            waiting ? DateTime.utc(2026, 12, 24, 12).toIso8601String() : null,
        lastAppliedAt: DateTime.utc(2026, 12, 20, 12).toIso8601String(),
      ),
    ),
    updateActivityRetention: (_) async =>
        throw const AccountSecurityHttpException(429),
  )..bindAccount(accountId: 'sample', isSignedIn: true, hasAccountToken: true);
  addTearDown(security.dispose);
  await settingsFixture(
    tester,
    size,
    language: language,
    dark: dark,
    email: !noEmail,
    verified: !noEmail,
    accountSecurityProvider: security,
  );
  final wide = size.width >= 1024;
  await openSetting(
    tester,
    emails
        ? (wide ? 'desktop_settings_sidebar_item_3' : 'settings_row_security')
        : (wide
            ? 'desktop_settings_sidebar_item_4'
            : 'settings_tile_privacy_settings'),
  );
  await tester.pump(const Duration(milliseconds: 400));
  final l10n =
      AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
  final row = find.text(emails
      ? l10n.securityHubSignInEmailsTitle
      : l10n.settingsActivityHistoryTitle);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  if (emails || state == 'activity-row' || waiting) return;

  await tester.tap(row);
  await tester.pumpAndSettle();
  if (state == 'activity-choice') return;
  if (state == 'activity-choice-end') {
    await tester.ensureVisible(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    return;
  }
  final option = find.descendant(
    of: find.byKey(const Key('settings_choice')),
    matching: find.text(l10n.settingsActivityHistory3Months),
  );
  await tester.ensureVisible(option);
  await tester.tap(option);
  await tester.pumpAndSettle();
  if (state == 'activity-question') return;
  await tester.tap(find.text(l10n.settingsActivityHistoryConfirmAction));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(l10n.settingsActivityHistoryTooMany));
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String path) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(frameKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final output = Platform.environment['KUBUS_VISUAL_OUT'];
  if (output == null || output.trim().isEmpty) {
    test('account security visual frames', () {},
        skip: 'Set KUBUS_VISUAL_OUT to write visual frames.');
    return;
  }

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(output).createSync(recursive: true);
  });

  for (final width in [390.0, 1440.0]) {
    for (final dark in [false, true]) {
      for (final language in ['en', 'sl']) {
        for (final state in _dataStates) {
          final name =
              'account-security-${width.toInt()}-${dark ? 'dark' : 'light'}-$language-$state';
          testWidgets(name, (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = Size(width, 900);
            addTearDown(tester.view.reset);
            await _pumpData(
              tester,
              size: Size(width, 900),
              language: language,
              dark: dark,
              state: state,
            );
            expect(tester.takeException(), isNull, reason: name);
            await _capture(tester, '$output/$name.png');
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          });
        }
      }
    }
  }

  for (final width in [390.0, 1024.0, 1440.0, 2400.0]) {
    for (final dark in [false, true]) {
      for (final language in ['en', 'sl']) {
        final states = <String>[
          'page',
          'choice',
          'waiting',
          'question',
          'sign-out-question',
          'failure',
          'passkeys-none',
          'passkeys-two',
        ];
        if (!AppConfig.isFeatureEnabled('web3')) states.add('store');
        for (final state in states) {
          final name =
              'account-security-${width.toInt()}-${dark ? 'dark' : 'light'}-$language-$state';
          testWidgets(name, (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = Size(width, 900);
            addTearDown(tester.view.reset);
            await _pumpPage(
              tester,
              size: Size(width, 900),
              language: language,
              dark: dark,
              state: state,
            );
            final l10n = AppLocalizations.of(
              tester.element(find.byType(SettingsScreen)),
            )!;

            if (state == 'choice') {
              await tester.tap(find.text(l10n.securityHubSignInLengthTitle));
              await tester.pumpAndSettle();
              expect(
                find.textContaining(
                    l10n.securityHubSignInLengthStandardChangeHint),
                findsOneWidget,
              );
            } else if (state == 'question') {
              await tester.tap(find.text(l10n.securityHubSignInLengthTitle));
              await tester.pumpAndSettle();
              await tester.tap(find.text(l10n.securityHubSignInLength1Day));
              await tester.pumpAndSettle();
            } else if (state == 'sign-out-question') {
              await tester
                  .tap(find.text(l10n.securityHubSignOutEverywhereAction));
              await tester.pumpAndSettle();
            } else if (state == 'passkeys-none' || state == 'passkeys-two') {
              final row = find.text(l10n.settingsPagePasskeys);
              await tester.ensureVisible(row);
              await tester.tap(row);
              await tester.pumpAndSettle();
            }
            await tester.pump();
            if (state == 'store') {
              final copy = tester
                  .widgetList<Text>(find.byType(Text))
                  .map((text) => text.data ?? '')
                  .join(' ')
                  .toLowerCase();
              expect(copy, isNot(contains('web3')));
              expect(copy, isNot(contains('wallet')));
            }
            expect(tester.takeException(), isNull, reason: name);
            await _capture(tester, '$output/$name.png');
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          });
        }
      }
    }
  }
}
