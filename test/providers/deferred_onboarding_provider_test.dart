import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeferredOnboardingProvider (protected-action resume only)', () {
    test('is idle until a journey is explicitly armed', () {
      final provider = DeferredOnboardingProvider();

      expect(provider.enabledForSession, isFalse);
      expect(provider.initialStepId, isNull);
      expect(provider.completionRoute, isNull);
    });

    test('arming records the step, return route and account-only scope', () {
      final provider = DeferredOnboardingProvider();

      provider.enableForProtectedAction(
        initialStepId: 'account',
        completionRoute: '/map',
      );

      expect(provider.enabledForSession, isTrue);
      expect(provider.initialStepId, 'account');
      expect(provider.completionRoute, '/map');
      expect(provider.requirements, ProtectedActionRequirements.accountOnly);
    });

    test('keeps the capability scope the journey was started for', () {
      final provider = DeferredOnboardingProvider();

      provider.enableForProtectedAction(
        initialStepId: 'walletConnect',
        requirements: ProtectedActionRequirements.wallet,
      );

      expect(provider.initialStepId, 'walletConnect');
      expect(provider.requirements, ProtectedActionRequirements.wallet);
    });

    test('arming twice is idempotent and never widens the scope', () {
      final provider = DeferredOnboardingProvider();

      provider.enableForProtectedAction(initialStepId: 'verifyEmail');
      provider.enableForProtectedAction(
        initialStepId: 'account',
        requirements: ProtectedActionRequirements.wallet,
      );

      expect(provider.initialStepId, 'verifyEmail');
      expect(provider.requirements, ProtectedActionRequirements.accountOnly);
    });

    test('reset clears the armed journey', () {
      final provider = DeferredOnboardingProvider();

      provider.enableForProtectedAction();
      provider.reset();

      expect(provider.enabledForSession, isFalse);
      expect(provider.initialStepId, isNull);
      expect(provider.completionRoute, isNull);
      expect(provider.requirements, ProtectedActionRequirements.accountOnly);
    });

    testWidgets('accepting the startup offer starts the saved journey once',
        (tester) async {
      var capturedNewAccountJourney = false;
      var capturedKeptAction = false;
      final provider = DeferredOnboardingProvider(
        onboardingBuilder: ({
          required bool forceDesktop,
          required String initialStepId,
          required String completionRoute,
          required Object? completionArguments,
          required ProtectedActionRequirements requirements,
          required bool requiresWalletSetup,
          required completionNavigation,
          required bool isNewAccountJourney,
          required bool hasKeptAction,
        }) {
          expect(initialStepId, 'profile');
          expect(completionRoute, '/artwork/item-1');
          capturedNewAccountJourney = isNewAccountJourney;
          capturedKeptAction = hasKeptAction;
          return const Scaffold(body: Text('offered introduction'));
        },
      );
      provider.offerInterruptedIntroduction(
        initialStepId: 'profile',
        completionRoute: '/artwork/item-1',
        requirements: ProtectedActionRequirements.accountOnly,
        hasKeptAction: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    provider.startInterruptedIntroductionOffer(context),
                child: const Text('accept offer'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('accept offer'));
      await tester.pumpAndSettle();

      expect(find.text('offered introduction'), findsOneWidget);
      expect(provider.interruptedIntroductionOffer, isNull);
      expect(capturedNewAccountJourney, isTrue);
      expect(capturedKeptAction, isTrue);
    });

    test('dismissing the startup offer clears only the in-memory offer', () {
      final provider = DeferredOnboardingProvider()
        ..offerInterruptedIntroduction(
          initialStepId: 'role',
          completionRoute: '/map',
          requirements: ProtectedActionRequirements.accountOnly,
          hasKeptAction: false,
        );

      provider.dismissInterruptedIntroductionOffer();

      expect(provider.interruptedIntroductionOffer, isNull);
      expect(provider.enabledForSession, isFalse);
    });

    testWidgets(
        'a resumed journey exposes a future that completes when it closes, '
        'so a locked destination can continue after sign-in', (tester) async {
      final provider = DeferredOnboardingProvider(
        onboardingBuilder: ({
          required bool forceDesktop,
          required String initialStepId,
          required String completionRoute,
          required Object? completionArguments,
          required ProtectedActionRequirements requirements,
          required bool requiresWalletSetup,
          required completionNavigation,
          required bool isNewAccountJourney,
          required bool hasKeptAction,
        }) =>
            Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('finish onboarding'),
            ),
          ),
        ),
      )..enableForProtectedAction();
      expect(provider.resumedJourney, isNull);

      var shown = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  shown = provider.maybeShowOnboardingForProtectedAction(
                    context,
                    returnRoute: '/community',
                  );
                },
                child: const Text('locked destination'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('locked destination'));
      await tester.pumpAndSettle();

      expect(shown, isTrue);
      final journey = provider.resumedJourney;
      expect(journey, isNotNull);
      var closed = false;
      journey!.then((_) => closed = true);
      await tester.pump();
      expect(closed, isFalse, reason: 'the journey is still open');

      await tester.tap(find.text('finish onboarding'));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(provider.resumedJourney, isNull);
    });

    testWidgets('an idle provider never navigates on ordinary use',
        (tester) async {
      final provider = DeferredOnboardingProvider();
      var shown = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              shown = provider.maybeShowOnboardingForProtectedAction(
                context,
                returnRoute: '/map',
              );
              return const Scaffold(body: Text('public discovery'));
            },
          ),
        ),
      );

      expect(shown, isFalse);
      expect(find.text('public discovery'), findsOneWidget);
    });
  });
}
