import 'dart:async';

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
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/node/node_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/node_fixtures.dart';

const _walletAddress = 'wallet123wallet123wallet123wallet123';

class _Wallet extends WalletProvider {
  _Wallet({required this.accountWallet}) : super(deferInit: true);

  final Future<String?> Function() accountWallet;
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
    return true;
  }
}

class _Profile extends ProfileProvider {
  final UserProfile _user = UserProfile(
    id: 'owner',
    userId: 'owner',
    walletAddress: _walletAddress,
    username: 'owner',
    displayName: 'Owner',
    bio: '',
    avatar: '',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  @override
  UserProfile? get currentUser => _user;

  @override
  bool get isSignedIn => true;
}

class _Operator extends AvailabilityOperatorProvider {
  _Operator({this.kept = const <AvailabilityOperatorTokenRecord>[]});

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
    if (creates == 1) throw StateError('first request refused');
    return const CreatedAvailabilityOperatorToken(
      token: 'kubus_node_test_token',
      record: AvailabilityOperatorTokenRecord(
        id: 'token-1',
        label: 'Operator token',
        walletAddress: _walletAddress,
        tokenPrefix: 'kubus_node_test',
        scopes: <String>['node:read'],
        status: 'active',
      ),
    );
  }
}

/// The page with its tokens unfolded.
Future<AppLocalizations> _openTokens(
  WidgetTester tester,
  _Wallet wallet,
  _Operator operator, {
  KubusNodeProvider? node,
}) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  final profile = _Profile();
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
        scopes: <String>['node:read'],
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
          scopes: const <String>['node:read'],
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
