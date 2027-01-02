import 'package:art_kubus/features/map/shared/marker_signer_ready.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/account_session_fixture.dart';

const _walletAddress = '11111111111111111111111111111111';

class _SignerWallet extends WalletProvider {
  _SignerWallet({
    required this.address,
    required this.transactable,
    required this.signResult,
    this.onEnsure,
    this.own,
  }) : super(deferInit: true);

  /// The wallet the server names, when it is not [address].
  final String? own;

  final String? address;
  final bool transactable;
  final bool signResult;
  final Future<void> Function()? onEnsure;
  int ensureCalls = 0;

  @override
  String? get currentWalletAddress => address;

  @override
  bool get hasWalletIdentity => (address ?? '').isNotEmpty;

  @override
  bool get canTransact => transactable;

  /// The account's own wallet, as its server profile names it.
  @override
  Future<String?> readAccountWallet() async => own ?? address;

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
    ensureCalls += 1;
    await onEnsure?.call();
    return signResult;
  }
}

ProfileProvider _profile(String accountId, {String wallet = ''}) {
  return ProfileProvider()
    ..setCurrentUser(
      UserProfile(
        id: 'profile-$accountId',
        userId: accountId,
        walletAddress: wallet,
        username: 'place_account',
        displayName: 'Place account',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    );
}

Widget _harness({
  required WalletProvider wallet,
  required ProfileProvider profile,
  required Widget child,
}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routes: {
          '/onboarding': (context) => Scaffold(
                body: Text('link step '
                    '${(ModalRoute.of(context)?.settings.arguments as Map?)?['initialStepId']}'),
              ),
        },
        home: Scaffold(body: child),
      ),
    );

