import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/widgets/security_gate_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);

  final List<String?> localizedReasons = [];

  @override
  Future<bool> hasPin() async => true;

  @override
  Future<bool> hasPinOrThrow() async => true;

  @override
  Future<bool> canUseBiometrics() async => true;

  @override
  Future<int> getPinLockoutRemainingSeconds() async => 0;

  @override
  Future<BiometricAuthOutcome> authenticateWithBiometricsDetailed({
    String? localizedReason,
  }) async {
    localizedReasons.add(localizedReason);
    return BiometricAuthOutcome.cancelled;
  }
}

Future<({SecurityGateProvider gate, _Wallet wallet})> _pumpLockedOverlay(
  WidgetTester tester,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'requirePin': true,
    'biometricAuth': true,
    'useBiometricsOnUnlock': true,
  });
  final wallet = _Wallet();
  final gate = SecurityGateProvider(promptCooldown: Duration.zero);
  gate.bindDependencies(
    profileProvider: ProfileProvider(),
    walletProvider: wallet,
    notificationProvider: NotificationProvider(),
  );
  await gate.reloadSettings();
  await gate.lock(SecurityLockReason.sensitiveAction);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const SecurityGateOverlay(child: SizedBox.shrink()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return (gate: gate, wallet: wallet);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'automatic and tapped biometric prompts use the app unlock reason',
      (tester) async {
    final state = await _pumpLockedOverlay(tester);
    const reason = 'Use biometrics to unlock the app.';

    await tester.pumpAndSettle();
    expect(state.gate.isLocked, isTrue);
    expect(state.wallet.localizedReasons, <String?>[reason]);

    await tester.tap(find.text('Biometric authentication'));
    await tester.pump();
    await tester.pump();

    expect(state.wallet.localizedReasons, <String?>[reason, reason]);
    expect(tester.takeException(), isNull);
  });
}
