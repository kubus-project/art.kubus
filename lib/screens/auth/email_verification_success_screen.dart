import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/services/auth_gating_service.dart';
import 'package:art_kubus/services/auth_onboarding_service.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EmailVerificationSuccessScreen extends StatefulWidget {
  const EmailVerificationSuccessScreen({
    super.key,
    this.email,
    this.autoContinue = false,
    this.sessionEstablished = false,
    this.otherAccount = false,
    this.signInUnfinished = false,
    this.autoContinueDelay = const Duration(seconds: 5),
  });

  final String? email;

  /// When true, the screen automatically continues into the logged-in app
  /// after [autoContinueDelay] (with a manual "Continue now" button as a skip).
  final bool autoContinue;

  /// True when a backend session token was already persisted from the
  /// verification response, so continuation must never fall back to /sign-in.
  final bool sessionEstablished;

  /// The confirmed address belongs to another account than the signed-in
  /// one: the page only offers to sign in as it.
  final bool otherAccount;

  /// The address is confirmed, but the link signed nobody in (the second step
  /// was left): whoever else is signed in here has confirmed nothing.
  final bool signInUnfinished;

  final Duration autoContinueDelay;

  @override
  State<EmailVerificationSuccessScreen> createState() =>
      _EmailVerificationSuccessScreenState();
}

