import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/core/app_route_observer.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/artwork_ar_config_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/screens/auth/email_verification_success_screen.dart';
import 'package:art_kubus/screens/auth/reset_password_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/auth/pending_action_continuation.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../screens/foundation_shell_test.dart' as shell;
import '../support/account_session_fixture.dart';
import '../support/artwork_page_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

/// The whole journey with the real coordinator and made-up services: a guest
/// asks for something, signs in while the answer is slow, the window changes
/// size meanwhile, and lands where they were with the action offered once.
const _work = '/a/$artworkKey';

class _Works extends SampleProvider {
  final saves = <String>[];
  @override
  Future<Artwork?> fetchArtworkIfNeeded(String artworkId) async =>
      getArtworkById(artworkId);
  @override
  Future<bool> setArtworkSavedState(String artworkId, bool saved) async {
    saves.add('$artworkId:$saved');
    return true;
  }
}

/// A made-up server. [login] holds the sign-in answer until the test lets it go.
class _Server {
  final login = Completer<void>();
  int logins = 0;
  int profileReads = 0;

  /// Set to hold the profile read, which the coordinator waits on.
  Completer<void>? profile;

  /// The profile read fails.
  bool profileFails = false;

  Future<http.Response> answer(http.Request request) async {
    Object body = {'success': true, 'data': <Object>[]};
    if (request.url.path.endsWith('/api/auth/login/email')) {
      logins += 1;
      await login.future;
      body = {
        'success': true,
        'data': {
          'token': AccountSessionFixture.jwt(
              accountId: 'acc-1', email: 'test@example.invalid'),
          'user': {'id': 'acc-1', 'email': 'test@example.invalid'},
        },
      };
    } else if (request.url.path.endsWith('/api/profiles/me')) {
      profileReads += 1;
      await profile?.future;
      if (profileFails) return http.Response('{"success":false}', 500);
      body = {
        'success': true,
        'data': {
          'id': 'acc-1',
          'userId': 'acc-1',
          'username': 'tester',
          'displayName': 'Test Person',
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
        },
      };
    }
    return http.Response(jsonEncode(body), 200,
        headers: {'content-type': 'application/json'});
  }
}

class _HeldAuthCredentialStore extends AuthCredentialStore {
  _HeldAuthCredentialStore() : super(web: true);

  final sessionWriteStarted = Completer<void>();
  final releaseSessionWrite = Completer<void>();
  int sessionWrites = 0;

  @override
  Future<bool> saveSession(String access, String? refresh) async {
    sessionWrites += 1;
    if (!sessionWriteStarted.isCompleted) sessionWriteStarted.complete();
    await releaseSessionWrite.future;
    return true;
  }
}

final _navigator = GlobalKey<NavigatorState>();

/// Another account signs in the way the app does it: the session first, then,
/// once the providers have dropped the old account, its profile.
Future<void> _signInAs(
  WidgetTester tester,
  ProfileProvider profile,
  String accountId, {
  bool loaded = true,
}) async {
  AccountSessionFixture.start(accountId: accountId);
  await tester.pump();
  if (!loaded) return;
  profile.setCurrentUser(UserProfile(
    id: accountId,
    userId: accountId,
    walletAddress: '',
    username: accountId,
    displayName: accountId,
    bio: '',
    avatar: '',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  ));
  await tester.pump();
}

/// Counts the runs and never finishes one.
class _Counting extends PostAuthCoordinator {
  int runs = 0;

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool registrationOpenedFromSignIn = false,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) {
    runs += 1;
    return Completer<PostAuthResult>().future;
  }
}

SignInScreen _signIn(BuildContext context) {
  final args = ModalRoute.of(context)!.settings.arguments as Map?;
  return SignInScreen(
    redirectRoute: args?['redirectRoute']?.toString(),
    redirectArguments: args?['redirectArguments'],
  );
}

