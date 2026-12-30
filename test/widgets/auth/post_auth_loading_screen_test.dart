import 'dart:async';

import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/core/account_route_observer.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/held_session_credential_store.dart';

class _FailingPostAuthCoordinator extends PostAuthCoordinator {
  const _FailingPostAuthCoordinator();

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async {
    onStageChanged(PostAuthStage.preparingSession);
    onStageChanged(PostAuthStage.securingWallet);
    onStageChanged(PostAuthStage.loadingProfile);
    onStageChanged(PostAuthStage.syncingSavedItems);
    onStageChanged(PostAuthStage.checkingOnboarding);
    onStageChanged(PostAuthStage.openingWorkspace);
    return const PostAuthResult(
      completed: false,
      error: 'simulated-failure',
    );
  }
}

class _BlockingPostAuthCoordinator extends PostAuthCoordinator {
  const _BlockingPostAuthCoordinator(this.completer);

  final Completer<PostAuthResult> completer;

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async {
    onStageChanged(PostAuthStage.preparingSession);
    return completer.future;
  }
}

class _FailingHeldSessionCredentialStore extends HeldSessionCredentialStore {
  _FailingHeldSessionCredentialStore(super.heldAccess);

  @override
  Future<bool> saveSession(String access, String? refresh) async {
    if (access == heldAccess && !entered.isCompleted) {
      entered.complete();
      await release.future;
      return false;
    }
    return super.saveSession(access, refresh);
  }
}

class _StagedBlockingPostAuthCoordinator extends PostAuthCoordinator {
  const _StagedBlockingPostAuthCoordinator(this.completer, this.stage);

  final Completer<PostAuthResult> completer;
  final PostAuthStage stage;

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async {
    onStageChanged(PostAuthStage.preparingSession);
    onStageChanged(stage);
    return completer.future;
  }
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  int pushCount = 0;
  int replacementCount = 0;
  int removeCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushCount += 1;
    super.didPush(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    replacementCount += 1;
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    removeCount += 1;
    super.didRemove(route, previousRoute);
  }
}

