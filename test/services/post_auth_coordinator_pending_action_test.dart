import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/services/introduction_journey.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/held_session_credential_store.dart';

class _HeldWalletIdentityProvider extends WalletProvider {
  _HeldWalletIdentityProvider() : super(deferInit: true);

  late Completer<void> syncStarted;
  late Completer<void> releaseSync;
  String? requestedWallet;
  int? requestedAuthEpoch;

  @override
  Future<void> setReadOnlyWalletIdentity(
    String address, {
    bool persist = true,
    bool loadData = true,
    bool syncBackend = false,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
    String? expectedAccountKey,
  }) async {
    requestedWallet = address;
    requestedAuthEpoch = expectedAuthEpoch;
    syncStarted.complete();
    await releaseSync.future;
  }
}

/// This device has its PIN already.
class _PinnedWalletProvider extends WalletProvider {
  _PinnedWalletProvider() : super(deferInit: true);

  @override
  Future<bool> hasPin() async => true;
}

/// Captures exactly what [PostAuthCoordinator] asked to resolve, standing in
/// for the real redirect logic so this test does not depend on a hydrated
/// profile/wallet session.
class _SpyAuthRedirectController extends AuthRedirectController {
  const _SpyAuthRedirectController(this.onResolve);

  final void Function({String? redirectRoute, Object? redirectArguments})
      onResolve;

  @override
  Future<PostAuthRedirectResult> resolvePostAuthRedirect({
    required SharedPreferences prefs,
    required Map<String, dynamic> payload,
    required bool hasHydratedProfile,
    required bool hasUsableProfile,
    bool accountUnknown = false,
    required bool requiresWalletBackup,
    String? walletAddress,
    String? userId,
    String? redirectRoute,
    Object? redirectArguments,
    String? heuristicNextStepId,
    String? persona,
    bool removeAuthStack = true,
    AuthOrigin origin = AuthOrigin.emailPassword,
    bool requiresWalletSetup = false,
    bool hasKeptAction = false,
    bool? emailConfirmed,
    IntroductionApprovalStatus? approvalStatus,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
  }) async {
    onResolve(
      redirectRoute: redirectRoute,
      redirectArguments: redirectArguments,
    );
    return PostAuthRedirectResult(
      state: PostAuthRouteState.ready,
      routeName:
          (redirectRoute ?? '').trim().isEmpty ? '/main' : redirectRoute!,
      arguments: redirectArguments,
      completionRoute: redirectRoute,
    );
  }
}

class _CountingGate extends SecurityGateProvider {
  int completions = 0;

  bool? byWallet;
  VoidCallback? whileLocked;

  @override
  Future<void> completeSignInFromLock({bool byWallet = false}) async {
    completions += 1;
    this.byWallet = byWallet;
    whileLocked?.call();
  }
}

