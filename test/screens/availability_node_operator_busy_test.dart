import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/settings/availability_node_operator_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/node/node_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/node_fixtures.dart';

const _walletAddress = 'wallet123wallet123wallet123wallet123';

class _Wallet extends WalletProvider {
  _Wallet({required this.accountWallet, this.signer}) : super(deferInit: true);

  final Future<String?> Function() accountWallet;
  final Future<bool>? signer;
  int accountWalletReads = 0;
  int sessionChecks = 0;

  @override
  String? get currentWalletAddress => _walletAddress;

  @override
  Future<String?> readAccountWallet() {
    accountWalletReads++;
    return accountWallet();
  }

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
    sessionChecks++;
    return await signer ?? true;
  }
}

class _Profile extends ProfileProvider {
  UserProfile _user = _named('owner', _walletAddress);

  static UserProfile _named(String id, String wallet) => UserProfile(
        id: id,
        userId: id,
        walletAddress: wallet,
        username: id,
        displayName: id,
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  bool _signedOut = false;

  void becomeAnother() {
    _user = _named('next', 'next456next456next456next456next456');
    _signedOut = false;
    notifyListeners();
  }

  void leave() {
    _signedOut = true;
    notifyListeners();
  }

  void comeBack() {
    _signedOut = false;
    notifyListeners();
  }

  @override
  UserProfile? get currentUser => _signedOut ? null : _user;

  @override
  bool get isSignedIn => !_signedOut;
}

class _Operator extends AvailabilityOperatorProvider {
  _Operator({
    this.kept = const <AvailabilityOperatorTokenRecord>[],
    this.held,
    this.refusesHeld = false,
    this.heldRevoke,
  });

  /// Holds every revoke until it is answered.
  final Future<void>? heldRevoke;

  /// Holds every create until it is answered.
  final Future<void>? held;
  final bool refusesHeld;
  final List<AvailabilityOperatorTokenRecord> kept;
  int creates = 0;
  int revokes = 0;

  @override
  List<AvailabilityOperatorTokenRecord> get tokens => kept;

  @override
  Future<void> revokeToken({
    required String tokenId,
    required String walletAddress,
  }) async {
    revokes++;
    await heldRevoke;
    throw StateError('refused');
  }

  @override
  Future<void> loadTokens({required String walletAddress}) async {}

