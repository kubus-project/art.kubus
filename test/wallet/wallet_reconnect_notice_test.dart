import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Somebody signed in by email whose own wallet has to be connected again.
class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);

  @override
  Future<bool> isManagedReconnectEligible() async => true;

  @override
  Future<ManagedWalletReconnectOutcome> recoverManagedWalletSession({
    String? walletAddress,
    bool refreshBackendSession = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async =>
      ManagedWalletReconnectOutcome.manualConnectRequired;
}

void main() {
  testWidgets('the message that asks for a wallet leads to connecting one',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final wallet = _Wallet();
    addTearDown(wallet.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routes: {
        '/connect-wallet': (_) => const Scaffold(body: Text('Wallets')),
      },
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => unawaited(
              WalletReconnectAction.handleReadOnlyReconnect(
                context: context,
                walletProvider: wallet,
              ),
            ),
            child: const Text('Reconnect'),
          ),
        ),
      ),
    ));
    final l10n = AppLocalizations.of(tester.element(find.text('Reconnect')))!;

    await tester.tap(find.text('Reconnect'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.walletReconnectManualRequiredToast), findsOneWidget);
    // The page stays until the person decides.
    expect(find.text('Wallets'), findsNothing);

    await tester.tap(find.text(l10n.authConnectWalletButton));
    await tester.pumpAndSettle();
    expect(find.text('Wallets'), findsOneWidget);
  });

  testWidgets('the message still leads there once its page is gone',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final wallet = _Wallet();
    addTearDown(wallet.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routes: {
        '/connect-wallet': (_) => const Scaffold(body: Text('Wallets')),
        '/send': (_) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => unawaited(
                    WalletReconnectAction.handleReadOnlyReconnect(
                      context: context,
                      walletProvider: wallet,
                    ),
                  ),
                  child: const Text('Reconnect'),
                ),
              ),
            ),
      },
      home: const Scaffold(body: Text('Wallet')),
    ));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.pushNamed('/send'));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.text('Reconnect')))!;
    await tester.tap(find.text('Reconnect'));
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('Reconnect'), findsNothing);
    await tester.tap(find.text(l10n.authConnectWalletButton));
    await tester.pumpAndSettle();
    expect(find.text('Wallets'), findsOneWidget);
  });
}
