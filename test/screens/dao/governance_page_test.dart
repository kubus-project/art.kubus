import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/models/dao.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/web3/dao/governance_hub.dart';
import 'package:art_kubus/screens/web3/dao/propose_page.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:art_kubus/widgets/dao/governance_delegates.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';

class _Dao extends DAOProvider {
  _Dao({this.failure, this.myVotes = const <Vote>[]});

  final Object? failure;
  final List<Vote> myVotes;
  final List<(String, VoteChoice)> cast = <(String, VoteChoice)>[];

  bool get _read => failure == null;

  @override
  List<Proposal> get proposals => !_read
      ? const []
      : [
          Proposal(
            id: 'p-1',
            title: 'Open the winter mural fund',
            description: 'Set aside a small budget to restore two murals.',
            type: ProposalType.rewards,
            status: ProposalStatus.voting,
            proposer: 'wallet-proposer',
            createdAt: DateTime.utc(2026, 9, 1),
            votingEndDate: DateTime.utc(2027, 1, 14),
            yesVotes: 12,
            noVotes: 3,
            abstainVotes: 1,
          ),
          Proposal(
            id: 'p-0',
            title: 'Open the archive to schools',
            description: 'Let teachers use the public pictures.',
            type: ProposalType.community,
            status: ProposalStatus.passed,
            proposer: 'wallet-proposer',
            createdAt: DateTime.utc(2026, 8, 1),
          ),
        ];

  @override
  List<Proposal> getActiveProposals() =>
      proposals.where((p) => p.isActive).toList();

  @override
  Proposal? getProposalById(String id) =>
      proposals.where((p) => p.id == id).firstOrNull;

  @override
  List<Vote> get votes => _read ? myVotes : const [];

  @override
  List<Delegate> get delegates => !_read
      ? const []
      : [
          Delegate(
            id: 'd-1',
            name: 'Maja Novak',
            description: '',
            address: 'wallet-delegate',
            votingPower: 1200,
            delegatorCount: 4,
            participationRate: 0.75,
            joinedAt: DateTime.utc(2026, 1, 1),
          ),
        ];

  @override
  List<DAOTransaction> get transactions => !_read
      ? const []
      : [
          DAOTransaction(
            id: 't-1',
            type: 'treasury',
            description: 'Mural restoration',
            amount: -40,
            currency: 'KUB8',
            timestamp: DateTime.now().subtract(const Duration(days: 3)),
            txHash: 'hash',
            status: 'confirmed',
          ),
        ];

  @override
  bool get isLoading => false;

  @override
  Object? get loadError => failure;

  @override
  bool readFailed(DaoList list) => failure != null;

  @override
  double? get treasuryOnChainBalance => null;

  @override
  Future<void> ensureTreasuryOnChainBalance() async {}

  @override
  Future<void> refreshData({bool force = false}) async {}

  @override
  Future<void> castVote({
    required String proposalId,
    required VoteChoice choice,
    String? reason,
    String? txHash,
  }) async {
    cast.add((proposalId, choice));
  }
}

class _NetworkDao extends DAOProvider {
  @override
  Future<void> ensureTreasuryOnChainBalance() async {}
}

class _Wallet extends WalletProvider {
  _Wallet({this.signer = false}) : super(deferInit: true) {
    setCurrentWalletAddressForTesting('wallet123');
  }

  final bool signer;

  @override
  Future<void> ensureWalletData({Duration maxAge = Duration.zero}) async {}

  @override
  WalletAuthoritySnapshot get authority => WalletAuthoritySnapshot(
        state: signer
            ? WalletAuthorityState.localSignerReady
            : WalletAuthorityState.walletReadOnly,
        signerSource:
            signer ? WalletSignerSource.local : WalletSignerSource.none,
        walletAddress: 'wallet123',
        hasLocalSigner: signer,
        hasExternalSigner: false,
        externalWalletConnected: false,
        externalWalletName: null,
        hasEncryptedBackup: false,
        encryptedBackupStatusKnown: true,
        hasPasskeyProtection: false,
        mnemonicBackupRequired: false,
        recoveryNeeded: false,
      );
}

/// The wallet that may vote holds five whole KUB8.
class _Web3 extends Web3Provider {
  @override
  double? get kub8Balance => 5;
}

