import 'dart:convert';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock.dart';
import '../auth/browser_session_backend_test.dart' show ScriptedSessionApi;
import 'package:art_kubus/services/device_identity_service.dart';
import '../support/two_factor_answers.dart';
import 'package:http/testing.dart';
import 'package:art_kubus/widgets/security/recent_sign_in_sheet.dart';
import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_wallet_link_service.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/services/wallet_session_sync_dependencies.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/widgets/onboarding/onboarding_wallet_connect_step.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/models/user_profile.dart';
import '../support/account_session_fixture.dart';

const String kWallet = 'walletlinkedtestaddress0000000000001';
const String kUserId = 'user-google-42';
// The Google account's session: a token for kUserId, as the app holds it.
final String kOriginalToken = AccountSessionFixture.jwt(accountId: kUserId);

class _FakeWalletProvider extends WalletProvider {
  _FakeWalletProvider()
      : super(
          solanaWalletService: SolanaWalletService(),
          deferInit: true,
        );

  Future<String>? deferredCreate;
  Object? createFailure;
  Object? importFailure;
  int createForAccountLinkCalls = 0;
  int importForAccountLinkCalls = 0;
  String? lastImportedMnemonic;
  String? readOnlyWallet;
  bool ensureBackendSessionCalled = false;
  bool legacyCreateWalletCalled = false;

  // The real provider keeps the words of a wallet it made and resumes that
  // wallet (wallet_phrase_safety_test); this fake stores no words.
  String? _made;

  @override
  Future<String> createOrResumeAccountWallet(
    String account, {
    AuthAttempt? attempt,
  }) async =>
      _made ??= await super.createOrResumeAccountWallet(
        account,
        attempt: attempt,
      );

  @override
  Future<String> createWalletForAccountLink() async {
    createForAccountLinkCalls += 1;
    if (createFailure != null) throw createFailure!;
    return deferredCreate ?? kWallet;
  }

  @override
  Future<String> importWalletForAccountLink(String mnemonic) async {
    importForAccountLinkCalls += 1;
    lastImportedMnemonic = mnemonic;
    if (importFailure != null) throw importFailure!;
    return kWallet;
  }

  @override
  Future<Map<String, String>> createWallet({bool syncBackend = true}) async {
    legacyCreateWalletCalled = true;
    return <String, String>{'address': kWallet, 'mnemonic': 'm'};
  }

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
    ensureBackendSessionCalled = true;
    return false;
  }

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
    readOnlyWallet = address;
  }
}

class _FakeProfileProvider extends ProfileProvider {
  bool autoRegisterAttempted = false;
  int authenticatedLoads = 0;

  @override
  Future<void> loadAuthenticatedProfile() async {
    authenticatedLoads += 1;
  }

  @override
  Future<void> loadProfile(
    String walletAddress, {
    bool allowWalletAutoRegister = false,
  }) async {
    if (allowWalletAutoRegister) {
      autoRegisterAttempted = true;
    }
  }
}

class _RecordingChatProvider extends ChatProvider {
  String? lastWallet;

  @override
  Future<void> setCurrentWallet(
    String wallet, {
    bool Function()? shouldContinue,
  }) async {
    if (shouldContinue?.call() == false) return;
    lastWallet = wallet;
  }
}

class _Harness {
  _Harness({
    required this.walletProvider,
    required this.profileProvider,
    required this.chatProvider,
  });

  final _FakeWalletProvider walletProvider;
  final _FakeProfileProvider profileProvider;
  final _RecordingChatProvider chatProvider;
  final List<String> linkedWallets = <String>[];
}

