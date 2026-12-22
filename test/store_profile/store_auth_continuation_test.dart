import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/forced_sign_out_fixture.dart';
import '../support/public_entity_outcome_fakes.dart';
import 'store_profile_test_helpers.dart';

const _accountId = 'synthetic-account';

class _ContinuationProfileApi extends WalletProfileApi {
  _ContinuationProfileApi()
      : super(<String, dynamic>{
          'id': _accountId,
          'userId': _accountId,
          'walletAddress': '',
          'displayName': '',
        });

  final hydration = Completer<void>();
  int requests = 0;

  @override
  Future<Map<String, dynamic>> getMyProfile() async {
    requests++;
    await hydration.future;
    return super.getMyProfile();
  }
}

Future<_ContinuationProfileApi> _openSignIn(
  WidgetTester tester, {
  required String target,
  required ProtectedActionRequirements requirements,
}) async {
  SharedPreferences.setMockInitialValues({});
  final profileApi = _ContinuationProfileApi();
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => WalletProvider(deferInit: true)),
        ChangeNotifierProvider(
          create: (_) => ProfileProvider(apiService: profileApi),
        ),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
        ChangeNotifierProvider(
          create: (_) =>
              SavedItemsProvider(repository: NoopSavedItemsRepository()),
        ),
        ChangeNotifierProvider(create: (_) => CacheProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(),
        onGenerateRoute: ArtKubus.buildRouteForTesting,
      ),
    ),
  );
  navigator.currentState!.pushNamed<void>('/sign-in', arguments: {
    'redirectRoute': target,
    'redirectArguments': const {'return': 'synthetic'},
    'requirements': requirements.storageValue,
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  return profileApi;
}

void main() {
  for (final (name, requirements, route, nextStep) in [
    (
      'group composer',
      ProtectedActionRequirements.participant,
      '/community',
      'profile'
    ),
    (
      'creator contribution',
      ProtectedActionRequirements.creator,
      '/community',
      'role'
    ),
  ]) {
    storeProfileWidgetTest(
      'named store sign-in preserves the $name scope through post-auth loading',
      (tester) async {
        final profileApi = await _openSignIn(tester,
            target: route, requirements: requirements);
        final signIn = tester.widget<SignInScreen>(find.byType(SignInScreen));
        expect(signIn.requirements, requirements);
        expect(signIn.redirectRoute, route);
        AccountSessionFixture.start(accountId: _accountId);
        addTearDown(AccountSessionFixture.end);
        final dynamic state = tester.state(find.byType(SignInScreen));
        await state.debugTriggerAuthSuccess({
          'user': {'id': _accountId},
        });
        await tester.pump();

        final handoff = tester.widget<PostAuthLoadingScreen>(
          find.byType(PostAuthLoadingScreen),
        );
        expect(handoff.requirements, requirements);
        expect(handoff.redirectArguments, {'return': 'synthetic'});
        expect(handoff.requiresWalletSetup, isFalse);

        await tester.pump();
        expect(profileApi.requests, 1);
        profileApi.hydration.complete();
        // The replacement is visible before Navigator disposes the outgoing
        // loading route. Let the real transition finish in the test clock.
        final loadingFinder = find.byType(PostAuthLoadingScreen);
        for (var frame = 0;
            frame < 40 && loadingFinder.evaluate().isNotEmpty;
            frame++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        final onboardingFinder = find.byType(OnboardingFlowScreen);
        final onboarding =
            tester.widget<OnboardingFlowScreen>(onboardingFinder);
        expect(onboarding.initialStepId, nextStep);
        expect(onboarding.requirements, requirements);
        expect(onboarding.completionRoute, route);
        expect(onboarding.completionArguments, {'return': 'synthetic'});
        expect(onboarding.requiresWalletSetup, isFalse);
        expect(loadingFinder, findsNothing);
        final profile =
            tester.element(onboardingFinder).read<ProfileProvider>();
        expect(profile.isSignedIn, isTrue);
        expect(profile.hasHydratedProfile, isTrue);
        expect(profile.hasUsablePublicProfile, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }

  storeProfileWidgetTest('wallet-scoped sign-in does not resume a mixed route',
      (tester) async {
    await _openSignIn(
      tester,
      target: '/community',
      requirements: ProtectedActionRequirements.merge(
        ProtectedActionRequirements.participant,
        ProtectedActionRequirements.wallet,
      ),
    );
    final signIn = tester.widget<SignInScreen>(find.byType(SignInScreen));
    expect(signIn.redirectRoute, isNull);
    expect(signIn.redirectArguments, isNull);
    expect(signIn.requirements, ProtectedActionRequirements.accountOnly);
  });
}
