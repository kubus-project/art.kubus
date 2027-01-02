import 'dart:async';
import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/security/security_hub_screen.dart';
import 'package:art_kubus/services/security/pin_management.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/security_page_fixture.dart';

class _HeldPinSetupWallet extends SecurityWallet {
  _HeldPinSetupWallet() : super(biometrics: true);

  final pinWriteStarted = Completer<void>();
  final releasePinWrite = Completer<void>();
  int biometricPrompts = 0;

  @override
  Future<void> setPin(String value) async {
    if (!pinWriteStarted.isCompleted) pinWriteStarted.complete();
    await releasePinWrite.future;
    pin = true;
    notifyListeners();
  }

  @override
  Future<bool> matchesStoredPin(String value) async => pin;

  @override
  Future<bool> authenticateWithBiometrics({String? localizedReason}) async {
    biometricPrompts += 1;
    return true;
  }
}

class _HeldPinReadWallet extends SecurityWallet {
  _HeldPinReadWallet() : super(biometrics: true);

  bool holdNextRead = false;
  bool readStarted = false;
  final releaseRead = Completer<void>();
  int biometricPrompts = 0;

  @override
  Future<void> setPin(String pin) async => this.pin = true;

  @override
  Future<bool> matchesStoredPin(String pin) async => this.pin;

  @override
  Future<bool> hasPinOrThrow() async {
    if (holdNextRead) {
      holdNextRead = false;
      readStarted = true;
      await releaseRead.future;
    }
    return super.hasPinOrThrow();
  }

  @override
  Future<bool> authenticateWithBiometrics({String? localizedReason}) async {
    biometricPrompts += 1;
    return true;
  }
}

class _VerifiedGate extends SecurityGateProvider {
  @override
  Future<bool> requireSensitiveActionVerification() async => true;
}