Future<_Harness> _pumpStep(
  WidgetTester tester, {
  required AccountWalletLinkService linkService,
  _Harness? existing,
  bool advance = false,
}) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final harness = existing ??
      _Harness(
        walletProvider: _FakeWalletProvider(),
        // The account behind the session is the owner's signed-in profile.
        profileProvider: _FakeProfileProvider()
          ..setCurrentUser(UserProfile(
            id: kUserId,
            userId: kUserId,
            walletAddress: '',
            username: 'google_user',
            displayName: 'Google User',
            bio: '',
            avatar: '',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          )),
        chatProvider: _RecordingChatProvider(),
      );

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<WalletProvider>.value(
            value: harness.walletProvider),
        ChangeNotifierProvider<ProfileProvider>.value(
            value: harness.profileProvider),
        ChangeNotifierProvider<ChatProvider>.value(value: harness.chatProvider),
        // For the sign-in page a confirmation may open.
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(builder: (context, update) {
            if (advance && harness.linkedWallets.isNotEmpty) {
              return const Text('Next onboarding step');
            }
            return OnboardingWalletConnectStep(
              linkService: linkService,
              onWalletLinked: (result) async {
                update(() => harness.linkedWallets.add(result.walletAddress));
                return true;
              },
            );
          }),
        ),
      ),
    ),
  );
  await tester.pump();
  return harness;
}

