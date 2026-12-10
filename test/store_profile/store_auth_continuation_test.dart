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
import 'package:art_kubus/services/auth_onboarding_service.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_profile_test_helpers.dart';

Future<void> _openSignIn(
  WidgetTester tester, {
  required String target,
  required ProtectedActionRequirements requirements,
}) async {
  SharedPreferences.setMockInitialValues({});
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => WalletProvider(deferInit: true)),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
        ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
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
        await _openSignIn(tester, target: route, requirements: requirements);
        final signIn = tester.widget<SignInScreen>(find.byType(SignInScreen));
        expect(signIn.requirements, requirements);
        expect(signIn.redirectRoute, route);
        final dynamic state = tester.state(find.byType(SignInScreen));
        await state.debugTriggerAuthSuccess({
          'user': {'id': 'synthetic-account'},
        });
        await tester.pump();

        final handoff = tester.widget<PostAuthLoadingScreen>(
          find.byType(PostAuthLoadingScreen),
        );
        expect(handoff.requirements, requirements);
        expect(handoff.redirectArguments, {'return': 'synthetic'});
        expect(handoff.requiresWalletSetup, isFalse);
        final result =
            await AuthOnboardingService.resolveStructuredOnboardingResume(
          prefs: await SharedPreferences.getInstance(),
          hasPendingAuthOnboarding: false,
          hasAuthenticatedSession: true,
          hasHydratedProfile: true,
          hasUsableProfile: false,
          requiresWalletBackup: false,
          heuristicNextStepId: null,
          persona: null,
          requirements: handoff.requirements,
        );
        expect(result.nextStepId, nextStep);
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
