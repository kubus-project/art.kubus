import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/wallet_recovery_flow_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FlowWalletProvider extends WalletProvider {
  _FlowWalletProvider({
    required this.walletAddressValue,
    required this.hasSignerValue,
    this.backupDefinition,
    this.passkeyThrows = false,
    this.passwordRestoreStarted,
    this.resumePasswordRestore,
  }) : super(deferInit: true);

  String? walletAddressValue;
  bool hasSignerValue;
  EncryptedWalletBackupDefinition? backupDefinition;
  bool passkeyThrows;
  final Completer<void>? passwordRestoreStarted;
  final Completer<void>? resumePasswordRestore;
  int backupLookups = 0;
  int passkeyRestoreAttempts = 0;
  int? passkeyRestoreExpectedAuthEpoch;
  int passwordRestoreAttempts = 0;
  int? passwordRestoreExpectedAuthEpoch;
  bool? passwordRestoreAccountHeld;

  @override
  String? get currentWalletAddress => walletAddressValue;

  @override
  bool get hasSigner => hasSignerValue;

  @override
  Future<void> setReadOnlyWalletIdentity(
    String address, {
    bool persist = true,
    bool loadData = true,
    bool syncBackend = false,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
    String? expectedAccountKey,
  }) async {
    walletAddressValue = address;
    hasSignerValue = false;
  }

  @override
  Future<ManagedWalletReconnectOutcome> recoverManagedWalletSession({
    String? walletAddress,
    bool refreshBackendSession = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    return ManagedWalletReconnectOutcome.manualConnectRequired;
  }

  @override
  Future<EncryptedWalletBackupDefinition?> getEncryptedWalletBackup({
    String? walletAddress,
    bool refresh = false,
  }) {
    backupLookups += 1;
    return Future.value(backupDefinition);
  }

  @override
  Future<bool> restoreSignerFromEncryptedWalletBackupPasskey({
    String? walletAddress,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    passkeyRestoreAttempts += 1;
    passkeyRestoreExpectedAuthEpoch = expectedAuthEpoch;
    if (passkeyThrows) {
      throw const EncryptedWalletBackupException('passkey failed');
    }
    if (!(sessionStillValid?.call() ??
        accountScope?.isCurrent ??
        (expectedAuthEpoch == BackendApiService().authSessionEpoch))) {
      return false;
    }
    walletAddressValue = walletAddress;
    hasSignerValue = true;
    return true;
  }

  @override
  Future<bool> restoreSignerFromEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    passwordRestoreAttempts += 1;
    passwordRestoreExpectedAuthEpoch = expectedAuthEpoch;
    passwordRestoreStarted?.complete();
    await resumePasswordRestore?.future;
    final current = sessionStillValid?.call() ??
        accountScope?.isCurrent ??
        (expectedAuthEpoch == BackendApiService().authSessionEpoch);
    passwordRestoreAccountHeld = current;
    if (!current) {
      return false;
    }
    walletAddressValue = walletAddress;
    hasSignerValue = true;
    return true;
  }
}

class _VerifiedSecurityGateProvider extends SecurityGateProvider {
  @override
  Future<bool> requireSensitiveActionVerification() async => true;
}

String _authTokenForAccount(String accountId, int version) {
  final header = base64Url
      .encode(utf8.encode(jsonEncode(<String, String>{'alg': 'none'})));
  final payload = base64Url.encode(
    utf8.encode(jsonEncode(<String, Object>{'sub': accountId, 'iat': version})),
  );
  return '$header.$payload.signature';
}

EncryptedWalletBackupDefinition _backupWithPasskey(String walletAddress) {
  return EncryptedWalletBackupDefinition(
    walletAddress: walletAddress,
    version: 1,
    kdfName: 'argon2id',
    kdfParams: const <String, dynamic>{},
    salt: 'salt',
    wrappedDekNonce: 'dekNonce',
    wrappedDekCiphertext: 'dekCiphertext',
    mnemonicNonce: 'mnemonicNonce',
    mnemonicCiphertext: 'mnemonicCiphertext',
    passkeys: const <WalletBackupPasskeyDefinition>[
      WalletBackupPasskeyDefinition(
        credentialId: 'credential',
        transports: <String>['internal'],
      ),
    ],
  );
}

Widget _testApp(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

/// The restore begins after a few real steps (the sheet closes, the session is
/// looked at). On a busy computer one pump is not always enough, and waiting
/// for the bare future would then hang instead of failing.
Future<void> _pumpUntilStarted(
    WidgetTester tester, Completer<void> started) async {
  for (var i = 0; i < 100 && !started.isCompleted; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(started.isCompleted, isTrue, reason: 'the restore never began');
}

void main() {
  testWidgets('local signer ready short-circuits recovery prompts',
      (tester) async {
    final walletProvider = _FlowWalletProvider(
      walletAddressValue: 'wallet-1',
      hasSignerValue: true,
    );
    final securityGateProvider = SecurityGateProvider();
    WalletRecoveryResult? result;

    await tester.pumpWidget(_testApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await const WalletRecoveryFlowService()
                .recoverSignerForAccountWallet(
              context: context,
              walletAddress: 'wallet-1',
              walletProvider: walletProvider,
              securityGateProvider: securityGateProvider,
              origin: WalletRecoveryOrigin.postAuth,
            );
          },
          child: const Text('recover'),
        ),
      ),
    ));

    await tester.tap(find.text('recover'));
    await tester.pumpAndSettle();

    expect(result?.kind, WalletRecoveryResultKind.restored);
    expect(result?.restoreMethod, WalletRecoveryRestoreMethod.localSigner);
    expect(walletProvider.backupLookups, 0);
    expect(walletProvider.passkeyRestoreAttempts, 0);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('passkey failure shows fallback choices before password prompt',
      (tester) async {
    final walletProvider = _FlowWalletProvider(
      walletAddressValue: 'wallet-2',
      hasSignerValue: false,
      backupDefinition: _backupWithPasskey('wallet-2'),
      passkeyThrows: true,
    );
    final securityGateProvider = SecurityGateProvider();

    await tester.pumpWidget(_testApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () {
            unawaited(
              const WalletRecoveryFlowService().recoverSignerForAccountWallet(
                context: context,
                walletAddress: 'wallet-2',
                walletProvider: walletProvider,
                securityGateProvider: securityGateProvider,
                origin: WalletRecoveryOrigin.postAuth,
              ),
            );
          },
          child: const Text('recover'),
        ),
      ),
    ));

    await tester.tap(find.text('recover'));
    await tester.pumpAndSettle();

    expect(walletProvider.passkeyRestoreAttempts, 1);
    expect(find.text('Passkey recovery failed'), findsOneWidget);
    expect(find.text('Use recovery password'), findsOneWidget);
    expect(find.text('Import recovery phrase'), findsOneWidget);
    expect(find.text('Continue without wallet'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('password restore accepts renewal while its prompt is open',
      (tester) async {
    final api = BackendApiService();
    api.refreshAuthSessionForTesting(_authTokenForAccount('account-a', 1));
    final walletProvider = _FlowWalletProvider(
      walletAddressValue: null,
      hasSignerValue: false,
      backupDefinition: _backupWithPasskey('wallet-3'),
      passkeyThrows: true,
    );
    WalletRecoveryResult? result;

    await tester.pumpWidget(_testApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () {
            unawaited(() async {
              result = await const WalletRecoveryFlowService()
                  .recoverSignerForAccountWallet(
                context: context,
                walletAddress: 'wallet-3',
                walletProvider: walletProvider,
                securityGateProvider: _VerifiedSecurityGateProvider(),
                origin: WalletRecoveryOrigin.postAuth,
              );
            }());
          },
          child: const Text('recover'),
        ),
      ),
    ));

    await tester.tap(find.text('recover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use recovery password'));
    await tester.pumpAndSettle();

    api.refreshAuthSessionForTesting(_authTokenForAccount('account-a', 2));
    await tester.enterText(
        find.byType(TextFormField), 'safe recovery password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(walletProvider.passwordRestoreAttempts, 1);
    expect(walletProvider.passwordRestoreExpectedAuthEpoch, isNull);
    expect(walletProvider.passwordRestoreAccountHeld, isTrue);
    expect(result?.kind, WalletRecoveryResultKind.restored);
    expect(result?.restoreMethod, WalletRecoveryRestoreMethod.recoveryPassword);
    expect(walletProvider.passwordRestoreAccountHeld, isTrue);
  });

  testWidgets('password restore accepts same-account renewal after it starts',
      (tester) async {
    final api = BackendApiService();
    api.refreshAuthSessionForTesting(_authTokenForAccount('account-a', 1));
    final restoreStarted = Completer<void>();
    final resumeRestore = Completer<void>();
    final walletProvider = _FlowWalletProvider(
      walletAddressValue: null,
      hasSignerValue: false,
      backupDefinition: _backupWithPasskey('wallet-4'),
      passkeyThrows: true,
      passwordRestoreStarted: restoreStarted,
      resumePasswordRestore: resumeRestore,
    );
    WalletRecoveryResult? result;

    await tester.pumpWidget(_testApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () {
            unawaited(() async {
              result = await const WalletRecoveryFlowService()
                  .recoverSignerForAccountWallet(
                context: context,
                walletAddress: 'wallet-4',
                walletProvider: walletProvider,
                securityGateProvider: _VerifiedSecurityGateProvider(),
                origin: WalletRecoveryOrigin.postAuth,
              );
            }());
          },
          child: const Text('recover'),
        ),
      ),
    ));

    await tester.tap(find.text('recover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use recovery password'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextFormField), 'safe recovery password');
    await tester.tap(find.byType(FilledButton));
    await _pumpUntilStarted(tester, restoreStarted);

    api.refreshAuthSessionForTesting(_authTokenForAccount('account-a', 2));
    resumeRestore.complete();
    await tester.pumpAndSettle();

    expect(result?.kind, WalletRecoveryResultKind.restored);
    expect(result?.restoreMethod, WalletRecoveryRestoreMethod.recoveryPassword);
  });

  testWidgets('password restore cancels when another account replaces it',
      (tester) async {
    final api = BackendApiService();
    api.refreshAuthSessionForTesting(_authTokenForAccount('account-a', 1));
    final restoreStarted = Completer<void>();
    final resumeRestore = Completer<void>();
    final walletProvider = _FlowWalletProvider(
      walletAddressValue: null,
      hasSignerValue: false,
      backupDefinition: _backupWithPasskey('wallet-5'),
      passkeyThrows: true,
      passwordRestoreStarted: restoreStarted,
      resumePasswordRestore: resumeRestore,
    );
    WalletRecoveryResult? result;

    await tester.pumpWidget(_testApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () {
            unawaited(() async {
              result = await const WalletRecoveryFlowService()
                  .recoverSignerForAccountWallet(
                context: context,
                walletAddress: 'wallet-5',
                walletProvider: walletProvider,
                securityGateProvider: _VerifiedSecurityGateProvider(),
                origin: WalletRecoveryOrigin.postAuth,
              );
            }());
          },
          child: const Text('recover'),
        ),
      ),
    ));

    await tester.tap(find.text('recover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use recovery password'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextFormField), 'safe recovery password');
    await tester.tap(find.byType(FilledButton));
    await _pumpUntilStarted(tester, restoreStarted);

    api.refreshAuthSessionForTesting(_authTokenForAccount('account-b', 1));
    resumeRestore.complete();
    await tester.pumpAndSettle();

    expect(result?.kind, WalletRecoveryResultKind.cancelled);
    expect(walletProvider.passwordRestoreAccountHeld, isFalse);
  });
}
