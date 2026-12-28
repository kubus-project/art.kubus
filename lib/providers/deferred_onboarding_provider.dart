import 'dart:async';

import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:flutter/material.dart';

import '../models/onboarding_completion_navigation.dart';
import '../models/protected_action_requirements.dart';
import '../services/account_identity.dart';
import '../screens/onboarding/onboarding_flow_screen.dart';

/// Holds one specific, already-started account journey so it can be resumed
/// the next time an anonymous visitor attempts an identity-required action.
///
/// This is the only thing it does. Ordinary navigation never opens onboarding:
/// a visitor can browse, open public entities, switch tabs and come back to the
/// map without any account surface replacing the app. The structured journey
/// appears only when the visitor has genuinely begun one (for example an email
/// verification that was left pending) and then tries something that needs an
/// identity.
/// Builds the resumed journey. Injectable so tests can observe exactly what the
/// visitor is sent to without constructing the whole onboarding screen.
typedef ResumedOnboardingBuilder = Widget Function({
  required bool forceDesktop,
  required String initialStepId,
  required String completionRoute,
  required Object? completionArguments,
  required ProtectedActionRequirements requirements,
  required bool requiresWalletSetup,
  required OnboardingCompletionNavigation completionNavigation,
  required bool isNewAccountJourney,
  required bool hasKeptAction,
});

Widget _defaultResumedOnboarding({
  required bool forceDesktop,
  required String initialStepId,
  required String completionRoute,
  required Object? completionArguments,
  required ProtectedActionRequirements requirements,
  required bool requiresWalletSetup,
  required OnboardingCompletionNavigation completionNavigation,
  required bool isNewAccountJourney,
  required bool hasKeptAction,
}) =>
    OnboardingFlowScreen(
      forceDesktop: forceDesktop,
      initialStepId: initialStepId,
      completionRoute: completionRoute,
      completionArguments: completionArguments,
      requirements: requirements,
      requiresWalletSetup: requiresWalletSetup,
      completionNavigation: completionNavigation,
      isNewAccountJourney: isNewAccountJourney,
      hasKeptAction: hasKeptAction,
    );

@immutable
class InterruptedIntroductionOffer {
  const InterruptedIntroductionOffer({
    required this.initialStepId,
    required this.completionRoute,
    required this.completionArguments,
    required this.requirements,
    required this.hasKeptAction,
    required this.accountKey,
    this.onAnswered,
  });

  final String initialStepId;
  final String completionRoute;
  final Object? completionArguments;
  final ProtectedActionRequirements requirements;
  final bool hasKeptAction;
  final String accountKey;

  /// Records for good that the person has answered, so that it is not asked
  /// again. An offer nobody saw stays open for the next start.
  final Future<void> Function()? onAnswered;
}

class DeferredOnboardingProvider extends ChangeNotifier {
  DeferredOnboardingProvider({
    ResumedOnboardingBuilder onboardingBuilder = _defaultResumedOnboarding,
  }) : _onboardingBuilder = onboardingBuilder;

  final ResumedOnboardingBuilder _onboardingBuilder;
  bool _enabledForSession = false;
  bool _presentedThisSession = false;
  String? _initialStepId;
  String? _completionRoute;
  ProtectedActionRequirements _requirements =
      ProtectedActionRequirements.accountOnly;
  bool _isNewAccountJourney = false;
  bool _hasKeptAction = false;
  InterruptedIntroductionOffer? _interruptedIntroductionOffer;
  Future<void>? _resumedJourney;

  bool get enabledForSession => _enabledForSession;

  /// The onboarding journey [maybeShowOnboardingForProtectedAction] opened,
  /// completing when it closes; null when none is open. A caller that wants to
  /// continue after sign-in (a locked destination) awaits it, because the
  /// journey is pushed without blocking the auth gate.
  Future<void>? get resumedJourney => _resumedJourney;

  // Verification can replace sign-in, and verification success can open
  // onboarding or sign-in again. Follow the active step, not the old route.
  ModalRoute<dynamic>? _accountStep;