Future<void> _settle(WidgetTester tester, [int pumps = 16]) async {
  for (var i = 0; i < pumps; i++) {
    // Secure storage completes through platform Futures outside FakeAsync.
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Link service whose transaction ends as superseded: the account changed
/// while the bind was in flight, so no failure may be shown for it.
class _SupersededLinkService extends AccountWalletLinkService {
  @override
  Future<AccountWalletLinkResult> linkWalletToCurrentAccount({
    required String walletAddress,
    required String expectedUserId,
    required String originalAuthToken,
    String? originalRefreshToken,
    WalletSessionSyncProvidersPayload? providers,
    bool deferSettlement = false,
  }) async {
    throw const AccountWalletLinkSupersededException();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    AccountWalletLinkService.forgetChecksForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'user_id': kUserId,
    });
    DeviceIdentityService.instance = DeviceIdentityService();
    BackendApiService().resetCredentialStoreForTesting();
    FlutterSecureStorage.setMockInitialValues({});
    await BackendApiService().setAuthToken(kOriginalToken);
  });

  testWidgets('a pending wallet creation survives leaving and returning',
      (tester) async {
    final release = Completer<String>();
    var binds = 0;
    final service = AccountWalletLinkService(
      bindWallet: (_, {signature}) async {
        binds++;
        return {'success': true};
      },
      fetchMyProfile: () async => {'userId': kUserId, 'walletAddress': kWallet},
    );
    final harness = await _pumpStep(tester, linkService: service);
    harness.walletProvider.deferredCreate = release.future;
    await tester.tap(find.text('Create wallet'));
    await _settle(tester, 2);
    expect(harness.walletProvider.createForAccountLinkCalls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpStep(tester, linkService: service, existing: harness);
    await tester.tap(find.text('Create wallet'));
    await _settle(tester, 2);
    release.complete(kWallet);
    await _settle(tester);
    expect(harness.walletProvider.createForAccountLinkCalls, 1);
    expect(binds, 1);
    expect(harness.linkedWallets, [kWallet]);
  });

  testWidgets('a bind accepted after leaving is only reconciled on return',
      (tester) async {
    final release = Completer<void>();
    var binds = 0;
    var signatures = 0;
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      if (!request.url.path.endsWith('/bind-wallet')) {
        return jsonAnswer(404, {});
      }
      binds++;
      await release.future;
      return jsonAnswer(200, {
        'success': true,
        'data': {
          'token':
              AccountSessionFixture.jwt(accountId: kUserId, wallet: kWallet)
        }
      });
    }));
    final service = AccountWalletLinkService(
        signWalletChallenge: (_) async => 'test-${++signatures}',
        fetchMyProfile: () async =>
            {'userId': kUserId, 'walletAddress': kWallet});
    final harness = await _pumpStep(tester, linkService: service);
    await tester.tap(find.text('Create wallet'));
    await _settle(tester, 3);
    expect(binds, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    release.complete();
    await _settle(tester);
    expect(harness.linkedWallets, isEmpty);
    expect(api.getAuthToken(), kOriginalToken);
    expect(AccountWalletLinkService.walletToCheck(kUserId), kWallet);
    await _pumpStep(tester, linkService: service, existing: harness);
    await tester.tap(find.text('Retry'));
    await _settle(tester);
    expect(harness.linkedWallets, [kWallet]);
    expect(harness.walletProvider.createForAccountLinkCalls, 1);
    expect(signatures, 1);
    expect(binds, 1);
  });

  for (final refusal in [
    null,
    BrowserSessionOutcome.rateLimited,
    BrowserSessionOutcome.unavailable,
  ]) {
    testWidgets('renewal before confirmation and browser recovery $refusal',
        (tester) async {
      final api = BackendApiService();
      final cookie = ScriptedSessionApi();
      String bearer(String nonce, {bool expired = false, bool linked = false}) {
        final claims = {
          'id': kUserId,
          'bsid': 'family',
          'nonce': nonce,
          'exp': expired ? 1000 : 2100000000,
          'email': 'person@example.test',
          if (linked) 'walletAddress': kWallet,
        };
        return 'e30.${base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '')}.test';
      }

      final renewed = bearer('renewed');
      final linked = bearer('linked', linked: true);
      BrowserSessionResult restored(String token) =>
          BrowserSessionResult.success({
            'data': {'token': token}
          });
      cookie.restoreScript =
          () => restored(bearer('initial', expired: refusal == null));
      api.setAuthTokenForTesting(null);
      api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
      api.debugSetBrowserSessionForTesting(
          BrowserSessionController(
              api: cookie, lock: InProcessBrowserSessionLock()),
          isWeb: () => true);
      addTearDown(() => api.debugSetBrowserSessionForTesting(null));
      final start = api.restoreBrowserSessionForStart();
      await _settle(tester, 6);
      expect(await start, isTrue);
      cookie.restoreScript = () => restored(renewed);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('secure_account_email', 'person@example.test');
      await prefs.setString(
          'secure_account_status_cache_v1', confirmationStatus(kUserId));
      var binds = 0;
      var signatures = 0;
      final sent = <String?>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/login/email')) {
          return jsonAnswer(200, {
            'success': true,
            'data': {
              'token': kOriginalToken,
              'user': {'id': kUserId}
            }
          });
        }
        if (!request.url.path.endsWith('/bind-wallet')) {
          return jsonAnswer(404, {});
        }
        sent.add(request.headers['Authorization']);
        if (++binds == 1) {
          return jsonAnswer(401, {'errorCode': 'REAUTH_REQUIRED'});
        }
        cookie.restoreScript = () => refusal == null
            ? restored(linked)
            : BrowserSessionResult.failure(refusal);
        return jsonAnswer(200, {
          'success': true,
          'data': {
            'token':
                AccountSessionFixture.jwt(accountId: kUserId, wallet: kWallet)
          }
        });
      }));
      final harness = await _pumpStep(tester,
          advance: true,
          linkService: AccountWalletLinkService(
            signWalletChallenge: (_) async => 'test-${++signatures}',
            fetchMyProfile: () async =>
                {'userId': kUserId, 'walletAddress': kWallet},
          ));
      await tester.tap(find.text('Create wallet'));
      await _settle(tester);
      expect(find.byType(RecentSignInSheet), findsOneWidget);
      if (refusal == null) expect(sent.single, 'Bearer $renewed');
      await confirmWithPassword(tester);
      await _settle(tester);
      if (refusal != null) {
        expect(harness.linkedWallets, isEmpty);
        expect(AccountWalletLinkService.walletToCheck(kUserId), kWallet);
        cookie.restoreScript = () => restored(linked);
        await tester.tap(find.text('Retry'));
        await _settle(tester);
      }
      expect(api.getAuthToken(), linked);
      expect(sent.last, 'Bearer $kOriginalToken');
      expect(binds, 2);
      expect(signatures, 2);
      expect(harness.walletProvider.createForAccountLinkCalls, 1);
      expect(harness.linkedWallets, [kWallet]);
      expect(
          prefs.getBool(
              OnboardingStateService.onboardingAccountLinkInProgressKey),
          isNull);
      expect(find.text('Next onboarding step'), findsOneWidget);
    });
  }

  testWidgets(
      'create wallet binds under the original token, never wallet-auths, and '
      'marks linked only after verification', (tester) async {
    String? tokenAtBindTime;
    final bindStarted = Completer<void>();
    final releaseBind = Completer<void>();

    final harness = await _pumpStep(
      tester,
      linkService: AccountWalletLinkService(
        bindWallet: (wallet, {signature}) async {
          tokenAtBindTime = BackendApiService().getAuthToken();
          if (!bindStarted.isCompleted) bindStarted.complete();
          await releaseBind.future;
          return <String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              // The server names the same account in the new session.
              'token':
                  AccountSessionFixture.jwt(accountId: kUserId, wallet: kWallet)
            },
          };
        },
        fetchMyProfile: () async => <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'userId': kUserId,
            'walletAddress': kWallet,
          },
        },
      ),
    );

    await tester.tap(find.text('Create wallet'));
    await _settle(tester);

    // Mid-transaction: wallet exists locally, but nothing may claim success
    // yet and no wallet-auth flow may have started.
    expect(bindStarted.isCompleted, isTrue);
    expect(
        find.textContaining('Linking wallet to your account'), findsOneWidget);
    expect(find.text('Wallet linked to this account.'), findsNothing);
    expect(harness.linkedWallets, isEmpty);
    expect(tokenAtBindTime, kOriginalToken);
    expect(harness.walletProvider.createForAccountLinkCalls, 1);
    expect(harness.walletProvider.ensureBackendSessionCalled, isFalse);
    expect(harness.profileProvider.autoRegisterAttempted, isFalse);

    // The persisted account-link guard protects refreshes mid-flow.
    final prefsDuring = await SharedPreferences.getInstance();
    expect(
      prefsDuring
          .getBool(OnboardingStateService.onboardingAccountLinkInProgressKey),
      isTrue,
    );
    expect(
      prefsDuring
          .getString(OnboardingStateService.onboardingAccountLinkUserIdKey),
      kUserId,
    );

    releaseBind.complete();
    await _settle(tester);

    expect(find.text('Wallet linked to this account.'), findsOneWidget);
    expect(harness.linkedWallets, <String>[kWallet]);
    expect(harness.walletProvider.legacyCreateWalletCalled, isFalse);
    expect(harness.profileProvider.autoRegisterAttempted, isFalse);
    expect(harness.walletProvider.ensureBackendSessionCalled, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('wallet_address'), kWallet);
    expect(prefs.getString('user_id'), kUserId);
    expect(
      prefs.getBool(OnboardingStateService.onboardingAccountLinkInProgressKey),
      isNull,
    );
  });

  testWidgets(
      'verification failure stays on WalletConnect, rolls back prefs and '
      'restores the original token', (tester) async {
    final harness = await _pumpStep(
      tester,
      linkService: AccountWalletLinkService(
        bindWallet: (wallet, {signature}) async => <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{'token': 'wallet-root-token'},
        },
        fetchMyProfile: () async => <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'userId': 'user-wallet-root-99',
            'walletAddress': kWallet,
          },
        },
      ),
    );

    await tester.tap(find.text('Create wallet'));
    await _settle(tester);

    expect(find.text('Wallet linked to this account.'), findsNothing);
    expect(
      find.textContaining('could not confirm whether this wallet was linked'),
      findsOneWidget,
    );
    expect(find.textContaining('bind request'), findsNothing);
    expect(harness.linkedWallets, isEmpty);
    expect(BackendApiService().getAuthToken(), kOriginalToken);

    // The step stays interactive for a retry.
    expect(find.text('Create wallet'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('wallet_address'), isNull);
    expect(prefs.getBool('has_wallet'), isNull);
    // The stored user id is a scope key that the account-change purge owns: the
    // session is a real token now, so the switch to the wallet-root account and
    // back purges it. The session itself is what rollback must restore.
    expect(prefs.getString('user_id'), anyOf(isNull, kUserId));
    // The guard stays active so an app refresh recovers into WalletConnect.
    expect(
      prefs.getBool(OnboardingStateService.onboardingAccountLinkInProgressKey),
      isTrue,
    );
  });

  testWidgets(
      'import wallet via "I already have a wallet" binds under the original '
      'token with the same guarantees as create', (tester) async {
    String? tokenAtBindTime;

    final harness = await _pumpStep(
      tester,
      linkService: AccountWalletLinkService(
        bindWallet: (wallet, {signature}) async {
          tokenAtBindTime = BackendApiService().getAuthToken();
          return <String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              // The server names the same account in the new session.
              'token':
                  AccountSessionFixture.jwt(accountId: kUserId, wallet: kWallet)
            },
          };
        },
        fetchMyProfile: () async => <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'userId': kUserId,
            'walletAddress': kWallet,
          },
        },
      ),
    );

    // The import/connect options sit behind progressive disclosure.
    expect(find.text('Import wallet'), findsNothing);
    await tester.tap(find.text('I already have a wallet'));
    // First pump starts the AnimatedSize reveal, second completes it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(
      find.byType(TextField),
      'pact midnight cube orbit canvas mural prize lobby spice vivid trend echo',
    );
    await tester.tap(find.text('Import wallet'));
    await _settle(tester);

    expect(find.text('Wallet linked to this account.'), findsOneWidget);
    expect(harness.linkedWallets, <String>[kWallet]);
    expect(harness.walletProvider.importForAccountLinkCalls, 1);
    expect(
      harness.walletProvider.lastImportedMnemonic,
      'pact midnight cube orbit canvas mural prize lobby spice vivid trend echo',
    );
    expect(tokenAtBindTime, kOriginalToken);
    expect(harness.walletProvider.legacyCreateWalletCalled, isFalse);
    expect(harness.walletProvider.ensureBackendSessionCalled, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('wallet_address'), kWallet);
    expect(prefs.getString('user_id'), kUserId);
    expect(
      prefs.getBool(OnboardingStateService.onboardingAccountLinkInProgressKey),
      isNull,
    );
  });

  testWidgets('account-link storage failure stops binding and says so',
      (tester) async {
    var binds = 0;
    final service = AccountWalletLinkService(
      bindWallet: (_, {signature}) async {
        binds++;
        return fail('bind must not run');
      },
      fetchMyProfile: () async => {'userId': kUserId, 'walletAddress': kWallet},
    );
    final harness = await _pumpStep(tester, linkService: service);
    harness.walletProvider.createFailure =
        const WalletRecoveryPhraseStorageException();

    await tester.tap(find.text('Create wallet'));
    await _settle(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(OnboardingWalletConnectStep)),
    )!;
    expect(find.text(l10n.walletRecoveryPhraseSecureStorageFailed),
        findsOneWidget);
    expect(binds, 0);
    expect(harness.walletProvider.ensureBackendSessionCalled, isFalse);
    expect(harness.linkedWallets, isEmpty);
    expect(harness.walletProvider.createForAccountLinkCalls, 1);

    harness.walletProvider.createFailure = null;
    await tester.tap(find.text('Create wallet'));
    await _settle(tester);
    expect(harness.walletProvider.createForAccountLinkCalls, 2);
  });

  testWidgets('an unconfirmed local phrase keeps the link warning visible',
      (tester) async {
    var binds = 0;
    final service = AccountWalletLinkService(
      bindWallet: (_, {signature}) async {
        binds++;
        return fail('bind must not run');
      },
      fetchMyProfile: () async => {'userId': kUserId, 'walletAddress': kWallet},
    );
    final harness = await _pumpStep(tester, linkService: service);
    harness.walletProvider.createFailure = UnsavedRecoveryPhraseException();

    await tester.tap(find.text('Create wallet'));
    await _settle(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(OnboardingWalletConnectStep)),
    )!;
    expect(find.text(l10n.walletSetupUnsavedPhraseError), findsOneWidget);
    expect(binds, 0);
    expect(harness.linkedWallets, isEmpty);
  });

  testWidgets('phrase mismatch names the wallet in onboarding', (tester) async {
    const otherWallet = 'AnotherWallet22222222222222222222222';
    final service = AccountWalletLinkService(
      bindWallet: (_, {signature}) async => fail('bind must not run'),
      fetchMyProfile: () async => {'userId': kUserId, 'walletAddress': kWallet},
    );
    final harness = await _pumpStep(tester, linkService: service);
    harness.walletProvider.importFailure =
        const WalletRecoveryPhraseWalletMismatchException(otherWallet);

    await tester.tap(find.text('I already have a wallet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.byType(TextField),
      'pact midnight cube orbit canvas mural prize lobby spice vivid trend echo',
    );
    await tester.tap(find.text('Import wallet'));
    await _settle(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(OnboardingWalletConnectStep)),
    )!;
    expect(
      find.text(l10n.walletRecoveryPhraseBelongsToWallet(
        WalletUtils.shortAddress(otherWallet),
      )),
      findsOneWidget,
    );
    expect(harness.walletProvider.importForAccountLinkCalls, 1);
    expect(harness.linkedWallets, isEmpty);
  });

  testWidgets(
      'missing account session shows recovery error without running any '
      'wallet action', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final harness = await _pumpStep(
      tester,
      linkService: AccountWalletLinkService(
        bindWallet: (wallet, {signature}) async =>
            fail('bind must not run without an account session'),
        fetchMyProfile: () async =>
            fail('verification must not run without an account session'),
      ),
    );
    // Clear the session under real async; secure storage calls stall in the
    // fake-async test zone.
    await tester.runAsync(() => BackendApiService().clearAuth());

    await tester.tap(find.text('Create wallet'));
    await _settle(tester);

    expect(harness.walletProvider.createForAccountLinkCalls, 0);
    expect(harness.linkedWallets, isEmpty);
    expect(
      find.textContaining('Your account session could not be confirmed'),
      findsOneWidget,
    );
  });

  testWidgets(
      'superseded link leaves the linking phase without showing a failure',
      (tester) async {
    final harness = await _pumpStep(
      tester,
      linkService: _SupersededLinkService(),
    );

    await tester.tap(find.text('Create wallet'));
    await _settle(tester);

    expect(find.textContaining('Linking wallet to your account'), findsNothing,
        reason: 'the step must not stay on the linking spinner');
    expect(find.textContaining('account session changed'), findsNothing,
        reason: 'a superseded link is not a failure');
    expect(find.textContaining('could not be confirmed'), findsNothing);
    expect(harness.linkedWallets, isEmpty);
  });

  testWidgets('native onboarding hides external connect without Reown',
      (tester) async {
    await _pumpStep(
      tester,
      linkService: AccountWalletLinkService(
        bindWallet: (wallet, {signature}) async =>
            fail('bind must not run while inspecting wallet options'),
        fetchMyProfile: () async =>
            fail('verification must not run while inspecting wallet options'),
      ),
    );

    await tester.tap(find.text('I already have a wallet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Import wallet'), findsOneWidget);
    expect(find.text('Connect wallet'), findsNothing);
  });
  testWidgets('onboarding preserves the deferred wallet reload instruction',
      (tester) async {
    final pendingWallet = Completer<String>();
    final harness =
        await _pumpStep(tester, linkService: _SupersededLinkService());
    harness.walletProvider.deferredCreate = pendingWallet.future;
    await tester.tap(find.text('Create wallet'));
    await _settle(tester, 2);
    pendingWallet.completeError(const WalletReloadRequired());
    await _settle(tester);
    expect(find.text('A newer version is ready. Reload to continue.'),
        findsOneWidget);
    expect(harness.linkedWallets, isEmpty);
  });

  testWidgets('a wallet failure is shown without the Dart error prefix',
      (tester) async {
    final pendingWallet = Completer<String>();
    final harness = await _pumpStep(tester,
        linkService: AccountWalletLinkService(
          bindWallet: (_, {signature}) async =>
              fail('a failed wallet action must not bind'),
          fetchMyProfile: () async => fail('nothing to verify'),
        ));
    harness.walletProvider.deferredCreate = pendingWallet.future;
    await tester.tap(find.text('Create wallet'));
    await _settle(tester, 2);
    pendingWallet.completeError(
      StateError('External wallet signer is not connected.'),
    );
    await _settle(tester);

    expect(
        find.textContaining('could not confirm whether this wallet was linked'),
        findsOneWidget);
    expect(find.textContaining('External wallet signer'), findsNothing);
    expect(find.textContaining('Bad state'), findsNothing);
    expect(harness.linkedWallets, isEmpty);
  });

  for (final newerAccount in [false, true]) {
    for (final failWallet in [false, true]) {
      testWidgets(
          'late wallet ${failWallet ? "failure" : "success"} cannot restore A after ${newerAccount ? "B login" : "logout"}',
          (tester) async {
        final pendingWallet = Completer<String>();
        final harness = await _pumpStep(tester,
            linkService: AccountWalletLinkService(
              bindWallet: (_, {signature}) async =>
                  fail('stale action must not bind'),
              fetchMyProfile: () async => fail('stale action must not verify'),
            ));
        harness.walletProvider.deferredCreate = pendingWallet.future;
        await tester.tap(find.text('Create wallet'));
        await _settle(tester, 2);
        expect(harness.walletProvider.createForAccountLinkCalls, 1);
        await tester.runAsync(() async {
          await BackendApiService().clearAuth();
          if (newerAccount) {
            await BackendApiService().setAuthToken('current-B-token');
          }
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
              'user_id', newerAccount ? 'current-B' : 'signed-out-sentinel');
          await prefs.setString('wallet_address', 'current-wallet-sentinel');
        });
        if (failWallet) {
          pendingWallet.completeError(StateError('synthetic wallet failure'));
        } else {
          pendingWallet.complete(kWallet);
        }
        await _settle(tester);
        expect(BackendApiService().getAuthToken(),
            newerAccount ? 'current-B-token' : isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('user_id'),
            newerAccount ? 'current-B' : 'signed-out-sentinel');
        expect(prefs.getString('wallet_address'), 'current-wallet-sentinel');
        expect(harness.linkedWallets, isEmpty);
        expect(harness.profileProvider.authenticatedLoads, 0);
      });
    }
  }

  testWidgets('a different verified wallet ends Retry and continues once',
      (tester) async {
    const other = 'walletlinkedtestaddress0000000000002';
    var binds = 0;
    final harness = await _pumpStep(tester,
        linkService: AccountWalletLinkService(
          bindWallet: (_, {signature}) async {
            binds++;
            throw TimeoutException('no answer');
          },
          fetchMyProfile: () async => {
            'data': {'userId': kUserId, 'walletAddress': other},
          },
        ));
    await tester.tap(find.text('Create wallet'));
    await _settle(tester);
    final previous = harness.profileProvider.authenticatedLoads;
    await tester.tap(find.text('Retry'));
    await _settle(tester, 5);
    expect(find.text('A different wallet is linked to this account.'),
        findsOneWidget);
    expect(harness.profileProvider.authenticatedLoads, greaterThan(previous));
    expect(harness.linkedWallets, [other]);
    expect(harness.walletProvider.readOnlyWallet, other);
    expect(find.text('Retry'), findsNothing);
    expect(find.textContaining('Verified linked wallet'), findsWidgets);
    expect(AccountWalletLinkService.walletToCheck(kUserId), isNull);
    expect(binds, 1);
    expect(harness.walletProvider.createForAccountLinkCalls, 1);
  });

  testWidgets('a second refusal stops after one fresh wallet bind',
      (tester) async {
    addTearDown(AccountSessionFixture.end);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('secure_account_email', 'person@example.test');
    await prefs.setString(
        'secure_account_status_cache_v1', confirmationStatus(kUserId));
    var logins = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (!request.url.path.endsWith('/login/email')) {
        return jsonAnswer(404, {});
      }
      logins++;
      return jsonAnswer(200, {
        'success': true,
        'data': {
          'token': kOriginalToken,
          'user': {'id': kUserId}
        },
      });
    }));
    var signatures = 0;
    final proofs = <String?>[];
    final harness = await _pumpStep(tester,
        linkService: AccountWalletLinkService(
          signWalletChallenge: (wallet) async => 'made-up-${++signatures}',
          bindWallet: (wallet, {signature}) async {
            proofs.add(signature);
            throw const BackendApiRequestException(
                statusCode: 401,
                path: '/api/auth/bind-wallet',
                body: '{"errorCode":"REAUTH_REQUIRED"}');
          },
        ));
    await tester.tap(find.text('Create wallet'));
    await confirmWithPassword(tester);
    await _settle(tester);
    expect(find.byType(RecentSignInSheet), findsNothing);
    expect(logins, 1);
    expect(signatures, 2);
    expect(proofs, ['made-up-1', 'made-up-2']);
    expect(harness.walletProvider.createForAccountLinkCalls, 1);
    expect(harness.linkedWallets, isEmpty);
  });

  for (final (confirmed, elsewhere) in [
    (true, false),
    (false, false),
    (true, true),
  ]) {
    testWidgets(
        'an old sign-in never makes a second wallet '
        '(confirmed: $confirmed, on the sign-in page: $elsewhere)',
        (tester) async {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
          'secure_account_email', 'person@example.test');
      await preferences.setString(
          'secure_account_status_cache_v1', confirmationStatus(kUserId));
      BackendApiService().setHttpClient(MockClient(
          (request) async => request.url.path == '/api/auth/login/email'
              ? jsonAnswer(200, {
                  'success': true,
                  'data': {
                    'token': kOriginalToken,
                    'user': {'id': kUserId},
                  },
                })
              : jsonAnswer(404, {'success': false})));
      var binds = 0;
      final harness = await _pumpStep(
        tester,
        linkService: AccountWalletLinkService(
          bindWallet: (wallet, {signature}) async {
            if (++binds == 1) {
              throw const BackendApiRequestException(
                  statusCode: 401,
                  path: '/api/auth/bind-wallet',
                  body: '{"errorCode":"REAUTH_REQUIRED"}');
            }
            return <String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                // The server names the same account in the new session.
                'token': AccountSessionFixture.jwt(
                    accountId: kUserId, wallet: kWallet)
              },
            };
          },
          fetchMyProfile: () async => <String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'userId': kUserId,
              'walletAddress': kWallet,
            },
          },
        ),
      );

      await tester.tap(find.text('Create wallet'));
      await _settle(tester);
      expect(find.byType(RecentSignInSheet), findsOneWidget);
      if (elsewhere) {
        await tester.tap(find.text('Sign in another way'));
        await _settle(tester);
        final dynamic page = tester.state(find.byType(SignInScreen));
        // Only a sign-in the server answered is a proof.
        final owner = tester
            .widget<SignInScreen>(find.byType(SignInScreen))
            .confirmation!;
        final signedIn = await owner.run(() => BackendApiService()
            .loginWithEmail(
                email: 'person@example.test', password: 'made-up-pass'));
        unawaited(page.debugTriggerAuthSuccess(signedIn) as Future<void>);
      } else if (confirmed) {
        await confirmWithPassword(tester);
      } else {
        await tester.tap(find.descendant(
            of: find.byType(RecentSignInSheet), matching: find.text('Cancel')));
        await _settle(tester);
        expect(find.text("We couldn't confirm it's you. Try again."),
            findsNothing);
        await tester.tap(find.text('Create wallet'));
      }
      await _settle(tester);

      expect(binds, 2);
      expect(harness.walletProvider.createForAccountLinkCalls, 1);
      expect(harness.linkedWallets, <String>[kWallet]);
    });
  }
}
