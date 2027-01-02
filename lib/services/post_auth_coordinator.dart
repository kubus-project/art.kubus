import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';
import '../models/pending_action_intent.dart';
import '../models/protected_action_requirements.dart';
import '../providers/pending_action_provider.dart';
import '../providers/account_verification_provider.dart';
import '../providers/artwork_provider.dart';
import '../services/meta/meta_conversion_adapter.dart';
import '../models/user_persona.dart';
import '../providers/chat_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/saved_items_provider.dart';
import '../providers/security_gate_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/auth_onboarding_service.dart';
import '../services/account_identity.dart';
import '../services/auth_redirect_controller.dart';
import '../services/introduction_journey.dart';
import '../services/backend_api_service.dart';
import '../services/app_bootstrap_service.dart';
import '../services/onboarding_state_service.dart';
import '../services/security/post_auth_security_setup_service.dart';
import '../services/telemetry/telemetry_service.dart';
import '../services/wallet_session_sync_service.dart';
import '../services/wallet_session_sync_dependencies.dart';
import '../services/wallet_recovery_flow_service.dart';
import '../utils/wallet_utils.dart';

enum PostAuthStage {
  preparingSession,
  securingWallet,
  // Accounts without a wallet are secured as an account; wallet wording never appears for them.
  securingAccount,
  loadingProfile,
  syncingSavedItems,
  checkingOnboarding,
  openingWorkspace,
  failed,
}

const String _pendingTermsAcceptanceKey = 'terms_acceptance_pending_v1';

/// An unconfirmed acceptance is sent again at this many later starts.
const int _pendingTermsAttempts = 5;

Map<String, String>? _decodePendingTermsAcceptance(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final version = (decoded['version'] ?? '').toString().trim();
    final locale = (decoded['locale'] ?? '').toString().trim().toLowerCase();
    if (version.isEmpty || locale.isEmpty) return null;
    return <String, String>{
      'version': version,
      'locale': locale,
      'attempt': (decoded['attempt'] ?? '0').toString(),
    };
  } catch (_) {
    return null;
  }
}

/// Identifies the committed session a post-auth continuation belongs to.
///
/// Account sessions survive credential renewal; accountless sessions are
/// bound to their captured credential and epoch.
class PostAuthSessionIdentity {
  PostAuthSessionIdentity._({
    required BackendApiService backendApi,
    required this.accountKey,
    required String credential,
    required int sessionEpoch,
  })  : _backendApi = backendApi,
        _credential = credential,
        _sessionEpoch = sessionEpoch;

  factory PostAuthSessionIdentity.capture(BackendApiService backendApi) {
    return PostAuthSessionIdentity._(
      backendApi: backendApi,
      accountKey: backendApi.pendingAuthAccountKey,
      credential: (backendApi.getAuthToken() ?? '').trim(),
      sessionEpoch: backendApi.authSessionEpoch,
    );
  }

  final BackendApiService _backendApi;
  final String _credential;
  final int _sessionEpoch;
  final String accountKey;

  int get sessionEpoch => _sessionEpoch;

  /// Nobody was signed in, or the stored session was not read yet.
  bool get isEmpty => accountKey.isEmpty && _credential.isEmpty;

  bool isCurrent({Map<String, dynamic>? response}) {
    final matchesCapturedSession = accountKey.isNotEmpty
        ? _backendApi.isSessionOfAccount(accountKey)
        : _backendApi.authSessionEpoch == _sessionEpoch &&
            (_credential.isEmpty ||
                (_backendApi.getAuthToken() ?? '').trim() == _credential);
    return matchesCapturedSession &&
        (response == null ||
            !_backendApi.isResponseForAnotherAccount(response));
  }
}

class PostAuthResult {
  const PostAuthResult({
    required this.completed,
    this.accountKey,
    this.isSessionCurrent,
    this.routeName,
    this.arguments,
    this.replaceStack = true,
    this.error,
    this.onboardingStepId,
    this.isNewAccountJourney = false,
    this.hasKeptAction = false,
    this.requiresWalletSetup = false,
    this.completionRoute,
    this.requirements,
    this.superseded = false,
  });

  final bool completed;
  final String? accountKey;

  /// The coordinator's session decision, kept for the loading screen after
  /// the success callback yields.
  final bool Function()? isSessionCurrent;
  final String? routeName;
  final Object? arguments;
  final bool replaceStack;
  final Object? error;
  final String? onboardingStepId;
  final bool isNewAccountJourney;
  final bool hasKeptAction;
  final bool requiresWalletSetup;
  final String? completionRoute;
  final ProtectedActionRequirements? requirements;

