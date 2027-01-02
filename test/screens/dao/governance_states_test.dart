import 'package:art_kubus/models/dao.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/dao/governance_hub.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/widgets/common/kubus_action_tile.dart';
import 'package:art_kubus/widgets/dao/governance_parts.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';

class _FakeDao extends DAOProvider {
  _FakeDao({this.active = const <Proposal>[], this.failure});

  final List<Proposal> active;
  final Object? failure;

  @override
  List<Proposal> get proposals => active;

  @override
  List<Proposal> getActiveProposals() => active;

  @override
  List<Delegate> get delegates => const <Delegate>[];

  @override
  List<Vote> get votes => const <Vote>[];

  @override
  bool get isLoading => false;

  @override
  Object? get loadError => failure;

  @override
  bool readFailed(DaoList list) => failure != null;

  @override
  Future<void> refreshData({bool force = false}) async {}
}

Proposal _proposal() => Proposal(
      id: 'p-1',
      title: 'Open the winter mural fund',
      description: 'Allocate a small budget to restore two public murals.',
      type: ProposalType.community,
      status: ProposalStatus.voting,
      proposer: 'wallet-proposer',
      createdAt: DateTime.utc(2026, 9, 1),
      votingEndDate: DateTime.utc(2099, 1, 10),
      yesVotes: 30,
      noVotes: 10,
      quorumRequired: 0.1,
    );

Future<void> _pump(WidgetTester tester, DAOProvider dao) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'DAO_onboarding_completed': true,
    'Governance_onboarding_completed': true,
  });
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: const GovernanceHub(),
    extraProviders: [ChangeNotifierProvider<DAOProvider>.value(value: dao)],
  );
  // Restore before expect(): the harness collects errors until teardown.
  FlutterError.onError = prior;
  expect(errors, isEmpty);
}

/// Wallet state is seeded through the provider's test hooks; deferInit keeps
/// the real wallet bootstrap (secure storage, network) out of the test.
class _GovernanceWallet extends WalletProvider {
  _GovernanceWallet() : super(deferInit: true);
}

EncryptedWalletBackupDefinition _governanceBackup() {
  return EncryptedWalletBackupDefinition(
    walletAddress: 'wallet123',
    version: 1,
    kdfName: 'argon2id',
    kdfParams: const <String, dynamic>{'iterations': 1},
    salt: 'salt',
    wrappedDekNonce: 'wrappedNonce',
    wrappedDekCiphertext: 'wrappedCipher',
    mnemonicNonce: 'mnemonicNonce',
    mnemonicCiphertext: 'mnemonicCipher',
    passkeys: const <WalletBackupPasskeyDefinition>[],
  );
}

/// A signed-in account: a live session behind its held profile. [wallet] is
/// the linked wallet, or null for a walletless account.
ProfileProvider _signedInProfile({String? wallet}) {
  AccountSessionFixture.start(
    accountId: 'governance-account',
    wallet: wallet,
    email: wallet == null ? 'walletless@example.com' : null,
  );
  return ProfileProvider()
    ..setCurrentUser(
      UserProfile(
        id: 'profile-governance-account',
        userId: 'governance-account',
        walletAddress: wallet ?? '',
        username: 'tester',
        displayName: 'Tester',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    );
}

Future<void> _pumpWithWallet(
  WidgetTester tester,
  WalletProvider wallet, {
  Locale locale = const Locale('en'),
  ProfileProvider? profile,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'DAO_onboarding_completed': true,
    'Governance_onboarding_completed': true,
  });
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: const GovernanceHub(),
    locale: locale,
    profileProvider: profile,
    extraProviders: [
      ChangeNotifierProvider<DAOProvider>.value(value: _FakeDao()),
      ChangeNotifierProvider<WalletProvider>.value(value: wallet),
    ],
  );
  // Restore before expect(): the harness collects errors until teardown.
  FlutterError.onError = prior;
  expect(errors, isEmpty);
}

