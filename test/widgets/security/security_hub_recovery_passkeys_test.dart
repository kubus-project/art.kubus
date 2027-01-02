import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/two_factor_answers.dart'
    show confirmWithPassword, confirmationStatus, jsonAnswer;

const _walletA = '7YgP1dXwz9exampleWalletA11111111111111111';
const _walletB = '7YgP1dXwz9exampleWalletB11111111111111111';

class _Wallet extends WalletProvider {
  _Wallet({
    this.phraseOnDevice = false,
    this.recoveryNeeded = false,
  }) : super(deferInit: true) {
    setCurrentWalletAddressForTesting(_walletA);
  }

  final bool phraseOnDevice;
  final bool recoveryNeeded;
  final List<String?> reads = <String?>[];
  int removals = 0;
  bool allowRemoval = false;
  bool holdRefresh = false;
  Completer<void>? refreshStarted;
  Completer<void>? heldRefresh;

  @override
  Future<List<WalletBackupPasskeyDefinition>>
      revokeEncryptedWalletBackupPasskey(
    String passkeyId, {
    String? walletAddress,
  }) async {
    removals += 1;
    if (allowRemoval) return const <WalletBackupPasskeyDefinition>[];
    throw const BackendApiRequestException(
      statusCode: 401,
      path: '/api/wallet-backup/passkey-recovery/credentials/of-wallet-a',
      body: '{"errorCode":"REAUTH_REQUIRED"}',
    );
  }

  @override
  WalletAuthoritySnapshot get authority {
    if (!recoveryNeeded) return super.authority;
    return WalletAuthoritySnapshot(
      state: WalletAuthorityState.recoveryNeeded,
      signerSource: WalletSignerSource.none,
      walletAddress: _walletA,
      hasLocalSigner: false,
      hasExternalSigner: false,
      externalWalletConnected: false,
      externalWalletName: null,
      hasEncryptedBackup: false,
      encryptedBackupStatusKnown: true,
      hasPasskeyProtection: false,
      mnemonicBackupRequired: phraseOnDevice,
      recoveryNeeded: true,
    );
  }

  @override
  List<WalletBackupPasskeyDefinition> get walletRecoveryPasskeys =>
      currentWalletAddress == _walletA && reads.contains(_walletA)
          ? <WalletBackupPasskeyDefinition>[
              WalletBackupPasskeyDefinition.fromJson(const <String, dynamic>{
                'id': 'of-wallet-a',
                'credential_id': 'cred-a',
                'nickname': 'Phone of A',
              }),
            ]
          : const <WalletBackupPasskeyDefinition>[];

  @override
  Future<List<WalletBackupPasskeyDefinition>> getWalletRecoveryPasskeys({
    String? walletAddress,
  }) async {
    reads.add(currentWalletAddress);
    notifyListeners();
    return walletRecoveryPasskeys;
  }

  @override
  Future<EncryptedWalletBackupDefinition?> refreshEncryptedWalletBackupStatus({
    String? walletAddress,
    bool notify = true,
  }) async {
    if (holdRefresh) {
      holdRefresh = false;
      refreshStarted?.complete();
      await heldRefresh!.future;
    }
    return null;
  }

  @override
  Future<bool> hasPinOrThrow() async => false;

  @override
  Future<bool> canUseBiometrics() async => false;

  @override
  Future<bool> isMnemonicBackupRequired({String? walletAddress}) async =>
      phraseOnDevice;
}

class _Profile extends ProfileProvider {
  _Profile({required this.signedIn});

  final bool signedIn;

  @override
  bool get isSignedIn => signedIn;
}