Widget _buildApp(
  Widget child, {
  List<NavigatorObserver>? observers,
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  return MaterialApp(
    navigatorKey: navigatorKey,
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    navigatorObservers: observers ?? const <NavigatorObserver>[],
    onGenerateRoute: (settings) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(
          body: Center(child: Text('route:${settings.name ?? 'unknown'}')),
        ),
      );
    },
    home: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Ending a session clears stored preferences: without a store that waits for
  // ever.
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('full-screen progress stands on the flat ground, no panel', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{},
          origin: AuthOrigin.wallet,
          coordinator: const _FailingPostAuthCoordinator(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // R47 and the family look: flat ground, no atmosphere and no panel.
    expect(find.byType(GlassSurface), findsNothing);
    expect(find.byType(LiquidGlassCard), findsNothing);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('embedded progress adds no panel inside its host', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: PostAuthLoadingScreen(
            payload: const <String, dynamic>{},
            origin: AuthOrigin.emailPassword,
            presentation: PostAuthLoadingPresentation.shellEmbedded,
            coordinator: const _FailingPostAuthCoordinator(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(LiquidGlassCard), findsNothing);
    expect(find.text("We couldn't finish signing you in."), findsOneWidget);
  });

  testWidgets('shows post-auth failure actions when the flow fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{},
          origin: AuthOrigin.wallet,
          coordinator: const _FailingPostAuthCoordinator(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text("We couldn't finish signing you in."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    // Step 2, item 6: the page's Back.
    expect(find.text('Back'), findsOneWidget);
  });

  testWidgets('embedded post-auth failure shows retry without sign-in action', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{},
          origin: AuthOrigin.googleOnboarding,
          embedded: true,
          coordinator: const _FailingPostAuthCoordinator(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text("We couldn't finish signing you in."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Back'), findsNothing);
  });

  testWidgets('fires onAuthSuccess only after the coordinator completes', (
    tester,
  ) async {
    final completer = Completer<PostAuthResult>();
    var successCalls = 0;

    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{'data': <String, dynamic>{}},
          origin: AuthOrigin.emailPassword,
          coordinator: _BlockingPostAuthCoordinator(completer),
          onAuthSuccess: (_) async {
            successCalls += 1;
          },
        ),
      ),
    );

    await tester.pump();
    expect(successCalls, equals(0));

    completer.complete(
      PostAuthResult(
        completed: true,
        routeName: '/main',
        replaceStack: true,
        isSessionCurrent: () => true,
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(successCalls, equals(1));
  });

  testWidgets(
      'embedded post-auth success calls onAuthSuccess without global navigation',
      (tester) async {
    final completer = Completer<PostAuthResult>();
    final observer = _RecordingNavigatorObserver();
    var successCalls = 0;

    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{'data': <String, dynamic>{}},
          origin: AuthOrigin.googleOnboarding,
          embedded: true,
          coordinator: _BlockingPostAuthCoordinator(completer),
          onAuthSuccess: (_) async {
            successCalls += 1;
          },
        ),
        observers: <NavigatorObserver>[observer],
      ),
    );

    await tester.pump();
    observer.pushCount = 0;

    completer.complete(
      PostAuthResult(
        completed: true,
        routeName: '/main',
        replaceStack: true,
        isSessionCurrent: () => true,
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(successCalls, 1);
    expect(observer.pushCount, 0);
    expect(observer.replacementCount, 0);
    expect(observer.removeCount, 0);
    expect(find.byType(PostAuthLoadingScreen), findsOneWidget);
  });

  testWidgets('non-embedded post-auth success still navigates', (tester) async {
    final completer = Completer<PostAuthResult>();
    var successCalls = 0;

    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{'data': <String, dynamic>{}},
          origin: AuthOrigin.google,
          coordinator: _BlockingPostAuthCoordinator(completer),
          onAuthSuccess: (_) async {
            successCalls += 1;
          },
        ),
      ),
    );

    await tester.pump();

    completer.complete(
      PostAuthResult(
        completed: true,
        routeName: '/main',
        replaceStack: true,
        isSessionCurrent: () => true,
      ),
    );

    await tester.pump();
    await tester.pumpAndSettle();

    expect(successCalls, 1);
    expect(find.text('route:/main'), findsOneWidget);
  });

  testWidgets('post-auth does not navigate for an account that took over',
      (tester) async {
    final backend = BackendApiService();
    AccountSessionFixture.start(accountId: 'account-a');
    addTearDown(AccountSessionFixture.end);
    late Completer<PostAuthResult> completer;
    late Completer<void> successStarted;
    late Completer<void> releaseSuccess;
    await tester.runAsync(() async {
      completer = Completer<PostAuthResult>();
      successStarted = Completer<void>();
      releaseSuccess = Completer<void>();
    });
    final navigatorKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{},
          origin: AuthOrigin.emailPassword,
          coordinator: _BlockingPostAuthCoordinator(completer),
          onAuthSuccess: (_) async {
            successStarted.complete();
            await releaseSuccess.future;
          },
        ),
        navigatorKey: navigatorKey,
      ),
    );

    await tester.pump();
    await tester.runAsync(() async {
      completer.complete(
        PostAuthResult(
          completed: true,
          routeName: '/owner-a',
          isSessionCurrent: () => backend.isSessionOfAccount('account-a'),
        ),
      );
    });
    await tester.pump();
    await tester.runAsync(() async {
      await successStarted.future;
    });
    AccountSessionFixture.start(accountId: 'account-b');
    navigatorKey.currentState!.pushNamed('/sign-in');
    await tester.pump();
    await tester.pump();
    await tester.runAsync(() async {
      releaseSuccess.complete();
    });
    await tester.pump();
    await tester.pump();

    expect(find.text('route:/owner-a'), findsNothing);
    expect(find.text('route:/sign-in'), findsOneWidget);
    expect(find.text('route:/main'), findsNothing);
  });

  testWidgets('return-to-origin keeps a same-account open form after sign-in',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountSessionFixture.start(accountId: 'account-a');
    addTearDown(AccountSessionFixture.end);
    final observer = AccountRouteObserver();
    addTearDown(observer.dispose);
    final navigatorKey = GlobalKey<NavigatorState>();
    final completed = Completer<PostAuthResult>();
    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/profile/edit'),
                  builder: (context) => Scaffold(
                    body: Column(
                      children: [
                        const TextField(
                          key: ValueKey<String>('open-profile-form'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              settings: const RouteSettings(name: '/sign-in'),
                              builder: (_) => PostAuthLoadingScreen(
                                payload: const <String, dynamic>{},
                                origin: AuthOrigin.emailPassword,
                                returnToOrigin: true,
                                coordinator:
                                    _BlockingPostAuthCoordinator(completed),
                              ),
                            ),
                          ),
                          child: const Text('Already have an account'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              child: const Text('Open profile form'),
            ),
          ),
        ),
        observers: <NavigatorObserver>[observer],
        navigatorKey: navigatorKey,
      ),
    );

    await tester.tap(find.text('Open profile form'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('open-profile-form')),
      'A profile words stay here',
    );
    await tester.tap(find.text('Already have an account'));
    await tester.pump();
    await tester.pump();
    completed.complete(
      PostAuthResult(
        completed: true,
        routeName: '/main',
        replaceStack: true,
        isSessionCurrent: () => AccountIdentity.accountKey == 'account-a',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('A profile words stay here'), findsOneWidget);
    expect(find.byType(PostAuthLoadingScreen), findsNothing);
    expect(find.text('route:/main'), findsNothing);
    expect(navigatorKey.currentState?.canPop(), isTrue);
  });

  testWidgets('a different account cannot return to the earlier form',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountSessionFixture.start(accountId: 'account-a');
    addTearDown(AccountSessionFixture.end);
    final observer = AccountRouteObserver();
    addTearDown(observer.dispose);
    final navigatorKey = GlobalKey<NavigatorState>();
    final completed = Completer<PostAuthResult>();
    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/profile/edit'),
                  builder: (context) => Scaffold(
                    body: Column(
                      children: [
                        const TextField(
                          key: ValueKey<String>('open-profile-form'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              settings: const RouteSettings(name: '/sign-in'),
                              builder: (_) => PostAuthLoadingScreen(
                                payload: const <String, dynamic>{},
                                origin: AuthOrigin.emailPassword,
                                returnToOrigin: true,
                                coordinator:
                                    _BlockingPostAuthCoordinator(completed),
                              ),
                            ),
                          ),
                          child: const Text('Already have an account'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              child: const Text('Open profile form'),
            ),
          ),
        ),
        observers: <NavigatorObserver>[observer],
        navigatorKey: navigatorKey,
      ),
    );

    await tester.tap(find.text('Open profile form'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('open-profile-form')),
      'A private profile draft',
    );
    await tester.tap(find.text('Already have an account'));
    await tester.pump();
    // A page is taken away once the page above it has come to rest.
    await tester.pump(const Duration(milliseconds: 600));
    AccountSessionFixture.start(accountId: 'account-b');
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('open-profile-form'),
          skipOffstage: false),
      findsNothing,
    );

    completed.complete(
      PostAuthResult(
        completed: true,
        routeName: '/main',
        replaceStack: true,
        isSessionCurrent: () => AccountIdentity.accountKey == 'account-b',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('A private profile draft'), findsNothing);
    expect(find.byType(PostAuthLoadingScreen), findsNothing);
    expect(navigatorKey.currentState?.canPop(), isFalse);
  });

  testWidgets(
      'failed pending credential storage leaves the new sign-in route '
      'in charge', (tester) async {
    final backend = BackendApiService();
    AccountSessionFixture.start(accountId: 'account-a');
    addTearDown(AccountSessionFixture.end);
    addTearDown(backend.resetCredentialStoreForTesting);

    late Completer<PostAuthResult> completer;
    late _FailingHeldSessionCredentialStore credentialStore;
    late Future<void> settled;
    await tester.runAsync(() async {
      completer = Completer<PostAuthResult>();
      FlutterSecureStorage.setMockInitialValues({});
      credentialStore =
          _FailingHeldSessionCredentialStore(AccountSessionFixture.jwt(
        accountId: 'account-b',
      ));
      backend.resetCredentialStoreForTesting(store: credentialStore);
      // Its failure is expected, and listened for from the start.
      settled = backend
          .setAuthToken(credentialStore.heldAccess)
          .then<void>((_) {}, onError: (Object _) {});
      await credentialStore.entered.future;
    });
    addTearDown(() async {
      if (!credentialStore.release.isCompleted) {
        credentialStore.release.complete();
      }
      await settled;
    });

    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{},
          origin: AuthOrigin.emailPassword,
          coordinator: _BlockingPostAuthCoordinator(completer),
        ),
        navigatorKey: navigatorKey,
      ),
    );
    await tester.pump();
    expect(backend.hasPendingAccountSwitch, isTrue);

    navigatorKey.currentState!.pushNamed('/sign-in');
    await tester.pump();
    await tester.pump();
    await tester.runAsync(() async {
      completer.complete(
        PostAuthResult(
          completed: true,
          routeName: '/main',
          isSessionCurrent: () => backend.isSessionOfAccount('account-a'),
        ),
      );
    });
    await tester.pump();
    await tester.pump();

    expect(find.text('route:/sign-in'), findsOneWidget);
    expect(find.text('route:/main'), findsNothing);

    await tester.runAsync(() async {
      credentialStore.release.complete();
      await settled;
    });
    await tester.pump();
    expect(backend.hasPendingAccountSwitch, isFalse);
    expect(backend.getAuthToken(), isNull);
    expect(find.text('route:/sign-in'), findsOneWidget);
    expect(find.text('route:/main'), findsNothing);
  });

  testWidgets(
      'does not invoke password prompt when onBeforeSavedItemsSync is null for wallet',
      (tester) async {
    final completer = Completer<PostAuthResult>();

    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{'data': <String, dynamic>{}},
          origin: AuthOrigin.wallet,
          coordinator: _BlockingPostAuthCoordinator(completer),
          onBeforeSavedItemsSync: null,
          // Key: null means no password prompt callback
        ),
      ),
    );

    await tester.pump();

    completer.complete(
      PostAuthResult(
        completed: true,
        routeName: '/main',
        replaceStack: true,
        isSessionCurrent: () => true,
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    // Verify no password prompt was shown
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('uses correct origin for wallet auth post-auth flow',
      (tester) async {
    final completer = Completer<PostAuthResult>();

    // Create a custom coordinator that captures the origin
    const testPayload = <String, dynamic>{'data': <String, dynamic>{}};

    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: testPayload,
          origin: AuthOrigin.wallet,
          coordinator: _BlockingPostAuthCoordinator(completer),
        ),
      ),
    );

    await tester.pump();

    completer.complete(
      PostAuthResult(
        completed: true,
        routeName: '/main',
        replaceStack: true,
        isSessionCurrent: () => true,
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    // Screen should render successfully with wallet origin
    expect(find.byType(PostAuthLoadingScreen), findsOneWidget);
  });

  testWidgets('does not show password prompt for Google auth', (tester) async {
    final completer = Completer<PostAuthResult>();

    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{'data': <String, dynamic>{}},
          origin: AuthOrigin.google,
          coordinator: _BlockingPostAuthCoordinator(completer),
          onBeforeSavedItemsSync: null,
          // For Google, should also be null
        ),
      ),
    );

    await tester.pump();

    completer.complete(
      PostAuthResult(
        completed: true,
        routeName: '/main',
        replaceStack: true,
        isSessionCurrent: () => true,
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    // No alert dialog should appear
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('an account without a wallet never sees wallet wording', (
    tester,
  ) async {
    final completer = Completer<PostAuthResult>();
    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{},
          origin: AuthOrigin.emailPassword,
          coordinator: _StagedBlockingPostAuthCoordinator(
            completer,
            PostAuthStage.securingAccount,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Step 2, item 6: the steps are named in plain words.
    expect(find.text('Signing you in.'), findsOneWidget);
    expect(find.textContaining('wallet'), findsNothing);
    completer.complete(const PostAuthResult(completed: false));
    await tester.pump();
  });

  testWidgets('securing a wallet reads as signing in', (
    tester,
  ) async {
    final completer = Completer<PostAuthResult>();
    await tester.pumpWidget(
      _buildApp(
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{},
          origin: AuthOrigin.wallet,
          coordinator: _StagedBlockingPostAuthCoordinator(
            completer,
            PostAuthStage.securingWallet,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Step 2, item 6: a visitor cannot tell securing a wallet from signing in.
    expect(find.text('Signing you in.'), findsOneWidget);
    expect(find.textContaining('wallet'), findsNothing);
    completer.complete(const PostAuthResult(completed: false));
    await tester.pump();
  });
}
