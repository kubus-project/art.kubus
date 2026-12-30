import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/wallet_recovery_flow_service.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import 'store_profile_test_helpers.dart';

void main() {
  storeProfileWidgetTest(
      'an account with a wallet is asked for no recovery in the store build',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final wallet = WalletProvider(deferInit: true);
    addTearDown(wallet.dispose);
    final gate = SecurityGateProvider();
    addTearDown(gate.dispose);
    WalletRecoveryResult? result;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await const WalletRecoveryFlowService()
                .recoverSignerForAccountWallet(
              context: context,
              walletAddress: 'wallet-1',
              walletProvider: wallet,
              securityGateProvider: gate,
              origin: WalletRecoveryOrigin.postAuth,
            );
          },
          child: const Text('recover'),
        ),
      ),
    ));
    await tester.tap(find.text('recover'));
    await tester.pumpAndSettle();

    expect(result?.kind, WalletRecoveryResultKind.cancelled);
    expect(find.byType(ModalBarrier), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  storeProfileWidgetTest('signing out asks nothing about a recovery phrase',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((_) async {
      requests++;
      return http.Response('{}', 404);
    }));
    AccountSessionFixture.start(wallet: 'wallet-1');
    addTearDown(AccountSessionFixture.end);
    final wallet = WalletProvider(deferInit: true);
    addTearDown(wallet.dispose);
    bool? mayGoOn;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => mayGoOn =
              await showRecoveryPhraseDeletionConfirmation(context, wallet),
          child: const Text('sign out'),
        ),
      ),
    ));
    await tester.tap(find.text('sign out'));
    await tester.pump();

    expect(mayGoOn, isTrue);
    expect(find.byType(ModalBarrier), findsOneWidget);
    expect(await wallet.readAccountWallet(), isNull);
    expect(await wallet.ensureBackendSessionForActiveSigner(), isFalse);
    expect(requests, 0);
  });
}