ProfileProvider _profile() {
  AccountSessionFixture.start(
    accountId: 'governance-account',
    wallet: 'wallet123',
  );
  return ProfileProvider()
    ..setCurrentUser(
      UserProfile(
        id: 'profile-governance-account',
        userId: 'governance-account',
        walletAddress: 'wallet123',
        username: 'tester',
        displayName: 'Tester',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    );
}

Future<List<String>> _pump(
  WidgetTester tester, {
  DAOProvider? dao,
  bool signer = true,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  Widget child = const GovernanceHub(),
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child,
    size: size,
    locale: locale,
    textScale: textScale,
    profileProvider: _profile(),
    extraProviders: [
      ChangeNotifierProvider<DAOProvider>.value(value: dao ?? _Dao()),
      ChangeNotifierProvider<WalletProvider>.value(
          value: _Wallet(signer: signer)),
      ChangeNotifierProvider<Web3Provider>(create: (_) => _Web3()),
    ],
  );
  FlutterError.onError = prior;
  return errors;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
}

Future<void> _section(WidgetTester tester, int index) async {
  final choice = find.byKey(ValueKey<String>('governance-tab-$index'),
      skipOffstage: false);
  await _show(tester, choice);
  await tester.tap(choice);
  await _settle(tester);
}

/// Scrolls through the whole page so that everything below the fold is built
/// and laid out too.
Future<void> _scrollThrough(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 100));
  }
  for (var i = 0; i < 6; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 500));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  tearDown(AccountSessionFixture.end);

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    for (final locale in const ['en', 'sl']) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets(
            'every section builds at ${size.width.toInt()} $locale x$scale '
            'with one title and at most one Back', (tester) async {
          final errors = await _pump(tester,
              size: size, locale: Locale(locale), textScale: scale);
          final prior = FlutterError.onError;
          FlutterError.onError = (d) => errors.add('$d');
          try {
            for (var section = 0; section < 4; section++) {
              await _section(tester, section);
              await _scrollThrough(tester);
            }
          } finally {
            FlutterError.onError = prior;
          }
          expect(errors, isEmpty);
          expect(find.byType(KubusSquareTitle), findsOneWidget);
          expect(find.byTooltip(locale == 'en' ? 'Back' : 'Nazaj'),
              anyOf(findsNothing, findsOneWidget));
        });
        testWidgets(
            'the new proposal builds at ${size.width.toInt()} $locale x$scale',
            (tester) async {
          final errors = await _pump(tester,
              size: size,
              locale: Locale(locale),
              textScale: scale,
              child: const ProposePage());
          expect(errors, isEmpty);
          expect(find.byType(KubusSquareTitle), findsOneWidget);
          expect(find.byTooltip(locale == 'en' ? 'Back' : 'Nazaj'),
              anyOf(findsNothing, findsOneWidget));
        });
      }
    }
  }

  testWidgets('every vote of the wallet can be read', (tester) async {
    await _pump(tester,
        dao: _Dao(myVotes: [
          for (var i = 0; i < 12; i++)
            Vote(
              id: 'v-$i',
              proposalId: 'p-0',
              voter: 'wallet123',
              choice: VoteChoice.no,
              votingPower: 5,
              timestamp: DateTime.utc(2026, 8, 3 + i),
            ),
        ]));
    await _section(tester, 1);
    expect(find.textContaining('You voted no.', skipOffstage: false),
        findsNWidgets(12));
  });

  testWidgets('each section shows its own content', (tester) async {
    await _pump(tester,
        dao: _Dao(myVotes: [
          Vote(
            id: 'v',
            proposalId: 'p-0',
            voter: 'wallet123',
            choice: VoteChoice.no,
            votingPower: 5,
            timestamp: DateTime.utc(2026, 8, 3),
          ),
        ]));
    expect(find.text('Open the winter mural fund', skipOffstage: false),
        findsOneWidget);
    expect(find.text('Open the archive to schools', skipOffstage: false),
        findsOneWidget);
    await _section(tester, 1);
    expect(find.textContaining('You voted no.', skipOffstage: false),
        findsOneWidget);
    expect(find.textContaining('Your power: 5 KUB8', skipOffstage: false),
        findsOneWidget);
    await _section(tester, 2);
    expect(find.text('Recorded treasury movements', skipOffstage: false),
        findsOneWidget);
    expect(find.text('Mural restoration', skipOffstage: false), findsOneWidget);
    await _section(tester, 3);
    expect(find.byType(GovernanceDelegateRow, skipOffstage: false),
        findsOneWidget);
  });

  testWidgets('a failed list says so once in every section', (tester) async {
    await _pump(tester, dao: _Dao(failure: Exception('500')));
    for (var section = 0; section < 4; section++) {
      await _section(tester, section);
      expect(find.text('This did not load.'), findsOneWidget,
          reason: '$section');
      expect(find.text('Retry'), findsOneWidget, reason: '$section');
    }
  });

  testWidgets('a proposal read failure shows Retry and a server 404 is empty',
      (tester) async {
    final api = BackendApiService();
    var proposalReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/dao/proposals') {
        proposalReads++;
        return proposalReads == 1
            ? http.Response('offline', 503)
            : http.Response('missing', 404);
      }
      if (request.url.path == '/api/dao/votes' ||
          request.url.path == '/api/dao/delegates' ||
          request.url.path == '/api/dao/transactions') {
        return http.Response('missing', 404);
      }
      return http.Response('unexpected test request', 503);
    }));
    addTearDown(() => api.setHttpClient(
          MockClient((_) async => http.Response('', 200)),
        ));

    final dao = _NetworkDao();
    addTearDown(dao.dispose);
    await _pump(tester, dao: dao);
    await letSessionReadsAnswer(tester);
    await _settle(tester);
    expect(
        find.text('This did not load.', skipOffstage: false), findsOneWidget);
    expect(find.text('Retry', skipOffstage: false), findsOneWidget);
    expect(proposalReads, 1);

    await tester.ensureVisible(find.text('Retry', skipOffstage: false));
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await letSessionReadsAnswer(tester);
    await _settle(tester);
    expect(proposalReads, 2);
    expect(find.text('This did not load.', skipOffstage: false), findsNothing);
    expect(
        find.text('No open proposals.', skipOffstage: false), findsOneWidget);
  });

  testWidgets('each section answers for its own list', (tester) async {
    final api = BackendApiService();
    final down = <String>{'votes'};
    api.setHttpClient(MockClient((request) async {
      final list = request.url.pathSegments.last;
      if (down.contains(list)) return http.Response('offline', 503);
      return http.Response(
        jsonEncode(<String, dynamic>{
          'data': [
            if (list == 'proposals')
              <String, dynamic>{
                'id': 'p-0',
                'title': 'Open the winter mural fund',
                'description': 'Restore two public murals.',
                'type': 'community',
                'status': 'voting',
                'proposer': 'wallet-proposer',
                'createdAt': '2026-09-01T00:00:00Z',
                'votingEndDate': '2099-01-10T00:00:00Z',
              },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));
    addTearDown(() => api.setHttpClient(
          MockClient((_) async => http.Response('', 200)),
        ));
    final failed = find.text('This did not load.', skipOffstage: false);
    final proposal =
        find.text('Open the winter mural fund', skipOffstage: false);

    final dao = _NetworkDao();
    addTearDown(dao.dispose);
    await _pump(tester, dao: dao);
    await letSessionReadsAnswer(tester);
    await _settle(tester);
    expect(proposal, findsOneWidget);
    expect(failed, findsNothing);
    await _section(tester, 1);
    expect(failed, findsOneWidget);
    await _section(tester, 2);
    expect(failed, findsNothing);
    await _section(tester, 3);
    expect(failed, findsNothing);

    // A refresh that fails keeps the proposals on the page and says so.
    down.add('proposals');
    await _section(tester, 0);
    unawaited(dao.refreshData(force: true));
    await letSessionReadsAnswer(tester);
    await _settle(tester);
    expect(proposal, findsOneWidget);
    expect(failed, findsOneWidget);
  });

  testWidgets('a vote is sent and can be answered anew', (tester) async {
    final dao = _Dao();
    await _pump(tester, dao: dao);
    await _show(tester, find.text('Vote no', skipOffstage: false));
    await tester.tap(find.text('Vote no'));
    await _settle(tester);
    expect(dao.cast, [('p-1', VoteChoice.no)]);
  });

  testWidgets('a sent vote stands in place of the buttons', (tester) async {
    await _pump(tester,
        dao: _Dao(myVotes: [
          Vote(
            id: 'v',
            proposalId: 'p-1',
            voter: 'wallet123',
            choice: VoteChoice.yes,
            votingPower: 5,
            timestamp: DateTime.utc(2026, 12, 1),
          ),
        ]));
    expect(find.text('You voted yes.', skipOffstage: false), findsOneWidget);
    expect(find.text('Vote yes', skipOffstage: false), findsNothing);
    await _show(tester, find.text('Change your vote', skipOffstage: false));
    await tester.tap(find.text('Change your vote'));
    await _settle(tester);
    expect(find.text('Vote yes', skipOffstage: false), findsOneWidget);
  });

  testWidgets('delegating is explained, then confirmed', (tester) async {
    await _pump(tester);
    await _section(tester, 3);
    await _show(
        tester, find.byType(GovernanceDelegateRow, skipOffstage: false));
    await tester.tap(find.byType(GovernanceDelegateRow));
    await _settle(tester);
    expect(find.textContaining('does not vote for you'), findsOneWidget);
    await tester.tap(find.widgetWithText(KubusButton, 'Delegate'));
    await _settle(tester);
    expect(find.text('Confirm delegation'), findsOneWidget);
  });

  testWidgets('the old create index opens the page of its own', (tester) async {
    final notifier = ValueNotifier<int>(0);
    addTearDown(notifier.dispose);
    await _pump(tester, child: GovernanceHub(selectedIndexNotifier: notifier));
    notifier.value = 2;
    await _settle(tester);
    expect(find.byType(ProposePage), findsOneWidget);
    expect(notifier.value, 0);
  });

  testWidgets('a proposal open for less than a day is not sent',
      (tester) async {
    await _pump(tester, child: const ProposePage());
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'A title');
    await tester.enterText(fields.at(1), 'What it says');
    await tester.enterText(fields.at(2), '-1');
    await _settle(tester);
    await _show(
        tester,
        find.widgetWithText(CreatorButton, 'Submit proposal',
            skipOffstage: false));
    await tester.tap(find.byType(CreatorButton));
    await _settle(tester);
    expect(find.text('Voting must stay open for at least one day.'),
        findsOneWidget);
  });

  testWidgets('no delegate shows a share nobody measured', (tester) async {
    await _pump(tester);
    await _section(tester, 3);
    expect(find.textContaining('%', skipOffstage: false), findsNothing);
  });

  testWidgets('leaving a typed proposal asks first', (tester) async {
    await _pump(tester, child: const ProposePage());
    await tester.enterText(find.byType(TextFormField).first, 'A title');
    await tester.pump();
    expect(
      tester
          .widget<CreatorUnsavedGuard>(find.byType(CreatorUnsavedGuard))
          .dirty,
      isTrue,
    );
  });

  test('nothing of the old look is left in the governance files', () {
    const files = [
      'lib/screens/web3/dao/governance_hub.dart',
      'lib/screens/web3/dao/propose_page.dart',
      'lib/screens/desktop/web3/desktop_governance_hub_screen.dart',
      'lib/widgets/dao/dao_proposal_entry.dart',
      'lib/widgets/dao/dao_proposal_status.dart',
      'lib/widgets/dao/governance_delegates.dart',
      'lib/widgets/dao/governance_delegation.dart',
      'lib/widgets/dao/governance_labels.dart',
      'lib/widgets/dao/governance_lead.dart',
      'lib/widgets/dao/governance_parts.dart',
      'lib/widgets/dao/governance_treasury.dart',
      'lib/widgets/dao/governance_votes.dart',
    ];
    final old = RegExp(
        r'\bIcons\.|Gradient|BackdropFilter|LiquidGlass|FrostedContainer|'
        r'BoxShadow|web3_onboarding|Chip\(|TabBar');
    for (final path in files) {
      final source = File(path).readAsStringSync();
      expect(old.hasMatch(source), isFalse, reason: path);
      expect(source.split('\n').length, lessThan(640), reason: path);
    }
  });
}
