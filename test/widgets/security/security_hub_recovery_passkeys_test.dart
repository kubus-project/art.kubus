import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  }) async =>
      null;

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
        home: const Scaffold(
          body: SecurityHubView(
            mode: SecurityHubMode.manage,
            initialSection: SecuritySection.wallet,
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