  @override
  Future<CreatedAvailabilityOperatorToken> createToken({
    required String label,
    required String walletAddress,
    required int expiresInDays,
  }) async {
    creates++;
    if (held != null) await held;
    if (held == null ? creates == 1 : refusesHeld) {
      throw StateError('request refused');
    }
    return const CreatedAvailabilityOperatorToken(
      token: 'kubus_node_test_token',
      record: AvailabilityOperatorTokenRecord(
        id: 'token-1',
        label: 'Operator token',
        walletAddress: _walletAddress,
        tokenPrefix: 'kubus_node_test',
        status: 'active',
      ),
    );
  }
}

/// The page with its tokens unfolded.
Future<AppLocalizations> _openTokens(
  WidgetTester tester,
  _Wallet wallet,
  AvailabilityOperatorProvider operator, {
  KubusNodeProvider? node,
  _Profile? account,
}) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  final profile = account ?? _Profile();
  addTearDown(wallet.dispose);
  addTearDown(operator.dispose);
  addTearDown(profile.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<AvailabilityOperatorProvider>.value(
            value: operator),
        ChangeNotifierProvider<KubusNodeProvider>(
            create: (_) => node ?? KubusNodeProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
        ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
        ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
        ChangeNotifierProvider(create: (_) => MainTabProvider()),
      ],
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AvailabilityNodeOperatorScreen(),
      ),
    ),
  );
  await tester.pump();
  final l10n = AppLocalizations.of(
    tester.element(find.byType(AvailabilityNodeOperatorScreen)),
  )!;
  final setup = find.text(l10n.kubusNodeSecuritySetup);
  await tester.ensureVisible(setup);
  await tester.tap(setup);
  await tester.pumpAndSettle();
  final advanced = find.text(l10n.kubusNodeAdvancedOperatorSetup);
  await tester.ensureVisible(advanced);
  await tester.tap(advanced);
  await tester.pumpAndSettle();
  return l10n;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Node disclosure has a family chevron and keyboard state',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: NodeDisclosure(
            title: 'Advanced details',
            children: [Text('Extra values')],
          ),
        ),
      ),
    );

    expect(find.byType(ExpansionTile), findsNothing);
    expect(
      tester.widgetList<KubusIcon>(find.byType(KubusIcon)).single.glyph,
      KubusGlyph.chevron,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
    final disclosure = find.bySemanticsLabel('Advanced details');
    expect(
      tester.getSemantics(disclosure),
      isSemantics(hasExpandedState: true, isExpanded: false),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('Extra values'), findsOneWidget);
    expect(
      tester.getSemantics(disclosure),
      isSemantics(hasExpandedState: true, isExpanded: true),
    );
    semanticsHandle.dispose();
  });

  testWidgets('one submit at a time through the result dialog and retry',
      (tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final lookupStarted = Completer<void>();
    final releaseLookup = Completer<String?>();
    final wallet = _Wallet(accountWallet: () {
      if (!lookupStarted.isCompleted) lookupStarted.complete();
      return releaseLookup.future;
    });
    final operator = _Operator();
    final l10n = await _openTokens(tester, wallet, operator);
    final createNodeButton = find.byKey(
      const ValueKey<String>('availability-node-create'),
    );
    final create = find.descendant(
      of: createNodeButton,
      matching: find.byType(TextButton),
    );

    await tester.ensureVisible(create);
    await tester.tap(create);
    // Both taps reach the same pre-frame button. The synchronous guard in its
    // callback must prevent a second wallet lookup.
    await tester.tap(create);
    await tester.pump();
    expect(lookupStarted.isCompleted, isTrue);
    expect(wallet.accountWalletReads, 1);
    expect(operator.creates, 0);
    expect(tester.widget<NodeButton>(createNodeButton).busy, isTrue);
    expect(tester.widget<NodeButton>(createNodeButton).onPressed, isNull);

    releaseLookup.complete(_walletAddress);
    await tester.pumpAndSettle();
    expect(operator.creates, 1);
    // The sentence alone, without the text of the error.
    expect(find.text(l10n.availabilityNodeCreateFailedToast), findsOneWidget);
    expect(tester.widget<NodeButton>(createNodeButton).busy, isFalse);
    expect(tester.widget<NodeButton>(createNodeButton).onPressed, isNotNull);

    await tester.tap(create);
    // The button stays busy behind the result, so nothing here ever settles.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(wallet.accountWalletReads, 2);
    expect(wallet.sessionChecks, 2);
    expect(operator.creates, 2);
    expect(find.text(l10n.availabilityNodeCreatedTitle), findsOneWidget);
    expect(tester.widget<NodeButton>(createNodeButton).busy, isTrue);
    expect(tester.widget<NodeButton>(createNodeButton).onPressed, isNull);

    await tester.tap(find.text(l10n.availabilityNodeCopySnippetButton));
    await tester.pumpAndSettle();
    expect(operator.creates, 2);
    expect(find.text(l10n.availabilityNodeCreatedTitle), findsNothing);
    expect(tester.widget<NodeButton>(createNodeButton).busy, isFalse);
    expect(tester.widget<NodeButton>(createNodeButton).onPressed, isNotNull);
  });

  for (final wait in ['signer', 'token', 'refusal']) {
    testWidgets('nothing of the person before is said after the $wait wait',
        (tester) async {
      final signer = Completer<bool>();
      final held = Completer<void>();
      final account = _Profile();
      final operator =
          _Operator(held: held.future, refusesHeld: wait == 'refusal');
      final l10n = await _openTokens(
        tester,
        _Wallet(
          accountWallet: () async => _walletAddress,
          signer: wait == 'signer' ? signer.future : null,
        ),
        operator,
        account: account,
      );
      final create = find.descendant(
        of: find.byKey(const ValueKey<String>('availability-node-create')),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.pump();

      account.becomeAnother();
      await tester.pump();
      if (wait == 'signer') signer.complete(true);
      held.complete();
      await tester.pumpAndSettle();

      expect(operator.creates, wait == 'signer' ? 0 : 1);
      expect(find.text(l10n.availabilityNodeCreatedTitle), findsNothing);
      expect(find.text(l10n.availabilityNodeCopyTokenButton), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  for (final leaves in [false, true]) {
    testWidgets(
        'a copied snippet is told to the one who pressed Copy, '
        'leaves: $leaves', (tester) async {
      final clipboard = Completer<void>();
      var writes = 0;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          writes++;
          await clipboard.future;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final account = _Profile();
      final l10n = await _openTokens(
        tester,
        _Wallet(accountWallet: () async => _walletAddress),
        _Operator(held: Future<void>.value()),
        account: account,
      );
      final create = find.descendant(
        of: find.byKey(const ValueKey<String>('availability-node-create')),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text(l10n.availabilityNodeCopySnippetButton));
      await tester.pump();
      if (leaves) account.becomeAnother();
      await tester.pump();
      clipboard.complete();
      await tester.pumpAndSettle();

      expect(writes, 1);
      expect(find.text(l10n.availabilityNodeSnippetCopiedToast),
          leaves ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('a refused clipboard keeps the token on the screen',
      (tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        throw PlatformException(code: 'refused');
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final l10n = await _openTokens(
      tester,
      _Wallet(accountWallet: () async => _walletAddress),
      _Operator(held: Future<void>.value()),
    );
    final create = find.descendant(
      of: find.byKey(const ValueKey<String>('availability-node-create')),
      matching: find.byType(TextButton),
    );
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text(l10n.availabilityNodeCopySnippetButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text(l10n.availabilityNodeCreatedTitle), findsOneWidget);
    expect(find.text(l10n.walletCopyUnavailableToast), findsOneWidget);
    expect(find.text(l10n.availabilityNodeSnippetCopiedToast), findsNothing);
  });

  testWidgets('a late refused revoke is not told to the next account',
      (tester) async {
    final held = Completer<void>();
    final account = _Profile();
    final operator = _Operator(
      heldRevoke: held.future,
      kept: const [
        AvailabilityOperatorTokenRecord(
          id: 'token-1',
          label: 'Studio node',
          walletAddress: _walletAddress,
          tokenPrefix: 'kubus_node_test',
          status: 'active',
        ),
      ],
    );
    final l10n = await _openTokens(
      tester,
      _Wallet(accountWallet: () async => _walletAddress),
      operator,
      account: account,
    );
    final revoke = find.text(l10n.commonDelete);
    await tester.ensureVisible(revoke);
    await tester.tap(revoke);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.commonDelete).last);
    await tester.pumpAndSettle();

    account.becomeAnother();
    await tester.pump();
    held.complete();
    await tester.pumpAndSettle();

    expect(operator.revokes, 1);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final (ended, returning) in [
    ('POST operator-tokens', 'owner'),
    ('GET operator-tokens', 'owner'),
    ('GET operator-dashboard', 'owner'),
    ('POST operator-tokens', 'next'),
  ]) {
    testWidgets('a session that ends during $ended, then $returning signs in',
        (tester) async {
      var lists = 0;
      String? holding;
      final release = Completer<void>();
      http.Response json(Object body) => http.Response(jsonEncode(body), 200,
          headers: const {'content-type': 'application/json'});
      AccountSessionFixture.start(accountId: 'owner');
      addTearDown(AccountSessionFixture.end);
      BackendApiService().setHttpClient(MockClient((request) async {
        final name = '${request.method} ${request.url.pathSegments.last}';
        if (name == 'GET operator-tokens') lists++;
        if (name == holding) {
          holding = null;
          await release.future;
        }
        if (name == 'POST operator-tokens') {
          return json({
            'data': {
              'token': 'kubus_node_unseen',
              'record': <String, Object>{}
            },
          });
        }
        return json({'data': <String, Object>{}});
      }));
      final account = _Profile();
      final l10n = await _openTokens(
        tester,
        _Wallet(accountWallet: () async => _walletAddress),
        AvailabilityOperatorProvider(),
        account: account,
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.availabilityNodeUnseenTokenHint), findsNothing);
      final create = find.descendant(
        of: find.byKey(const ValueKey<String>('availability-node-create')),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(create);
      holding = ended;
      await tester.tap(create);
      await tester.pump();
      await tester.pump();

      // As a forced sign-out does it: no credential, and the owners are told.
      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      account.leave();
      await tester.pump();
      release.complete();
      await tester.pumpAndSettle();
      expect(find.text('kubus_node_unseen'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      final read = lists;

      AccountSessionFixture.start(accountId: returning);
      returning == 'owner' ? account.comeBack() : account.becomeAnother();
      await tester.pumpAndSettle();

      expect(lists, greaterThan(read));
      expect(find.text(l10n.availabilityNodeUnseenTokenHint),
          returning == 'owner' ? findsOneWidget : findsNothing);
      expect(find.text('kubus_node_unseen'), findsNothing);
    });
  }

  testWidgets('a Node that cannot be reached is not said to contribute',
      (tester) async {
    for (final reached in [true, false]) {
      final l10n = await _openTokens(tester,
          _Wallet(accountWallet: () async => _walletAddress), _Operator(),
          node: FakeNode(
            snapshot: fullSnapshot,
            state: reached
                ? KubusNodeConnectionState.paired
                : KubusNodeConnectionState.unavailable,
          ));
      expect(find.text('Studio tower'), findsOneWidget);
      expect(find.text(l10n.kubusNodeParticipationContributing),
          reached ? findsOneWidget : findsNothing);
      expect(find.text(l10n.kubusNodeOffline),
          reached ? findsNothing : findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a token that could not be revoked is said to be kept',
      (tester) async {
    final operator = _Operator(kept: const [
      AvailabilityOperatorTokenRecord(
        id: 'token-1',
        label: 'Studio node',
        walletAddress: _walletAddress,
        tokenPrefix: 'kubus_node_test',
        status: 'active',
      ),
    ]);
    final l10n = await _openTokens(
        tester, _Wallet(accountWallet: () async => _walletAddress), operator);

    final revoke = find.text(l10n.commonDelete);
    await tester.ensureVisible(revoke);
    await tester.tap(revoke);
    await tester.pumpAndSettle();
    // The dialog stands above the row and has the same word.
    await tester.tap(find.text(l10n.commonDelete).last);
    await tester.pumpAndSettle();

    expect(operator.revokes, 1);
    expect(tester.takeException(), isNull);
    expect(find.text(l10n.availabilityNodeRevokeFailedToast), findsOneWidget);
    expect(find.text('Studio node'), findsOneWidget);
  });

  testWidgets('token states and dates use localized words and date format',
      (tester) async {
    final expires = DateTime(2027, 1, 29, 14, 3, 11);
    final operator = _Operator(kept: [
      for (final (id, status) in [
        ('active-token', 'active'),
        ('revoked-token', 'revoked'),
        ('expired-token', 'expired'),
        ('unknown-token', 'future-state'),
      ])
        AvailabilityOperatorTokenRecord(
          id: id,
          label: 'Record $id',
          walletAddress: _walletAddress,
          tokenPrefix: 'prefix-$id',
          status: status,
          expiresAt: expires,
        ),
    ]);
    final l10n = await _openTokens(
      tester,
      _Wallet(accountWallet: () async => _walletAddress),
      operator,
    );

    expect(find.textContaining(l10n.securityHubStatusActive), findsOneWidget);
    expect(
      find.textContaining(l10n.verificationRequestStatusRevoked),
      findsOneWidget,
    );
    expect(
      find.textContaining(l10n.spatialNetworkStateExpired),
      findsOneWidget,
    );
    final pageContext = tester.element(
      find.byType(AvailabilityNodeOperatorScreen),
    );
    expect(
      find.textContaining(KubusDateFormat.dateTime(pageContext, expires)),
      findsNWidgets(4),
    );
    expect(find.textContaining('future-state'), findsNothing);
    expect(find.textContaining('Record unknown-token'), findsOneWidget);
  });
}