Future<_Wallet> _open(
  WidgetTester tester, {
  required bool signedIn,
  bool phraseOnDevice = false,
  bool recoveryNeeded = false,
  Future<void> Function()? onBackupStateChanged,
}) async {
  await tester.binding.setSurfaceSize(const Size(1200, 3200));
  addTearDown(() async => tester.binding.setSurfaceSize(null));
  final wallet = _Wallet(
    phraseOnDevice: phraseOnDevice,
    recoveryNeeded: recoveryNeeded,
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<GlassCapabilitiesProvider>(
          create: (_) => GlassCapabilitiesProvider(),
        ),
        // The phone island of the page reads these.
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => _Profile(signedIn: signedIn),
        ),
        ChangeNotifierProvider<SecurityGateProvider>(
          create: (_) => SecurityGateProvider(),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SecurityHubView(
            mode: SecurityHubMode.manage,
            initialSection: SecuritySection.wallet,
            onBackupStateChanged: onBackupStateChanged,
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  return wallet;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i += 1) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets(
      'another wallet closes the open list of passkeys and reads its own',
      (tester) async {
    final wallet = await _open(tester, signedIn: true);
    expect(wallet.reads, <String?>[_walletA]);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(SecurityHubView)),
    )!;
    await tester.tap(find.text(l10n.securityHubManageWalletRecoveryPasskeys));
    await _settle(tester);
    expect(
      find.byKey(const ValueKey('wallet-recovery-passkey-of-wallet-a')),
      findsOneWidget,
    );

    wallet.setCurrentWalletAddressForTesting(_walletB);
    await _settle(tester);

    expect(wallet.reads, <String?>[_walletA, _walletB]);
    expect(
      find.byKey(const ValueKey('wallet-recovery-passkey-of-wallet-a')),
      findsNothing,
    );
    expect(find.text(l10n.commonClose), findsNothing,
        reason: 'the list belonged to the other wallet');
    expect(find.text(l10n.commonLoading), findsNothing);
  });

  testWidgets('removing a recovery passkey with an old sign-in asks for it',
      (tester) async {
    AccountSessionFixture.start(accountId: 'sample');
    final wallet = await _open(tester, signedIn: true);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(SecurityHubView)),
    )!;
    await tester.tap(find.text(l10n.securityHubManageWalletRecoveryPasskeys));
    await _settle(tester);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('wallet-recovery-passkey-of-wallet-a')),
      matching: find.byTooltip(l10n.commonDelete),
    ));
    await _settle(tester);
    await tester
        .tap(find.text(l10n.securityHubRemoveRecoveryPasskeyAction).last);
    await _settle(tester);

    expect(wallet.removals, 1);
    expect(find.text(l10n.authReauthDialogTitle), findsOneWidget);
    expect(find.text(l10n.securityHubWalletRecoveryPasskeyRemoveFailedToast),
        findsNothing);

    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text(l10n.securityHubWalletRecoveryPasskeyRemoveFailedToast),
        findsNothing,
        reason: 'closing confirmation stays quiet');
  });

  testWidgets(
      'a second refusal after confirming shows the existing removal failure',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'secure_account_email': 'person@example.test',
      'secure_account_status_cache_v1': confirmationStatus(),
    });
    AccountSessionFixture.start(accountId: 'sample');
    final confirmed = AccountSessionFixture.jwt(accountId: 'sample');
    BackendApiService().setHttpClient(MockClient((_) async => jsonAnswer(200, {
          'success': true,
          'data': {'token': confirmed},
        })));
    final wallet = await _open(tester, signedIn: true);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(SecurityHubView)),
    )!;
    await tester.tap(find.text(l10n.securityHubManageWalletRecoveryPasskeys));
    await _settle(tester);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('wallet-recovery-passkey-of-wallet-a')),
      matching: find.byTooltip(l10n.commonDelete),
    ));
    await _settle(tester);
    await tester
        .tap(find.text(l10n.securityHubRemoveRecoveryPasskeyAction).last);
    await _settle(tester);

    await confirmWithPassword(tester);
    await _settle(tester);

    expect(wallet.removals, 2);
    expect(find.text(l10n.securityHubWalletRecoveryPasskeyRemoveFailedToast),
        findsOneWidget);
    expect(find.text('Sign in again'), findsNothing,
        reason: 'exception text is not shown');
  });

  testWidgets('a passkey removal refresh cannot confirm for a new wallet',
      (tester) async {
    AccountSessionFixture.start(accountId: 'sample');
    var parentCalls = 0;
    final wallet = await _open(
      tester,
      signedIn: true,
      onBackupStateChanged: () async {
        parentCalls += 1;
      },
    );
    wallet.allowRemoval = true;
    final refreshStarted = Completer<void>();
    final releaseRefresh = Completer<void>();
    wallet
      ..holdRefresh = true
      ..refreshStarted = refreshStarted
      ..heldRefresh = releaseRefresh;

    final l10n = AppLocalizations.of(
      tester.element(find.byType(SecurityHubView)),
    )!;
    await tester.tap(find.text(l10n.securityHubManageWalletRecoveryPasskeys));
    await _settle(tester);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('wallet-recovery-passkey-of-wallet-a')),
      matching: find.byTooltip(l10n.commonDelete),
    ));
    await _settle(tester);
    await tester
        .tap(find.text(l10n.securityHubRemoveRecoveryPasskeyAction).last);
    await _settle(tester);
    await tester.runAsync(() async => refreshStarted.future);

    wallet.setCurrentWalletAddressForTesting(_walletB);
    releaseRefresh.complete();
    await _settle(tester);

    expect(wallet.removals, 1);
    expect(parentCalls, 0,
        reason: 'the old wallet cannot refresh its parent after a switch');
    expect(find.text(l10n.securityHubWalletRecoveryPasskeyRemovedToast),
        findsNothing);
  });

  testWidgets('a passkey removal still confirms for its unchanged wallet',
      (tester) async {
    AccountSessionFixture.start(accountId: 'sample');
    var parentCalls = 0;
    final wallet = await _open(
      tester,
      signedIn: true,
      onBackupStateChanged: () async {
        parentCalls += 1;
      },
    );
    wallet.allowRemoval = true;
    final refreshStarted = Completer<void>();
    final releaseRefresh = Completer<void>();
    wallet
      ..holdRefresh = true
      ..refreshStarted = refreshStarted
      ..heldRefresh = releaseRefresh;

    final l10n = AppLocalizations.of(
      tester.element(find.byType(SecurityHubView)),
    )!;
    await tester.tap(find.text(l10n.securityHubManageWalletRecoveryPasskeys));
    await _settle(tester);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('wallet-recovery-passkey-of-wallet-a')),
      matching: find.byTooltip(l10n.commonDelete),
    ));
    await _settle(tester);
    await tester
        .tap(find.text(l10n.securityHubRemoveRecoveryPasskeyAction).last);
    await _settle(tester);
    await tester.runAsync(() async => refreshStarted.future);
    releaseRefresh.complete();
    await _settle(tester);

    expect(wallet.currentWalletAddress, _walletA);
    expect(parentCalls, 1);
    expect(find.text(l10n.securityHubWalletRecoveryPasskeyRemovedToast),
        findsOneWidget);
  });

  testWidgets('a signed-out person is not asked for a list they cannot have',
      (tester) async {
    final wallet = await _open(tester, signedIn: false);

    expect(wallet.reads, isEmpty);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(SecurityHubView)),
    )!;
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);
    expect(find.text(l10n.commonLoading), findsNothing);
  });

  testWidgets('Show phrase appears only when the phrase is on this device',
      (tester) async {
    final absent = await _open(
      tester,
      signedIn: true,
      phraseOnDevice: false,
      recoveryNeeded: true,
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(SecurityHubView)),
    )!;
    expect(find.text(l10n.settingsShowPhraseButton), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    absent.dispose();
    final present = await _open(
      tester,
      signedIn: true,
      phraseOnDevice: true,
      recoveryNeeded: true,
    );
    expect(find.text(l10n.settingsShowPhraseButton), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    present.dispose();
  });
}
