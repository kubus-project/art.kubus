import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/security_setup_screen.dart';
import 'package:art_kubus/screens/security/security_hub_screen.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_backup_protection_screen.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/security/post_auth_security_setup_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SecuritySetupWalletProvider extends WalletProvider {
  _SecuritySetupWalletProvider({
    required this.hasPinValue,
    required this.canUseBiometricsValue,
    required this.hasEncryptedWalletBackupValue,
    required this.mnemonicBackupRequiredValue,
    this.passkeys = const <WalletBackupPasskeyDefinition>[],
    this.failPasskeyRevoke = false,
  }) : super(deferInit: true);

  bool hasPinValue;
  bool canUseBiometricsValue;
  bool hasEncryptedWalletBackupValue;
  bool mnemonicBackupRequiredValue;
  String walletAddress = '7YgP1dXwz9exampleWallet111111111111111111';
  List<WalletBackupPasskeyDefinition> passkeys;
  bool failPasskeyRevoke;
  int walletRecoveryPasskeyRevokeCalls = 0;
  String? lastRevokedWalletRecoveryPasskeyId;

  @override
  String? get currentWalletAddress => walletAddress;

  @override
  bool get hasLocalSigner => true;

  @override
  bool get hasExternalSigner => false;

  @override
  bool get hasSigner => true;

  @override
  WalletAuthoritySnapshot get authority => WalletAuthoritySnapshot(
        state: WalletAuthorityState.localSignerReady,
        signerSource: WalletSignerSource.local,
        walletAddress: walletAddress,
        hasLocalSigner: true,
        hasExternalSigner: false,
        externalWalletConnected: false,
        externalWalletName: null,
        hasEncryptedBackup: hasEncryptedWalletBackupValue,
        encryptedBackupStatusKnown: true,
        hasPasskeyProtection: passkeys.isNotEmpty,
        mnemonicBackupRequired: mnemonicBackupRequiredValue,
        recoveryNeeded: false,
      );

  @override
  Future<bool> hasPinOrThrow() async => hasPinValue;

  @override
  Future<bool> canUseBiometrics() async => canUseBiometricsValue;

  @override
  bool get hasEncryptedWalletBackup => hasEncryptedWalletBackupValue;

  @override
  DateTime? get encryptedWalletBackupLastVerifiedAt =>
      hasEncryptedWalletBackupValue ? DateTime(2026, 1, 2) : null;

  @override
  List<WalletBackupPasskeyDefinition> get encryptedWalletBackupPasskeys =>
      passkeys;

  // The page reads the account's own list, unfinished ones included.
  @override
  List<WalletBackupPasskeyDefinition> get walletRecoveryPasskeys => passkeys;

  @override
  Future<List<WalletBackupPasskeyDefinition>> getWalletRecoveryPasskeys({
    String? walletAddress,
  }) async =>
      passkeys;

  @override
  Future<bool> isMnemonicBackupRequired({String? walletAddress}) async {
    return mnemonicBackupRequiredValue;
  }

  @override
  Future<EncryptedWalletBackupDefinition?> refreshEncryptedWalletBackupStatus({
    String? walletAddress,
    bool notify = true,
  }) async {
    if (!hasEncryptedWalletBackupValue) return null;
    return EncryptedWalletBackupDefinition(
      walletAddress: this.walletAddress,
      version: 1,
      kdfName: 'argon2id',
      kdfParams: const <String, dynamic>{},
      salt: 'salt',
      wrappedDekNonce: 'nonce',
      wrappedDekCiphertext: 'cipher',
      mnemonicNonce: 'mnemonicNonce',
      mnemonicCiphertext: 'mnemonicCipher',
      lastVerifiedAt: DateTime(2026, 1, 2),
      passkeys: passkeys,
    );
  }

  @override
  Future<List<WalletBackupPasskeyDefinition>>
      revokeEncryptedWalletBackupPasskey(
    String passkeyId, {
    String? walletAddress,
  }) async {
    walletRecoveryPasskeyRevokeCalls += 1;
    lastRevokedWalletRecoveryPasskeyId = passkeyId;
    if (failPasskeyRevoke) {
      throw Exception('backend exploded');
    }
    passkeys = passkeys
        .where((passkey) => (passkey.id ?? passkey.credentialId) != passkeyId)
        .toList(growable: false);
    notifyListeners();
    return passkeys;
  }
}

