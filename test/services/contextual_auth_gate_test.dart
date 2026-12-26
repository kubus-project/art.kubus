import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/onboarding_completion_navigation.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/contextual_auth_gate.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

Widget _harness({
  required Widget child,
  PendingActionProvider? pendingActions,
  ProfileProvider? profile,
  WalletProvider? wallet,
  Locale locale = const Locale('en'),
  Map<String, WidgetBuilder> routes = const <String, WidgetBuilder>{},
}) {
  final app = MaterialApp(
    locale: locale,
    theme: ThemeData(splashFactory: NoSplash.splashFactory),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routes: routes,
    home: Scaffold(body: child),
  );
  if (pendingActions == null && profile == null && wallet == null) return app;
  return MultiProvider(
    providers: [
      if (pendingActions != null)
        ChangeNotifierProvider<PendingActionProvider>.value(
          value: pendingActions,
        ),
      if (profile != null)
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
      if (wallet != null)
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
    ],
    child: app,
  );
}

class _GateWallet extends WalletProvider {
  _GateWallet({this.address}) : super(deferInit: true);

  final String? address;

  @override
  String? get currentWalletAddress => address;

  @override
  bool get hasWalletIdentity => (address ?? '').isNotEmpty;
}

void main() {
  setUp(() {
    BackendApiService().setAuthTokenForTesting(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('the gate leads with the value of the attempted action', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        child: Builder(
          builder: (context) => Column(
            children: [
              const Text('public artwork'),
              TextButton(
                onPressed: () => const ContextualAuthGate().ensureAuthenticated(
                  context,
                  actionLabel: 'save',
                  returnRoute: '/a/art-1',
                  actionType: PendingActionType.save,
                  targetType: PendingActionTargetType.artwork,
                  targetId: 'art-1',
                ),
                child: const Text('save'),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();

    // Value-first, not a requirement notice.
    expect(find.text('Save this artwork to your collection'), findsOneWidget);
    expect(find.textContaining('Sign-in required'), findsNothing);
    expect(find.text('Not now'), findsOneWidget);
  });

  testWidgets('the headline adapts to the action and target', (tester) async {
    await tester.pumpWidget(
      _harness(
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'follow',
              returnRoute: '/u/artist-1',
              actionType: PendingActionType.follow,
              targetType: PendingActionTargetType.user,
              targetId: 'artist-1',
            ),
            child: const Text('follow'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('follow'));
    await tester.pumpAndSettle();

    expect(find.text('Follow this artist'), findsOneWidget);
  });

  testWidgets('a guest sees the place wallet note before choosing sign-in', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'add a place',
              returnRoute: '/map',
              actionType: PendingActionType.addMarker,
              targetType: PendingActionTargetType.marker,
              targetId: 'new-marker',
              requirements: const ProtectedActionRequirements(
                requiresProfile: true,
                requiresWallet: true,
              ),
            ),
            child: const Text('add a place'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add a place'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        AppLocalizations.of(tester.element(find.text('Not now')))!
            .mapAddPlaceGateWalletNote,
      ),
      findsOneWidget,
    );
  });

  testWidgets('a signed-in walletless account goes straight to wallet setup', (
    tester,
  ) async {
    const accountId = 'place-walletless-account';
    AccountSessionFixture.start(accountId: accountId);
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()
      ..setCurrentUser(
        UserProfile(
          id: 'profile-$accountId',
          userId: accountId,
          walletAddress: '',
          username: 'place_account',
          displayName: 'Place account',
          bio: '',
          avatar: '',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      );
    Object? onboardingArguments;

    await tester.pumpWidget(
      _harness(
        profile: profile,
        wallet: _GateWallet(),
        routes: <String, WidgetBuilder>{
          '/onboarding': (context) {
            onboardingArguments = ModalRoute.of(context)?.settings.arguments;
            return const Scaffold(body: Text('wallet onboarding route'));
          },
        },
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'add a place',
              returnRoute: '/map',
              actionType: PendingActionType.addMarker,
              targetType: PendingActionTargetType.marker,
              targetId: 'new-marker',
              requirements: const ProtectedActionRequirements(
                requiresProfile: true,
                requiresWallet: true,
              ),
            ),
            child: const Text('add a place'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add a place'));
    await tester.pumpAndSettle();

    expect(find.text('wallet onboarding route'), findsOneWidget);
    expect(find.text('Continue with email'), findsNothing);
    expect((onboardingArguments as Map?)?['initialStepId'], 'walletConnect');
    expect((onboardingArguments as Map?)?['requiresWalletSetup'], isTrue);
    expect((onboardingArguments as Map?)?['requirements'],
        'account,profile,wallet');
  });

  testWidgets('a profile and wallet satisfy the place gate immediately', (
    tester,
  ) async {
    const accountId = 'place-wallet-ready-account';
    AccountSessionFixture.start(accountId: accountId);
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()
      ..setCurrentUser(
        UserProfile(
          id: 'profile-$accountId',
          userId: accountId,
          walletAddress: '11111111111111111111111111111111',
          username: 'place_account',
          displayName: 'Place account',
          bio: '',
          avatar: '',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      );
    var allowed = false;

    await tester.pumpWidget(
      _harness(
        profile: profile,
        wallet: _GateWallet(address: '11111111111111111111111111111111'),
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              allowed = await const ContextualAuthGate().ensureAuthenticated(
                context,
                actionLabel: 'add a place',
                returnRoute: '/map',
                requirements: const ProtectedActionRequirements(
                  requiresProfile: true,
                  requiresWallet: true,
                ),
              );
            },
            child: const Text('add a place'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add a place'));
    await tester.pump();

    expect(allowed, isTrue);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('institution save gate uses the localized institution name', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        locale: const Locale('sl'),
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'shrani',
              returnRoute: '/sl/institucije/fake-institution-1',
              actionType: PendingActionType.save,
              targetType: PendingActionTargetType.institution,
              targetId: 'fake-institution-1',
              targetLabel: 'Synthetic Museum',
            ),
            child: const Text('shrani'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('shrani'));
    await tester.pumpAndSettle();

    expect(find.text('Shrani to institucijo v svojo zbirko'), findsOneWidget);
  });

  testWidgets('dismissing returns to the same entity and runs no mutation', (
    tester,
  ) async {
    bool? result;
    var mutationRuns = 0;
    await tester.pumpWidget(
      _harness(
        child: Builder(
          builder: (context) => Column(
            children: [
              const Text('public artwork'),
              TextButton(
                onPressed: () async {
                  result = await const ContextualAuthGate().ensureAuthenticated(
                    context,
                    actionLabel: 'save',
                    returnRoute: '/a/art-1',
                    actionType: PendingActionType.save,
                    targetType: PendingActionTargetType.artwork,
                    targetId: 'art-1',
                  );
                  if (result == true) mutationRuns += 1;
                },
                child: const Text('save'),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
    expect(mutationRuns, 0);
    expect(find.text('public artwork'), findsOneWidget);
    expect(find.text('Save this artwork to your collection'), findsNothing);
  });

  testWidgets(
    'choosing a method enters structured onboarding with the return route',
    (tester) async {
      var mutationRuns = 0;
      Object? onboardingArguments;

      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/onboarding': (context) {
              onboardingArguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('onboarding route'));
            },
          },
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final authenticated =
                    await const ContextualAuthGate().ensureAuthenticated(
                  context,
                  actionLabel: 'follow',
                  returnRoute: '/u/profile-1',
                  actionType: PendingActionType.follow,
                  targetType: PendingActionTargetType.user,
                  targetId: 'profile-1',
                );
                if (authenticated) mutationRuns += 1;
              },
              child: const Text('follow'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('follow'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();

      expect(find.text('onboarding route'), findsOneWidget);
      // The mutation is deliberately never replayed by the gate itself.
      expect(mutationRuns, 0);
      expect((onboardingArguments as Map?)?['completionRoute'], '/u/profile-1');
    },
  );

  testWidgets(
    'choosing Google forwards a preferred method so the account step does '
    'not ask again',
    (tester) async {
      Object? onboardingArguments;
      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/onboarding': (context) {
              onboardingArguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('onboarding route'));
            },
          },
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => const ContextualAuthGate().ensureAuthenticated(
                context,
                actionLabel: 'save',
                returnRoute: '/a/art-1',
                actionType: PendingActionType.save,
                targetType: PendingActionTargetType.artwork,
                targetId: 'art-1',
              ),
              child: const Text('save'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('save'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(GoogleSignInButton));
      await tester.pumpAndSettle();

      expect(find.text('onboarding route'), findsOneWidget);
      expect((onboardingArguments as Map?)?['preferredAuthMethod'], 'google');
    },
  );

  testWidgets(
    'choosing email forwards a preferred method so the account step does '
    'not ask again',
    (tester) async {
      Object? onboardingArguments;
      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/onboarding': (context) {
              onboardingArguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('onboarding route'));
            },
          },
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => const ContextualAuthGate().ensureAuthenticated(
                context,
                actionLabel: 'save',
                returnRoute: '/a/art-1',
                actionType: PendingActionType.save,
                targetType: PendingActionTargetType.artwork,
                targetId: 'art-1',
              ),
              child: const Text('save'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();

      expect(find.text('onboarding route'), findsOneWidget);
      expect((onboardingArguments as Map?)?['preferredAuthMethod'], 'email');
    },
  );

  testWidgets(
    'choosing wallet forwards a preferred method so the account step does '
    'not ask again',
    (tester) async {
      Object? onboardingArguments;
      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/onboarding': (context) {
              onboardingArguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('onboarding route'));
            },
          },
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => const ContextualAuthGate().ensureAuthenticated(
                context,
                actionLabel: 'save',
                returnRoute: '/a/art-1',
                actionType: PendingActionType.save,
                targetType: PendingActionTargetType.artwork,
                targetId: 'art-1',
              ),
              child: const Text('save'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('save'));
      await tester.pumpAndSettle();
      if (!AppConfig.enableWeb3) {
        expect(find.text('Use wallet'), findsNothing);
        expect(find.text('Continue with email'), findsOneWidget);
        expect(onboardingArguments, isNull);
        return;
      }
      await tester.tap(find.text('Use wallet'));
      await tester.pumpAndSettle();

      expect(find.text('onboarding route'), findsOneWidget);
      expect((onboardingArguments as Map?)?['preferredAuthMethod'], 'wallet');
    },
  );

  testWidgets(
    'onboarding opened from the gate is flagged to return to origin, not '
    'duplicate it',
    (tester) async {
      Object? onboardingArguments;
      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/onboarding': (context) {
              onboardingArguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('onboarding route'));
            },
          },
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => const ContextualAuthGate().ensureAuthenticated(
                context,
                actionLabel: 'save',
                returnRoute: '/a/art-1',
                actionType: PendingActionType.save,
                targetType: PendingActionTargetType.artwork,
                targetId: 'art-1',
              ),
              child: const Text('save'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();

      expect(
        (onboardingArguments as Map?)?['completionNavigation'],
        'returnToOrigin',
      );
    },
  );

  testWidgets('an existing-account choice routes to sign-in', (tester) async {
    await tester.pumpWidget(
      _harness(
        routes: <String, WidgetBuilder>{
          '/sign-in': (_) => const Scaffold(body: Text('sign-in route')),
        },
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'save',
              returnRoute: '/a/art-1',
              actionType: PendingActionType.save,
              targetType: PendingActionTargetType.artwork,
              targetId: 'art-1',
            ),
            child: const Text('save'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Already have an account? Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('sign-in route'), findsOneWidget);
  });

  testWidgets(
    'wallet-required acquisition carries wallet setup into onboarding',
    (tester) async {
      Object? onboardingArguments;
      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/onboarding': (context) {
              onboardingArguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('wallet onboarding route'));
            },
          },
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => const ContextualAuthGate().ensureAuthenticated(
                context,
                actionLabel: 'infrastructure',
                returnRoute: '/wallet/availability-node',
                requirements: ProtectedActionRequirements.wallet,
              ),
              child: const Text('open infrastructure'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open infrastructure'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();

      expect(find.text('wallet onboarding route'), findsOneWidget);
      expect((onboardingArguments as Map?)?['initialStepId'], 'account');
      expect((onboardingArguments as Map?)?['requiresWalletSetup'], isTrue);
      expect(
        (onboardingArguments as Map?)?['completionRoute'],
        '/wallet/availability-node',
      );
    },
  );

  group('capability scope carried into the account journey', () {
    Future<Map?> scopeFor(
      WidgetTester tester, {
      required String label,
      PendingActionType? actionType,
      PendingActionTargetType? targetType,
      String? targetId,
      ProtectedActionRequirements? requirements,
    }) async {
      Object? onboardingArguments;
      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/onboarding': (context) {
              onboardingArguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('onboarding route'));
            },
          },
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => const ContextualAuthGate().ensureAuthenticated(
                context,
                actionLabel: label,
                returnRoute: '/a/art-1',
                actionType: actionType,
                targetType: targetType,
                targetId: targetId,
                requirements:
                    requirements ?? ProtectedActionRequirements.accountOnly,
              ),
              child: Text(label),
            ),
          ),
        ),
      );

      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();
      return onboardingArguments as Map?;
    }

    testWidgets('save asks for an account and nothing else', (tester) async {
      final args = await scopeFor(
        tester,
        label: 'save',
        actionType: PendingActionType.save,
        targetType: PendingActionTargetType.artwork,
        targetId: 'art-1',
      );

      expect(args?['requirements'], 'accountOnly');
      expect(args?['requiresWalletSetup'], isFalse);
      expect(args?['initialStepId'], 'account');
      expect(args?['completionRoute'], '/a/art-1');
      expect(
        args?['completionNavigation'],
        OnboardingCompletionNavigation.returnToOrigin.storageValue,
      );
    });

    testWidgets('follow asks for an account and nothing else', (tester) async {
      final args = await scopeFor(
        tester,
        label: 'follow',
        actionType: PendingActionType.follow,
        targetType: PendingActionTargetType.user,
        targetId: 'profile-1',
      );

      expect(args?['requirements'], 'accountOnly');
      expect(args?['requiresWalletSetup'], isFalse);
    });

    testWidgets('comment asks for an account and nothing else', (tester) async {
      final args = await scopeFor(
        tester,
        label: 'comment',
        actionType: PendingActionType.comment,
        targetType: PendingActionTargetType.artwork,
        targetId: 'art-1',
      );

      expect(args?['requirements'], 'accountOnly');
      expect(args?['requiresWalletSetup'], isFalse);
    });

    testWidgets('a public-identity action names the participant scope', (
      tester,
    ) async {
      final args = await scopeFor(
        tester,
        label: 'message',
        requirements: ProtectedActionRequirements.participant,
      );

      expect(args?['requirements'], 'participant');
      expect(args?['requiresWalletSetup'], isFalse);
    });

    testWidgets('a creator action names the creator scope, without a wallet', (
      tester,
    ) async {
      final args = await scopeFor(
        tester,
        label: 'create',
        requirements: ProtectedActionRequirements.creator,
      );

      expect(args?['requirements'], 'creator');
      expect(args?['requiresWalletSetup'], isFalse);
    });

    testWidgets('a wallet action is the only one that asks for wallet setup', (
      tester,
    ) async {
      final args = await scopeFor(
        tester,
        label: 'connect',
        requirements: ProtectedActionRequirements.wallet,
      );

      expect(args?['requirements'], 'wallet');
      expect(args?['requiresWalletSetup'], isTrue);
    });

    testWidgets('adding a place keeps profile and wallet scope together', (
      tester,
    ) async {
      final args = await scopeFor(
        tester,
        label: 'add a place',
        actionType: PendingActionType.addMarker,
        targetType: PendingActionTargetType.marker,
        targetId: 'new-marker',
        requirements: const ProtectedActionRequirements(
          requiresProfile: true,
          requiresWallet: true,
        ),
      );

      expect(args?['requirements'], 'account,profile,wallet');
      expect(args?['requiresWalletSetup'], isTrue);
      expect(args?['initialStepId'], 'account');
    });
  });

  testWidgets('the attempted action is captured for later continuation', (
    tester,
  ) async {
    final pendingActions = PendingActionProvider();

    await tester.pumpWidget(
      _harness(
        pendingActions: pendingActions,
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'save',
              returnRoute: '/m/marker-9',
              actionType: PendingActionType.save,
              targetType: PendingActionTargetType.artwork,
              targetId: 'art-1',
              targetLabel: 'Blue Wall',
              markerId: 'marker-9',
              sourceScreen: 'map_marker',
            ),
            child: const Text('save'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();

    final captured = pendingActions.pending;
    expect(captured, isNotNull);
    expect(captured!.actionType, PendingActionType.save);
    expect(captured.targetType, PendingActionTargetType.artwork);
    expect(captured.targetId, 'art-1');
    expect(captured.returnRoute, '/m/marker-9');
    expect(captured.markerId, 'marker-9');
    expect(captured.sourceScreen, 'map_marker');

    // ...and it survives to storage so it outlives the auth round trip.
    final stored = await const PendingActionService().read();
    expect(stored?.targetId, 'art-1');

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
  });

  testWidgets('privileged actions capture no replayable intent', (
    tester,
  ) async {
    final pendingActions = PendingActionProvider();

    await tester.pumpWidget(
      _harness(
        pendingActions: pendingActions,
        child: Builder(
          builder: (context) => TextButton(
            // Claiming street art is privileged: no descriptors are supplied, so
            // nothing about it may cross the authentication boundary.
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'claim',
              returnRoute: '/map',
            ),
            child: const Text('claim'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('claim'));
    await tester.pumpAndSettle();

    expect(find.text('Create a free account to claim'), findsOneWidget);
    expect(pendingActions.pending, isNull);
    expect(await const PendingActionService().read(), isNull);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
  });

  testWidgets('non-replayable comments retain their contextual copy', (
    tester,
  ) async {
    final pendingActions = PendingActionProvider();

    await tester.pumpWidget(
      _harness(
        pendingActions: pendingActions,
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'comments',
              returnRoute: '/a/art-1',
              actionType: PendingActionType.comment,
            ),
            child: const Text('comment'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('comment'));
    await tester.pumpAndSettle();

    expect(find.text('Join this discussion'), findsOneWidget);
    expect(pendingActions.pending, isNull);
    expect(await const PendingActionService().read(), isNull);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
  });

  testWidgets('an authenticated visitor is never gated', (tester) async {
    BackendApiService().setAuthTokenForTesting('token');
    addTearDown(() => BackendApiService().setAuthTokenForTesting(null));

    bool? result;
    await tester.pumpWidget(
      _harness(
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await const ContextualAuthGate().ensureAuthenticated(
                context,
                actionLabel: 'save',
                returnRoute: '/a/art-1',
                actionType: PendingActionType.save,
                targetType: PendingActionTargetType.artwork,
                targetId: 'art-1',
              );
            },
            child: const Text('save'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(find.text('Save this artwork to your collection'), findsNothing);
  });

  testWidgets('message notification keeps its conversation through sign-in', (
    tester,
  ) async {
    Object? onboardingArguments;
    await tester.pumpWidget(
      _harness(
        routes: <String, WidgetBuilder>{
          '/onboarding': (context) {
            onboardingArguments = ModalRoute.of(context)?.settings.arguments;
            return const Scaffold(body: Text('onboarding route'));
          },
        },
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'messages',
              returnRoute: '/messages',
              returnArguments: const <String, String>{
                'conversationId': 'conversation-notification-1',
              },
            ),
            child: const Text('open message notification'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open message notification'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();

    expect(find.text('onboarding route'), findsOneWidget);
    expect(onboardingArguments, isA<Map>());
    final arguments = onboardingArguments! as Map;
    expect(arguments['completionRoute'], '/messages');
    expect(arguments['completionArguments'], <String, String>{
      'conversationId': 'conversation-notification-1',
    });
  });

  group('onAuthJourneyStarted', () {
    Widget gateButton(VoidCallback onStarted) => Builder(
          builder: (context) => TextButton(
            onPressed: () => const ContextualAuthGate().ensureAuthenticated(
              context,
              actionLabel: 'write a post',
              returnRoute: '/community',
              onAuthJourneyStarted: onStarted,
            ),
            child: const Text('compose'),
          ),
        );

    testWidgets('does not fire when the visitor dismisses the gate', (
      tester,
    ) async {
      var started = 0;
      await tester.pumpWidget(_harness(child: gateButton(() => started++)));
      await tester.tap(find.text('compose'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(started, 0);
    });

    testWidgets('fires once when the visitor continues into onboarding', (
      tester,
    ) async {
      var started = 0;
      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/onboarding': (_) =>
                const Scaffold(body: Text('onboarding route')),
          },
          child: gateButton(() => started++),
        ),
      );
      await tester.tap(find.text('compose'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();
      expect(find.text('onboarding route'), findsOneWidget);
      expect(started, 1);
    });

    testWidgets('fires when an existing account chooses to sign in', (
      tester,
    ) async {
      var started = 0;
      await tester.pumpWidget(
        _harness(
          routes: <String, WidgetBuilder>{
            '/sign-in': (_) => const Scaffold(body: Text('sign-in route')),
          },
          child: gateButton(() => started++),
        ),
      );
      await tester.tap(find.text('compose'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Already have an account? Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('sign-in route'), findsOneWidget);
      expect(started, 1);
    });
  });
}