  /// Another session took over during the run: nothing is offered, shown or
  /// done for the earlier session.
  final bool superseded;

  static const failed = PostAuthResult(completed: false);
  static const stoodAside = PostAuthResult(completed: false, superseded: true);
}

typedef PostAuthWalletProvisioner = Future<String?> Function({
  required BuildContext context,
  required SecurityGateProvider securityGateProvider,
  String? existingWallet,
  String? expectedAccountKey,
});

class PostAuthCoordinator {
  /// [redirectController] is injectable so tests can verify exactly what
  /// route/arguments this coordinator asks it to resolve, without needing a
  /// fully hydrated profile/wallet session.
  const PostAuthCoordinator({
    AuthRedirectController redirectController = const AuthRedirectController(),
    PostAuthWalletProvisioner? walletProvisioner,
    Future<void> Function(String?)? forgetRegistrationAddress,
  })  : _redirectController = redirectController,
        _walletProvisioner = walletProvisioner,
        _forgetRegistrationAddress = forgetRegistrationAddress;

  final AuthRedirectController _redirectController;
  final PostAuthWalletProvisioner? _walletProvisioner;
  final Future<void> Function(String?)? _forgetRegistrationAddress;

  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async {
    void setStage(PostAuthStage stage) {
      onStageChanged(stage);
    }

    try {
      final backendApi = BackendApiService();
      // Capture the account before any wallet/profile work can yield. This key
      // is stable across token renewal and changes as soon as another account
      // becomes the credential target. Opaque credentials have no account key,
      // so their captured credential and epoch identify the run. The epoch also
      // covers a run that started without a credential.
      final sessionIdentity = PostAuthSessionIdentity.capture(backendApi);
      final sessionAtStart = sessionIdentity.accountKey;
      final sessionEpochAtStart = sessionIdentity.sessionEpoch;
      final navigator = Navigator.of(context);
      final termsLocale =
          Localizations.maybeLocaleOf(context)?.languageCode ?? 'en';
      final walletProvider = context.read<WalletProvider>();
      final profileProvider = context.read<ProfileProvider>();
      ArtworkProvider? pendingActionArtworkProvider;
      try {
        pendingActionArtworkProvider = context.read<ArtworkProvider>();
      } catch (_) {
        // Some reauthentication surfaces do not provide artwork state.
      }
      AccountVerificationProvider? accountVerificationProvider;
      try {
        accountVerificationProvider =
            context.read<AccountVerificationProvider>();
      } catch (_) {
        // Minimal auth callers may not mount the verification provider.
      }
      final securityGateProvider = context.read<SecurityGateProvider>();
      final savedItemsProvider = context.read<SavedItemsProvider>();
      PendingActionProvider? pendingActionProvider;
      try {
        pendingActionProvider = context.read<PendingActionProvider>();
      } catch (_) {
        // Reauth modals and tests can run outside the full provider tree.
      }
      NotificationProvider? notificationProvider;
      try {
        notificationProvider = context.read<NotificationProvider>();
      } catch (_) {
        // Same as above: not every caller has the full provider tree.
      }
      final walletSessionProviders = WalletSessionSyncProvidersPayload(
        walletProvider: walletProvider,
        profileProvider: profileProvider,
        chatProvider: context.read<ChatProvider>(),
      );
      final data = _mapOrNull(payload['data']) ?? payload;
      final user = _mapOrNull(data['user']) ?? data;
      var normalizedWallet = _walletAddressForFlow(
        walletAddress: walletAddress,
        walletProvider: walletProvider,
        payload: payload,
      );
      // The account, in one place: a payload built from a profile read carries
      // the profile row in `id` and the account in `userId`, and callers hand
      // on `id`.
      final normalizedUserId =
          (user['userId'] ?? user['user_id'] ?? user['id'] ?? userId ?? '')
              .toString()
              .trim();
      var expectedWalletFromPayload = _expectedWalletFromPayload(data, user);
      final isGoogleAuth =
          origin == AuthOrigin.google || origin == AuthOrigin.googleOnboarding;
      final isAccountAuth = isGoogleAuth ||
          origin == AuthOrigin.emailPassword ||
          origin == AuthOrigin.passkey;
      final isGoogleOnboarding = origin == AuthOrigin.googleOnboarding;
      final payloadRequiresWalletSetup = _payloadRequiresWalletSetup(
        payload: payload,
        data: data,
      );
      var accountAuthWithoutWallet = isAccountAuth &&
          expectedWalletFromPayload.isEmpty &&
          (walletAddress ?? '').trim().isEmpty;
      final isNewAccount = AuthOnboardingService.payloadIndicatesNewAccount(
        payload,
      );
      bool sessionIsCurrent() => sessionIdentity.isCurrent(response: payload);
      bool? accountWalletKnown;

      Future<PostAuthResult> standAside() async {
        return PostAuthResult(
          completed: false,
          superseded: true,
          accountKey: sessionAtStart.isEmpty ? null : sessionAtStart,
          isSessionCurrent: sessionIsCurrent,
        );
      }

      if (!modalReauth && sessionIsCurrent()) {
        await securityGateProvider.completeSignInFromLock(
          byWallet: origin == AuthOrigin.wallet,
        );
        if (!sessionIsCurrent()) return standAside();
      }

      // A guest's held action becomes this account's now, before anything here
      // waits for the server: the run may end before it can be offered.
      if (!modalReauth) {
        if (!sessionIsCurrent()) return standAside();
        await pendingActionProvider?.reserveFor(normalizedUserId);
        if (!sessionIsCurrent()) return standAside();
      }

      if (accountAuthWithoutWallet && backendApi.hasAuthSession) {
        if (isNewAccount) {
          accountWalletKnown = true;
        } else {
          final accountWallet = await walletProvider.readAccountWallet();
          if (!sessionIsCurrent()) return standAside();
          accountWalletKnown = accountWallet != null;
          if (accountWallet != null) {
            expectedWalletFromPayload = accountWallet;
            accountAuthWithoutWallet = accountWallet.isEmpty;
            if (accountWallet.isNotEmpty) normalizedWallet = accountWallet;
          }
        }
      }

      final prefs = await SharedPreferences.getInstance();
      await OnboardingStateService.forgetRegistrationAddressBestEffort(
        backendApi.getCurrentAuthEmail(),
        forget: _forgetRegistrationAddress,
      );
      if (!sessionIsCurrent()) return standAside();

      final pendingTermsKey = AccountIdentity.scopedKey(
        _pendingTermsAcceptanceKey,
        accountKey: sessionAtStart,
      );
      var retriedPendingTerms = false;
      if (!modalReauth && pendingTermsKey != null) {
        final pendingRaw = prefs.getString(pendingTermsKey);
        if (pendingRaw != null) {
          final pendingTerms = _decodePendingTermsAcceptance(pendingRaw);
          if (pendingTerms == null) {
            await prefs.remove(pendingTermsKey);
          } else {
            retriedPendingTerms = true;
            final attempt =
                (int.tryParse(pendingTerms.remove('attempt') ?? '') ?? 0) + 1;
            var confirmed = false;
            try {
              confirmed = await backendApi.recordTermsAcceptance(
                termsAccepted: pendingTerms,
              );
            } catch (error) {
              AppConfig.debugPrint(
                'PostAuthCoordinator: pending terms receipt unavailable: ${error.runtimeType}',
              );
            }
            // Kept until the server confirms it, but never sent for ever.
            if (confirmed || attempt >= _pendingTermsAttempts) {
              await prefs.remove(pendingTermsKey);
            } else {
              await prefs.setString(
                pendingTermsKey,
                jsonEncode({...pendingTerms, 'attempt': '$attempt'}),
              );
            }
            if (!sessionIsCurrent()) return standAside();
          }
        }
      }

      setStage(PostAuthStage.preparingSession);
      if (normalizedUserId.isNotEmpty) {
        if (!sessionIsCurrent()) return standAside();
        await prefs.setString('user_id', normalizedUserId);
        if (!sessionIsCurrent()) return standAside();
        TelemetryService().setActorUserId(normalizedUserId);
      }

      if (!modalReauth &&
          !retriedPendingTerms &&
          isNewAccount &&
          (origin == AuthOrigin.google ||
              origin == AuthOrigin.googleOnboarding ||
              origin == AuthOrigin.passkey ||
              origin == AuthOrigin.wallet)) {
        final termsAccepted =
            AuthOnboardingService.termsAcceptedForLocale(termsLocale);
        var termsConfirmed = false;
        try {
          termsConfirmed = await backendApi.recordTermsAcceptance(
            termsAccepted: termsAccepted,
          );
        } catch (error) {
          AppConfig.debugPrint(
            'PostAuthCoordinator: terms receipt unavailable: ${error.runtimeType}',
          );
        }
        if (!termsConfirmed && pendingTermsKey != null) {
          try {
            await prefs.setString(
              pendingTermsKey,
              jsonEncode(termsAccepted),
            );
          } catch (error) {
            AppConfig.debugPrint(
              'PostAuthCoordinator: pending terms receipt could not be saved: ${error.runtimeType}',
            );
          }
        }
        if (!sessionIsCurrent()) return standAside();
      }

      // A usable authenticated session now exists. This — not the backend
      // accepting a registration form — is the point the funnel may call an
      // account "activated".
      if (!modalReauth) {
        if (!sessionIsCurrent()) return standAside();
        unawaited(
          TelemetryService().trackAccountSessionCreated(
            method: _authMethodName(origin),
            isNewAccount: isNewAccount,
          ),
        );
        if (isNewAccount) {
          if (!sessionIsCurrent()) return standAside();
          // Kept for continuity with existing dashboards, but now emitted from
          // exactly one place and only once a session exists — previously it
          // fired from four call sites, twice for wallet, and prematurely for
          // email.
          unawaited(
            TelemetryService().trackSignUpSuccess(
              method: _authMethodName(origin),
            ),
          );
        }
        if (isNewAccount) {
          if (!sessionIsCurrent()) return standAside();
          unawaited(
            MetaConversionAdapter.instance.trackCompleteRegistration(
              method: _authMethodName(origin),
              userId: normalizedUserId.isEmpty ? null : normalizedUserId,
            ),
          );
        }
      }

      if (!modalReauth && accountAuthWithoutWallet) {
        await walletProvider.applyAuthenticatedWalletResolution(
          walletKnown: accountWalletKnown ?? true,
          accountKey:
              sessionAtStart.isEmpty ? normalizedUserId : sessionAtStart,
          sessionStillValid: sessionIsCurrent,
        );
        if (!sessionIsCurrent()) return standAside();
      }

      setStage(accountAuthWithoutWallet
          ? PostAuthStage.securingAccount
          : PostAuthStage.securingWallet);
      if (!modalReauth && !isGoogleOnboarding) {
        if (!sessionIsCurrent()) return standAside();
        // Ensure wallet is provisioned from the auth payload before session sync
        String? provisionedWallet = normalizedWallet;
        final expectedWallet = expectedWalletFromPayload;
        if (accountAuthWithoutWallet) {
          normalizedWallet = '';
          provisionedWallet = null;
        }

        if (!context.mounted) {
          return const PostAuthResult(completed: false);
        }

        if (!accountAuthWithoutWallet) {
          try {
            final existingWallet =
                normalizedWallet.isEmpty ? expectedWallet : normalizedWallet;
            final provisioner = _walletProvisioner;
            provisionedWallet = await (provisioner == null
                ? _ensureWalletProvisioned(
                    context: context,
                    securityGateProvider: securityGateProvider,
                    existingWallet: existingWallet,
                    expectedAccountKey: sessionAtStart,
                    expectedAuthEpoch:
                        sessionAtStart.isEmpty ? sessionEpochAtStart : null,
                    isSessionCurrent: sessionIsCurrent,
                  )
                : provisioner(
                    context: context,
                    securityGateProvider: securityGateProvider,
                    existingWallet: existingWallet,
                    expectedAccountKey: sessionAtStart,
                  ));
            if (!sessionIsCurrent()) return standAside();
          } catch (e) {
            AppConfig.debugPrint(
              'PostAuthCoordinator: wallet provisioning failed: ${e.runtimeType}',
            );
          }
        }

        var resolvedWallet = (provisionedWallet ?? '').toString().trim();

        // If expected wallet exists but signer restoration/provisioning is not ready,
        // continue with a read-only identity instead of hard-failing auth.
        if (expectedWallet.isNotEmpty && resolvedWallet.isEmpty) {
          try {
            await walletProvider
                .setReadOnlyWalletIdentity(
                  expectedWallet,
                  expectedAuthEpoch:
                      sessionAtStart.isEmpty ? sessionEpochAtStart : null,
                  expectedAccountKey: sessionAtStart,
                )
                .timeout(const Duration(seconds: 6));
            if (!sessionIsCurrent()) return standAside();
            resolvedWallet = expectedWallet;
          } catch (e) {
            AppConfig.debugPrint(
              'PostAuthCoordinator: fallback read-only wallet identity failed: ${e.runtimeType}',
            );
          }
        }

        // Sync wallet session with backend
        if (resolvedWallet.isNotEmpty) {
          if (!context.mounted) {
            return const PostAuthResult(completed: false);
          }
          if (!sessionIsCurrent()) return standAside();
          final shouldSyncBackendWallet = isGoogleAuth &&
              expectedWallet.isNotEmpty &&
              resolvedWallet.isNotEmpty &&
              !WalletUtils.equals(expectedWallet, resolvedWallet);

          try {
            await const WalletSessionSyncService().bindAuthenticatedWallet(
              providers: walletSessionProviders,
              walletAddress: resolvedWallet,
              userId: normalizedUserId,
              expectedAccountKey: sessionAtStart,
              isSessionCurrent: sessionIsCurrent,
              loadProfile:
                  false, // Profile loading happens in loadingProfile stage
              syncBackend: shouldSyncBackendWallet,
            );
            if (!context.mounted) {
              return const PostAuthResult(completed: false);
            }
            if (!sessionIsCurrent()) return standAside();
            await _warmUpWalletSession(
              context: context,
              walletAddress: resolvedWallet,
            );
            if (!context.mounted) {
              return const PostAuthResult(completed: false);
            }
            if (!sessionIsCurrent()) return standAside();
          } catch (e) {
            AppConfig.debugPrint(
              'PostAuthCoordinator: wallet session sync failed: ${e.runtimeType}',
            );
          }
        }
        // NOTE: No wallet is ever auto-created or auto-bound for Google/email
        // accounts here. When the authenticated account has no wallet, the
        // redirect below routes into the dedicated WalletSetup step, which
        // binds the wallet to the same users.id through the verified
        // account-link transaction.

        // Update normalized wallet for remaining stages
        if (resolvedWallet.isNotEmpty) {
          normalizedWallet = resolvedWallet;
        }

        // Set backup required flag
        final wallet = normalizedWallet.isNotEmpty
            ? normalizedWallet
            : accountAuthWithoutWallet && accountWalletKnown != true
                ? ''
                : (walletProvider.currentWalletAddress ?? '').trim();
        final shouldRequireBackup = requiresWalletBackup ||
            (AuthOnboardingService.payloadIndicatesNewAccount(payload) &&
                wallet.isNotEmpty);
        if (shouldRequireBackup &&
            wallet.isNotEmpty &&
            walletProvider.hasSigner) {
          try {
            if (!sessionIsCurrent()) return standAside();
            await walletProvider.setMnemonicBackupRequired(
              required: true,
              walletAddress: wallet,
              expectedAuthEpoch:
                  sessionAtStart.isEmpty ? sessionEpochAtStart : null,
              expectedAccountKey: sessionAtStart,
            );
            if (!sessionIsCurrent()) return standAside();
          } catch (e) {
            AppConfig.debugPrint(
              'PostAuthCoordinator: failed to set wallet backup-required state: ${e.runtimeType}',
            );
          }
        }
      }

      // The new session's notification state (unread summary, user-room
      // socket) follows the sign-in; force re-binds after an account switch.
      if (notificationProvider != null && sessionIsCurrent()) {
        unawaited(notificationProvider.initialize(force: true));
      }
      if (!sessionIsCurrent()) return standAside();
      setStage(PostAuthStage.loadingProfile);
      var walletForProfile = accountAuthWithoutWallet
          ? ''
          : (normalizedWallet.isNotEmpty
              ? normalizedWallet
              : (walletProvider.currentWalletAddress ?? '').trim());
      if (isAccountAuth) {
        try {
          if (!sessionIsCurrent()) return standAside();
          await profileProvider.loadAuthenticatedProfile().timeout(
                const Duration(seconds: 5),
              );
          if (!sessionIsCurrent()) return standAside();
          final hydratedWallet =
              (profileProvider.heldProfile?.walletAddress ?? '').trim();
          if (hydratedWallet.isNotEmpty) {
            walletForProfile = hydratedWallet;
            normalizedWallet = hydratedWallet;
          }
        } catch (e) {
          AppConfig.debugPrint(
            'PostAuthCoordinator: authenticated profile load skipped/failed: ${e.runtimeType}',
          );
        }
      } else if (walletForProfile.isNotEmpty) {
        try {
          if (!sessionIsCurrent()) return standAside();
          await profileProvider
              .loadProfile(
                walletForProfile,
                allowWalletAutoRegister: origin == AuthOrigin.wallet,
              )
              .timeout(const Duration(seconds: 5));
          if (!sessionIsCurrent()) return standAside();
        } catch (e) {
          AppConfig.debugPrint(
            'PostAuthCoordinator: profile load skipped/failed: ${e.runtimeType}',
          );
        }
      }

      // The run belongs to the account it was started for. ProfileProvider
      // says who is signed in now.
      String signedIn() => profileProvider.currentUser?.accountId ?? '';
      final sawOwner =
          normalizedUserId.isNotEmpty && signedIn() == normalizedUserId;
      bool superseded() {
        // The session moved on while the run waited: the profile of whoever
        // came next may not be loaded yet, so it cannot say so itself.
        if (!sessionIsCurrent()) return true;
        if (normalizedUserId.isEmpty) return false;
        final now = signedIn();
        return now.isEmpty ? sawOwner : now != normalizedUserId;
      }

      if (superseded()) return standAside();

      if (!modalReauth) {
        final walletForSecurity = walletForProfile.isNotEmpty
            ? walletForProfile
            : accountAuthWithoutWallet && accountWalletKnown != true
                ? ''
                : (walletProvider.currentWalletAddress ?? '').trim();
        if (walletForSecurity.isNotEmpty) {
          final securityOk = await const PostAuthSecuritySetupService()
              .ensurePostAuthSecuritySetup(
            navigator: navigator,
            walletProvider: walletProvider,
            securityGateProvider: securityGateProvider,
          );
          if (!context.mounted || !securityOk) {
            return const PostAuthResult(
              completed: false,
              error: 'security-setup-cancelled',
            );
          }
          if (!sessionIsCurrent()) return standAside();
        }
      }

      if (!sessionIsCurrent()) return standAside();
      setStage(PostAuthStage.syncingSavedItems);
      if (onBeforeSavedItemsSync != null) {
        if (!sessionIsCurrent()) return standAside();
        await onBeforeSavedItemsSync();
        if (!context.mounted) {
          return const PostAuthResult(completed: false);
        }
        if (!sessionIsCurrent()) return standAside();
      }

      try {
        if (!sessionIsCurrent()) return standAside();
        await savedItemsProvider.refreshFromBackend();
        if (!sessionIsCurrent()) return standAside();
      } catch (e) {
        AppConfig.debugPrint(
          'PostAuthCoordinator: saved items refresh skipped/failed: ${e.runtimeType}',
        );
      }

      if (superseded()) return standAside();

      // Restore the action the visitor attempted before they had an account.
      // Restoring only *offers* it back — nothing is replayed here, and the
      // presence of an intent is what puts this session into minimal-account
      // mode below.
      var hasPendingAction = false;
      PendingActionIntent? restoredPendingAction;
      if (!modalReauth) {
        try {
          if (!sessionIsCurrent()) return standAside();
          restoredPendingAction = await pendingActionProvider?.restore();
          if (!sessionIsCurrent()) return standAside();
          hasPendingAction = restoredPendingAction != null;
        } catch (e) {
          AppConfig.debugPrint(
            'PostAuthCoordinator: pending action restore skipped/failed: ${e.runtimeType}',
          );
        }
      }

      final emailConfirmed =
          AuthOnboardingService.emailConfirmedSignal(payload) ??
              (!isNewAccount || origin != AuthOrigin.emailPassword);
      if (hasPendingAction && pendingActionProvider != null) {
        var action = pendingActionProvider.pending ?? restoredPendingAction;
        if (action != null &&
            action.status != PendingActionStatus.done &&
            action.status != PendingActionStatus.failed) {
          if (!emailConfirmed) {
            await pendingActionProvider.waitForEmailConfirmation();
          } else {
            if (action.status == PendingActionStatus.waitingForEmail) {
              await pendingActionProvider.emailConfirmationArrived();
            }
            action = pendingActionProvider.pending;
            if (action?.status == PendingActionStatus.captured &&
                pendingActionProvider.isForSignedInAccount) {
              try {
                final artworkProvider = pendingActionArtworkProvider;
                if (artworkProvider != null) {
                  await pendingActionProvider.confirm(
                    artworkProvider: artworkProvider,
                    savedItemsProvider: savedItemsProvider,
                  );
                }
              } catch (e) {
                AppConfig.debugPrint(
                  'PostAuthCoordinator: pending action execution was unavailable: ${e.runtimeType}',
                );
              }
            }
          }
        }
        restoredPendingAction = pendingActionProvider.pending ?? action;
        hasPendingAction = restoredPendingAction != null;
        if (!sessionIsCurrent()) return standAside();
      }

      if (!sessionIsCurrent()) return standAside();
      setStage(PostAuthStage.checkingOnboarding);
      final approvalStatus = _approvalStatusFor(
        accountVerificationProvider,
        profileProvider.userPersona,
      );
      final routeResult = await _redirectController.resolvePostAuthRedirect(
        prefs: prefs,
        payload: payload,
        hasHydratedProfile: profileProvider.hasHydratedProfile,
        hasUsableProfile: profileProvider.hasUsablePublicProfile,
        // A profile that did not arrive within the wait above is not known
        // either: nobody is asked for a name they may already have.
        accountUnknown: profileProvider.isAccountUnknown ||
            !profileProvider.hasHydratedProfile,
        requiresWalletBackup: requiresWalletBackup,
        // Wallet setup is requested by the originating action or a trusted
        // backend requirement; generic account authentication stays Web3-free.
        requiresWalletSetup: !modalReauth &&
            (requiresWalletSetup || payloadRequiresWalletSetup) &&
            walletForProfile.isEmpty,
        walletAddress: walletForProfile.isEmpty ? null : walletForProfile,
        userId: normalizedUserId.isEmpty ? null : normalizedUserId,
        // A restored intent means the visitor returns to the exact entity that
        // triggered signup, not to a generic shell. Route and arguments are
        // paired from the same intent so the destination is never rebuilt
        // with a mismatched, unrelated set of arguments.
        redirectRoute: hasPendingAction
            ? restoredPendingAction!.returnRoute
            : redirectRoute,
        redirectArguments: hasPendingAction
            ? Map<String, String>.from(restoredPendingAction!.returnArguments)
            : redirectArguments,
        heuristicNextStepId: profileProvider.nextStructuredOnboardingStepId,
        persona: profileProvider.userPersona?.storageValue,
        hasKeptAction: hasPendingAction,
        emailConfirmed: emailConfirmed,
        approvalStatus: approvalStatus,
        registrationOpenedFromSignIn: registrationOpenedFromSignIn,
        origin: origin,
        requirements: requirements,
      );

      if (superseded()) return standAside();

      setStage(PostAuthStage.openingWorkspace);
      return PostAuthResult(
        completed: true,
        accountKey: sessionAtStart.isEmpty ? null : sessionAtStart,
        isSessionCurrent: sessionIsCurrent,
        routeName: routeResult.routeName,
        arguments: routeResult.arguments,
        replaceStack: routeResult.removeAuthStack,
        onboardingStepId: routeResult.onboardingStepId,
        isNewAccountJourney: routeResult.isNewAccountJourney,
        hasKeptAction: routeResult.hasKeptAction,
        requiresWalletSetup: routeResult.requiresWalletSetup,
        completionRoute: routeResult.completionRoute,
        requirements: routeResult.requirements,
      );
    } catch (e) {
      AppConfig.debugPrint('PostAuthCoordinator: failed: ${e.runtimeType}');
      onStageChanged(PostAuthStage.failed);
      return PostAuthResult(completed: false, error: e);
    }
  }