class _EmailVerificationSuccessScreenState
    extends State<EmailVerificationSuccessScreen> {
  bool _continuing = false;
  String? _error;
  Timer? _autoContinueTimer;
  Timer? _endedSessionTimer;
  late PostAuthSessionIdentity _sessionIdentity;

  /// The page only offers to sign in; it carries nothing on.
  bool get _signInOnly => widget.otherAccount || widget.signInUnfinished;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context
        .read<DeferredOnboardingProvider?>()
        ?.trackAccountStep(ModalRoute.of(context));
  }

  @override
  void initState() {
    super.initState();
    _sessionIdentity = PostAuthSessionIdentity.capture(BackendApiService());
    if (widget.autoContinue && !_signInOnly) {
      _autoContinueTimer = Timer(widget.autoContinueDelay, () {
        if (!mounted) return;
        unawaited(_continue());
      });
    }
  }

  @override
  void dispose() {
    _autoContinueTimer?.cancel();
    _endedSessionTimer?.cancel();
    super.dispose();
  }

  Future<bool> _hasValidSession(
    SharedPreferences prefs, {
    required bool Function() isSessionCurrent,
  }) async {
    await BackendApiService().loadAuthToken();
    if (!isSessionCurrent()) return false;
    final inMemoryToken = BackendApiService().getAuthToken();
    if (inMemoryToken != null &&
        inMemoryToken.trim().isNotEmpty &&
        AuthGatingService.isAccessTokenValid(inMemoryToken)) {
      return true;
    }
    final status = AuthGatingService.evaluateStoredSession(prefs: prefs);
    if (status == StoredSessionStatus.valid) return true;
    if (status == StoredSessionStatus.refreshRequired) {
      try {
        final restored = await BackendApiService().restoreExistingSession(
          allowRefresh: false,
        );
        if (!isSessionCurrent()) return false;
        return restored;
      } catch (_) {
        if (!isSessionCurrent()) return false;
        return false;
      }
    }
    return false;
  }

  Future<void> _continue() async {
    if (_continuing) return;
    bool isSessionCurrent() => _sessionIdentity.isCurrent();
    _autoContinueTimer?.cancel();
    setState(() {
      _continuing = true;
      _error = null;
    });

    try {
      final navigator = Navigator.of(context);
      final isDesktop = DesktopBreakpoints.isDesktop(context);
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || !isSessionCurrent()) return;
      // Opened from a link, the page stood before the stored session was read:
      // the account that read brings is the one it goes on with.
      final beforeStoredSession = _sessionIdentity.isEmpty;
      // When the verification response already persisted a backend session,
      // continuation is authenticated and must never fall back to /sign-in.
      final hasSession = widget.sessionEstablished ||
          await _hasValidSession(prefs,
              isSessionCurrent:
                  beforeStoredSession ? () => true : isSessionCurrent);
      if (!mounted) return;
      if (beforeStoredSession) {
        if (ModalRoute.of(context)?.isCurrent != true) return;
        _sessionIdentity = PostAuthSessionIdentity.capture(BackendApiService());
      }
      if (!isSessionCurrent()) return;
      final googleRegistrationGuardActive =
          OnboardingStateService.hasActiveGoogleOnboardingRegistrationGuardSync(
        prefs,
      );
      final accountLinkGuardActive =
          OnboardingStateService.hasActiveAccountLinkGuardSync(prefs);
      final guardActive =
          googleRegistrationGuardActive || accountLinkGuardActive;

      if (!hasSession && !guardActive) {
        if (!isSessionCurrent()) return;
        _openSignIn();
        return;
      }

      final profileProvider = context.read<ProfileProvider>();
      final walletProvider = context.read<WalletProvider>();
      if (hasSession) {
        try {
          await profileProvider
              .loadAuthenticatedProfile()
              .timeout(const Duration(seconds: 6));
        } catch (error) {
          AppConfig.debugPrint(
            'EmailVerificationSuccessScreen: profile refresh failed: ${error.runtimeType}',
          );
        }
        if (!mounted || !isSessionCurrent()) return;
      }

      // A held action is offered by the one run every sign-in makes, which
      // also carries its owner back to where it was asked for.
      // A held action runs only for the account this address was confirmed
      // for, never for whoever else happens to be signed in.
      final address = (widget.email ?? '').trim().toLowerCase();
      final confirmedHere = widget.sessionEstablished ||
          (address.isNotEmpty &&
              BackendApiService().getCurrentAuthEmail() == address);
      if (hasSession && confirmedHere && !guardActive && mounted) {
        final accountId = profileProvider.heldProfile?.accountId ??
            BackendApiService().authAccountKey;
        final pendingActions = context.read<PendingActionProvider?>();
        PendingActionIntent? held;
        if (pendingActions != null) {
          try {
            held = await pendingActions.resumeAfterAuthentication(
              emailConfirmed: true,
              artworkProvider: context.read<ArtworkProvider>(),
              savedItemsProvider: context.read<SavedItemsProvider>(),
            );
          } catch (error) {
            AppConfig.debugPrint(
              'EmailVerificationSuccessScreen: kept action resume skipped: '
              '${error.runtimeType}',
            );
            held = pendingActions.pending ?? await pendingActions.restore();
          }
        }
        if (!mounted || !isSessionCurrent()) return;
        if (held != null &&
            accountId.isNotEmpty &&
            held.isClaimableBy(accountId)) {
          final scope = ProtectedActionRequirements.fromStorage(
                OnboardingStateService.capabilityScopeSync(prefs),
              ) ??
              ProtectedActionRequirements.accountOnly;
          final wallet =
              (profileProvider.heldProfile?.walletAddress ?? '').trim();
          unawaited(navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(
              builder: (_) => PostAuthLoadingScreen(
                origin: AuthOrigin.emailPassword,
                userId: accountId,
                requirements: scope,
                payload: <String, dynamic>{
                  'data': <String, dynamic>{
                    'user': <String, dynamic>{
                      'userId': accountId,
                      'emailVerified': true,
                      if (wallet.isNotEmpty) 'walletAddress': wallet,
                    },
                  },
                },
              ),
              settings: const RouteSettings(name: '/verify-email/continue'),
            ),
            (_) => false,
          ));
          return;
        }
      }

      final walletAddress = (profileProvider.heldProfile?.walletAddress ??
              walletProvider.currentWalletAddress ??
              '')
          .trim();
      // Onboarding-record scope key (the stored id is its fallback), not an
      // identity source.
      final userIdentity = (profileProvider.heldProfile?.accountId ??
              prefs.getString('user_id') ??
              widget.email ??
              '')
          .trim();
      final userId = userIdentity.contains('@')
          ? userIdentity.toLowerCase()
          : userIdentity;
      final scopeKey = OnboardingStateService.buildAuthOnboardingScopeKey(
        walletAddress: walletAddress.isEmpty ? null : walletAddress,
        userId: userId.isEmpty ? null : userId,
      );
      final hasPendingAuthOnboarding =
          OnboardingStateService.hasPendingAuthOnboardingSync(
        prefs,
        scopeKey: scopeKey,
      );

      if (guardActive || hasPendingAuthOnboarding) {
        // The journey resumes inside the scope it was started for; with none
        // recorded it is an account-only one, so verifying an email never
        // walks the visitor on into role, profile or wallet setup.
        final scope = accountLinkGuardActive && hasSession
            ? ProtectedActionRequirements.wallet
            : (ProtectedActionRequirements.fromStorage(
                  OnboardingStateService.capabilityScopeSync(prefs),
                ) ??
                ProtectedActionRequirements.accountOnly);
        String initialStepId = 'account';
        var isNewAccountJourney = false;
        if (hasSession) {
          if (accountLinkGuardActive && walletAddress.isEmpty) {
            initialStepId = 'walletConnect';
          } else {
            final requiresWalletBackup =
                AppConfig.isFeatureEnabled('walletBackupOnboarding')
                    ? await walletProvider.isMnemonicBackupRequired(
                        walletAddress: walletAddress,
                      )
                    : false;
            if (!mounted || !isSessionCurrent()) return;
            final resumeFullIntroduction =
                OnboardingStateService.isFullIntroductionPendingSync(
              prefs,
              scopeKey: scopeKey,
            );
            final resume =
                await AuthOnboardingService.resolveStructuredOnboardingResume(
              prefs: prefs,
              hasPendingAuthOnboarding: true,
              hasAuthenticatedSession: true,
              hasHydratedProfile: profileProvider.hasHydratedProfile,
              hasUsableProfile: profileProvider.hasUsablePublicProfile,
              requiresWalletBackup: requiresWalletBackup,
              heuristicNextStepId:
                  profileProvider.nextStructuredOnboardingStepId,
              persona: profileProvider.userPersona?.storageValue,
              flowScopeKey: scopeKey,
              requirements: scope,
              resumeFullIntroduction: resumeFullIntroduction,
            );
            if (!mounted || !isSessionCurrent()) return;
            if (!resume.requiresStructuredOnboarding) {
              // The account is verified and nothing else was asked for.
              if (!isSessionCurrent()) return;
              await OnboardingStateService.clearPendingAuthOnboarding(
                prefs: prefs,
                scopeKey: scopeKey,
              );
              if (!mounted || !isSessionCurrent()) return;
              await OnboardingStateService.clearCapabilityScope(prefs: prefs);
              if (!mounted || !isSessionCurrent()) return;
              navigator.pushNamedAndRemoveUntil(ShellRoutes.main, (_) => false);
              return;
            }
            initialStepId = resume.nextStepId ?? 'account';
            isNewAccountJourney = resume.isNewAccountJourney;
          }
        }
        if (!mounted || !isSessionCurrent()) return;
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => OnboardingFlowScreen(
              forceDesktop: isDesktop,
              initialStepId: initialStepId,
              requiresWalletSetup:
                  accountLinkGuardActive && walletAddress.isEmpty,
              requirements: scope,
              isNewAccountJourney: isNewAccountJourney,
            ),
            settings: const RouteSettings(name: '/onboarding'),
          ),
          (_) => false,
        );
        return;
      }

      if (!mounted || !isSessionCurrent()) return;
      navigator.pushNamedAndRemoveUntil(
        ShellRoutes.main,
        (_) => false,
      );
    } catch (error) {
      if (!mounted || !isSessionCurrent()) return;
      setState(() {
        _error = AppLocalizations.of(context)!.authVerifyEmailSessionFailed;
      });
    } finally {
      if (mounted) {
        setState(() {
          _continuing = false;
        });
        if (!isSessionCurrent()) _leaveEndedSession();
      } else {
        _continuing = false;
      }
    }
  }

  /// The session this page began with has ended. Nothing of it is carried on,
  /// but a page that nothing covers still leads somewhere.
  void _leaveEndedSession() {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final api = BackendApiService();
    if (api.hasPendingAccountSwitch) {
      // Another sign-in is being stored; where this leads depends on it.
      _endedSessionTimer?.cancel();
      _endedSessionTimer = Timer(const Duration(milliseconds: 200), () {
        if (mounted) _leaveEndedSession();
      });
      return;
    }
    if ((api.getAuthToken() ?? '').trim().isEmpty) {
      _openSignIn();
      return;
    }
    unawaited(Navigator.of(context)
        .pushNamedAndRemoveUntil(ShellRoutes.main, (_) => false));
  }

  void _signInAsConfirmed() => _openSignIn();

  void _leave() => unawaited(Navigator.of(context)
      .pushNamedAndRemoveUntil(ShellRoutes.main, (_) => false));

  /// The confirmed address travels along, never in a URL.
  void _openSignIn() {
    final email = (widget.email ?? '').trim();
    Navigator.of(context).pushNamedAndRemoveUntil(
      '/sign-in',
      (_) => false,
      arguments: email.isEmpty ? null : <String, Object?>{'email': email},
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final email = (widget.email ?? '').trim();

    // A session saved for this account: an older auth page below is no way
    // back, so both Backs carry on.
    final signedIn = widget.sessionEstablished && !_signInOnly;
    final shell = AuthEntryShell(
      title: l10n.authTitleDone,
      drawing: AuthDrawing.work2,
      lead: _signInOnly
          ? l10n.authVerifyEmailOtherAccountBody
          : widget.autoContinue
              ? (email.isEmpty
                  ? l10n.authVerifyEmailSuccessBodyAutoContinue
                  : l10n.authVerifyEmailSuccessBodyAutoContinueWithEmail(email))
              : (email.isEmpty
                  ? l10n.authVerifyEmailSuccessBodyManual
                  : l10n.authVerifyEmailSuccessBodyManualWithEmail(email)),
      // Opened from a link there is no page below; Back then carries on.
      onBack: signedIn
          ? () => unawaited(_continue())
          : () => AuthEntryShell.back(
              context, _signInOnly ? _leave : () => unawaited(_continue())),
      form: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.autoContinue) ...[
            InlineLoading(height: 4, borderRadius: BorderRadius.circular(2)),
            const SizedBox(height: KubusSpace.s21),
          ],
          if (_error != null) ...[
            KubusProblemLine(_error!),
            const SizedBox(height: KubusSpace.s13),
          ],
          KubusButton(
            form: true,
            onPressed: _continuing
                ? null
                : _signInOnly
                    ? _signInAsConfirmed
                    : () {
                        unawaited(_continue());
                      },
            isLoading: _continuing,
            label: _signInOnly
                ? l10n.commonSignIn
                : widget.autoContinue
                    ? l10n.authVerifyEmailContinueNow
                    : l10n.authVerifyEmailContinue,
            isFullWidth: true,
          ),
        ],
      ),
    );
    return PopScope(
      canPop: !signedIn,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_continue());
      },
      child: shell,
    );
  }
}