  void trackAccountStep(ModalRoute<dynamic>? route) {
    if (route == null || !route.isCurrent || identical(route, _accountStep)) {
      return;
    }
    _accountStep = route;
    route.popped.then<void>((_) {
      if (identical(_accountStep, route)) _accountStep = null;
    });
  }

  Future<void> waitForAccountJourney() async {
    await resumedJourney;
    // Navigator completes the old route before the replacement's first
    // build. Give that route a frame to identify itself as an account step.
    while (true) {
      await WidgetsBinding.instance.endOfFrame;
      final step = _accountStep;
      if (step == null) return;
      await step.popped;
    }
  }

  String? get initialStepId => _initialStepId;
  String? get completionRoute => _completionRoute;
  ProtectedActionRequirements get requirements => _requirements;
  bool get isNewAccountJourney => _isNewAccountJourney;
  bool get hasKeptAction => _hasKeptAction;
  InterruptedIntroductionOffer? get interruptedIntroductionOffer =>
      _interruptedIntroductionOffer;

  /// Arms the resume for [initialStepId]. Idempotent for the session.
  ///
  /// [requirements] is the scope the interrupted journey was started for; the
  /// resumed flow stays inside it (an account journey ends at the account).
  void enableForProtectedAction({
    String initialStepId = 'account',
    String completionRoute = '/map',
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    bool isNewAccountJourney = false,
    bool hasKeptAction = false,
  }) {
    final normalizedStep = initialStepId.trim();
    final normalizedRoute = completionRoute.trim();
    if (_enabledForSession) {
      var changed = false;
      if (_initialStepId == null && normalizedStep.isNotEmpty) {
        _initialStepId = normalizedStep;
        changed = true;
      }
      if (_completionRoute == null && normalizedRoute.isNotEmpty) {
        _completionRoute = normalizedRoute;
        changed = true;
      }
      if (isNewAccountJourney && !_isNewAccountJourney) {
        _isNewAccountJourney = true;
        changed = true;
      }
      if (hasKeptAction && !_hasKeptAction) {
        _hasKeptAction = true;
        changed = true;
      }
      if (changed) notifyListeners();
      return;
    }

    _enabledForSession = true;
    _presentedThisSession = false;
    _initialStepId = normalizedStep.isEmpty ? 'account' : normalizedStep;
    _completionRoute = normalizedRoute.isEmpty ? '/map' : normalizedRoute;
    _requirements = requirements;
    _isNewAccountJourney = isNewAccountJourney;
    _hasKeptAction = hasKeptAction;
    notifyListeners();
  }

  /// Publishes the one startup offer of an interrupted introduction. The host
  /// above the navigator asks; [onAnswered] is called once the person did.
  void offerInterruptedIntroduction({
    required String initialStepId,
    required String completionRoute,
    Object? completionArguments,
    required ProtectedActionRequirements requirements,
    required bool hasKeptAction,
    Future<void> Function()? onAnswered,
  }) {
    if (_interruptedIntroductionOffer != null) return;
    _interruptedIntroductionOffer = InterruptedIntroductionOffer(
      initialStepId: initialStepId.trim().isEmpty ? 'welcome' : initialStepId,
      completionRoute:
          completionRoute.trim().isEmpty ? '/map' : completionRoute.trim(),
      completionArguments: completionArguments,
      requirements: requirements,
      hasKeptAction: hasKeptAction,
      accountKey: AccountIdentity.accountKey,
      onAnswered: onAnswered,
    );
    notifyListeners();
  }

  /// Ends the offer for good: the same journey is not offered at another start.
  void dismissInterruptedIntroductionOffer() {
    if (_interruptedIntroductionOffer == null) return;
    _answerOffer();
    notifyListeners();
  }

  void _answerOffer() {
    final answered = _interruptedIntroductionOffer?.onAnswered;
    _interruptedIntroductionOffer = null;
    if (answered != null) unawaited(answered());
  }