/// The wallet's security page: one word, the one thing that is missing and the
/// action that mends it, and three groups of ruled rows. Every value is made up.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  Future<void> frames(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<List<String>> open(
    WidgetTester tester,
    SecurityWallet wallet, {
    Size size = const Size(390, 844),
    Locale locale = const Locale('en'),
    double textScale = 1,
    SecurityHubMode mode = SecurityHubMode.manage,
    SecuritySignedIn? profile,
    SecurityGateProvider? gate,
    bool deferInitialPumps = false,
  }) async {
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: size,
      locale: locale,
      textScale: textScale,
      profileProvider: profile ?? SecuritySignedIn(),
      deferInitialPumps: deferInitialPumps,
      extraProviders: [
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<SecurityGateProvider>(
            create: (_) => gate ?? securityGate()),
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

  testWidgets(
      'a wallet to be recovered has no phrase here, not "nothing to do"',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    const size = Size(1440, 2400);
    await open(tester, SecurityWallet(signer: false), size: size);
    expect(find.text(l10n.mnemonicRevealNotFound), findsOneWidget);
    expect(find.text(l10n.securityHubNoRecoveryPhraseActionRequired),
        findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester, SecurityWallet(), size: size);
    expect(find.text(l10n.mnemonicRevealNotFound), findsNothing);
    expect(find.text(l10n.securityHubNoRecoveryPhraseActionRequired),
        findsOneWidget);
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

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets(
        'backup mismatch names the phrase wallet in Settings '
        '(${locale.languageCode})', (tester) async {
      const otherWallet = 'AnotherWallet22222222222222222222222';
      final wallet = SecurityWallet()
        ..createBackupFailure =
            const WalletRecoveryPhraseWalletMismatchException(otherWallet);
      // The provider that [open] builds disposes it.
      final gate = _VerifiedGate();
      final l10n = lookupAppLocalizations(locale);
      await open(
        tester,
        wallet,
        locale: locale,
        gate: gate,
        deferInitialPumps: true,
      );

      final create = find.text(l10n.walletBackupProtectionCreateBackupAction);
      await reach(tester, create);
      expect(find.text(l10n.securityGroupWallet), findsOneWidget);
      final createButton =
          find.ancestor(of: create, matching: find.byType(TextButton));
      expect(createButton, findsOneWidget);
      expect(tester.widget<TextButton>(createButton).onPressed, isNotNull);
      await tester.ensureVisible(createButton);
      await tester.pump();
      await tester.tap(createButton);
      await frames(tester);
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), 'recovery-password-123');
      await tester.enterText(fields.at(1), 'recovery-password-123');
      await tester.tap(find.text(l10n.securityHubSaveEncryptedBackup));
      await frames(tester);

      expect(wallet.backupCreations, 1);
      expect(
        find.text(l10n.walletRecoveryPhraseBelongsToWallet(
          WalletUtils.shortAddress(otherWallet),
        )),
        findsOneWidget,
      );
      expect(
          find.text(l10n.walletBackupProtectionBackupSavedToast), findsNothing);
    },
        skip: !AppConfig.enableWeb3 ||
            !AppConfig.isFeatureEnabled('encryptedWalletBackup'));
  }

  testWidgets('a PIN without an account on the device locks nothing',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'requirePin': true,
      'autoLockTime': '5 minutes',
      'autoLockSeconds': 300,
    });
    await open(tester, SecurityWallet(pin: true, backup: true),
        size: const Size(1440, 2400),
        profile: SecuritySignedIn(signedIn: false));
    expect(find.text(l10n.securityStateAutoLockOff), findsOneWidget);
  });

  testWidgets('an unknown stored auto-lock label is shown as it is',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'requirePin': true,
      'autoLockTime': 'Future label',
      'autoLockSeconds': 300,
      'auth_onboarding_completed': true,
      'user_id': 'made-up-account',
    });
    final gate = SecurityGateProvider();
    await gate.reloadSettings();
    await open(tester, SecurityWallet(pin: true, backup: true),
        size: const Size(1440, 2400), gate: gate);
    expect(find.text('Future label'), findsOneWidget);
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

  testWidgets('Enable waits for a successful first PIN before biometrics',
      (tester) async {
    PinManagement.resetQueueForTesting();
    final l10n = lookupAppLocalizations(const Locale('en'));
    final wallet = _HeldPinSetupWallet();
    await open(tester, wallet, size: const Size(1440, 2400));
    final enable = find.text(l10n.commonEnable);
    await reach(tester, enable);
    await tester.tap(enable);
    await frames(tester);
    final fields = find.descendant(
        of: find.byType(KubusAlertDialog), matching: find.byType(TextField));
    await tester.enterText(fields.first, '123456');
    await tester.enterText(fields.last, '123456');
    await tester.tap(find.text(l10n.securityHubSavePin));
    await frames(tester);
    for (var i = 0; i < 12 && !wallet.pinWriteStarted.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(wallet.pinWriteStarted.isCompleted, isTrue);
    expect(wallet.biometricPrompts, 0);

    wallet.releasePinWrite.complete();
    for (var i = 0; i < 24 && wallet.biometricPrompts == 0; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final prefs = await SharedPreferences.getInstance();
    expect(wallet.biometricPrompts, 1);
    expect(prefs.getBool('biometricAuth'), isTrue);
    expect(prefs.getBool('useBiometricsOnUnlock'), isTrue);
  });

  testWidgets(
      'Enable does not continue after the hub is popped during PIN read',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final wallet = _HeldPinReadWallet();
    await open(tester, wallet, size: const Size(1440, 2400));
    wallet.holdNextRead = true;
    await tester.ensureVisible(find.text(l10n.commonEnable));
    await tester.tap(find.text(l10n.commonEnable));
    for (var i = 0; i < 12 && !wallet.readStarted; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(wallet.readStarted, isTrue);

    await tester.pumpWidget(const SizedBox());
    wallet.releaseRead.complete();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('two Enable taps during the PIN read open one PIN sheet',
      (tester) async {
    PinManagement.resetQueueForTesting();
    final l10n = lookupAppLocalizations(const Locale('en'));
    final wallet = _HeldPinReadWallet();
    await open(tester, wallet, size: const Size(1440, 2400));
    wallet.holdNextRead = true;
    final enable = find.text(l10n.commonEnable);
    await tester.ensureVisible(enable);
    await tester.tap(enable);
    for (var i = 0; i < 12 && !wallet.readStarted; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(wallet.readStarted, isTrue);

    await tester.tap(enable);
    await tester.pump();
    wallet.releaseRead.complete();
    await frames(tester);
    expect(find.byType(KubusAlertDialog), findsOneWidget);

    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(find.byType(KubusAlertDialog), findsNothing);
    expect(wallet.biometricPrompts, 0);
  });

  // Review 1I, 3: Enable and Skip answer one question, and each answer closes
  // the page. Two answers would close the page under it too.
  for (final first in const ['enable', 'skip']) {
    testWidgets('required setup takes one answer, $first first',
        (tester) async {
      PinManagement.resetQueueForTesting();
      final l10n = lookupAppLocalizations(const Locale('en'));
      final wallet = _HeldPinReadWallet();
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        size: const Size(390, 844),
        profileProvider: SecuritySignedIn(),
        extraProviders: [
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ChangeNotifierProvider<SecurityGateProvider>(
              create: (_) => securityGate()),
        ],
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const SecurityHubScreen(
                        mode: SecurityHubMode.requiredSetup),
                  ),
                ),
                child: const Text('the page below'),
              ),
            ),
          ),
        ),
      );
      FlutterError.onError = prior;
      await tester.tap(find.text('the page below'));
      await frames(tester);
      await tester.enterText(find.byType(TextField).first, '123456');
      await tester.enterText(find.byType(TextField).last, '123456');
      await tester.tap(find.text(l10n.commonContinue));
      await frames(tester);
      final enable = find.text(l10n.securityHubEnableBiometrics);
      final skip = find.text(l10n.commonSkipForNow);
      expect(enable, findsOneWidget);
      await tester.ensureVisible(enable);
      await tester.pump();
      // The words give way to a spinner, so the later taps go to the places.
      final enableAt = tester.getCenter(enable);
      final skipAt = tester.getCenter(skip);

      wallet.holdNextRead = true;
      await tester.tapAt(first == 'enable' ? enableAt : skipAt);
      for (var i = 0; i < 12 && !wallet.readStarted; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(wallet.readStarted, isTrue);
      await tester.tapAt(skipAt);
      await tester.tapAt(enableAt);
      await tester.tapAt(skipAt);
      await tester.pump();
      wallet.releaseRead.complete();
      await frames(tester);
      await frames(tester);

      final settings = await SettingsService.loadSettings();
      expect(wallet.biometricPrompts, first == 'enable' ? 1 : 0);
      expect(settings.biometricAuth, first == 'enable');
      expect(settings.biometricsDeclined, first == 'skip');
      expect(find.byType(SecurityHubScreen), findsNothing);
      expect(find.text('the page below'), findsOneWidget);
      expect(errors, isEmpty);
    });
  }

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