  /// Stable auth-method label for funnel reporting.
  String _authMethodName(AuthOrigin origin) => switch (origin) {
        AuthOrigin.google || AuthOrigin.googleOnboarding => 'google',
        AuthOrigin.emailPassword => 'email',
        AuthOrigin.passkey => 'passkey',
        AuthOrigin.wallet => 'wallet',
        AuthOrigin.restoredSession => 'restored_session',
      };

  IntroductionApprovalStatus _approvalStatusFor(
    AccountVerificationProvider? verification,
    UserPersona? persona,
  ) {
    if (persona == null || persona == UserPersona.lover) {
      return IntroductionApprovalStatus.notRequired;
    }
    if (persona == UserPersona.creator) {
      final application = verification?.artistApplication;
      if (verification?.isArtist == true || application?.isApproved == true) {
        return IntroductionApprovalStatus.approved;
      }
      if (application?.isPending == true) {
        return IntroductionApprovalStatus.pending;
      }
      return IntroductionApprovalStatus.notSubmitted;
    }
    if (verification?.hasInstitutionAccess == true) {
      return IntroductionApprovalStatus.approved;
    }
    if (verification?.hasOpenInstitutionRequest == true) {
      return IntroductionApprovalStatus.pending;
    }
    return IntroductionApprovalStatus.notSubmitted;
  }