void main() {
  setUp(() {
    BackendApiService().setAuthTokenForTesting(null);
  });

  testWidgets('upgrades an account-linked session before the caller opens', (
    tester,
  ) async {
    AccountSessionFixture.start(accountId: 'place-account-a');
    addTearDown(AccountSessionFixture.end);
    final wallet = _SignerWallet(
      address: _walletAddress,
      transactable: true,
      signResult: true,
    );
    var opened = false;

    await tester.pumpWidget(
      _harness(
        wallet: wallet,
        profile: _profile('place-account-a', wallet: _walletAddress),
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              if (await ensureMarkerSignerReady(context)) opened = true;
            },
            child: const Text('open marker form'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open marker form'));
    await tester.pump();

    expect(wallet.ensureCalls, 1);
    expect(opened, isTrue);
  });

  testWidgets('a wallet stored on another device stops before opening', (
    tester,
  ) async {
    AccountSessionFixture.start(
      accountId: 'place-account-a',
      wallet: _walletAddress,
    );
    addTearDown(AccountSessionFixture.end);
    final wallet = _SignerWallet(
      address: _walletAddress,
      transactable: false,
      signResult: false,
    );
    var opened = false;

    await tester.pumpWidget(
      _harness(
        wallet: wallet,
        profile: _profile('place-account-a', wallet: _walletAddress),
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              if (await ensureMarkerSignerReady(context)) opened = true;
            },
            child: const Text('open marker form'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open marker form'));
    await tester.pump();

    expect(opened, isFalse);
    expect(wallet.ensureCalls, 0);
    expect(
      find.text(
        AppLocalizations.of(tester.element(find.text('open marker form')))!
            .mapMarkerWalletNotHere,
      ),
      findsOneWidget,
    );
    // The sentence comes with its way out, not with another try.
    expect(find.text('Restore wallet'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a missing wallet stops before any signer request', (
    tester,
  ) async {
    AccountSessionFixture.start(accountId: 'place-account-a');
    addTearDown(AccountSessionFixture.end);
    final wallet = _SignerWallet(
      address: null,
      transactable: false,
      signResult: false,
    );
    var opened = false;

    await tester.pumpWidget(
      _harness(
        wallet: wallet,
        profile: _profile('place-account-a'),
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              if (await ensureMarkerSignerReady(context)) opened = true;
            },
            child: const Text('open marker form'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open marker form'));
    await tester.pump();

    expect(opened, isFalse);
    expect(wallet.ensureCalls, 0);
    expect(
      find.text(
        AppLocalizations.of(tester.element(find.text('open marker form')))!
            .mapMarkerCreateWalletRequired,
      ),
      findsOneWidget,
    );
  });

  testWidgets("a wallet that is not the account's own is never asked to sign", (
    tester,
  ) async {
    AccountSessionFixture.start(accountId: 'place-account-a');
    addTearDown(AccountSessionFixture.end);
    for (final (own, linkStep) in [('', true), ('another-wallet', false)]) {
      final wallet = _SignerWallet(
        address: _walletAddress,
        transactable: true,
        signResult: true,
        own: own,
      );
      var opened = false;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _harness(
          wallet: wallet,
          profile: _profile('place-account-a'),
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                if (await ensureMarkerSignerReady(context)) opened = true;
              },
              child: const Text('open marker form'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open marker form'));
      await tester.pumpAndSettle();

      expect(opened, isFalse);
      expect(wallet.ensureCalls, 0);
      final l10n =
          AppLocalizations.of(tester.element(find.text('open marker form')))!;
      expect(
        find.text(linkStep
            ? l10n.mapMarkerCreateWalletRequired
            : l10n.mapMarkerWalletNotHere),
        findsOneWidget,
      );
      if (!linkStep) continue;
      // The way out leads to the link step, not to the page of a wallet the
      // account does not have.
      await tester.tap(find.text(l10n.walletPromptSetUpAction));
      await tester.pumpAndSettle();
      expect(find.text('link step walletConnect'), findsOneWidget);
    }
  });

  testWidgets('a refused signature says so and never opens', (tester) async {
    AccountSessionFixture.start(accountId: 'place-account-a');
    addTearDown(AccountSessionFixture.end);
    final wallet = _SignerWallet(
      address: _walletAddress,
      transactable: true,
      signResult: false,
    );
    var opened = false;

    await tester.pumpWidget(
      _harness(
        wallet: wallet,
        profile: _profile('place-account-a', wallet: _walletAddress),
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              if (await ensureMarkerSignerReady(context)) opened = true;
            },
            child: const Text('open marker form'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open marker form'));
    await tester.pump();

    expect(opened, isFalse);
    expect(wallet.ensureCalls, 1);
    expect(
      find.text(
        AppLocalizations.of(tester.element(find.text('open marker form')))!
            .mapMarkerSignNotConfirmed,
      ),
      findsOneWidget,
    );
  });

  testWidgets('an account switch during signing drops the old request', (
    tester,
  ) async {
    const accountA = 'place-account-a';
    const accountB = 'place-account-b';
    AccountSessionFixture.start(accountId: accountA);
    addTearDown(AccountSessionFixture.end);
    final profile = _profile(accountA, wallet: _walletAddress);
    final wallet = _SignerWallet(
      address: _walletAddress,
      transactable: true,
      signResult: true,
      onEnsure: () async {
        AccountSessionFixture.start(accountId: accountB);
        profile.setCurrentUser(
          UserProfile(
            id: 'profile-$accountB',
            userId: accountB,
            walletAddress: _walletAddress,
            username: 'next_account',
            displayName: 'Next account',
            bio: '',
            avatar: '',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        );
      },
    );
    var opened = false;

    await tester.pumpWidget(
      _harness(
        wallet: wallet,
        profile: profile,
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              if (await ensureMarkerSignerReady(context)) opened = true;
            },
            child: const Text('open marker form'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open marker form'));
    await tester.pump();

    expect(opened, isFalse);
    expect(wallet.ensureCalls, 1);
    expect(
      find.text(
        AppLocalizations.of(tester.element(find.text('open marker form')))!
            .mapMarkerSignNotConfirmed,
      ),
      findsNothing,
    );
  });
}