Future<List<String>> _pump(
  WidgetTester tester, {
  required _Server server,
  required Widget home,
  required double width,
  required ProfileProvider profile,
  List<SingleChildWidget> providers = const [],
}) async {
  installEmptySecureStorage();
  // The map's tour is not part of these journeys, and the map publishes its
  // state while it is being taken down (a map fault, outside this area).
  SharedPreferences.setMockInitialValues({
    PreferenceKeys.mapOnboardingMobileSeenV2: true,
    PreferenceKeys.mapOnboardingDesktopSeenV2: true,
  });
  BackendApiService().setHttpClient(MockClient(server.answer));
  // A store in memory: the secure one queues work across a test's clock.
  BackendApiService()
      .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
  AccountSessionFixture.end();
  addTearDown(AccountSessionFixture.end);
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: Size(width, 900),
    profileProvider: profile,
    navigatorKey: _navigator,
    // As in main.dart: a page learns here that it is uncovered again.
    navigatorObservers: [appRouteObserver],
    builder: (_, child) =>
        PendingActionContinuationHost(navigatorKey: _navigator, child: child!),
    extraProviders: [
      ChangeNotifierProvider(create: (_) => PresenceProvider()),
      ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
      ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
      ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
      ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
      // Bound to the profile, as main.dart binds it.
      ChangeNotifierProvider(
          create: (_) => PendingActionProvider()..bindIdentityOwner(profile)),
      ...providers,
    ],
    child: home,
    routes: {
      '/main': (_) => const MainApp(),
      '/sign-in': _signIn,
      _work: (context) => MediaQuery.sizeOf(context).width >= 1024
          ? const DesktopArtworkDetailScreen(artworkId: artworkKey)
          : const ArtDetailScreen(artworkId: artworkKey),
    },
  );
  FlutterError.onError = prior;
  return errors;
}

Future<void> _submitEmail(WidgetTester tester, AppLocalizations l) async {
  await tester.tap(find.text(l.activationGateHaveAccount));
  await shell.advance(tester);
  await tester.tap(find.text(l.authContinueWithEmail));
  await shell.advance(tester);
  await tester.enterText(find.byType(TextField).first, 'test@example.invalid');
  await tester.enterText(find.byType(TextField).last, 'made-up-password');
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump();
}

Future<void> _resize(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 900);
  await shell.advance(tester);
}

Future<void> _settle(WidgetTester tester) async {
  // Replacing a session waits up to four made-up seconds for its storage.
  for (var i = 0; i < 12; i++) {
    await shell.advance(tester);
  }
}

_Works _works() {
  final works = _Works()..viewer = ArtworkPageViewer(false);
  works.seedArtworksForTesting([
    Artwork(
      id: artworkKey,
      title: 'Vrt na zidu',
      artist: 'Made-up Painter',
      description: 'A made-up work.',
      position: const LatLng(46.051, 14.5088),
      rewards: 0,
      createdAt: DateTime(2026),
    )
  ]);
  return works;
}