void main() {
  tearDown(AccountSessionFixture.end);

  testWidgets('a network failure is not presented as "no proposals"',
      (tester) async {
    await _pump(
      tester,
      _FakeDao(failure: Exception('SocketException: Failed host lookup')),
    );
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('No open proposals.'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('SocketException'), findsNothing);
  });

  testWidgets('an empty DAO shows the empty state, not an error',
      (tester) async {
    await _pump(tester, _FakeDao());
    expect(find.text('Retry'), findsNothing);
    expect(find.text('No open proposals.'), findsOneWidget);
  });

  testWidgets(
      'proposal entry: title, state, timeline, quorum requirement, results; '
      'never an invented quorum status', (tester) async {
    await _pump(tester, _FakeDao(active: [_proposal()]));
    expect(find.text('Open the winter mural fund'), findsOneWidget);
    expect(find.text('Community · Voting open'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Voting ends')), findsOneWidget);
    expect(find.text('Quorum: 10% of voting power'), findsOneWidget);
    expect(find.text('Quorum reached'), findsNothing);
    expect(find.text('Quorum pending'), findsNothing);
    expect(find.text('30 yes, 10 no, 0 abstained'), findsOneWidget);
  });

  testWidgets('the head counts what is open and who can be trusted',
      (tester) async {
    await _pump(tester, _FakeDao(active: [_proposal()]));
    final rows = tester
        .widgetList<GovernanceFigureRow>(find.byType(GovernanceFigureRow))
        .map((row) => '${row.label}: ${row.value}')
        .toList();
    expect(rows, ['Open proposals: 1', 'Delegates: 0']);
  });

  testWidgets('a count nobody read is a dash', (tester) async {
    await _pump(tester, _FakeDao(failure: Exception('500')));
    final values = tester
        .widgetList<GovernanceFigureRow>(find.byType(GovernanceFigureRow))
        .map((row) => row.value);
    expect(values, everyElement('–'));
  });

  group('governance does not print its sections a second time', () {
    const tabDuplicates = <String>[
      'dao_destination_treasury',
      'dao_destination_delegation',
      'dao_destination_voting_history',
      'dao_destination_create_proposal',
    ];

    testWidgets(
        'with proposals, no tile merely repeats a section; proposals stay '
        'content', (tester) async {
      await _pump(tester, _FakeDao(active: [_proposal()]));

      for (final key in tabDuplicates) {
        expect(find.byKey(ValueKey<String>(key)), findsNothing, reason: key);
      }
      expect(find.byType(KubusActionTile), findsNothing);
      expect(find.text('Open the winter mural fund'), findsOneWidget);
    });

    testWidgets('an empty list offers no signing task without the capability',
        (tester) async {
      await _pump(tester, _FakeDao());

      expect(find.text('No open proposals.'), findsOneWidget);
      for (final key in tabDuplicates) {
        expect(find.byKey(ValueKey<String>(key)), findsNothing, reason: key);
      }
      expect(
        find.byKey(const ValueKey<String>('dao_task_create_proposal')),
        findsNothing,
      );
      expect(find.text('New proposal'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(HomeChoices),
          matching: find.text('Create'),
        ),
        findsNothing,
      );
    });
  });

  group('participation action follows the wallet identity state', () {
    testWidgets('a walletless account is offered a connect, never a restore',
        (tester) async {
      final wallet = _GovernanceWallet()
        ..setCurrentWalletAddressForTesting(null);

      await _pumpWithWallet(tester, wallet, profile: _signedInProfile());

      expect(
        find.text(
          'Your account is signed in without a wallet. Connect one to continue with this action.',
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(KubusButton, 'Connect wallet'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(KubusButton, 'Restore wallet'),
        findsNothing,
      );
    });

    testWidgets(
        'a read-only wallet with no proven backup is offered a reconnect',
        (tester) async {
      final wallet = _GovernanceWallet()
        ..setCurrentWalletAddressForTesting('wallet123');

      await _pumpWithWallet(tester, wallet,
          profile: _signedInProfile(wallet: 'wallet123'));

      expect(
        find.widgetWithText(KubusButton, 'Reconnect'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(KubusButton, 'Restore wallet'),
        findsNothing,
      );
    });

    testWidgets(
        'a wallet with a proven backup and no local key is offered restore',
        (tester) async {
      final wallet = _GovernanceWallet()
        ..setCurrentWalletAddressForTesting('wallet123')
        ..setEncryptedWalletBackupDefinitionForTesting(_governanceBackup());

      await _pumpWithWallet(tester, wallet,
          profile: _signedInProfile(wallet: 'wallet123'));

      expect(
        find.widgetWithText(KubusButton, 'Restore wallet'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(KubusButton, 'Reconnect'),
        findsNothing,
      );
    });

    testWidgets('a walletless account reads the connect copy in Slovenian',
        (tester) async {
      final wallet = _GovernanceWallet()
        ..setCurrentWalletAddressForTesting(null);

      await _pumpWithWallet(tester, wallet,
          locale: const Locale('sl'), profile: _signedInProfile());

      expect(
        find.widgetWithText(KubusButton, 'Poveži denarnico'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(KubusButton, 'Obnovi denarnico'),
        findsNothing,
      );
    });

    testWidgets(
        'an account whose wallet link is still settling is not told to connect one',
        (tester) async {
      final wallet = _GovernanceWallet();

      await _pumpWithWallet(tester, wallet, profile: _signedInProfile());

      expect(find.text('Checking wallet status…'), findsOneWidget);
      expect(
        find.text(
          'Your account is signed in without a wallet. Connect one to continue with this action.',
        ),
        findsNothing,
      );
      expect(
        find.widgetWithText(KubusButton, 'Connect wallet'),
        findsNothing,
      );

      // The link settles without a wallet: only now is connecting offered.
      wallet.setCurrentWalletAddressForTesting(null);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Checking wallet status…'), findsNothing);
      expect(
        find.widgetWithText(KubusButton, 'Connect wallet'),
        findsOneWidget,
      );
    });
  });
}
