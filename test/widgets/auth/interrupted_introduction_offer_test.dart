import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/onboarding_completion_navigation.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/core/dialog_cover_observer.dart';
import 'package:art_kubus/widgets/auth/interrupted_introduction_offer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late int answered;
  late String? openedStep;
  late DeferredOnboardingProvider provider;
  late GlobalKey<NavigatorState> navigator;
  late DialogCoverObserver routeObserver;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    answered = 0;
    openedStep = null;
    navigator = GlobalKey<NavigatorState>();
    routeObserver = DialogCoverObserver();
    AccountIdentity.resetForTesting();
    provider = DeferredOnboardingProvider(
      onboardingBuilder: ({
        required bool forceDesktop,
        required String initialStepId,
        required String completionRoute,
        required Object? completionArguments,
        required ProtectedActionRequirements requirements,
        required bool requiresWalletSetup,
        required OnboardingCompletionNavigation completionNavigation,
        required bool isNewAccountJourney,
        required bool hasKeptAction,
      }) {
        openedStep = initialStepId;
        return const Scaffold(body: Text('introduction'));
      },
    );
  });

  void offer() => provider.offerInterruptedIntroduction(
        initialStepId: 'profile',
        completionRoute: '/main',
        requirements: ProtectedActionRequirements.accountOnly,
        hasKeptAction: false,
        onAnswered: () async => answered++,
      );

  Widget home() => Scaffold(
        body: Column(
          children: [
            const Text('home'),
            TextButton(
              key: const Key('open-sheet'),
              onPressed: () => showModalBottomSheet<void>(
                context: navigator.currentContext!,
                builder: (context) => TextButton(
                  key: const Key('close-sheet'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('sheet'),
                ),
              ),
              child: const Text('Open sheet'),
            ),
            TextButton(
              key: const Key('open-introduction'),
              onPressed: () => navigator.currentState!.push<void>(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/onboarding'),
                  builder: (_) => const Scaffold(
                    body: Text('introduction in wait'),
                  ),
                ),
              ),
              child: const Text('Open introduction'),
            ),
          ],
        ),
      );

  Future<void> mount(WidgetTester tester, {String locale = 'en'}) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<DeferredOnboardingProvider>.value(
            value: provider),
        ChangeNotifierProvider(create: (_) => PendingActionProvider()),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [routeObserver],
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => InterruptedIntroductionHost(
          navigatorKey: navigator,
          routeObserver: routeObserver,
          child: child!,
        ),
        home: home(),
      ),
    ));
  }

  Future<void> start(WidgetTester tester, {String locale = 'en'}) async {
    await mount(tester, locale: locale);
    await tester.pump(InterruptedIntroductionHost.settleDelay);
    await tester.pumpAndSettle();
  }

  testWidgets('nothing left half way asks nothing', (tester) async {
    await start(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Finish your profile?'), findsNothing);
  });

  testWidgets('Continue opens the introduction where it stopped',
      (tester) async {
    offer();
    await start(tester);
    expect(find.text('Finish your profile?'), findsOneWidget);
    expect(answered, 0, reason: 'seen is not answered');

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('introduction'), findsOneWidget);
    expect(openedStep, 'profile');
    expect(answered, 1);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(find.text('Finish your profile?'), findsNothing);
  });

  for (final way in ['Pozneje', 'Back']) {
    testWidgets('$way stays on the page and is not asked again',
        (tester) async {
      offer();
      await start(tester, locale: 'sl');
      expect(find.text('Dokončaš svoj profil?'), findsOneWidget);
      if (way == 'Back') {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.text(way));
      }
      await tester.pumpAndSettle();
      await tester.pump(InterruptedIntroductionHost.settleDelay * 2);
      expect(find.text('Dokončaš svoj profil?'), findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect(openedStep, isNull);
      expect(answered, 1);
      expect(provider.interruptedIntroductionOffer, isNull);
    });
  }

  testWidgets('a page that replaces the question brings it back, unanswered',
      (tester) async {
    offer();
    await start(tester);
    expect(find.text('Finish your profile?'), findsOneWidget);
    navigator.currentState!.pushAndRemoveUntil(
      MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('shell'))),
      (_) => false,
    );
    await tester.pumpAndSettle();
    expect(answered, 0);
    await tester.pump(InterruptedIntroductionHost.settleDelay);
    await tester.pumpAndSettle();
    expect(find.text('shell'), findsOneWidget);
    expect(find.text('Finish your profile?'), findsOneWidget);
  });

  testWidgets('a sheet opened during the wait is not covered', (tester) async {
    offer();
    await mount(tester);
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsOneWidget);

    await tester.pump(InterruptedIntroductionHost.settleDelay);
    await tester.pumpAndSettle();
    expect(find.text('Finish your profile?'), findsNothing);
    expect(find.text('sheet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('close-sheet')));
    await tester.pumpAndSettle();
    expect(find.text('Finish your profile?'), findsOneWidget);
  });

  testWidgets('an introduction opened during the wait is not covered',
      (tester) async {
    offer();
    await mount(tester);
    await tester.tap(find.byKey(const Key('open-introduction')));
    await tester.pumpAndSettle();
    expect(find.text('introduction in wait'), findsOneWidget);

    await tester.pump(InterruptedIntroductionHost.settleDelay);
    await tester.pumpAndSettle();
    expect(find.text('Finish your profile?'), findsNothing);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Finish your profile?'), findsOneWidget);
  });

  testWidgets('account change closes the question and keeps it from others',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    offer();
    await start(tester);
    expect(find.text('Finish your profile?'), findsOneWidget);

    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();
    await tester.pump(InterruptedIntroductionHost.settleDelay * 2);

    expect(find.text('Finish your profile?'), findsNothing);
    expect(openedStep, isNull);
  });
}