List<SingleChildWidget> _artworkProviders(_Works works) => [
      ChangeNotifierProvider<ArtworkProvider>.value(value: works),
      ChangeNotifierProvider<AttendanceProvider>(
          create: (_) => AttendanceProvider()),
      ChangeNotifierProvider<MapDeepLinkProvider>(
          create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider<ArtworkArConfigProvider>(
          create: (_) => ArtworkArConfigProvider()),
    ];

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  for (final (from, to) in [(390.0, 1440.0), (1440.0, 390.0)]) {
    testWidgets('from an artwork, ${from.round()} to ${to.round()}',
        (tester) async {
      final server = _Server();
      final works = _works();
      final errors = await _pump(tester,
          server: server,
          width: from,
          profile: ProfileProvider(),
          home: const Scaffold(),
          providers: _artworkProviders(works));
      unawaited(_navigator.currentState!.pushNamed(_work));
      await _settle(tester);
      final l = AppLocalizations.of(_navigator.currentContext!)!;
      await tester.tap(find.byKey(const ValueKey('work-save')));
      await shell.advance(tester);
      await _submitEmail(tester, l);
      await _resize(tester, to);
      expect(server.logins, 1);
      server.login.complete();
      await _settle(tester);

      // Back on the work, with nothing of the account journey behind it.
      expect(find.byType(SignInScreen), findsNothing);
      expect(
          find.byType(
              to >= 1024 ? DesktopArtworkDetailScreen : ArtDetailScreen),
          findsOneWidget);
      expect(works.saves, ['$artworkKey:true'],
          reason: 'the pressed action is done as soon as the account may');
      expect(find.text(l.activationConfirmHeading), findsNothing);
      expect(_navigator.currentState!.canPop(), isFalse,
          reason: 'Back cannot return into the account journey');
      await shell.finish(tester, errors);
    });
  }

  for (final (from, to) in [(390.0, 1440.0), (1440.0, 390.0)]) {
    testWidgets('from Saved, ${from.round()} to ${to.round()}', (tester) async {
      final server = _Server();
      final phone = from == 390;
      final errors = await _pump(tester,
          server: server,
          width: from,
          profile: ProfileProvider(),
          home: phone
              ? const KubusPage(
                  title: 'Edit', place: KubusPlace.home, slivers: [])
              : const DesktopShell());
      final l = AppLocalizations.of(tester.element(shell.key('island_home')))!;
      tester
          .element(shell.key('island_home'))
          .read<MainTabProvider>()
          .setIndex(3);
      if (phone) {
        await tester.longPress(shell.key('island_home'));
        await shell.advance(tester);
      }
      await tester.tap(shell.key(phone ? 'island_open_saved' : 'island_saved'));
      await shell.advance(tester);
      await _submitEmail(tester, l);
      await _resize(tester, to);
      server.login.complete();
      await _settle(tester);
      expect(find.byType(SignInScreen), findsNothing);
      expect(find.byType(SavedItemsScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(SavedItemsScreen), findsNothing);
      expect(find.byType(SignInScreen), findsNothing);
      await shell.finish(tester, errors);
    });
  }

  for (final superseded in ['signed out', 'another account', 'left']) {
    testWidgets('a late answer changes nothing: $superseded', (tester) async {
      final server = _Server();
      final works = _works();
      final profile = ProfileProvider();
      final errors = await _pump(tester,
          server: server,
          width: 390,
          profile: profile,
          home: const Scaffold(),
          providers: _artworkProviders(works));
      unawaited(_navigator.currentState!.pushNamed(_work));
      await _settle(tester);
      final l = AppLocalizations.of(_navigator.currentContext!)!;
      await tester.tap(find.byKey(const ValueKey('work-save')));
      await shell.advance(tester);
      await _submitEmail(tester, l);
      final pending = _navigator.currentContext!.read<PendingActionProvider>();
      if (superseded == 'left') {
        _navigator.currentState!.pop();
      } else {
        // As a real sign-in or sign-out elsewhere does: the session moves on.
        BackendApiService().refreshAuthSessionForTesting(
            superseded == 'signed out'
                ? ''
                : AccountSessionFixture.jwt(accountId: 'acc-2'));
      }
      await shell.advance(tester);
      server.login.complete();
      await _settle(tester);

      expect(works.saves, isEmpty);
      expect(find.text(l.activationConfirmHeading), findsNothing);
      expect(pending.isAwaitingConfirmation, isFalse);
      if (superseded != 'left') {
        expect(BackendApiService().authAccountKey, isNot(contains('acc-1')));
      }
      await shell.finish(tester, errors);
    });
  }

  // Step 2, item 1: the run belongs to the account it was started for.
  for (final loaded in [true, false]) {
    testWidgets(
        'another account takes over while the work is being opened, '
        'profile ${loaded ? 'loaded' : 'not loaded yet'}', (tester) async {
      final server = _Server()..profile = Completer<void>();
      final works = _works();
      final profile = ProfileProvider();
      final errors = await _pump(tester,
          server: server,
          width: 390,
          profile: profile,
          home: const Scaffold(),
          providers: _artworkProviders(works));
      unawaited(_navigator.currentState!.pushNamed(_work));
      await _settle(tester);
      final l = AppLocalizations.of(_navigator.currentContext!)!;
      await tester.tap(find.byKey(const ValueKey('work-save')));
      await shell.advance(tester);
      await _submitEmail(tester, l);
      final pending = _navigator.currentContext!.read<PendingActionProvider>();
      server.login.complete();
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      await _signInAs(tester, profile, 'acc-2', loaded: loaded);
      server.profile!.complete();
      server.profile = null;
      await _settle(tester);

      // Nothing is offered to the second account, and nothing is lost.
      expect(works.saves, isEmpty);
      expect(find.text(l.activationConfirmHeading), findsNothing);
      expect(await pending.restore(), isNull);
      expect(await const PendingActionService().read(), isNotNull);

      // The first account comes back: offered once.
      await _signInAs(tester, profile, 'acc-1');
      expect(await pending.restore(), isNotNull);
      await _settle(tester);
      expect(find.text(l.activationConfirmHeading), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await _settle(tester);
      expect(works.saves, ['$artworkKey:true']);
      expect((await pending.restore())?.status, PendingActionStatus.done,
          reason: 'what stays is the receipt, for its own account');
      await shell.finish(tester, errors);
    });
  }

  // Design closing, item 8: with no profile nobody can be asked.
  testWidgets('a profile that will not load keeps the action and says nothing',
      (tester) async {
    final server = _Server()..profileFails = true;
    final works = _works();
    final errors = await _pump(tester,
        server: server,
        width: 390,
        profile: ProfileProvider(),
        home: const Scaffold(),
        providers: _artworkProviders(works));
    unawaited(_navigator.currentState!.pushNamed(_work));
    await _settle(tester);
    final l = AppLocalizations.of(_navigator.currentContext!)!;
    await tester.tap(find.byKey(const ValueKey('work-save')));
    await shell.advance(tester);
    await _submitEmail(tester, l);
    server.login.complete();
    await _settle(tester);

    expect(works.saves, isEmpty);
    expect(find.text(l.activationConfirmHeading), findsNothing);
    expect(await const PendingActionService().read(), isNotNull);
    await shell.finish(tester, errors);
  });

  // Second review, 4: the held action is this account's as soon as it has a
  // session, also when the run ends before it can be offered.
  testWidgets('an unclaimed action of a failed run is not offered to another',
      (tester) async {
    final server = _Server()..profileFails = true;
    final works = _works();
    final profile = ProfileProvider();
    final errors = await _pump(tester,
        server: server,
        width: 390,
        profile: profile,
        home: const Scaffold(),
        providers: _artworkProviders(works));
    unawaited(_navigator.currentState!.pushNamed(_work));
    await _settle(tester);
    final l = AppLocalizations.of(_navigator.currentContext!)!;
    await tester.tap(find.byKey(const ValueKey('work-save')));
    await shell.advance(tester);
    await _submitEmail(tester, l);
    final pending = _navigator.currentContext!.read<PendingActionProvider>();
    server.login.complete();
    await _settle(tester);

    await _signInAs(tester, profile, 'acc-2');
    expect(await pending.restore(), isNull);
    expect(
        (await const PendingActionService().read())?.capturedByUserId, 'acc-1');
    await shell.finish(tester, errors);
  });

  testWidgets(
      'chosen Save resumes once when Reset covers credential and profile writes',
      (tester) async {
    const email = 'chosen-save@example.invalid';
    final server = _Server()..profile = Completer<void>();
    final works = _works();
    final profile = ProfileProvider();
    final errors = await _pump(
      tester,
      server: server,
      width: 390,
      profile: profile,
      home: const Scaffold(),
      providers: _artworkProviders(works),
    );
    final credentialStore = _HeldAuthCredentialStore();
    BackendApiService().resetCredentialStoreForTesting(store: credentialStore);

    unawaited(_navigator.currentState!.pushNamed(_work));
    await _settle(tester);
    final l = AppLocalizations.of(_navigator.currentContext!)!;
    await tester.tap(find.byKey(const ValueKey('work-save')));
    await shell.advance(tester);
    await tester.tap(find.text(l.activationGateHaveAccount));
    await shell.advance(tester);

    unawaited(_navigator.currentState!.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => EmailVerificationSuccessScreen(
          email: email,
          otherAccount: true,
          verificationResponse: {
            'data': {
              // The answer names this account by id; its token has no email.
              'token': AccountSessionFixture.jwt(accountId: 'acc-1'),
              'user': {'userId': 'acc-1', 'email': email},
            },
          },
        ),
      ),
      (_) => false,
    ));
    await _settle(tester);
    await tester.tap(find.text(l.authVerifyEmailContinueAs(email)));
    for (var i = 0;
        i < 12 && !credentialStore.sessionWriteStarted.isCompleted;
        i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(credentialStore.sessionWriteStarted.isCompleted, isTrue);

    final credentialReset = _navigator.currentState!.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const ResetPasswordScreen(token: 'held-reset-token'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    credentialStore.releaseSessionWrite.complete();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    expect(server.profileReads, 0,
        reason: 'profile work waits until the accepted page is uncovered');

    _navigator.currentState!.pop();
    await credentialReset;
    for (var i = 0; i < 12 && server.profileReads == 0; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(server.profileReads, 1);
    // The page that was left finishes its way out before the next one opens.
    await tester.pump(const Duration(milliseconds: 600));

    final profileReset = _navigator.currentState!.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const ResetPasswordScreen(token: 'held-reset-token'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    server.profile!.complete();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    expect(works.saves, isEmpty);

    _navigator.currentState!.pop();
    await profileReset;
    await _settle(tester);
    await _settle(tester);

    expect(credentialStore.sessionWrites, 1);
    expect(works.saves, ['$artworkKey:true']);
    expect(find.byType(ArtDetailScreen), findsOneWidget);
    await shell.finish(tester, errors);
  });

  // Second review, 2: the mail link settles its kept action before routing.
  for (final held in [
    'existing account',
    'existing account, chosen on the page',
    'new account',
    'none',
    'another account\'s',
  ]) {
    testWidgets('verifying by the mail link, held action $held',
        (tester) async {
      final server = _Server();
      final works = _works();
      final errors = await _pump(tester,
          server: server,
          width: 390,
          profile: ProfileProvider(),
          home: const Scaffold(),
          providers: _artworkProviders(works));
      unawaited(_navigator.currentState!.pushNamed(_work));
      await _settle(tester);
      final l = AppLocalizations.of(_navigator.currentContext!)!;
      if (held != 'none') {
        await tester.tap(find.byKey(const ValueKey('work-save')));
        await shell.advance(tester);
        // The visitor goes on to an account; closing the sheet would end
        // the attempt and drop the action.
        await tester.tap(find.text(l.activationGateHaveAccount));
        await shell.advance(tester);
      }
      if (held == 'another account\'s') {
        const service = PendingActionService();
        final intent = (await service.read())!;
        await service.save(intent.copyWith(capturedByUserId: 'acc-2'));
      }
      final firstTab = PendingActionProvider();
      addTearDown(firstTab.dispose);
      if (held == 'existing account' || held == 'new account') {
        expect(await firstTab.restore(), isNotNull);
      }
      final chosen = held == 'existing account, chosen on the page';
      if (!chosen) AccountSessionFixture.start(accountId: 'acc-1');
      firstTab.bindIdentityOwner(
        _navigator.currentContext!.read<ProfileProvider>(),
      );
      if (held == 'new account') {
        final prefs = await SharedPreferences.getInstance();
        await OnboardingStateService.markFullIntroductionPending(
          prefs: prefs,
          scopeKey: OnboardingStateService.buildAuthOnboardingScopeKey(
            userId: 'acc-1',
          ),
        );
      }
      unawaited(_navigator.currentState!.pushAndRemoveUntil(
          MaterialPageRoute<void>(
              builder: (_) => chosen
                  // The token of the answer names the account, not its address.
                  ? EmailVerificationSuccessScreen(
                      email: 'person@example.invalid',
                      otherAccount: true,
                      verificationResponse: {
                          'data': {
                            'token':
                                AccountSessionFixture.jwt(accountId: 'acc-1'),
                            'user': {
                              'userId': 'acc-1',
                              'email': 'person@example.invalid',
                            },
                          },
                        })
                  : const EmailVerificationSuccessScreen(
                      sessionEstablished: true)),
          (_) => false));
      await _settle(tester);
      if (chosen) {
        await tester.pump(const Duration(seconds: 6));
        expect(works.saves, isEmpty);
      }
      await tester.tap(find.text(chosen
          ? l.authVerifyEmailContinueAs('person@example.invalid')
          : l.authVerifyEmailContinue));
      await _settle(tester);
      await _settle(tester);

      expect(find.byType(EmailVerificationSuccessScreen), findsNothing);
      if (held == 'existing account' || chosen) {
        expect(works.saves, ['$artworkKey:true']);
        expect(find.byType(ArtDetailScreen), findsOneWidget);
        expect(find.text(l.activationConfirmHeading), findsNothing);
        expect(find.byType(OnboardingFlowScreen), findsNothing);
      } else if (held == 'new account') {
        expect(works.saves, ['$artworkKey:true']);
        expect(find.byType(OnboardingFlowScreen), findsOneWidget);
        expect(
          find.text(l.introHelloActionSaved('Vrt na zidu')),
          findsOneWidget,
        );
        await firstTab.resumeAfterAuthentication(
          emailConfirmed: true,
          artworkProvider: _navigator.currentContext!.read<ArtworkProvider>(),
          savedItemsProvider:
              _navigator.currentContext!.read<SavedItemsProvider>(),
        );
        expect(works.saves, ['$artworkKey:true']);
      } else {
        expect(works.saves, isEmpty);
        expect(find.byType(MainApp), findsOneWidget);
        expect(find.text(l.activationConfirmHeading), findsNothing);
      }
      await shell.finish(tester, errors);
    });
  }

  // Step 2, item 1: a window that changes size does not start the work again.
  for (final (from, to) in [(390.0, 900.0), (900.0, 390.0), (1440.0, 390.0)]) {
    testWidgets(
        'resizing from ${from.round()} to ${to.round()} keeps one post-auth run',
        (tester) async {
      final server = _Server()..login.complete();
      final coordinator = _Counting();
      final errors = await _pump(tester,
          server: server,
          width: from,
          profile: ProfileProvider(),
          // The harness fixes the home's MediaQuery; this one follows the
          // window, as the app's does.
          home: Builder(
              builder: (context) => MediaQuery.fromView(
                  view: View.of(context),
                  child: SignInScreen(postAuthCoordinator: coordinator))));
      final l = AppLocalizations.of(_navigator.currentContext!)!;
      await tester.tap(find.text(l.authContinueWithEmail));
      await shell.advance(tester);
      await tester.enterText(
          find.byType(TextField).first, 'test@example.invalid');
      await tester.enterText(find.byType(TextField).last, 'made-up-password');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _settle(tester);
      expect(coordinator.runs, 1);
      await _resize(tester, to);
      await _resize(tester, from);
      expect(coordinator.runs, 1);
      await shell.finish(tester, errors);
    });
  }
}