/// Recovery passkeys belong to an account, so only a signed-in person has any.
class _SignedInProfileProvider extends ProfileProvider {
  @override
  bool get isSignedIn => true;
}

Widget _buildSecurityApp({
  required Widget home,
  required _SecuritySetupWalletProvider walletProvider,
  bool signedIn = false,
  GlobalKey<NavigatorState>? navigatorKey,
  List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
  SecurityGateProvider? securityGateProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<GlassCapabilitiesProvider>(
        create: (_) => GlassCapabilitiesProvider(),
      ),
      ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
      ChangeNotifierProvider<ProfileProvider>(
        create: (_) =>
            signedIn ? _SignedInProfileProvider() : ProfileProvider(),
      ),
      if (securityGateProvider == null)
        ChangeNotifierProvider<SecurityGateProvider>(
          create: (_) => SecurityGateProvider(),
        )
      else
        ChangeNotifierProvider<SecurityGateProvider>.value(
          value: securityGateProvider,
        ),
    ],
    child: MaterialApp(
      navigatorKey: navigatorKey,
      navigatorObservers: navigatorObservers,
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    ),
  );
}

class _SetupRouteObserver extends NavigatorObserver {
  final List<String?> pushed = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route.settings.name);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('post-auth PIN setup follows wallet capability on mobile',
      (tester) async {
    const retainedPhrase = 'fake-store-wallet-credential-preserve-me';
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      'cached_mnemonic': retainedPhrase,
      'cached_mnemonic_ts': '1760000000000',
    });
    final oldPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    final navigatorKey = GlobalKey<NavigatorState>();
    final observer = _SetupRouteObserver();
    final wallet = _SecuritySetupWalletProvider(
      hasPinValue: false,
      canUseBiometricsValue: false,
      hasEncryptedWalletBackupValue: false,
      mnemonicBackupRequiredValue: false,
    );
    final gate = SecurityGateProvider();
    addTearDown(wallet.dispose);
    addTearDown(gate.dispose);
    await tester.pumpWidget(_buildSecurityApp(
      home: const SizedBox(),
      walletProvider: wallet,
      navigatorKey: navigatorKey,
      navigatorObservers: <NavigatorObserver>[observer],
      securityGateProvider: gate,
    ));
    await tester.pump();

    var completed = false;
    var result = false;
    final setup =
        const PostAuthSecuritySetupService().ensurePostAuthSecuritySetup(
      navigator: navigatorKey.currentState!,
      walletProvider: wallet,
      securityGateProvider: gate,
    )..then((value) {
            result = value;
            completed = true;
          });
    for (var i = 0; i < 12 && !completed; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    final setupWasPushed = observer.pushed.contains('/security-setup');
    expect(setupWasPushed, AppConfig.web3Enabled);
    if (setupWasPushed) {
      navigatorKey.currentState!.pop(false);
      for (var i = 0; i < 12 && !completed; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    await setup;
    expect(result, !AppConfig.web3Enabled);
    const secure = FlutterSecureStorage();
    expect(await secure.read(key: 'cached_mnemonic'), retainedPhrase);
    debugDefaultTargetPlatformOverride = oldPlatform;
  });

  testWidgets('renders compact mobile canonical security setup hub',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(390, 820));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _buildSecurityApp(
        home: const SecuritySetupScreen(),
        walletProvider: _SecuritySetupWalletProvider(
          hasPinValue: false,
          canUseBiometricsValue: true,
          hasEncryptedWalletBackupValue: false,
          mnemonicBackupRequiredValue: true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SecurityHubScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('security-hub-mobile-layout')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('security-setup-mobile-layout')),
        findsOneWidget);
    expect(find.text('PIN / local lock'), findsOneWidget);
    expect(find.text('Account sign-in passkey'), findsOneWidget);
    expect(find.text('Wallet recovery / unlock passkey'), findsOneWidget);
    expect(find.text('Secure this device'), findsOneWidget);
  });

  testWidgets('renders compact desktop canonical security setup hub',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _buildSecurityApp(
        home: const SecuritySetupScreen(),
        walletProvider: _SecuritySetupWalletProvider(
          hasPinValue: true,
          canUseBiometricsValue: false,
          hasEncryptedWalletBackupValue: true,
          mnemonicBackupRequiredValue: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('security-hub-desktop-layout')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('security-setup-desktop-layout')),
        findsOneWidget);
    expect(find.text('Wallet access state'), findsOneWidget);
    expect(find.text('Encrypted server backup'), findsOneWidget);
    expect(find.text('Security hub'), findsNothing);
  });

  testWidgets('wallet security route renders canonical hub without old cards',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _buildSecurityApp(
        signedIn: true,
        home: const WalletBackupProtectionScreen(),
        walletProvider: _SecuritySetupWalletProvider(
          hasPinValue: true,
          canUseBiometricsValue: false,
          hasEncryptedWalletBackupValue: true,
          mnemonicBackupRequiredValue: false,
          passkeys: [
            WalletBackupPasskeyDefinition(
              id: 'wallet-passkey-1',
              credentialId: 'credential-1',
              transports: const ['internal'],
              nickname: 'Laptop',
              prfSupported: true,
              createdAt: DateTime(2026, 1, 1),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SecurityHubScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('security-hub-desktop-layout')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('security-methods-list')), findsOneWidget);
    expect(find.text('Wallet recovery / unlock passkey'), findsOneWidget);
    expect(find.text('Manage wallet recovery passkeys'), findsOneWidget);
    expect(find.text('Laptop'), findsNothing);
    expect(find.text('Wallet security status'), findsNothing);
    expect(find.text('Protect your web3 wallet'), findsNothing);
  });

  testWidgets('wallet recovery passkey manager deletes a passkey successfully',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    final walletProvider = _SecuritySetupWalletProvider(
      hasPinValue: true,
      canUseBiometricsValue: false,
      hasEncryptedWalletBackupValue: true,
      mnemonicBackupRequiredValue: false,
      passkeys: [
        WalletBackupPasskeyDefinition(
          id: 'wallet-passkey-1',
          credentialId: 'credential-1',
          transports: const ['internal'],
          nickname: 'Laptop',
          prfSupported: true,
          hasEncryptedRecoveryKey: true,
          createdAt: DateTime(2026, 1, 1),
          lastVerifiedAt: DateTime(2026, 1, 3),
        ),
      ],
    );

    await tester.pumpWidget(
      _buildSecurityApp(
        signedIn: true,
        home: const WalletBackupProtectionScreen(),
        walletProvider: walletProvider,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final manageAction = find.text('Manage wallet recovery passkeys');
    await tester.ensureVisible(manageAction);
    await tester.pumpAndSettle();
    await tester.tap(manageAction);
    await tester.pumpAndSettle();

    expect(find.text('Laptop'), findsOneWidget);
    expect(find.textContaining('Created 2026-01-01'), findsOneWidget);
    expect(find.textContaining('PRF supported'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Remove wallet recovery passkey?'), findsOneWidget);

    await tester.tap(find.text('Remove recovery passkey'));
    await tester.pumpAndSettle();

    expect(walletProvider.walletRecoveryPasskeyRevokeCalls, 1);
    expect(
        walletProvider.lastRevokedWalletRecoveryPasskeyId, 'wallet-passkey-1');
    expect(find.text('Wallet recovery passkey removed.'), findsOneWidget);
    expect(find.text('Laptop'), findsNothing);
  });

  testWidgets('wallet recovery passkey delete failure shows friendly error',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    final walletProvider = _SecuritySetupWalletProvider(
      hasPinValue: true,
      canUseBiometricsValue: false,
      hasEncryptedWalletBackupValue: true,
      mnemonicBackupRequiredValue: false,
      failPasskeyRevoke: true,
      passkeys: [
        WalletBackupPasskeyDefinition(
          id: 'wallet-passkey-1',
          credentialId: 'credential-1',
          transports: const ['internal'],
          nickname: 'Laptop',
          prfSupported: true,
          hasEncryptedRecoveryKey: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      ],
    );

    await tester.pumpWidget(
      _buildSecurityApp(
        signedIn: true,
        home: const WalletBackupProtectionScreen(),
        walletProvider: walletProvider,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final manageAction = find.text('Manage wallet recovery passkeys');
    await tester.ensureVisible(manageAction);
    await tester.pumpAndSettle();
    await tester.tap(manageAction);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove recovery passkey'));
    await tester.pumpAndSettle();

    expect(walletProvider.walletRecoveryPasskeyRevokeCalls, 1);
    expect(
      find.text('Could not remove wallet recovery passkey. Try again.'),
      findsOneWidget,
    );
    expect(find.text('Laptop'), findsOneWidget);
  });
}
