import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/app_route_observer.dart';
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
import 'package:art_kubus/services/auth/auth_verification_response_reader.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/foundation.dart';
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
    this.verificationResponse,
    this.isWebForTesting,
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
  /// one: the page asks whether to continue as that account or sign in.
  final bool otherAccount;

  /// The address is confirmed, but the link signed nobody in (the second step
  /// was left): whoever else is signed in here has confirmed nothing.
  final bool signInUnfinished;

  /// The server answer is held in memory until the person chooses this account.
  final Map<String, dynamic>? verificationResponse;

  /// Overrides platform detection in route tests.
  final bool? isWebForTesting;

  final Duration autoContinueDelay;

  @override
  State<EmailVerificationSuccessScreen> createState() =>
      _EmailVerificationSuccessScreenState();
}

class _EmailVerificationSuccessScreenState
    extends State<EmailVerificationSuccessScreen> with RouteAware {
  bool _continuing = false;
  bool _verificationAcceptanceInProgress = false;
  bool _verificationResponseAccepted = false;
  bool _verificationStatusSynced = false;
  bool _registrationAddressForgotten = false;
  bool _profileRefreshed = false;
  bool _walletSettled = false;
  bool _pendingActionResolved = false;
  PendingActionIntent? _heldActionAfterAuthentication;
  String? _error;
  Timer? _autoContinueTimer;
  Timer? _endedSessionTimer;
  late PostAuthSessionIdentity _sessionIdentity;
  PageRoute<dynamic>? _subscribedRoute;

  /// A link without an accepted local session needs an explicit account choice.
  bool get _needsAccountChoice =>
      !_verificationResponseAccepted &&
      (widget.otherAccount || widget.signInUnfinished);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_subscribedRoute != route) {
      if (_subscribedRoute != null) appRouteObserver.unsubscribe(this);
      _subscribedRoute = route is PageRoute<dynamic> ? route : null;
      if (_subscribedRoute != null) {
        appRouteObserver.subscribe(this, _subscribedRoute!);
      }
    }
    context
        .read<DeferredOnboardingProvider?>()
        ?.trackAccountStep(ModalRoute.of(context));
  }

  @override
  void didPopNext() {
    if (!_verificationResponseAccepted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        unawaited(_continue());
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _sessionIdentity = PostAuthSessionIdentity.capture(BackendApiService());
    if (widget.autoContinue && !_needsAccountChoice) {
      _autoContinueTimer = Timer(widget.autoContinueDelay, () {
        // Never from under a page that was opened meanwhile; its button stays.
        if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
        unawaited(_continue());
      });
    }
  }

  @override
  void dispose() {
    if (_subscribedRoute != null) appRouteObserver.unsubscribe(this);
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

  Future<void> _continue({bool acceptVerificationResponse = false}) async {
    if (_continuing) return;
    bool isSessionCurrent() => _sessionIdentity.isCurrent();
    bool isOwnRouteCurrent() => ModalRoute.of(context)?.isCurrent == true;
    if (!isOwnRouteCurrent()) return;
    _autoContinueTimer?.cancel();
    setState(() {
      _continuing = true;
      _verificationAcceptanceInProgress = acceptVerificationResponse;
      _error = null;
    });

    try {
      final navigator = Navigator.of(context);
      final isDesktop = DesktopBreakpoints.isDesktop(context);
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) return;
      if (acceptVerificationResponse) {
        final response = widget.verificationResponse;
        if (response == null) {
          throw StateError('Verification answer is unavailable.');
        }
        final api = BackendApiService();
        final accountAtChoice = api.authAccountKey;
        final responseAccount =
            AuthVerificationResponseReader.accountKey(response);
        final sameAccount = accountAtChoice.isNotEmpty &&
            responseAccount.isNotEmpty &&
            accountAtChoice == responseAccount;
        final expectedEpoch = api.authSessionEpoch;
        if ((widget.isWebForTesting ?? kIsWeb) && !sameAccount) {
          final previousSessionEnded =
              await api.endBrowserSessionForLogout(requireConfirmation: true);
          if (!mounted ||
              api.authSessionEpoch != expectedEpoch ||
              !isOwnRouteCurrent()) {
            return;
          }
          if (!previousSessionEnded) {
            throw StateError('The previous browser session is still active.');
          }
        }
        final committed = await api.persistAuthTokensFromResponseCommitted(
          response,
          sessionEpoch: expectedEpoch,
        );
        if (!mounted || committed != api.authSessionEpoch) return;
        _sessionIdentity = PostAuthSessionIdentity.capture(api);
        _verificationResponseAccepted = true;
        if (!isOwnRouteCurrent()) return;
      }
      if (_verificationResponseAccepted) {
        final response = widget.verificationResponse;
        if (response == null) {
          throw StateError('Verification answer is unavailable.');
        }
        final api = BackendApiService();
        final acceptedEpoch = api.authSessionEpoch;
        if (!_verificationStatusSynced) {
          await api.syncSecureAccountStatusFromResponse(
            response,
            fetchIfMissing: false,
            sessionEpoch: acceptedEpoch,
          );
          _verificationStatusSynced = true;
          if (!mounted ||
              acceptedEpoch != api.authSessionEpoch ||
              !isOwnRouteCurrent()) {
            return;
          }
        }
        if (!_registrationAddressForgotten) {
          await OnboardingStateService.forgetRegistrationAddressBestEffort(
            widget.email,
          );
          _registrationAddressForgotten = true;
          if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) return;
        }
      }
      // Opened from a link, the page stood before the stored session was read:
      // the account that read brings is the one it goes on with.
      final beforeStoredSession = _sessionIdentity.isEmpty;
      // When the verification response already persisted a backend session,
      // continuation is authenticated and must never fall back to /sign-in.
      final hasSession = widget.sessionEstablished ||
          await _hasValidSession(prefs,
              isSessionCurrent:
                  beforeStoredSession ? () => true : isSessionCurrent);
      if (!mounted || !isOwnRouteCurrent()) return;
      if (beforeStoredSession) {
        _sessionIdentity = PostAuthSessionIdentity.capture(BackendApiService());
      }
      if (!isSessionCurrent()) return;
      final googleRegistrationGuardActive =
          OnboardingStateService.hasActiveGoogleOnboardingRegistrationGuardSync(
        prefs,
      );
      final accountLinkGuardRecorded =
          OnboardingStateService.hasActiveAccountLinkGuardSync(prefs);
      final accountLinkGuardOwner =
          OnboardingStateService.accountLinkGuardUserIdSync(prefs);
      final currentAccountKey = BackendApiService().authAccountKey.trim();
      final accountLinkGuardActive = accountLinkGuardRecorded &&
          (currentAccountKey.isEmpty ||
              accountLinkGuardOwner == currentAccountKey);
      final guardActive =
          googleRegistrationGuardActive || accountLinkGuardActive;

      if (!hasSession && !guardActive) {
        if (!isSessionCurrent() || !isOwnRouteCurrent()) return;
        _openSignIn();
        return;
      }

      final profileProvider = context.read<ProfileProvider>();
      final walletProvider = context.read<WalletProvider>();
      if (hasSession && !_profileRefreshed) {
        try {
          await profileProvider
              .loadAuthenticatedProfile()
              .timeout(const Duration(seconds: 6));
        } catch (error) {
          AppConfig.debugPrint(
            'EmailVerificationSuccessScreen: profile refresh failed: ${error.runtimeType}',
          );
        } finally {
          _profileRefreshed = true;
        }
        if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) return;
      }

      // A session that a mailed link made has no sign-in run behind it: the
      // wallet kept on this device is settled for its account here.
      if (hasSession &&
          !_walletSettled &&
          AppConfig.web3Enabled &&
          (widget.sessionEstablished || _verificationResponseAccepted)) {
        try {
          await walletProvider
              .initialize()
              .then((_) => walletProvider.restoreAccountShellFromBackend(
                    allowRefresh: false,
                    loadWalletData: false,
                  ))
              .timeout(const Duration(seconds: 8));
        } catch (error) {
          AppConfig.debugPrint(
            'EmailVerificationSuccessScreen: wallet not settled: ${error.runtimeType}',
          );
        } finally {
          _walletSettled = true;
        }
        if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) return;
      }

      // A held action is offered by the one run every sign-in makes, which
      // also carries its owner back to where it was asked for.
      // A held action runs only for the account this address was confirmed
      // for, never for whoever else happens to be signed in.
      final address = (widget.email ?? '').trim().toLowerCase();
      final confirmedHere = widget.sessionEstablished ||
          _verificationResponseAccepted ||
          acceptVerificationResponse ||
          (address.isNotEmpty &&
              BackendApiService().getCurrentAuthEmail() == address);
      if (hasSession && confirmedHere && !guardActive && mounted) {
        final accountId = profileProvider.heldProfile?.accountId ??
            BackendApiService().authAccountKey;
        final pendingActions = context.read<PendingActionProvider?>();
        PendingActionIntent? held = _heldActionAfterAuthentication;
        if (pendingActions != null && !_pendingActionResolved) {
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
          _heldActionAfterAuthentication = held;
          _pendingActionResolved = true;
        }
        if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) return;
        if (held != null &&
            accountId.isNotEmpty &&
            held.isClaimableBy(accountId)) {
          final scope = ProtectedActionRequirements.fromStorage(
                OnboardingStateService.capabilityScopeSync(prefs),
              ) ??
              ProtectedActionRequirements.accountOnly;
          final wallet =
              (profileProvider.heldProfile?.walletAddress ?? '').trim();
          if (!isOwnRouteCurrent()) return;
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
              BackendApiService().getCurrentAuthWalletAddress() ??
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
            if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) {
              return;
            }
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
              accountUnknown: profileProvider.isAccountUnknown,
              requiresWalletBackup: requiresWalletBackup,
              heuristicNextStepId:
                  profileProvider.nextStructuredOnboardingStepId,
              persona: profileProvider.userPersona?.storageValue,
              flowScopeKey: scopeKey,
              requirements: scope,
              resumeFullIntroduction: resumeFullIntroduction,
            );
            if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) {
              return;
            }
            if (!resume.requiresStructuredOnboarding) {
              // The account is verified and nothing else was asked for.
              await OnboardingStateService.clearPendingAuthOnboarding(
                prefs: prefs,
                scopeKey: scopeKey,
              );
              if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) {
                return;
              }
              await OnboardingStateService.clearCapabilityScope(prefs: prefs);
              if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) {
                return;
              }
              navigator.pushNamedAndRemoveUntil(ShellRoutes.main, (_) => false);
              return;
            }
            initialStepId = resume.nextStepId ?? 'account';
            isNewAccountJourney = resume.isNewAccountJourney;
          }
        }
        if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) return;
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

      if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) return;
      navigator.pushNamedAndRemoveUntil(
        ShellRoutes.main,
        (_) => false,
      );
    } on AuthSessionCommitFailure catch (failure) {
      if (!mounted ||
          failure.invalidatedEpoch != BackendApiService().authSessionEpoch) {
        return;
      }
      _sessionIdentity = PostAuthSessionIdentity.capture(BackendApiService());
      _showSignInUnfinished();
    } catch (error) {
      if (!mounted || !isSessionCurrent() || !isOwnRouteCurrent()) return;
      setState(() {
        _error = AppLocalizations.of(context)!.authVerifyEmailSessionFailed;
      });
    } finally {
      if (mounted) {
        setState(() {
          _continuing = false;
          _verificationAcceptanceInProgress = false;
        });
        if (!isSessionCurrent()) _leaveEndedSession();
      } else {
        _continuing = false;
        _verificationAcceptanceInProgress = false;
      }
    }
  }

  void _showSignInUnfinished() {
    _autoContinueTimer?.cancel();
    AuthEntryShell.replaceWith(
      context,
      EmailVerificationSuccessScreen(
        email: widget.email,
        signInUnfinished: true,
      ),
      settings: const RouteSettings(name: '/verify-email/success'),
    );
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

  /// The answer to the link can sign in here, once the person says so.
  bool get _canContinueAs {
    final response = widget.verificationResponse;
    if (response == null || (widget.email ?? '').trim().isEmpty) return false;
    return AuthVerificationResponseReader.token(response).isNotEmpty;
  }

  /// The confirmed address travels along, never in a URL.
  void _openSignIn() {
    final email = (widget.email ?? '').trim();
    AuthEntryShell.returnToSignIn(
      context,
      arguments: email.isEmpty ? null : <String, Object?>{'email': email},
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final email = (widget.email ?? '').trim();

    // A session saved for this account: an older auth page below is no way
    // back, so both Backs carry on.
    final signedIn = _verificationAcceptanceInProgress ||
        ((widget.sessionEstablished || _verificationResponseAccepted) &&
            !_needsAccountChoice);
    final shell = AuthEntryShell(
      title: l10n.authTitleDone,
      drawing: AuthDrawing.work2,
      lead: _needsAccountChoice
          ? (_canContinueAs
              ? l10n.authVerifyEmailChooseAccountBody
              : l10n.authVerifyEmailOtherAccountBody)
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
          : () => AuthEntryShell.back(context,
              _needsAccountChoice ? _leave : () => unawaited(_continue())),
      form: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.autoContinue) ...[
            InlineLoading(height: 4, borderRadius: BorderRadius.zero),
            const SizedBox(height: KubusSpace.s21),
          ],
          if (_error != null) ...[
            KubusProblemLine(_error!),
            const SizedBox(height: KubusSpace.s13),
          ],
          if (_needsAccountChoice && !_canContinueAs)
            KubusButton(
              form: true,
              onPressed: _signInAsConfirmed,
              label: l10n.commonSignIn,
              isFullWidth: true,
            )
          else if (_needsAccountChoice) ...[
            KubusButton(
              form: true,
              onPressed: _continuing
                  ? null
                  : () => unawaited(
                        _continue(acceptVerificationResponse: true),
                      ),
              isLoading: _continuing,
              label: l10n.authVerifyEmailContinueAs(email),
              isFullWidth: true,
            ),
            const SizedBox(height: KubusSpace.s8),
            KubusButton(
              variant: KubusButtonVariant.quiet,
              onPressed: _continuing ? null : _leave,
              label: l10n.authVerifyEmailNotMe,
              form: true,
              isFullWidth: true,
            ),
          ] else
            KubusButton(
              form: true,
              onPressed: _continuing
                  ? null
                  : () {
                      unawaited(_continue());
                    },
              isLoading: _continuing,
              label: widget.autoContinue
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
