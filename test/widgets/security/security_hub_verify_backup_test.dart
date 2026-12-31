import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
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

const _address = '7YgP1dXwz9exampleWalletA11111111111111111';
const _password = 'right-password';

class _Wallet extends WalletProvider {
  _Wallet(this.failure) : super(deferInit: true) {
    setCurrentWalletAddressForTesting(_address);
  }

  /// Thrown for a password that fits (for example without a connection).
  final Object? failure;
  final List<String> tried = <String>[];

  /// Runs while the backup is being opened.
  VoidCallback? meanwhile;

  @override
  bool get hasEncryptedWalletBackup => true;

  @override
  Future<EncryptedWalletBackupDefinition?> refreshEncryptedWalletBackupStatus({
    String? walletAddress,
    bool notify = true,
  }) async =>
      null;

  @override
  Future<List<WalletBackupPasskeyDefinition>> getWalletRecoveryPasskeys({
    String? walletAddress,
  }) async =>
      const <WalletBackupPasskeyDefinition>[];

  @override
  Future<String?> verifyEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    bool emitSecurityEvent = true,
  }) async {
    tried.add(recoveryPassword);
    meanwhile?.call();
    if (recoveryPassword != _password) {
      throw const EncryptedWalletBackupException(
        'Recovery password is incorrect or the backup data was tampered with.',
        problem: WalletBackupProblem.password,
      );
    }
    if (failure != null) throw failure!;
    return 'invented words';
  }

  @override
  Future<bool> hasPinOrThrow() async => false;

  @override
  Future<bool> canUseBiometrics() async => false;

  @override
  Future<bool> isMnemonicBackupRequired({String? walletAddress}) async => false;
}

class _Profile extends ProfileProvider {
  @override
  bool get isSignedIn => true;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i += 1) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<_Wallet> _open(
  WidgetTester tester, {
  Object? failure,
  Locale locale = const Locale('en'),
}) async {
  await tester.binding.setSurfaceSize(const Size(1200, 3200));
  addTearDown(() async => tester.binding.setSurfaceSize(null));
  final wallet = _Wallet(failure);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<GlassCapabilitiesProvider>(
          create: (_) => GlassCapabilitiesProvider(),
        ),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<ProfileProvider>(create: (_) => _Profile()),
        ChangeNotifierProvider<SecurityGateProvider>(
          create: (_) => SecurityGateProvider(),
        ),
      ],
      child: MaterialApp(
        locale: locale,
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

Future<void> _try(
  WidgetTester tester,
  AppLocalizations l10n,
  String password,
) async {
  await tester.enterText(find.byType(TextFormField), password);
  await tester.tap(find.descendant(
    of: find.byType(FilledButton),
    matching: find.text(l10n.walletBackupProtectionVerifyBackupAction),
  ));
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  AppLocalizations wordsOf(WidgetTester tester) => AppLocalizations.of(
        tester.element(find.byType(SecurityHubView)),
      )!;

  testWidgets('a password that does not fit is said in the open window',
      (tester) async {
    final wallet = await _open(tester);
    final l10n = wordsOf(tester);
    await tester.tap(find.text(l10n.securityHubVerifyBackup));
    await _settle(tester);

    await _try(tester, l10n, 'wrong-password');
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text(l10n.walletBackupPasswordRefused), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    await _try(tester, l10n, _password);
    expect(find.byType(TextFormField), findsNothing);
    expect(
      find.text(l10n.walletBackupProtectionBackupVerifiedToast),
      findsOneWidget,
    );
    expect(wallet.tried, <String>['wrong-password', _password]);
  });

  testWidgets('a refusal for a wallet that has left closes the window',
      (tester) async {
    final wallet = await _open(tester);
    final l10n = wordsOf(tester);
    await tester.tap(find.text(l10n.securityHubVerifyBackup));
    await _settle(tester);
    wallet.meanwhile =
        () => wallet.setCurrentWalletAddressForTesting('another-wallet');

    await _try(tester, l10n, 'wrong-password');
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text(l10n.walletBackupPasswordRefused), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final (name, failure) in <(String, Object)>[
    ('a missing backup', const EncryptedWalletBackupException('No backup.')),
    ('a broken state', StateError('Developer words')),
    ('no connection', Exception('ClientException: Failed to fetch')),
  ]) {
    testWidgets('$name is never told in the words of the exception',
        (tester) async {
      await _open(tester, failure: failure, locale: const Locale('sl'));
      final l10n = wordsOf(tester);
      await tester.tap(find.text(l10n.securityHubVerifyBackup));
      await _settle(tester);
      await _try(tester, l10n, _password);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text(l10n.securityHubActionFailed), findsOneWidget);
    });
  }
}