  Map<String, dynamic>? _mapOrNull(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  String _walletAddressForFlow({
    required String? walletAddress,
    required WalletProvider walletProvider,
    required Map<String, dynamic> payload,
  }) {
    final candidate = (walletAddress ?? '').trim();
    if (candidate.isNotEmpty) return candidate;
    final data = _mapOrNull(payload['data']) ?? payload;
    final user = _mapOrNull(data['user']) ?? data;
    final fromPayload = (user['walletAddress'] ?? user['wallet_address'] ?? '')
        .toString()
        .trim();
    if (fromPayload.isNotEmpty) return fromPayload;
    return (walletProvider.currentWalletAddress ?? '').trim();
  }

  String _expectedWalletFromPayload(
    Map<String, dynamic>? data,
    Map<String, dynamic>? user,
  ) {
    return ((user ?? data)?['walletAddress'] ??
            (user ?? data)?['wallet_address'] ??
            '')
        .toString()
        .trim();
  }

  bool _payloadRequiresWalletSetup({
    required Map<String, dynamic> payload,
    required Map<String, dynamic>? data,
  }) {
    bool readBool(Map<String, dynamic>? source, String key) {
      if (source == null) return false;
      final value = source[key];
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) {
        final normalized = value.trim().toLowerCase();
        return normalized == 'true' || normalized == '1' || normalized == 'yes';
      }
      return false;
    }

    return readBool(payload, 'requiresWalletSetup') ||
        readBool(data, 'requiresWalletSetup');
  }

