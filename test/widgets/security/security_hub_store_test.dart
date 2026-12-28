import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);

  @override
  Future<bool> hasPinOrThrow() async => false;

  @override
  Future<bool> canUseBiometrics() async => false;

  @override
  Future<bool> isMnemonicBackupRequired({String? walletAddress}) async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('security hub PIN failures use the shared problem line', () {
    final source =
        File('lib/widgets/security/security_hub_view.dart').readAsStringSync();
    expect(source, isNot(contains('Text(_inlineError!')));
    expect(source, isNot(contains('color: scheme.error')));
    expect(
      'KubusProblemLine(_inlineError!)'.allMatches(source),
      hasLength(2),
    );
  });

  testWidgets('the store version explains the PIN and passkey without a wallet',
      (tester) async {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => GlassCapabilitiesProvider()),
        ChangeNotifierProvider<WalletProvider>(create: (_) => _Wallet()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
        // The phone island of the page reads these.
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
      ],
      child: const MaterialApp(
        locale: Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: SecurityHubView(mode: SecurityHubMode.manage)),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    final l =
        AppLocalizations.of(tester.element(find.byType(SecurityHubView)))!;

    expect(find.text(l.securityHubPinStoreDescription), findsOneWidget);
    expect(
        find.text(l.securityHubAccountSignInStoreDescription), findsOneWidget);
    expect(find.text(l.securityHubPinDescription), findsNothing);
    expect(find.text(l.securityHubAccountSignInDescription), findsNothing);
  }, skip: AppConfig.isFeatureEnabled('web3'));
}