Widget _harness({
  required PendingActionProvider pendingActionProvider,
  WalletProvider? walletProvider,
  SecurityGateProvider? securityGate,
  required Widget child,
}) {
  final effectiveWalletProvider =
      walletProvider ?? WalletProvider(deferInit: true);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<WalletProvider>.value(
        value: effectiveWalletProvider,
      ),
      ChangeNotifierProvider<ProfileProvider>(create: (_) => ProfileProvider()),
      ChangeNotifierProvider<SavedItemsProvider>(
        create: (_) => SavedItemsProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>(
        create: (_) => securityGate ?? SecurityGateProvider(),
      ),
      ChangeNotifierProvider<ChatProvider>(create: (_) => ChatProvider()),
      ChangeNotifierProvider<PendingActionProvider>.value(
        value: pendingActionProvider,
      ),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'restores the pending intent\'s own route AND arguments together, '
    'not paired with an unrelated redirect',
    (tester) async {
      final pendingActionProvider = PendingActionProvider();
      final intent = PendingActionIntent.create(
        actionType: PendingActionType.save,
        targetType: PendingActionTargetType.event,
        targetId: 'event-42',
        returnRoute: '/e/event-42',
        returnArguments: const <String, String>{'eventId': 'event-42'},
        sourceScreen: 'map_marker',
      )!;
      await pendingActionProvider.capture(intent);

      String? capturedRoute;
      Object? capturedArguments;
      final spy = _SpyAuthRedirectController((
          {String? redirectRoute, Object? redirectArguments}) {
        capturedRoute = redirectRoute;
        capturedArguments = redirectArguments;
      });
      final coordinator = PostAuthCoordinator(redirectController: spy);

      late BuildContext capturedContext;
      await tester.pumpWidget(_harness(
        pendingActionProvider: pendingActionProvider,
        child: Builder(
          builder: (context) {
            capturedContext = context;
            return const SizedBox.shrink();
          },
        ),
      ));

      // The coordinator awaits real timeouts (profile/wallet network calls)
      // that never trigger a widget rebuild, so pumpAndSettle alone would
      // return before they resolve. runAsync lets them actually complete.
      await tester.runAsync(() async {
        await coordinator.complete(
          context: capturedContext,
          origin: AuthOrigin.emailPassword,
          payload: const <String, dynamic>{
            'data': <String, dynamic>{
              'user': <String, dynamic>{'id': 'user-1'},
            },
          },
          // An unrelated redirect the caller happened to pass — the restored
          // pending intent must win over this, route AND args together, not
          // just the route.
          redirectRoute: '/main',
          redirectArguments: const <String, String>{'unrelated': 'value'},
          onStageChanged: (_) {},
        );
      });

      expect(capturedRoute, '/e/event-42');
      expect(capturedArguments, <String, String>{'eventId': 'event-42'});
    },
  );

  for (final modalReauth in [false, true]) {
    testWidgets(
        modalReauth
            ? 'confirming an action opens no lock'
            : 'a full sign-in opens its lock and ends the wait for the mail',
        (tester) async {
      AccountSessionFixture.start(
          accountId: 'user-1', email: 'person@example.test');
      addTearDown(AccountSessionFixture.end);
      await OnboardingStateService.rememberRegistrationAddress(
          'person@example.test');
      final gate = _CountingGate();
      final pendingActionProvider = PendingActionProvider();
      late BuildContext capturedContext;
      await tester.pumpWidget(_harness(
        pendingActionProvider: pendingActionProvider,
        securityGate: gate,
        child: Builder(builder: (context) {
          capturedContext = context;
          return const SizedBox.shrink();
        }),
      ));

      await tester.runAsync(() => PostAuthCoordinator(
            redirectController: _SpyAuthRedirectController(
                ({String? redirectRoute, Object? redirectArguments}) {}),
          ).complete(
            context: capturedContext,
            origin: AuthOrigin.emailPassword,
            payload: const <String, dynamic>{
              'data': <String, dynamic>{
                'user': <String, dynamic>{'id': 'user-1'},
              },
            },
            modalReauth: modalReauth,
            onStageChanged: (_) {},
          ));

      expect(gate.completions, modalReauth ? 0 : 1);
      expect(gate.byWallet, modalReauth ? isNull : isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(
        OnboardingStateService.pendingVerificationEmailSync(prefs,
            accountKey: 'user-1', signedInEmail: 'person@example.test'),
        isNull,
      );
    });
  }

  testWidgets('a failed address-hint cleanup does not fail password sign-in',
      (tester) async {
    AccountSessionFixture.start(
        accountId: 'user-cleanup', email: 'person@example.test');
    addTearDown(AccountSessionFixture.end);
    await OnboardingStateService.rememberRegistrationAddress(
        'person@example.test');
    BackendApiService().setHttpClient(
      MockClient((_) async => http.Response('{}', 404)),
    );
    final pendingActionProvider = PendingActionProvider();
    late BuildContext context;
    await tester.pumpWidget(_harness(
      pendingActionProvider: pendingActionProvider,
      child: Builder(builder: (value) {
        context = value;
        return const SizedBox.shrink();
      }),
    ));

    var cleanupAttempted = false;
    PostAuthResult? result;
    await tester.runAsync(() async {
      result = await PostAuthCoordinator(
        redirectController: _SpyAuthRedirectController(
            ({String? redirectRoute, Object? redirectArguments}) {}),
        forgetRegistrationAddress: (_) async {
          cleanupAttempted = true;
          throw StateError('synthetic preference removal failure');
        },
      ).complete(
        context: context,
        origin: AuthOrigin.emailPassword,
        payload: const <String, dynamic>{
          'data': <String, dynamic>{
            'user': <String, dynamic>{'id': 'user-cleanup'},
          },
        },
        onStageChanged: (_) {},
      );
    });

    expect(cleanupAttempted, isTrue);
    expect(result?.completed, isTrue);
    expect(result?.superseded, isFalse);
  });

  for (final readable in [true, false]) {
    testWidgets(
        readable
            ? 'an account without a name owes it to an action that shows one'
            : 'an account that could not be read is not asked for its name',
        (tester) async {
      AccountSessionFixture.start(accountId: 'user-1');
      addTearDown(AccountSessionFixture.end);
      BackendApiService().setHttpClient(MockClient((request) async {
        if (readable && request.url.path.endsWith('/api/profiles/me')) {
          return http.Response(
              jsonEncode(<String, dynamic>{
                'success': true,
                'data': <String, dynamic>{
                  'id': 'row-1',
                  'userId': 'user-1',
                  'username': '',
                  'displayName': '',
                },
              }),
              200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response('{}', 500);
      }));
      late BuildContext context;
      await tester.pumpWidget(_harness(
        pendingActionProvider: PendingActionProvider(),
        child: Builder(builder: (value) {
          context = value;
          return const SizedBox.shrink();
        }),
      ));

      PostAuthResult? result;
      await tester.runAsync(() async {
        result = await const PostAuthCoordinator().complete(
          context: context,
          origin: AuthOrigin.emailPassword,
          payload: const <String, dynamic>{
            'data': <String, dynamic>{
              'user': <String, dynamic>{'id': 'user-1'},
            },
          },
          redirectRoute: '/community',
          requirements: ProtectedActionRequirements.participant,
          onStageChanged: (_) {},
        );
      });

      expect(context.read<ProfileProvider>().isAccountUnread, !readable);
      expect(result?.completed, isTrue);
      expect(result?.onboardingStepId, readable ? 'profile' : isNull);
      expect(result?.routeName == '/community', !readable);
    });
  }

  testWidgets('a wallet profile that is slow to arrive owes nothing yet',
      (tester) async {
    const wallet = '4Nd1mYw4pZ8n5kR2vT7xQ3sL6bC9fG1hJ8dK5mP2aBcD';
    AccountSessionFixture.start(accountId: 'user-1', wallet: wallet);
    addTearDown(AccountSessionFixture.end);
    late BuildContext context;
    await tester.pumpWidget(_harness(
      pendingActionProvider: PendingActionProvider(),
      walletProvider: _PinnedWalletProvider(),
      child: Builder(builder: (value) {
        context = value;
        return const SizedBox.shrink();
      }),
    ));

    PostAuthResult? result;
    await tester.runAsync(() async {
      // Longer than the wait of the sign-in, shorter than a read gives up.
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/profiles')) {
          await Future<void>.delayed(const Duration(seconds: 7));
        }
        return http.Response('{}', 500);
      }));
      result = await const PostAuthCoordinator().complete(
        context: context,
        origin: AuthOrigin.wallet,
        payload: const <String, dynamic>{
          'data': <String, dynamic>{
            'user': <String, dynamic>{'id': 'user-1'},
          },
        },
        walletAddress: wallet,
        userId: 'user-1',
        redirectRoute: '/community',
        requirements: ProtectedActionRequirements.participant,
        onStageChanged: (_) {},
      );
      expect(context.read<ProfileProvider>().hasHydratedProfile, isFalse);
    });

    expect(result?.completed, isTrue);
    expect(result?.onboardingStepId, isNull);
  });

  testWidgets('a wallet sign-in that ends at the lock goes no further',
      (tester) async {
    AccountSessionFixture.start(accountId: 'user-1');
    addTearDown(AccountSessionFixture.end);
    final gate = _CountingGate()..whileLocked = AccountSessionFixture.end;
    final stages = <PostAuthStage>[];
    late BuildContext context;
    await tester.pumpWidget(_harness(
      pendingActionProvider: PendingActionProvider(),
      securityGate: gate,
      child: Builder(builder: (c) {
        context = c;
        return const SizedBox.shrink();
      }),
    ));

    PostAuthResult? result;
    await tester.runAsync(() async {
      result = await const PostAuthCoordinator().complete(
        context: context,
        origin: AuthOrigin.wallet,
        payload: const <String, dynamic>{
          'data': <String, dynamic>{
            'user': <String, dynamic>{'id': 'user-1'},
          },
        },
        onStageChanged: stages.add,
      );
    });

    expect(gate.byWallet, isTrue);
    expect(result?.superseded, isTrue);
    expect(stages, isEmpty);
  });

  // Review of 23 December, 1: a wallet flow that closed without an answer
  // signs in with the profile row, where `id` is not the account.
  testWidgets('the run belongs to the account, not to the profile row',
      (tester) async {
    AccountSessionFixture.start(accountId: 'acc-1');
    addTearDown(AccountSessionFixture.end);
    BackendApiService().setHttpClient(MockClient((request) async {
      final me = request.url.path.endsWith('/api/profiles/me');
      return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': me
                ? <String, Object?>{
                    'id': 'row-9',
                    'userId': 'acc-1',
                    'username': 'tester',
                    'displayName': 'Test Person',
                    'createdAt': '2026-01-01T00:00:00Z',
                    'updatedAt': '2026-01-01T00:00:00Z',
                  }
                : <Object>[],
          }),
          200,
          headers: const {'content-type': 'application/json'});
    }));
    final pending = PendingActionProvider();
    late BuildContext context;
    await tester.pumpWidget(_harness(
      pendingActionProvider: pending,
      child: Builder(builder: (c) {
        context = c;
        return const SizedBox.shrink();
      }),
    ));

    PostAuthResult? result;
    await tester.runAsync(() async {
      result = await PostAuthCoordinator(
        redirectController: _SpyAuthRedirectController(
            ({String? redirectRoute, Object? redirectArguments}) {}),
      ).complete(
        context: context,
        origin: AuthOrigin.emailPassword,
        payload: const <String, dynamic>{
          'data': <String, dynamic>{
            'user': <String, dynamic>{'id': 'row-9', 'userId': 'acc-1'},
          },
        },
        userId: 'row-9',
        onStageChanged: (_) {},
      );
    });

    expect(result!.superseded, isFalse);
    expect(result!.completed, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('user_id'), 'acc-1');
  });

  testWidgets(
    'post-auth binds its account session before wallet provisioning',
    (tester) async {
      AccountSessionFixture.start(accountId: 'acc-a', wallet: 'wallet-a');
      addTearDown(AccountSessionFixture.end);
      BackendApiService().setHttpClient(
        MockClient((_) async => http.Response('{}', 500)),
      );
      final walletProvider = WalletProvider(deferInit: true)
        ..setCurrentWalletAddressForTesting('wallet-a');
      final pending = PendingActionProvider();
      var redirectCalls = 0;
      final redirect = _SpyAuthRedirectController((
          {String? redirectRoute, Object? redirectArguments}) {
        redirectCalls++;
      });
      // Made inside runAsync: a completer answers in the zone it was made in.
      late Completer<void> provisioningStarted;
      late Completer<String?> releaseProvisioning;
      final coordinator = PostAuthCoordinator(
        redirectController: redirect,
        walletProvisioner: ({
          required BuildContext context,
          required SecurityGateProvider securityGateProvider,
          String? existingWallet,
          String? expectedAccountKey,
        }) {
          provisioningStarted.complete();
          return releaseProvisioning.future;
        },
      );

      late BuildContext context;
      await tester.pumpWidget(_harness(
        pendingActionProvider: pending,
        walletProvider: walletProvider,
        child: Builder(builder: (value) {
          context = value;
          return const SizedBox.shrink();
        }),
      ));

      PostAuthResult? result;
      await tester.runAsync(() async {
        provisioningStarted = Completer<void>();
        releaseProvisioning = Completer<String?>();
        final run = coordinator.complete(
          context: context,
          origin: AuthOrigin.wallet,
          payload: const <String, dynamic>{
            'data': <String, dynamic>{
              'user': <String, dynamic>{'id': 'acc-a'},
            },
          },
          walletAddress: 'wallet-a',
          userId: 'acc-a',
          onStageChanged: (_) {},
        );
        await Future.any<Object?>([provisioningStarted.future, run]);
        expect(provisioningStarted.isCompleted, isTrue);
        AccountSessionFixture.start(accountId: 'acc-b', wallet: 'wallet-b');
        walletProvider.setCurrentWalletAddressForTesting('wallet-b');
        releaseProvisioning.complete('wallet-a');
        result = await run;
      });

      expect(result!.superseded, isTrue);
      expect(walletProvider.currentWalletAddress, 'wallet-b');
      expect(redirectCalls, 0);
    },
  );

  testWidgets(
    'an opaque account switch stands aside before saved-item sync',
    (tester) async {
      final backend = BackendApiService();
      backend.setAuthTokenForTesting('opaque-session-a');
      addTearDown(AccountSessionFixture.end);
      backend.setHttpClient(
        MockClient((_) async => http.Response('{}', 500)),
      );

      final pending = PendingActionProvider();
      late ProfileProvider profileProvider;
      late BuildContext context;
      await tester.pumpWidget(_harness(
        pendingActionProvider: pending,
        child: Builder(builder: (value) {
          context = value;
          profileProvider = value.read<ProfileProvider>();
          return const SizedBox.shrink();
        }),
      ));

      final redirect = <String>[];
      final coordinator = PostAuthCoordinator(
        redirectController: _SpyAuthRedirectController((
            {String? redirectRoute, Object? redirectArguments}) {
          redirect.add(redirectRoute ?? '');
        }),
      );

      PostAuthResult? result;
      await tester.runAsync(() async {
        final savedItemSyncStarted = Completer<void>();
        final releaseSavedItemSync = Completer<void>();
        final run = coordinator.complete(
          context: context,
          origin: AuthOrigin.emailPassword,
          payload: const <String, dynamic>{
            'data': <String, dynamic>{
              'user': <String, dynamic>{'id': 'account-a'},
            },
          },
          redirectRoute: '/account-a',
          userId: 'account-a',
          onBeforeSavedItemsSync: () async {
            savedItemSyncStarted.complete();
            await releaseSavedItemSync.future;
          },
          onStageChanged: (_) {},
        );
        await savedItemSyncStarted.future;

        backend.setAuthTokenForTesting('opaque-session-b');
        profileProvider.setCurrentUser(
          UserProfile(
            id: 'profile-b',
            userId: 'account-b',
            walletAddress: '',
            username: 'account-b',
            displayName: 'Account B',
            bio: '',
            avatar: '',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );
        releaseSavedItemSync.complete();
        result = await run;
      });

      expect(result!.superseded, isTrue);
      expect(result!.isSessionCurrent?.call(), isFalse);
      expect(redirect, isEmpty, reason: 'account A route was not resolved');
      expect(profileProvider.heldProfile?.userId, 'account-b');
    },
  );

  testWidgets(
    'an accepted opaque sign-in ends wallet sync before credential storage',
    (tester) async {
      final backend = BackendApiService();
      backend.setAuthTokenForTesting('opaque-session-a');
      final authEpochAtStart = backend.authSessionEpoch;
      // Made inside runAsync: its completers answer in the zone they are made in.
      late HeldSessionCredentialStore credentialStore;
      addTearDown(() async {
        if (!credentialStore.release.isCompleted) {
          credentialStore.release.complete();
        }
        AccountSessionFixture.end();
      });
      backend.setHttpClient(MockClient((_) async => http.Response('{}', 500)));

      final walletProvider = _HeldWalletIdentityProvider();
      walletProvider.setCurrentWalletAddressForTesting('wallet-before');
      final pending = PendingActionProvider();
      late BuildContext context;
      await tester.pumpWidget(_harness(
        pendingActionProvider: pending,
        walletProvider: walletProvider,
        child: Builder(builder: (value) {
          context = value;
          return const SizedBox.shrink();
        }),
      ));

      var redirectCalls = 0;
      final coordinator = PostAuthCoordinator(
        redirectController: _SpyAuthRedirectController((
            {String? redirectRoute, Object? redirectArguments}) {
          redirectCalls++;
        }),
        walletProvisioner: ({
          required BuildContext context,
          required SecurityGateProvider securityGateProvider,
          String? existingWallet,
          String? expectedAccountKey,
        }) async =>
            'wallet-a',
      );

      PostAuthResult? result;
      Map<String, Object?>? prefsAtTakeover;
      late Future<int> pendingBCommit;
      await tester.runAsync(() async {
        FlutterSecureStorage.setMockInitialValues({});
        credentialStore = HeldSessionCredentialStore('opaque-session-b');
        backend.resetCredentialStoreForTesting(store: credentialStore);
        walletProvider.syncStarted = Completer<void>();
        walletProvider.releaseSync = Completer<void>();
        final run = coordinator.complete(
          context: context,
          origin: AuthOrigin.wallet,
          payload: const <String, dynamic>{
            'data': <String, dynamic>{
              'user': <String, dynamic>{'id': 'account-a'},
            },
          },
          walletAddress: 'wallet-a',
          userId: 'account-a',
          redirectRoute: '/account-a',
          onStageChanged: (_) {},
        );
        await walletProvider.syncStarted.future;
        expect(walletProvider.requestedAuthEpoch, authEpochAtStart);

        pendingBCommit = backend.setAuthToken('opaque-session-b');
        await credentialStore.entered.future;
        expect(credentialStore.release.isCompleted, isFalse);

        final prefs = await SharedPreferences.getInstance();
        prefsAtTakeover = <String, Object?>{
          for (final key in prefs.getKeys()) key: prefs.get(key),
        };

        walletProvider.releaseSync.complete();
        result = await run;
        expect(credentialStore.release.isCompleted, isFalse);

        final prefsAfterSync = <String, Object?>{
          for (final key in prefs.getKeys()) key: prefs.get(key),
        };
        expect(prefsAfterSync, prefsAtTakeover);
        credentialStore.release.complete();
        await pendingBCommit;
      });

      expect(result!.superseded, isTrue);
      expect(redirectCalls, 0);
      expect(walletProvider.currentWalletAddress, 'wallet-before');
    },
  );

  testWidgets('a token renewal for the same account keeps post-auth running',
      (tester) async {
    AccountSessionFixture.start(accountId: 'acc-a');
    addTearDown(AccountSessionFixture.end);
    final backend = BackendApiService();
    final sessionEpochAtStart = backend.authSessionEpoch;
    backend.setHttpClient(
      MockClient((_) async => http.Response('{}', 500)),
    );
    final pending = PendingActionProvider();
    // Made inside runAsync: a completer answers in the zone it was made in.
    late Completer<void> provisioningStarted;
    late Completer<String?> releaseProvisioning;
    var redirectCalls = 0;
    final coordinator = PostAuthCoordinator(
      redirectController: _SpyAuthRedirectController((
          {String? redirectRoute, Object? redirectArguments}) {
        redirectCalls++;
      }),
      walletProvisioner: ({
        required BuildContext context,
        required SecurityGateProvider securityGateProvider,
        String? existingWallet,
        String? expectedAccountKey,
      }) {
        provisioningStarted.complete();
        return releaseProvisioning.future;
      },
    );

    late BuildContext context;
    await tester.pumpWidget(_harness(
      pendingActionProvider: pending,
      child: Builder(builder: (value) {
        context = value;
        return const SizedBox.shrink();
      }),
    ));

    PostAuthResult? result;
    await tester.runAsync(() async {
      provisioningStarted = Completer<void>();
      releaseProvisioning = Completer<String?>();
      final run = coordinator.complete(
        context: context,
        origin: AuthOrigin.wallet,
        payload: const <String, dynamic>{
          'data': <String, dynamic>{
            'user': <String, dynamic>{'id': 'acc-a'},
          },
        },
        userId: 'acc-a',
        onStageChanged: (_) {},
      );
      await Future.any<Object?>([provisioningStarted.future, run]);
      expect(provisioningStarted.isCompleted, isTrue);
      final parts = AccountSessionFixture.jwt(accountId: 'acc-a').split('.');
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      ) as Map<String, dynamic>;
      claims['exp'] =
          DateTime.now().add(const Duration(hours: 3)).millisecondsSinceEpoch ~/
              1000;
      final renewedPayload =
          base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '');
      backend.refreshAuthSessionForTesting('e30.$renewedPayload.');
      expect(backend.authSessionEpoch, greaterThan(sessionEpochAtStart));
      releaseProvisioning.complete(null);
      result = await run;
    });

    expect(result!.completed, isTrue);
    expect(result!.superseded, isFalse);
    expect(redirectCalls, 1);
  });
}
