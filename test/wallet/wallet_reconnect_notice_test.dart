import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds the eligibility answer and counts the recoveries asked for.
class _HeldWallet extends WalletProvider {
  _HeldWallet() : super(deferInit: true);

  final eligibility = Completer<bool>();
  final recoveries = <(bool, AccountCacheScope?)>[];
  bool leftDuringRecovery = false;

  @override
  Future<bool> isManagedReconnectEligible() => eligibility.future;

  @override
  Future<ManagedWalletReconnectOutcome> recoverManagedWalletSession({
    String? walletAddress,
    bool refreshBackendSession = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    recoveries.add((refreshBackendSession, accountScope));
    if (leftDuringRecovery) AccountCacheStore.bindAccount('second');
    return ManagedWalletReconnectOutcome.failed;
  }
}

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

/// A wallet to reconnect while nobody is named yet: the session is first named
/// during the wait [boundDuring], and belongs to the account of [accountWallet].
class _Returning extends WalletProvider {
  _Returning(this.boundDuring, this.accountWallet) : super(deferInit: true) {
    setCurrentWalletAddressForTesting('mine');
  }

  final String boundDuring;
  final String accountWallet;
  final recoveries = <String>[];
  bool _connected = false;

  void _bind(String wait) {
    if (boundDuring == wait) AccountCacheStore.bindAccount('returned');
  }

  @override
  bool get canTransact => _connected;

  @override
  Future<bool> isManagedReconnectEligible() async {
    _bind('eligibility');
    return true;
  }

  @override
  Future<String?> readAccountWallet() async => accountWallet;

  @override
  Future<ManagedWalletReconnectOutcome> recoverManagedWalletSession({
    String? walletAddress,
    bool refreshBackendSession = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    recoveries.add(accountScope!.account);
    _bind('restore');
    // As the provider does: an ended scope does nothing.
    if (!accountScope.isCurrent) return ManagedWalletReconnectOutcome.failed;
    _connected = true;
    return ManagedWalletReconnectOutcome.signerRestored;
  }
}

void main() {
  for (final wait in ['eligibility', 'restore']) {
    for (final owner in ['mine', 'theirs']) {
      testWidgets('a session first named during $wait, wallet $owner',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        AccountCacheStore.bindAccount('');
        addTearDown(() => AccountCacheStore.bindAccount(''));
        final wallet = _Returning(wait, owner);
        addTearDown(wallet.dispose);
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => unawaited(
                  WalletReconnectAction.reconnect(context, wallet),
                ),
                child: const Text('Reconnect'),
              ),
            ),
          ),
        ));
        final l10n =
            AppLocalizations.of(tester.element(find.text('Reconnect')))!;

        await tester.tap(find.text('Reconnect'));
        await tester.pumpAndSettle();

        final mine = owner == 'mine';
        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.text(mine
              ? l10n.walletReconnectSuccessToast
              : l10n.walletReconnectManualRequiredToast),
          findsOneWidget,
        );
        // Nothing goes on for an account with another wallet.
        expect(wallet.recoveries.contains('returned'), mine);
        expect(wallet.canTransact, mine);
      });
    }
  }

  const changes = [
    'another account',
    'signed out',
    'page gone',
    'account in recovery',
  ];
  for (final change in [...changes, 'nothing']) {
    // Only an eligible account gets as far as a recovery.
    for (final eligible in [true, if (change != 'account in recovery') false]) {
      testWidgets('reconnect after the wait: $change, eligible $eligible',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        AccountCacheStore.bindAccount('first');
        addTearDown(() => AccountCacheStore.bindAccount(''));
        final wallet = _HeldWallet()
          ..leftDuringRecovery = change == 'account in recovery';
        addTearDown(wallet.dispose);
        Widget app(Widget home) => MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              routes: {
                '/connect-wallet': (_) => const Scaffold(body: Text('Wallets')),
              },
              home: Scaffold(body: home),
            );
        await tester.pumpWidget(app(Builder(
          builder: (context) => TextButton(
            onPressed: () => unawaited(WalletReconnectAction.reconnect(
              context,
              wallet,
            )),
            child: const Text('Reconnect'),
          ),
        )));

        await tester.tap(find.text('Reconnect'));
        if (change == 'another account') {
          AccountCacheStore.bindAccount('second');
        }
        if (change == 'signed out') AccountCacheStore.bindAccount('');
        if (change == 'page gone') {
          await tester.pumpWidget(app(const Text('Elsewhere')));
        }
        wallet.eligibility.complete(eligible);
        await tester.pumpAndSettle();

        final goesOn = change == 'nothing';
        final recovers = goesOn || change == 'account in recovery';
        expect(wallet.recoveries, hasLength(recovers && eligible ? 1 : 0));
        expect(find.byType(SnackBar),
            goesOn && eligible ? findsOneWidget : findsNothing);
        expect(find.text('Wallets'),
            goesOn && !eligible ? findsOneWidget : findsNothing);
        if (goesOn && eligible) {
          expect(wallet.recoveries.single.$1, isTrue);
          expect(wallet.recoveries.single.$2?.account, 'first');
          // A failed recovery is not called a refreshed session.
          final l10n =
              AppLocalizations.of(tester.element(find.text('Reconnect')))!;
          expect(find.text(l10n.walletReconnectManualRequiredToast),
              findsOneWidget);
        }
      });
    }
  }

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
              WalletReconnectAction.reconnect(context, wallet),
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
                    WalletReconnectAction.reconnect(context, wallet),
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
