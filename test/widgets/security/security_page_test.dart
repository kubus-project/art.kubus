import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/security/security_hub_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/security_page_fixture.dart';

/// The wallet's security page: one word, the one thing that is missing and the
/// action that mends it, and three groups of ruled rows. Every value is made up.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<List<String>> open(
    WidgetTester tester,
    SecurityWallet wallet, {
    Size size = const Size(390, 844),
    Locale locale = const Locale('en'),
    double textScale = 1,
    SecurityHubMode mode = SecurityHubMode.manage,
    SecuritySignedIn? profile,
  }) async {
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: size,
      locale: locale,
      textScale: textScale,
      profileProvider: profile ?? SecuritySignedIn(),
      extraProviders: [
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<SecurityGateProvider>(
            create: (_) => securityGate()),
      ],
      child: SecurityHubScreen(mode: mode),
    );
    await frames(tester);
    FlutterError.onError = prior;
    return errors;
  }

  String lead(WidgetTester tester) => tester
      .widgetList<Text>(find.descendant(
          of: find.byKey(const ValueKey('security-lead')),
          matching: find.byType(Text)))
      .first
      .data!;

  Future<void> reach(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200,
        scrollable: find.byType(Scrollable).first);
    expect(finder, findsOneWidget);
  }

  for (final locale in const [Locale('en'), Locale('sl')]) {
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets(
            'builds with every group at ${size.width.toInt()} '
            '${locale.languageCode} x$scale', (tester) async {
          final l10n = lookupAppLocalizations(locale);
          final errors = await open(
              tester,
              SecurityWallet(
                  pin: true,
                  backup: true,
                  passkeys: [securityRecoveryPasskey()]),
              size: size,
              locale: locale,
              textScale: scale);
          expect(find.byType(KubusSquareTitle), findsOneWidget);
          expect(
              tester
                  .widget<KubusSquareTitle>(find.byType(KubusSquareTitle))
                  .title,
              l10n.securityPageTitle);
          expect(find.byKey(const Key('page_back')).evaluate().length,
              lessThanOrEqualTo(1));
          for (final text in [
            l10n.securityGroupWallet,
            l10n.securityGroupAccountPasskeys,
            l10n.securityGroupThisDevice,
            l10n.settingsAutoLockTileTitle,
            l10n.settingsDangerZoneSectionTitle,
            l10n.securityHubDeleteBackupAction,
          ]) {
            await reach(tester, find.text(text));
          }
          expect(errors, isEmpty);
        });
      }
    }
  }

  testWidgets('one missing thing is named, the phrase before the backup',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await open(tester, SecurityWallet(phraseDue: true));
    expect(lead(tester), l10n.securityLeadPhraseNotSaved);
    expect(find.text(l10n.securityLeadSavePhrase), findsOneWidget);
    expect(find.text(l10n.securityLeadMakeBackup), findsNothing);
    expect(find.text(l10n.securityLeadSetPin), findsNothing);
  });

  testWidgets('then the backup, then the PIN', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await open(tester, SecurityWallet());
    expect(lead(tester), l10n.securityLeadNoBackup);
    await tester.pumpWidget(const SizedBox());
    await open(tester, SecurityWallet(backup: true));
    expect(lead(tester), l10n.securityLeadNoPin);
  });

  testWidgets('nothing missing has no ink action', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await open(tester, SecurityWallet(pin: true, backup: true));
    expect(lead(tester), l10n.securityLeadNothingMissing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('an unread state is said once and never called missing or safe',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final wallet = SecurityWallet(pinReadFails: true);
    await open(tester, wallet);
    expect(find.text(l10n.securityHubWalletSecurityStatusRefreshFailed),
        findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    for (final claim in [
      l10n.securityLeadNothingMissing,
      l10n.securityLeadNoPin,
      l10n.securityLeadNoBackup,
      l10n.securityLeadPhraseNotSaved,
      l10n.securityStateNoPin,
      l10n.securityHubNoRecoveryPhraseActionRequired,
    ]) {
      expect(find.text(claim), findsNothing, reason: claim);
    }
    final reads = wallet.reads;
    await tester.tap(find.text(l10n.commonRetry));
    await frames(tester);
    expect(wallet.reads, greaterThan(reads));
  });

  testWidgets(
      'an unreadable PIN store does not keep the backup from being read',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final wallet = SecurityWallet(pinReadFails: true, backup: true);
    await open(tester, wallet, size: const Size(1440, 2400));
    expect(wallet.backupReads, 1);
    expect(find.text(l10n.securityHubDeleteBackupAction), findsOneWidget);
    expect(find.text(l10n.securityStateNotRead), findsWidgets);
  });

  testWidgets('an unread backup is never offered as a missing one',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await open(tester, SecurityWallet(pin: true)..backupReadFails = true,
        size: const Size(1440, 2400));
    expect(find.text(l10n.securityStateNotRead), findsWidgets);
    expect(
        find.text(l10n.walletBackupProtectionCreateBackupAction), findsNothing);
    expect(find.text(l10n.securityHubSetUpBackupFirst), findsNothing);
    expect(find.text(l10n.securityLeadNothingMissing), findsNothing);
  });

  testWidgets('a passkey that cannot open the backup is not "nothing missing"',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    // The fixture's passkey was never finished: it has no wrapping algorithm.
    await open(
        tester,
        SecurityWallet(
            pin: true, backup: true, passkeys: [securityRecoveryPasskey()]),
        size: const Size(1440, 2400));
    expect(find.text(l10n.securityHubWalletRecoveryPasskeyUnfinished),
        findsOneWidget);
    expect(find.text(l10n.securityLeadNothingMissing), findsNothing);
  });

  testWidgets('a PIN without an account on the device locks nothing',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'requirePin': true,
      'autoLockTime': '5 minutes',
      'autoLockSeconds': 300,
    });
    await open(tester, SecurityWallet(pin: true, backup: true),
        size: const Size(1440, 2400));
    expect(find.text(l10n.securityStateAutoLockOff), findsOneWidget);
  });

  testWidgets('a profile that arrives after the page has its passkeys read',
      (tester) async {
    final wallet = SecurityWallet();
    final profile = SecuritySignedIn(signedIn: false);
    await open(tester, wallet, profile: profile);
    expect(wallet.passkeyReads, 0);
    profile.arrive();
    await frames(tester);
    expect(wallet.passkeyReads,
        AppConfig.isFeatureEnabled('walletBackupPasskeyWeb') ? 1 : 0);
    expect(wallet.reads, 2);
  });

  testWidgets('a PIN typed for one wallet is not offered to the next',
      (tester) async {
    for (final replaced in const [true, false]) {
      await tester.pumpWidget(const SizedBox());
      final wallet = SecurityWallet()
        ..address = replaced ? securityWalletAddress : '';
      await open(tester, wallet, mode: SecurityHubMode.requiredSetup);
      await tester.enterText(find.byType(TextField).first, '123456');
      wallet.moveTo('9ZgP1dXwz9anotherWallet22222222222222222222');
      await frames(tester);
      expect(find.text('123456'), replaced ? findsNothing : findsOneWidget);
    }
  });

  testWidgets('the PIN sheet closes when the wallet is replaced',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final wallet = SecurityWallet(backup: true);
    await open(tester, wallet, size: const Size(1440, 2400));
    await tester.tap(find.text(l10n.securityLeadSetPin));
    await frames(tester);
    expect(find.text(l10n.securityHubSavePin), findsOneWidget);
    wallet.moveTo('9ZgP1dXwz9anotherWallet22222222222222222222');
    await frames(tester);
    expect(find.text(l10n.securityHubSavePin), findsNothing);
    expect(find.byType(SecurityHubScreen), findsOneWidget);
  });

  testWidgets('without a PIN the page does not say that the app locks',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await open(tester, SecurityWallet(backup: true),
        size: const Size(1440, 2400));
    expect(find.text(l10n.securityStateAutoLockOff), findsOneWidget);
    expect(find.text(l10n.settingsAutoLockNotSignOutHint), findsNothing);
  });

  testWidgets(
      'a backup is deleted for the wallet that was asked about, or not at all',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final moves in const [false, true]) {
      await tester.pumpWidget(const SizedBox());
      final wallet = SecurityWallet(backup: true);
      await open(tester, wallet, size: const Size(1440, 2400));
      await tester.tap(find.text(l10n.securityHubDeleteBackupAction));
      await frames(tester);
      if (moves) wallet.moveTo('9ZgP1dXwz9anotherWallet22222222222222222222');
      await frames(tester);
      await tester.tap(find.descendant(
          of: find.byType(KubusAlertDialog),
          matching:
              find.text(l10n.walletBackupProtectionDeleteBackupAction).last));
      await frames(tester);
      expect(wallet.deletedBackups,
          moves ? isEmpty : <String?>[securityWalletAddress]);
      await tester.pump(const Duration(seconds: 6));
    }
  });

  testWidgets('a PIN that does not match is said after the sheet has closed',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await open(tester, SecurityWallet(backup: true),
        size: const Size(1440, 2400));
    await tester.tap(find.text(l10n.securityLeadSetPin));
    await frames(tester);
    final fields = find.descendant(
        of: find.byType(KubusAlertDialog), matching: find.byType(TextField));
    await tester.enterText(fields.first, '123456');
    await tester.enterText(fields.last, '654321');
    await tester.tap(find.text(l10n.securityHubSavePin));
    await frames(tester);
    expect(find.text(l10n.settingsPinMismatchError), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  test('the page draws with family parts only', () {
    for (final path in const [
      'lib/widgets/security/security_hub_view.dart',
      'lib/widgets/security/security_method_row.dart',
      'lib/widgets/security/security_danger_zone.dart',
      'lib/screens/security/security_hub_screen.dart',
    ]) {
      final source = File(path).readAsStringSync();
      for (final banned in const ['Icons.', 'Glass(', 'Gradient', 'Pill(']) {
        expect(source.contains(banned), isFalse, reason: '$path: $banned');
      }
    }
  });
}