  /// Ensure wallet is provisioned for the authenticated user.
  /// Returns the wallet address if successful, null otherwise.
  Future<String?> _ensureWalletProvisioned({
    required BuildContext context,
    required SecurityGateProvider securityGateProvider,
    required bool Function() isSessionCurrent,
    int? expectedAuthEpoch,
    String? existingWallet,
    String? expectedAccountKey,
  }) async {
    final walletProvider = context.read<WalletProvider>();
    final targetWallet = (existingWallet ?? '').trim();

    // Wallet provisioning should be quick, but use a reasonable timeout
    const walletConnectTimeout = Duration(seconds: 6);

    if (targetWallet.isNotEmpty) {
      if (!isSessionCurrent()) return null;
      // Target wallet from auth payload
      final currentWallet = (walletProvider.currentWalletAddress ?? '').trim();
      if (currentWallet.isEmpty ||
          !WalletUtils.equals(currentWallet, targetWallet)) {
        try {
          await walletProvider
              .setReadOnlyWalletIdentity(
                targetWallet,
                expectedAuthEpoch: expectedAuthEpoch,
                expectedAccountKey: expectedAccountKey,
              )
              .timeout(walletConnectTimeout);
          if (!isSessionCurrent()) return null;
        } catch (e) {
          AppConfig.debugPrint(
            'PostAuthCoordinator: setReadOnlyWalletIdentity failed: ${e.runtimeType}',
          );
        }
      }

      if (walletProvider.isReadOnlySession) {
        try {
          if (!isSessionCurrent()) return null;
          final managedEligible =
              await walletProvider.isManagedReconnectEligible();
          if (!isSessionCurrent()) return null;
          if (managedEligible) {
            await walletProvider
                .recoverManagedWalletSession(
                  walletAddress: targetWallet,
                  refreshBackendSession: false,
                )
                .timeout(walletConnectTimeout);
            if (!isSessionCurrent()) return null;
          }
        } catch (e) {
          AppConfig.debugPrint(
            'PostAuthCoordinator: managed reconnect after auth failed: ${e.runtimeType}',
          );
        }
      }

      final activeWallet = (walletProvider.currentWalletAddress ?? '').trim();
      if (walletProvider.hasSigner &&
          WalletUtils.equals(activeWallet, targetWallet)) {
        return targetWallet;
      }

      // Try encrypted backup recovery if available
      if (!context.mounted) {
        return null;
      }
      if (!isSessionCurrent()) return null;
      WalletRecoveryResult result;
      try {
        result = await const WalletRecoveryFlowService()
            .recoverSignerForAccountWallet(
          context: context,
          walletAddress: targetWallet,
          walletProvider: walletProvider,
          securityGateProvider: securityGateProvider,
          origin: WalletRecoveryOrigin.postAuth,
        );
      } catch (e) {
        AppConfig.debugPrint(
          'PostAuthCoordinator: wallet recovery flow failed: ${e.runtimeType}',
        );
        result = WalletRecoveryResult(
          kind: WalletRecoveryResultKind.failed,
          walletAddress: targetWallet,
          error: e,
        );
      }
      if (result.restored) {
        if (!isSessionCurrent()) return null;
        final restoredWallet =
            (walletProvider.currentWalletAddress ?? '').trim();
        if (walletProvider.hasSigner &&
            WalletUtils.equals(restoredWallet, targetWallet)) {
          return targetWallet;
        }
      }
      return null;
    }

    // No target wallet: never create one implicitly. Wallet creation happens
    // only in the dedicated WalletSetup step (account-link mode) or in the
    // explicit wallet sign-in flow.
    return null;
  }

  Future<void> _warmUpWalletSession({
    required BuildContext context,
    required String walletAddress,
  }) async {
    try {
      await const AppBootstrapService()
          .warmUp(context: context, walletAddress: walletAddress)
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      AppConfig.debugPrint(
          'PostAuthCoordinator: bootstrap warm-up failed: ${e.runtimeType}');
    }
  }
}