  /// Starts the accepted startup offer above the current shell route.
  bool startInterruptedIntroductionOffer(BuildContext context) {
    final offer = _interruptedIntroductionOffer;
    if (offer == null) return false;
    _answerOffer();
    if (_enabledForSession) reset();
    notifyListeners();
    _pushIntroduction(
      context,
      forceDesktop: DesktopBreakpoints.isDesktop(context),
      initialStepId: offer.initialStepId,
      completionRoute: offer.completionRoute,
      completionArguments: offer.completionArguments,
      requirements: offer.requirements,
      isNewAccountJourney: true,
      hasKeptAction: offer.hasKeptAction,
      completionNavigation: OnboardingCompletionNavigation.returnToOrigin,
    );
    return true;
  }

  /// Resumes the armed journey exactly once, when an anonymous visitor first
  /// attempts an identity-required action.
  ///
  /// The caller has already captured the attempted action, so the journey is
  /// pushed *above* the screen the visitor is on and completes back to
  /// [returnRoute]/[returnArguments] (the exact origin), never to the shell
  /// route stored when it was armed and never by replacing the current route.
  /// The resumed scope is the wider of the interrupted journey's and the
  /// attempted action's [requirements], so neither is dropped.
  ///
  /// Returns true if onboarding navigation was triggered and the caller should
  /// stop (the action is resumed from inside the journey).
  bool maybeShowOnboardingForProtectedAction(
    BuildContext context, {
    required String returnRoute,
    Map<String, String> returnArguments = const <String, String>{},
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
  }) {
    if (!_enabledForSession ||
        _presentedThisSession ||
        _interruptedIntroductionOffer != null) {
      return false;
    }

    final isDesktop = DesktopBreakpoints.isDesktop(context);
    final initialStepId = _initialStepId ?? 'account';
    final isNewAccountJourney = _isNewAccountJourney;
    final scope =
        ProtectedActionRequirements.merge(_requirements, requirements);

    _presentedThisSession = true;
    reset(keepPresentedFlag: true);

    _pushIntroduction(
      context,
      forceDesktop: isDesktop,
      initialStepId: initialStepId,
      completionRoute: returnRoute,
      completionArguments: returnArguments.isEmpty ? null : returnArguments,
      requirements: scope,
      isNewAccountJourney: isNewAccountJourney,
      hasKeptAction: true,
      completionNavigation: OnboardingCompletionNavigation.returnToOrigin,
    );
    return true;
  }

  void _pushIntroduction(
    BuildContext context, {
    required bool forceDesktop,
    required String initialStepId,
    required String completionRoute,
    required Object? completionArguments,
    required ProtectedActionRequirements requirements,
    required bool isNewAccountJourney,
    required bool hasKeptAction,
    required OnboardingCompletionNavigation completionNavigation,
  }) {
    final navigator = Navigator.of(context);
    final journey = navigator.push(
      MaterialPageRoute(
        builder: (_) => _onboardingBuilder(
          forceDesktop: forceDesktop,
          initialStepId: initialStepId,
          completionRoute: completionRoute,
          completionArguments: completionArguments,
          requirements: requirements,
          requiresWalletSetup: requirements.requiresWallet,
          completionNavigation: completionNavigation,
          isNewAccountJourney: isNewAccountJourney,
          hasKeptAction: hasKeptAction,
        ),
        settings: const RouteSettings(name: '/onboarding'),
      ),
    );
    final closed = journey.then<void>((_) {}, onError: (_) {});
    _resumedJourney = closed;
    closed.whenComplete(() {
      if (identical(_resumedJourney, closed)) _resumedJourney = null;
    });
  }

  /// Clears the deferral state for the current session.
  void reset({bool keepPresentedFlag = false}) {
    if (!_enabledForSession) return;
    _enabledForSession = false;
    _initialStepId = null;
    _completionRoute = null;
    _requirements = ProtectedActionRequirements.accountOnly;
    _isNewAccountJourney = false;
    _hasKeptAction = false;
    if (!keepPresentedFlag) {
      _presentedThisSession = false;
    }
    notifyListeners();
  }
}
