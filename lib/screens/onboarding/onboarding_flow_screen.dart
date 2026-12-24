import '../../services/walking_location_service.dart';
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/account_verification.dart';
import 'package:art_kubus/models/artist_application.dart';
import 'package:art_kubus/models/onboarding_completion_navigation.dart';
import 'package:art_kubus/models/preferred_auth_method.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/services/auth_onboarding_service.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/notification_helper.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/onboarding_embedded_auth_service.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:art_kubus/services/wallet_backup_passkey_service.dart';
import 'package:art_kubus/services/wallet_session_sync_dependencies.dart';
import 'package:art_kubus/services/wallet_session_sync_service.dart';
import 'package:art_kubus/services/stored_wallet_address.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_accent_gradients.dart';
import 'package:art_kubus/widgets/verification/artist_verification_panel.dart';
import 'package:art_kubus/widgets/verification/institution_verification_panel.dart';
import 'package:art_kubus/utils/media_url_resolver.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/utils/wallet_backup_status.dart';
import 'package:art_kubus/widgets/app_logo.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/auth_title_row.dart';
import 'package:art_kubus/widgets/common/keyboard_inset_padding.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/common/kubus_context_icon.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/onboarding/onboarding_wallet_connect_step.dart';
import 'package:art_kubus/widgets/user_persona_picker_content.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:flutter/foundation.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum _OnboardingStep {
  welcome,

  // Phase 2a: Guest branch
  guestPermissions,

  // Phase 2b: Account branch
  account,
  verifyEmail,
  role,
  profile,
  walletConnect,
  walletBackupIntro,
  walletBackup,
  verification,
  accountPermissions,
  done,
}

enum _OnboardingBranch {
  none,
  guest,
  account,
}

/// User-facing stages. Several internal steps collapse into one stage so the
/// flow reads as a short, calm journey instead of a long checklist.
enum _OnboardingStage {
  welcome,
  account,
  profile,
  wallet,
  secure,
  enter,
}

class _StepPalette {
  const _StepPalette({
    required this.start,
    required this.end,
    required this.accent,
  });

  final Color start;
  final Color end;
  final Color accent;
}

/// The artist application being typed during onboarding. It is persisted so
/// it survives OAuth, email verification, refresh and navigation. Institution
/// requests are sent from the claim / request sheets and need no draft.
class _VerificationDraftRecord {
  const _VerificationDraftRecord({
    required this.portfolioUrl,
    required this.medium,
    required this.statement,
  });

  final String portfolioUrl;
  final String medium;
  final String statement;

  bool get hasContent =>
      portfolioUrl.isNotEmpty || medium.isNotEmpty || statement.isNotEmpty;

  bool get isSubmittable =>
      portfolioUrl.isNotEmpty && medium.isNotEmpty && statement.isNotEmpty;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'portfolioUrl': portfolioUrl,
      'medium': medium,
      'statement': statement,
    };
  }

  /// Older drafts also carried institution fields; those are ignored.
  factory _VerificationDraftRecord.fromJson(Map<String, dynamic> json) {
    if (json['isInstitution'] == true) {
      return const _VerificationDraftRecord(
        portfolioUrl: '',
        medium: '',
        statement: '',
      );
    }
    return _VerificationDraftRecord(
      portfolioUrl: (json['portfolioUrl'] ?? '').toString().trim(),
      medium: (json['medium'] ?? '').toString().trim(),
      statement: (json['statement'] ?? '').toString().trim(),
    );
  }
}

class OnboardingFlowScreen extends StatefulWidget {
  const OnboardingFlowScreen({
    super.key,
    this.forceDesktop = false,
    this.initialStepId,
    this.completionRoute,
    this.completionArguments,
    this.requiresWalletSetup = false,
    this.preferredAuthMethod,
    this.requirements,
    this.completionNavigation =
        OnboardingCompletionNavigation.replaceWithDestination,
  });

  final bool forceDesktop;
  final String? initialStepId;
  final String? completionRoute;
  final Object? completionArguments;

  /// Wallet capability is requested by the originating protected action.
  /// Account creation itself must not silently turn this on.
  final bool requiresWalletSetup;

  /// The capability the originating action actually needs. When set, the
  /// account journey presents only the steps that capability requires and
  /// returns to the origin the moment they are done: an account-only action
  /// stops after the account (and its email verification), and never walks on
  /// into role, profile, wallet, DAO review or permissions.
  ///
  /// When null the flow is the complete structured journey, which remains
  /// available as an explicit, voluntary entry (`/onboarding`). An interrupted
  /// scoped journey is recovered from storage, so resuming it cannot silently
  /// widen it into the full flow.
  final ProtectedActionRequirements? requirements;

  /// Auth method the visitor already chose on the contextual activation
  /// sheet. When set, the embedded account step enters that method's state
  /// directly instead of showing the Google/email/wallet choice again.
  final PreferredAuthMethod? preferredAuthMethod;

  /// Whether completion should reveal the origin route still on the stack
  /// beneath onboarding, or navigate to [completionRoute] because that
  /// origin is no longer there. See [OnboardingCompletionNavigation].
  final OnboardingCompletionNavigation completionNavigation;

  @override
  State<OnboardingFlowScreen> createState() => _OnboardingFlowScreenState();
}

class _OnboardingFlowScreenState extends State<OnboardingFlowScreen>
    with WidgetsBindingObserver {
  static const int _flowVersion = AuthOnboardingService.onboardingFlowVersion;
  static const String _personaDraftKey = 'onboarding_persona_draft_v3';
  static const String _profileDraftKey = 'onboarding_profile_draft_v3';
  // Storage key kept as is so drafts written by older builds are still found.
  static const String _verificationDraftKey =
      'onboarding_dao_application_draft_v1';
  static const String _verificationEmailDraftKey =
      'onboarding_verification_email_v3';
  static const String _verificationPendingFlagKey =
      'onboarding_pending_email_verification_v1';
  static const String _verificationSignupMethodKey =
      'onboarding_pending_signup_method_v1';
  static const String _emailSignupMethod = 'email';
  static const Duration _verificationPollInterval = Duration(seconds: 4);
  static const Duration _verificationPollMaxDuration = Duration(seconds: 75);

  List<_OnboardingStep> _steps = const <_OnboardingStep>[];
  final Set<_OnboardingStep> _completed = <_OnboardingStep>{};
  final Set<_OnboardingStep> _deferred = <_OnboardingStep>{};

  _OnboardingBranch _branch = _OnboardingBranch.none;
  bool _isFinishingOnboarding = false;

  /// Capability scope of this journey (see [OnboardingFlowScreen.requirements]),
  /// resolved in [_bootstrap]. Null means the full structured journey.
  ProtectedActionRequirements? _scope;

  int _currentIndex = 0;
  bool _primaryActionInFlight = false;
  _OnboardingStep? _lastSideEffectStep;
  bool _isInitializing = true;
  bool _locationEnabled = false;
  bool _notificationEnabled = false;
  bool _cameraEnabled = false;
  bool _isRequestingPermission = false;
  int _permissionStatusEpoch = 0;
  bool _webLocationGrantedOverride = false;

  bool _isSkippingFlow = false;

  /// The embedded sign-in or registration has a request out: no way out of
  /// the step until it ends.
  bool _authBusy = false;

  /// The server said the registration mail did not leave.
  bool _verificationMailNotSent = false;
  bool _pendingEmailVerification = false;
  String? _pendingVerificationEmail;
  String _pendingVerificationSignupMethod = _emailSignupMethod;
  String? _permissionHint;
  UserPersona? _selectedPersona;
  UserPersona? _personaSelectionInFlight;
  Map<String, String> _localProfileDraft = <String, String>{};
  _VerificationDraftRecord? _verificationDraft;
  Uint8List? _pendingAvatarBytes;
  String? _pendingAvatarFileName;
  String? _pendingAvatarMimeType;
  Timer? _verificationPollTimer;
  DateTime? _verificationPollStartedAt;
  bool _verificationPollInFlight = false;
  bool _verificationConfirmInFlight = false;
  bool _emailVerifiedConfirmed = false;
  bool _autoAdvancingVerification = false;
  bool _finishSignInPromptShown = false;
  bool _verifiedSigningInMessageShown = false;
  String? _capturedVerificationEmail;
  String? _capturedVerificationPassword;
  bool _requiresWalletBackupStep = false;
  String? _flowScopeKey;

  /// Consumed exactly once so navigating away from and back to the account
  /// step (or a rebuild) does not re-trigger the preferred method's
  /// auto-entry a second time.
  PreferredAuthMethod? _pendingPreferredAuthMethod;
  WalletBackupStatusSnapshot _walletBackupStatus =
      const WalletBackupStatusSnapshot.noWallet();

  bool get _walletBackupOnboardingEnabled =>
      AppConfig.isFeatureEnabled('walletBackupOnboarding');
  bool get _encryptedBackupRequiredForOnboarding =>
      AppConfig.isFeatureEnabled('encryptedWalletBackup');
  bool get _hasRecoveryPhraseBackup =>
      !_walletBackupStatus.mnemonicBackupRequired;
  bool get _hasEncryptedBackupForOnboarding =>
      !_encryptedBackupRequiredForOnboarding ||
      _walletBackupStatus.encryptedBackupRequirementSatisfiedForGating;
  bool get _hasAllRequiredWalletBackups =>
      _hasRecoveryPhraseBackup && _hasEncryptedBackupForOnboarding;
  bool get _hasPartialWalletBackupProgress =>
      (_hasRecoveryPhraseBackup ||
          (_encryptedBackupRequiredForOnboarding &&
              _walletBackupStatus.hasEncryptedServerBackup)) &&
      !_hasAllRequiredWalletBackups;

  /// Whether the optional "Secure your wallet" step should be offered.
  ///
  /// Backup is a recommendation, not a gate — this only decides whether the
  /// single, skippable [_OnboardingStep.walletBackupIntro] card is inserted.
  /// It appears once after wallet setup when the account has a wallet (or a
  /// generated wallet shell) and there is still something worth recommending
  /// (incomplete backup, or passkey hardening available on web). When every
  /// recommendation is already satisfied we omit it so a fully-secured user is
  /// never nagged.
  bool get _shouldOfferWalletBackupIntro {
    if (!AppConfig.web3Enabled || !_walletBackupOnboardingEnabled) {
      return false;
    }
    final hasWalletShell = _walletBackupStatus.walletAddress != null ||
        _walletBackupStatus.hasWalletIdentity ||
        _walletBackupStatus.isSignedIn;
    if (!hasWalletShell) return false;
    if (!_hasAllRequiredWalletBackups) return true;
    // Required backups are satisfied; still surface the step while web passkey
    // hardening remains available as a stronger, optional protection.
    final passkeyRecommendationAvailable = kIsWeb &&
        AppConfig.isFeatureEnabled('walletBackupPasskeyWeb') &&
        _walletBackupStatus.hasEncryptedServerBackup &&
        !_walletBackupStatus.hasPasskeyProtection;
    return passkeyRecommendationAvailable;
  }

  String _accountBody(AppLocalizations l10n) => AppConfig.web3Enabled &&
          AppConfig.allowsDestination(AppDestination.wallet)
      ? l10n.onboardingFlowAccountBody
      : l10n.authStoreRegistration;

  bool get _accountRequiresWalletSetup {
    if (!AppConfig.web3Enabled ||
        !AppConfig.allowsDestination(AppDestination.wallet)) {
      return false;
    }
    // `walletConnect` is an explicit legacy/deep-link contract for the wallet
    // setup flow. Preserve it as an intentional capability request while
    // keeping ordinary account acquisition wallet-optional.
    final explicitlyRequested =
        AuthOnboardingService.normalizeStepId(widget.initialStepId) ==
            'walletConnect';
    if (!widget.requiresWalletSetup &&
        !explicitlyRequested &&
        _scope?.requiresWallet != true) {
      return false;
    }
    final account =
        Provider.of<ProfileProvider>(context, listen: false).currentUser;
    if (account == null) return false;
    return account.walletAddress.trim().isEmpty;
  }

  static _StepPalette _paletteFrom(KubusAccentGradient g) =>
      _StepPalette(start: g.start, end: g.end, accent: g.accent);

  _StepPalette _paletteForStep(_OnboardingStep step) {
    switch (step) {
      case _OnboardingStep.welcome:
        return _paletteFrom(KubusAccentGradients.tealBlue);
      case _OnboardingStep.guestPermissions:
        return _paletteFrom(KubusAccentGradients.emerald);
      case _OnboardingStep.account:
        return _paletteFrom(KubusAccentGradients.indigo);
      case _OnboardingStep.verifyEmail:
        return _paletteFrom(KubusAccentGradients.emerald);
      case _OnboardingStep.role:
        return _paletteFrom(KubusAccentGradients.gold);
      case _OnboardingStep.profile:
        return _paletteFrom(KubusAccentGradients.emerald);
      case _OnboardingStep.walletConnect:
        return _paletteFrom(KubusAccentGradients.tealBlue);
      case _OnboardingStep.walletBackupIntro:
        return _paletteFrom(KubusAccentGradients.skyCyan);
      case _OnboardingStep.walletBackup:
        return _paletteFrom(KubusAccentGradients.cyanBlue);
      case _OnboardingStep.verification:
        return _paletteFrom(KubusAccentGradients.violet);
      case _OnboardingStep.accountPermissions:
        return _paletteFrom(KubusAccentGradients.emerald);
      case _OnboardingStep.done:
        return _paletteFrom(KubusAccentGradients.gold);
    }
  }

  bool get _isDesktop =>
      widget.forceDesktop || DesktopBreakpoints.isDesktop(context);

  String get _completionRoute {
    final route = (widget.completionRoute ?? '').trim();
    return route.isEmpty ? '/main' : route;
  }

  /// Navigates away from a completed/skipped onboarding without leaving a
  /// duplicate of the destination route behind.
  ///
  /// When onboarding was pushed above the entity/screen that triggered it
  /// (see [OnboardingCompletionNavigation.returnToOrigin]), that route is
  /// still directly beneath this one on the stack, so popping reveals it —
  /// pushing a fresh copy of the same route on top of it is what produced
  /// the dead first Back press this fixes. Otherwise (the origin route was
  /// removed by an auth callback, or onboarding was entered directly) there
  /// is nothing to reveal, so the destination is pushed as before.
  void _navigateToCompletion() {
    final navigator = Navigator.of(context);
    if (widget.completionNavigation ==
            OnboardingCompletionNavigation.returnToOrigin &&
        navigator.canPop()) {
      navigator.pop();
      return;
    }
    navigator.pushReplacementNamed(
      _completionRoute,
      arguments: widget.completionArguments,
    );
  }

  _OnboardingStep get _currentStep {
    if (_steps.isEmpty) return _OnboardingStep.welcome;
    final safeIndex = _currentIndex.clamp(0, _steps.length - 1);
    return _steps[safeIndex];
  }

  bool get _isWelcomePhase => _branch == _OnboardingBranch.none;

  @visibleForTesting
  String get debugCurrentStepId => _stepId(_currentStep);

  @visibleForTesting
  Set<String> get debugCompletedStepIds => _completed.map(_stepId).toSet();

  /// Ordered ids of the steps the flow will actually present. Used by tests to
  /// assert that wallet backup is never inserted as a mandatory onboarding step.
  @visibleForTesting
  List<String> get debugStepIds => _steps.map(_stepId).toList(growable: false);

  @visibleForTesting
  Future<void> debugStageAvatar({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) =>
      _stageAvatarForLaterUpload(
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
      );

  @visibleForTesting
  Future<String?> debugFlushPendingAvatarUpload() =>
      _flushPendingAvatarUploadIfPossible();

  @visibleForTesting
  bool get debugHasStagedAvatar => _pendingAvatarBytes != null;

  @visibleForTesting
  Future<void> debugEnsureAvatarHydratedForMainShell(
      String? uploadedAvatarUrl) {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    return _ensureAvatarHydratedForMainShell(
        profileProvider, uploadedAvatarUrl);
  }

  @visibleForTesting
  String? get debugLocalProfileDraftAvatar => _localProfileDraft['avatar'];

  @visibleForTesting
  bool get debugVerificationConfirmInFlight => _verificationConfirmInFlight;

  @visibleForTesting
  Future<void> debugTriggerPrimaryAction() => _onPrimaryAction();

  @visibleForTesting
  String? get debugLocalProfileDraftUsername => _localProfileDraft['username'];

  @visibleForTesting
  String? get debugLocalProfileDraftDisplayName =>
      _localProfileDraft['displayName'];

  @visibleForTesting
  Future<void> debugCaptureEmailRegistration({
    required String email,
    String? typedUsername,
    String? backendUsername,
    String? displayName,
    String? walletAddress,
  }) {
    return _handleEmbeddedEmailRegistrationCaptured(
      AuthEmailRegistrationCapture(
        email: email,
        typedUsername: typedUsername,
        backendUsername: backendUsername,
        displayName: displayName,
        walletAddress: walletAddress,
      ),
    );
  }

  @visibleForTesting
  Future<void> debugCaptureEmailCredentials({
    required String email,
    required String password,
  }) {
    return _handleEmbeddedEmailCredentialsCaptured(email, password);
  }

  UserPersona? get _trustedProviderPersona {
    if (_pendingEmailVerification) return null;
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    if (!profileProvider.isSignedIn) return null;
    // The persona is scoped to the signed-in ACCOUNT, so an account without a
    // wallet is trusted like any other. A wallet is only compared when both
    // sides have one, to refuse a persona carried over from another wallet.
    final providerWallet =
        (profileProvider.heldProfile?.walletAddress ?? '').trim();
    final sessionWallet = _currentSessionWalletAddress();
    if (providerWallet.isNotEmpty &&
        sessionWallet.isNotEmpty &&
        !WalletUtils.equals(providerWallet, sessionWallet)) {
      return null;
    }
    return profileProvider.userPersona;
  }

  UserPersona? get _effectivePersona {
    return _selectedPersona ?? _trustedProviderPersona;
  }

  bool get _requiresVerificationStep {
    final persona = _effectivePersona;
    return persona == UserPersona.creator || persona == UserPersona.institution;
  }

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
    WidgetsBinding.instance.addObserver(this);
    _pendingPreferredAuthMethod = widget.preferredAuthMethod;
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _verificationPollTimer?.cancel();
    _capturedVerificationPassword = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    if (_isInitializing || _steps.isEmpty) return;
    if (_isPermissionRelatedStep(_currentStep)) {
      unawaited(_loadPermissionStatuses());
    }
    if (_currentStep == _OnboardingStep.verifyEmail) {
      _logVerificationRefresh('resume trigger');
      _startVerificationPollingIfNeeded(restartWindow: true);
      unawaited(_pollVerificationStatus(trigger: 'resume'));
    }
  }

  void _logVerificationRefresh(String message) {
    if (!kDebugMode) return;
    debugPrint('OnboardingFlowScreen.$message');
  }

  Future<void> _bootstrap() async {
    try {
      final isWidgetTestBinding = WidgetsBinding.instance.runtimeType
          .toString()
          .contains('TestWidgetsFlutterBinding');

      final prefs = await SharedPreferences.getInstance();
      _hydrateLocalDrafts(prefs);
      await _resolveCapabilityScope(prefs);
      await _syncWalletBackupRequirement();

      // Infer branch from initialStepId so that tests and deep-links can jump
      // directly into account or guest steps without going through the welcome
      // wizard.
      var initialStepId =
          AuthOnboardingService.normalizeStepId(widget.initialStepId);
      if (!AppConfig.web3Enabled &&
          const <String>{'walletConnect', 'walletBackupIntro', 'walletBackup'}
              .contains(initialStepId)) {
        initialStepId = 'account';
      }
      if (initialStepId.isNotEmpty) {
        final accountStepIds = AuthOnboardingService.accountStepIds.toSet();
        const guestStepIds = {'guestPermissions'};
        if (accountStepIds.contains(initialStepId)) {
          _branch = _OnboardingBranch.account;
        } else if (guestStepIds.contains(initialStepId)) {
          _branch = _OnboardingBranch.guest;
        }
      }

      _steps = _buildSteps();
      final flowScopeKey =
          _flowScopeKey ?? await _resolveFlowScopeKey(prefs: prefs);
      _flowScopeKey = flowScopeKey;
      final progress = await OnboardingStateService.loadFlowProgress(
        prefs: prefs,
        onboardingVersion: _flowVersion,
        flowScopeKey: flowScopeKey,
      );

      if (!mounted) return;

      final completed = isWidgetTestBinding
          ? <_OnboardingStep>{}
          : progress.completedSteps
              .map(_stepFromId)
              .whereType<_OnboardingStep>()
              .toSet();
      final deferred = isWidgetTestBinding
          ? <_OnboardingStep>{}
          : progress.deferredSteps
              .map(_stepFromId)
              .whereType<_OnboardingStep>()
              .toSet();
      if (completed.contains(_OnboardingStep.walletBackup)) {
        completed.add(_OnboardingStep.walletBackupIntro);
      }
      if (deferred.contains(_OnboardingStep.walletBackup) &&
          !completed.contains(_OnboardingStep.walletBackupIntro)) {
        deferred.add(_OnboardingStep.walletBackupIntro);
      }
      final hasSavedProgress = completed.isNotEmpty || deferred.isNotEmpty;
      var seededInitialProgress = false;
      if (!hasSavedProgress && initialStepId.isNotEmpty) {
        final targetIndex =
            _steps.indexWhere((step) => _stepId(step) == initialStepId);
        if (targetIndex > 0) {
          for (final step in _steps.take(targetIndex)) {
            if (completed.add(step)) {
              seededInitialProgress = true;
            }
          }
        }
      }

      setState(() {
        _completed
          ..clear()
          ..addAll(completed);
        _deferred
          ..clear()
          ..addAll(deferred);
        _isInitializing = false;
        _currentIndex = _nextIncompleteIndex();
      });
      if (seededInitialProgress) {
        await _persistProgress();
      }

      await _loadPermissionStatuses();
      _syncStepSideEffects();
      _finishScopedFlowIfSatisfied();
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint(
            'OnboardingFlowScreen._bootstrap failed: $error\n$stackTrace');
      }
      if (!mounted) return;
      final fallbackSteps = _buildSteps();
      setState(() {
        _steps = fallbackSteps.isEmpty
            ? const <_OnboardingStep>[_OnboardingStep.welcome]
            : fallbackSteps;
        _isInitializing = false;
        _currentIndex = _nextIncompleteIndex();
      });
      _syncStepSideEffects();
    }
  }

  /// Settles the capability scope: the caller's explicit requirement wins and
  /// is remembered with the journey; otherwise a scope persisted by an
  /// interrupted journey is recovered. A journey with neither is the full
  /// structured flow.
  Future<void> _resolveCapabilityScope(SharedPreferences prefs) async {
    final explicit = widget.requirements;
    if (explicit != null) {
      _scope = explicit;
      await OnboardingStateService.saveCapabilityScope(
        explicit.storageValue,
        prefs: prefs,
      );
      return;
    }
    _scope = ProtectedActionRequirements.fromStorage(
      OnboardingStateService.capabilityScopeSync(prefs),
    );
  }

  void _setPendingEmailVerification(
    String email, {
    String signupMethod = _emailSignupMethod,
  }) {
    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty) return;
    _pendingVerificationEmail = normalizedEmail;
    _pendingEmailVerification = true;
    _pendingVerificationSignupMethod = signupMethod;
    _emailVerifiedConfirmed = false;
    _finishSignInPromptShown = false;
    _verifiedSigningInMessageShown = false;
  }

  void _clearPendingEmailVerificationState() {
    _pendingVerificationEmail = null;
    _pendingEmailVerification = false;
    _pendingVerificationSignupMethod = _emailSignupMethod;
    _emailVerifiedConfirmed = false;
    _finishSignInPromptShown = false;
    _verifiedSigningInMessageShown = false;
    _capturedVerificationEmail = null;
    _capturedVerificationPassword = null;
  }

  void _hydrateLocalDrafts(SharedPreferences prefs) {
    final rawPersona = (prefs.getString(_personaDraftKey) ?? '').trim();
    _selectedPersona = UserPersonaX.tryParse(rawPersona);

    final rawProfile = (prefs.getString(_profileDraftKey) ?? '').trim();
    if (rawProfile.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawProfile);
        if (decoded is Map<String, dynamic>) {
          _localProfileDraft = decoded.map(
            (key, value) => MapEntry(key, (value ?? '').toString()),
          );
        }
      } catch (_) {
        _localProfileDraft = <String, String>{};
      }
    } else {
      _localProfileDraft = <String, String>{};
    }

    final rawDraft = (prefs.getString(_verificationDraftKey) ?? '').trim();
    _verificationDraft = null;
    if (rawDraft.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawDraft);
        if (decoded is Map<String, dynamic>) {
          final parsed = _VerificationDraftRecord.fromJson(decoded);
          if (parsed.hasContent) {
            _verificationDraft = parsed;
          }
        }
      } catch (_) {
        _verificationDraft = null;
      }
    }

    final pendingEmail =
        (prefs.getString(_verificationEmailDraftKey) ?? '').trim();
    final pendingFlag = prefs.getBool(_verificationPendingFlagKey) ?? false;
    final pendingMethod =
        (prefs.getString(_verificationSignupMethodKey) ?? _emailSignupMethod)
            .trim();
    _pendingVerificationSignupMethod =
        pendingMethod.isEmpty ? _emailSignupMethod : pendingMethod;

    if (pendingEmail.isNotEmpty) {
      // Legacy migration: old builds persisted only email; treat it as pending.
      _setPendingEmailVerification(
        pendingEmail,
        signupMethod: _pendingVerificationSignupMethod,
      );
    } else {
      _pendingEmailVerification = pendingFlag;
      if (!_pendingEmailVerification) {
        _pendingVerificationEmail = null;
      }
    }

    if ((_pendingVerificationEmail ?? '').trim().isEmpty) {
      _pendingEmailVerification = false;
    }

    _verificationDraft =
        _normalizeVerificationDraftForPersona(_selectedPersona);
  }

  /// Only an artist has a draft to keep. The portfolio defaults to the
  /// website typed on the profile step.
  _VerificationDraftRecord? _normalizeVerificationDraftForPersona(
      UserPersona? persona) {
    if (persona != UserPersona.creator) {
      return null;
    }
    final existing = _verificationDraft;
    final profileWebsite = (_localProfileDraft['website'] ?? '').trim();
    return _VerificationDraftRecord(
      portfolioUrl: existing?.portfolioUrl ?? profileWebsite,
      medium: existing?.medium ?? '',
      statement: existing?.statement ?? '',
    );
  }

  Future<void> _persistLocalDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final personaValue = _selectedPersona?.storageValue ?? '';
    if (personaValue.isEmpty) {
      await prefs.remove(_personaDraftKey);
    } else {
      await prefs.setString(_personaDraftKey, personaValue);
    }
    if (_localProfileDraft.isEmpty) {
      await prefs.remove(_profileDraftKey);
    } else {
      await prefs.setString(_profileDraftKey, jsonEncode(_localProfileDraft));
    }
    final draft = _verificationDraft;
    if (draft == null || !draft.hasContent) {
      await prefs.remove(_verificationDraftKey);
    } else {
      await prefs.setString(_verificationDraftKey, jsonEncode(draft.toJson()));
    }

    final pendingEmail = (_pendingVerificationEmail ?? '').trim();
    if (pendingEmail.isEmpty) {
      await prefs.remove(_verificationEmailDraftKey);
    } else {
      await prefs.setString(_verificationEmailDraftKey, pendingEmail);
    }
    await prefs.setBool(_verificationPendingFlagKey, _pendingEmailVerification);
    if (_pendingVerificationSignupMethod.trim().isEmpty) {
      await prefs.remove(_verificationSignupMethodKey);
    } else {
      await prefs.setString(
        _verificationSignupMethodKey,
        _pendingVerificationSignupMethod,
      );
    }
  }

  String _currentSessionEmailLower() {
    return (BackendApiService().getCurrentAuthEmail() ?? '')
        .trim()
        .toLowerCase();
  }

  String _currentSessionWalletAddress() {
    return (BackendApiService().getCurrentAuthWalletAddress() ?? '').trim();
  }

  Future<String?> _resolveWalletForBackupCheck({
    SharedPreferences? prefs,
  }) async {
    if (!AppConfig.web3Enabled ||
        !AppConfig.allowsDestination(AppDestination.wallet)) {
      return null;
    }
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final fromProfile =
        (profileProvider.heldProfile?.walletAddress ?? '').trim();
    if (fromProfile.isNotEmpty) return fromProfile;
    final fromWallet = (walletProvider.currentWalletAddress ?? '').trim();
    if (fromWallet.isNotEmpty) return fromWallet;
    final fromSession = _currentSessionWalletAddress();
    if (fromSession.isNotEmpty) return fromSession;
    final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
    return StoredWalletAddress.read(resolvedPrefs,
        const <String>['wallet_address', 'walletAddress', 'wallet']);
  }

  Future<String?> _resolveFlowScopeKey({
    SharedPreferences? prefs,
  }) async {
    final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
    final walletAddress =
        await _resolveWalletForBackupCheck(prefs: resolvedPrefs);
    // Onboarding-record scope key, not an identity source.
    final userId = (resolvedPrefs.getString('user_id') ?? '').trim();
    return OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: walletAddress,
      userId: userId,
    );
  }

  Future<void> _syncWalletBackupRequirement() async {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final isSignedIn =
        Provider.of<ProfileProvider>(context, listen: false).isSignedIn;
    final prefs = await SharedPreferences.getInstance();
    final walletAddress = await _resolveWalletForBackupCheck(prefs: prefs);
    final normalizedWalletAddress = (walletAddress ?? '').trim();
    _flowScopeKey = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: normalizedWalletAddress,
      // Onboarding-record scope key, not an identity source.
      userId: (prefs.getString('user_id') ?? '').trim(),
    );
    if (!_walletBackupOnboardingEnabled ||
        !AppConfig.web3Enabled ||
        !AppConfig.allowsDestination(AppDestination.wallet)) {
      _walletBackupStatus = const WalletBackupStatusSnapshot.noWallet();
      _requiresWalletBackupStep = false;
      return;
    }
    if (normalizedWalletAddress.isEmpty) {
      _walletBackupStatus = const WalletBackupStatusSnapshot.noWallet();
      _requiresWalletBackupStep = false;
      return;
    }
    _walletBackupStatus = await WalletBackupStatusResolver.resolve(
      walletProvider: walletProvider,
      isSignedIn: isSignedIn,
      walletAddress: normalizedWalletAddress,
      refreshRemote: true,
    );
    _requiresWalletBackupStep = !_hasAllRequiredWalletBackups;
  }

  void _showSnack(
    String message, {
    KubusSnackBarTone tone = KubusSnackBarTone.neutral,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(message)),
      tone: tone,
    );
  }

  bool _sessionMatchesPendingVerificationEmail() {
    if (!_pendingEmailVerification) return true;
    final pending = (_pendingVerificationEmail ?? '').trim().toLowerCase();
    if (pending.isEmpty) return false;
    final sessionEmail = _currentSessionEmailLower();
    if (sessionEmail.isEmpty) return false;
    return sessionEmail == pending;
  }

  Future<void> _syncWalletSessionIntoProviders({
    String? preferredWalletAddress,
    Object? userId,
    bool loadProfile = true,
  }) async {
    if (!AppConfig.web3Enabled ||
        !AppConfig.allowsDestination(AppDestination.wallet)) {
      return;
    }
    final sessionWallet = (preferredWalletAddress ?? '').trim().isNotEmpty
        ? (preferredWalletAddress ?? '').trim()
        : _currentSessionWalletAddress();
    if (sessionWallet.isEmpty) return;

    final providers = WalletSessionSyncProvidersPayload(
      walletProvider: Provider.of<WalletProvider>(context, listen: false),
      profileProvider: Provider.of<ProfileProvider>(context, listen: false),
      chatProvider: Provider.of<ChatProvider>(context, listen: false),
    );
    await const WalletSessionSyncService().bindAuthenticatedWallet(
      providers: providers,
      walletAddress: sessionWallet,
      userId: userId,
      loadProfile: loadProfile,
    );
    await _syncWalletBackupRequirement();
  }

  String _cleanProfileValue(Object? value) {
    return (value ?? '').toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Map<String, dynamic> _userFromAuthPayload(Map<String, dynamic> payload) {
    final data = (payload['data'] as Map<String, dynamic>?) ?? payload;
    return (data['user'] as Map<String, dynamic>?) ?? data;
  }

  Future<void> _handleEmbeddedEmailCredentialsCaptured(
    String email,
    String password,
  ) async {
    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty || password.isEmpty) return;
    _capturedVerificationEmail = normalizedEmail;
    _capturedVerificationPassword = password;
  }

  Future<void> _handleEmbeddedEmailRegistrationCaptured(
    AuthEmailRegistrationCapture capture,
  ) async {
    final data = capture.response?['data'] ?? capture.response;
    _verificationMailNotSent =
        data is Map && data['emailVerificationSent'] == false;
    final email = capture.email.trim();
    if (email.isNotEmpty) {
      _setPendingEmailVerification(email);
    }

    final backendUsername =
        _cleanProfileValue(capture.backendUsername).replaceFirst(
      RegExp(r'^@+'),
      '',
    );
    final typedUsername =
        _cleanProfileValue(capture.typedUsername).replaceFirst(
      RegExp(r'^@+'),
      '',
    );
    final existingDraftUsername =
        _cleanProfileValue(_localProfileDraft['username']).replaceFirst(
      RegExp(r'^@+'),
      '',
    );
    final providerUsername = _cleanProfileValue(
      Provider.of<ProfileProvider>(context, listen: false)
          .heldProfile
          ?.username,
    ).replaceFirst(RegExp(r'^@+'), '');
    final resolvedUsername = <String>[
      backendUsername,
      typedUsername,
      existingDraftUsername,
      providerUsername,
    ].firstWhere((value) => value.isNotEmpty, orElse: () => '');

    final resolvedDisplayName = _cleanProfileValue(capture.displayName);
    final walletAddress = _cleanProfileValue(capture.walletAddress);

    _localProfileDraft = <String, String>{
      ..._localProfileDraft,
      if (resolvedUsername.isNotEmpty) 'username': resolvedUsername,
      if (resolvedDisplayName.isNotEmpty) 'displayName': resolvedDisplayName,
    };
    if (walletAddress.isNotEmpty) {
      BackendApiService().setPreferredWalletAddress(walletAddress);
    }
    await _persistLocalDrafts();
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _mergeProfileDraftFromCurrentUserIfMissing() async {
    final user =
        Provider.of<ProfileProvider>(context, listen: false).heldProfile;
    if (user == null) return;
    final currentUsername =
        _cleanProfileValue(user.username).replaceFirst(RegExp(r'^@+'), '');
    final currentDisplayName = _cleanProfileValue(user.displayName);
    var changed = false;
    final existingUsername = _cleanProfileValue(_localProfileDraft['username']);
    final existingDisplayName =
        _cleanProfileValue(_localProfileDraft['displayName']);
    if (existingUsername.isEmpty && currentUsername.isNotEmpty) {
      _localProfileDraft = <String, String>{
        ..._localProfileDraft,
        'username': currentUsername,
      };
      changed = true;
    }
    if (existingDisplayName.isEmpty && currentDisplayName.isNotEmpty) {
      _localProfileDraft = <String, String>{
        ..._localProfileDraft,
        'displayName': currentDisplayName,
      };
      changed = true;
    }
    if (changed) {
      await _persistLocalDrafts();
    }
  }

  Future<void> _mergeProfileDraftFromAuthPayloadIfMissing(
    Map<String, dynamic> payload,
  ) async {
    final user = _userFromAuthPayload(payload);
    final username = _cleanProfileValue(user['username']).replaceFirst(
      RegExp(r'^@+'),
      '',
    );
    final displayName = _cleanProfileValue(
      user['displayName'] ?? user['display_name'],
    );
    var changed = false;
    if (_cleanProfileValue(_localProfileDraft['username']).isEmpty &&
        username.isNotEmpty) {
      _localProfileDraft = <String, String>{
        ..._localProfileDraft,
        'username': username,
      };
      changed = true;
    }
    if (_cleanProfileValue(_localProfileDraft['displayName']).isEmpty &&
        displayName.isNotEmpty) {
      _localProfileDraft = <String, String>{
        ..._localProfileDraft,
        'displayName': displayName,
      };
      changed = true;
    }
    if (changed) {
      await _persistLocalDrafts();
    }
  }

  Future<void> _syncSessionProvidersAndProfile({
    Map<String, dynamic>? authPayload,
    String? preferredWalletAddress,
  }) async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    await BackendApiService()
        .restoreExistingSession(allowRefresh: false)
        .timeout(const Duration(seconds: 3));
    if (!mounted) return;
    final user = authPayload == null ? null : _userFromAuthPayload(authPayload);
    final payloadWallet =
        _cleanProfileValue(user?['walletAddress'] ?? user?['wallet_address']);
    await _syncWalletSessionIntoProviders(
      preferredWalletAddress: preferredWalletAddress ??
          (payloadWallet.isEmpty ? null : payloadWallet),
      userId: user?['id'],
      loadProfile: false,
    ).timeout(const Duration(seconds: 8));
    if (!mounted) return;
    await _syncWalletBackupRequirement();
    try {
      await profileProvider
          .loadAuthenticatedProfile()
          .timeout(const Duration(seconds: 6));
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'OnboardingFlowScreen._syncSessionProvidersAndProfile authenticated profile refresh failed: $error',
        );
      }
    }
    await _mergeProfileDraftFromCurrentUserIfMissing();
    _refreshAuthDerivedSteps();
  }

  void _showVerificationSnack(
    String message, {
    KubusSnackBarTone tone = KubusSnackBarTone.neutral,
  }) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showKubusSnackBar(
      SnackBar(content: Text(message)),
      tone: tone,
    );
  }

  List<_OnboardingStep> _buildSteps() {
    switch (_branch) {
      case _OnboardingBranch.none:
        return const <_OnboardingStep>[
          _OnboardingStep.welcome,
        ];
      case _OnboardingBranch.guest:
        return const <_OnboardingStep>[
          _OnboardingStep.guestPermissions,
          _OnboardingStep.done,
        ];
      case _OnboardingBranch.account:
        final scope = _scope;
        if (scope != null) return _buildScopedAccountSteps(scope);
        return <_OnboardingStep>[
          _OnboardingStep.account,
          if (_verificationRequired) _OnboardingStep.verifyEmail,
          _OnboardingStep.role,
          _OnboardingStep.profile,
          if (_accountRequiresWalletSetup) _OnboardingStep.walletConnect,
          // Optional "Secure your wallet" recommendation. Inserted exactly once
          // after wallet setup when there is a wallet / generated wallet shell
          // and something is still worth recommending. It is non-blocking: the
          // user can continue ("Do this later") without revealing the recovery
          // phrase, creating an encrypted backup, or adding a passkey. Backup
          // status and creation also remain available later in WalletHome and
          // wallet security settings.
          //
          // The legacy `_OnboardingStep.walletBackup` step is intentionally
          // NEVER inserted here — it is retained in the enum (with its handler
          // `_handleWalletBackupStep`) only so older saved progress that
          // recorded it migrates forward safely. Bootstrap promotes a completed
          // / deferred `walletBackup` to `walletBackupIntro`, and
          // `_refreshAuthDerivedSteps` prunes any entry no longer in `_steps`.
          if (_shouldOfferWalletBackupIntro) _OnboardingStep.walletBackupIntro,
          if (_requiresVerificationStep) _OnboardingStep.verification,
          _OnboardingStep.accountPermissions,
          _OnboardingStep.done,
        ];
    }
  }

  /// The account journey for one named capability: the account (and its email
  /// verification) plus only what the originating action needs. Capabilities
  /// the account already has are omitted, and there is no permissions or
  /// celebratory "done" step: the journey ends, and the visitor returns to the
  /// origin, as soon as the last required step is complete.
  List<_OnboardingStep> _buildScopedAccountSteps(
    ProtectedActionRequirements scope,
  ) {
    ProfileProvider? profile;
    try {
      profile = Provider.of<ProfileProvider>(context, listen: false);
    } catch (_) {
      profile = null;
    }
    final roleMissing = profile == null ||
        !profile.isSignedIn ||
        !profile.hasHydratedProfile ||
        profile.needsStructuredRoleSelection;
    final user = profile?.heldProfile;
    final profileMissing = profile == null ||
        !profile.isSignedIn ||
        !profile.hasHydratedProfile ||
        user == null ||
        user.displayName.trim().isEmpty;
    return <_OnboardingStep>[
      _OnboardingStep.account,
      if (_verificationRequired) _OnboardingStep.verifyEmail,
      if (scope.requiresRole && roleMissing) _OnboardingStep.role,
      if (scope.requiresProfile && profileMissing) _OnboardingStep.profile,
      if (_accountRequiresWalletSetup) _OnboardingStep.walletConnect,
      if (scope.requiresWallet && _shouldOfferWalletBackupIntro)
        _OnboardingStep.walletBackupIntro,
    ];
  }

  /// A scoped journey is over once the visitor has an account and every step
  /// it asked for is complete or deliberately put off. The structured journey
  /// (no scope) keeps its explicit finish step.
  void _finishScopedFlowIfSatisfied() {
    if (!mounted || _scope == null || _isFinishingOnboarding) return;
    if (_isInitializing ||
        _steps.isEmpty ||
        !Provider.of<ProfileProvider>(context, listen: false).isSignedIn) {
      return;
    }
    if (_verificationRequired) return;
    final satisfied = _steps.every(
      (step) => _completed.contains(step) || _deferred.contains(step),
    );
    if (!satisfied) return;
    unawaited(_finishOnboarding(reason: 'capability_scope_complete'));
  }

  bool get _verificationRequired =>
      _pendingEmailVerification &&
      (_pendingVerificationEmail ?? '').trim().isNotEmpty;

  bool _isPermissionRelatedStep(_OnboardingStep step) {
    return step == _OnboardingStep.guestPermissions ||
        step == _OnboardingStep.accountPermissions;
  }

  bool _isStatusBlocked(PermissionStatus status) =>
      status.isPermanentlyDenied || status.isRestricted;

  Future<PermissionStatus> _safePermissionStatus(Permission permission) async {
    try {
      return await permission.status;
    } catch (_) {
      return PermissionStatus.denied;
    }
  }

  Future<List<PermissionStatus>> _locationStatuses() async {
    if (kIsWeb) {
      return <PermissionStatus>[
        await _safePermissionStatus(Permission.location),
      ];
    }
    return <PermissionStatus>[
      await _safePermissionStatus(Permission.locationWhenInUse),
      await _safePermissionStatus(Permission.location),
    ];
  }

  Future<bool> _isLocationPermissionGranted() async {
    if (kIsWeb) {
      if (_webLocationGrantedOverride) return true;
      try {
        final permission = await Geolocator.checkPermission();
        final granted = permission == LocationPermission.whileInUse ||
            permission == LocationPermission.always;
        if (granted) _webLocationGrantedOverride = true;
        if (granted) return true;
      } catch (_) {}

      // Fallback: keep UI accurate if Geolocator.checkPermission() is stale on
      // some browsers by consulting permission_handler as a secondary signal.
      final status = await _safePermissionStatus(Permission.location);
      if (status.isGranted) {
        _webLocationGrantedOverride = true;
        return true;
      }
      return false;
    }
    final statuses = await _locationStatuses();
    return statuses.any((status) => status.isGranted);
  }

  Future<bool> _isLocationPermissionBlocked() async {
    if (kIsWeb) {
      try {
        final permission = await Geolocator.checkPermission();
        // On web, a user "deny" is effectively sticky until changed in browser
        // site settings; treat both denied and deniedForever as blocked.
        return permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever;
      } catch (_) {
        final status = await _safePermissionStatus(Permission.location);
        return _isStatusBlocked(status);
      }
    }
    final statuses = await _locationStatuses();
    if (statuses.any((status) => status.isGranted)) return false;
    return statuses.any(_isStatusBlocked);
  }

  Future<bool> _isNotificationPermissionGranted() async {
    if (kIsWeb) {
      try {
        return await isWebNotificationPermissionGranted();
      } catch (_) {
        return false;
      }
    }

    final handlerGranted =
        (await _safePermissionStatus(Permission.notification)).isGranted;
    if (handlerGranted) return true;

    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('notification_permission_granted') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _isPermissionBlocked(Permission permission) async {
    if (permission == Permission.location) {
      return _isLocationPermissionBlocked();
    }
    if (permission == Permission.notification) {
      if (await _isNotificationPermissionGranted()) return false;
      if (kIsWeb) {
        // On web, browser won't re-prompt after a deny; treat that as blocked
        // and guide the user to site settings.
        return webNotificationPermissionStateNow() == 'denied';
      }
      return _isStatusBlocked(
        await _safePermissionStatus(Permission.notification),
      );
    }
    if (permission == Permission.camera) {
      if (kIsWeb) return false;
      return _isStatusBlocked(await _safePermissionStatus(Permission.camera));
    }
    return false;
  }

  bool _isPermissionGrantedFor(Permission permission) {
    if (permission == Permission.location) {
      return _locationEnabled;
    }
    if (permission == Permission.notification) {
      return _notificationEnabled;
    }
    if (permission == Permission.camera) {
      return _cameraEnabled;
    }
    return false;
  }

  Future<void> _loadPermissionStatuses() async {
    final requestEpoch = ++_permissionStatusEpoch;
    var locationEnabled = false;
    var notificationEnabled = false;
    var cameraEnabled = false;
    try {
      locationEnabled = await _isLocationPermissionGranted();
    } catch (_) {}

    if (kIsWeb) {
      notificationEnabled = await _isNotificationPermissionGranted();
      cameraEnabled = true;
    } else {
      try {
        notificationEnabled = await _isNotificationPermissionGranted();
      } catch (_) {
        notificationEnabled = false;
      }
      try {
        final camera = await Permission.camera.status;
        cameraEnabled = camera.isGranted;
      } catch (_) {
        cameraEnabled = false;
      }
    }

    if (!mounted || requestEpoch != _permissionStatusEpoch) return;
    setState(() {
      _locationEnabled = locationEnabled;
      _notificationEnabled = notificationEnabled;
      _cameraEnabled = cameraEnabled;
    });
  }

  _OnboardingStep? _stepFromId(String raw) {
    final normalized = AuthOnboardingService.normalizeStepId(raw);
    for (final step in _steps) {
      if (_stepId(step) == normalized) {
        return step;
      }
    }
    return null;
  }

  String _stepId(_OnboardingStep step) => step.name;

  _OnboardingStage _stageForStep(_OnboardingStep step) {
    switch (step) {
      case _OnboardingStep.welcome:
        return _OnboardingStage.welcome;
      case _OnboardingStep.account:
      case _OnboardingStep.verifyEmail:
        return _OnboardingStage.account;
      case _OnboardingStep.role:
      case _OnboardingStep.profile:
        return _OnboardingStage.profile;
      case _OnboardingStep.walletConnect:
        return _OnboardingStage.wallet;
      case _OnboardingStep.walletBackupIntro:
      case _OnboardingStep.walletBackup:
        return _OnboardingStage.secure;
      case _OnboardingStep.guestPermissions:
      case _OnboardingStep.verification:
      case _OnboardingStep.accountPermissions:
      case _OnboardingStep.done:
        return _OnboardingStage.enter;
    }
  }

  /// Stages present in the current flow, in step order, deduplicated.
  List<_OnboardingStage> get _visibleStages {
    final stages = <_OnboardingStage>[];
    for (final step in _steps) {
      final stage = _stageForStep(step);
      if (stages.isEmpty || stages.last != stage) {
        stages.add(stage);
      }
    }
    return stages;
  }

  String _stageLabel(AppLocalizations l10n, _OnboardingStage stage) {
    switch (stage) {
      case _OnboardingStage.welcome:
        return l10n.onboardingStageWelcome;
      case _OnboardingStage.account:
        return l10n.onboardingStageAccount;
      case _OnboardingStage.profile:
        return l10n.onboardingStageProfile;
      case _OnboardingStage.wallet:
        return l10n.onboardingStageWallet;
      case _OnboardingStage.secure:
        return l10n.onboardingStageSecure;
      case _OnboardingStage.enter:
        return l10n.onboardingStageEnter;
    }
  }

  IconData _stageIcon(_OnboardingStage stage) {
    switch (stage) {
      case _OnboardingStage.welcome:
        return Icons.explore_outlined;
      case _OnboardingStage.account:
        return Icons.person_add_alt_1_outlined;
      case _OnboardingStage.profile:
        return Icons.badge_outlined;
      case _OnboardingStage.wallet:
        return Icons.account_balance_wallet_outlined;
      case _OnboardingStage.secure:
        return Icons.shield_outlined;
      case _OnboardingStage.enter:
        return Icons.rocket_launch_outlined;
    }
  }

  bool _stageCompleted(_OnboardingStage stage) {
    final stageSteps =
        _steps.where((step) => _stageForStep(step) == stage).toList();
    if (stageSteps.isEmpty) return false;
    return stageSteps.every(_completed.contains);
  }

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  Future<void> _persistProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final flowScopeKey =
        _flowScopeKey ?? await _resolveFlowScopeKey(prefs: prefs);
    _flowScopeKey = flowScopeKey;
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: _flowVersion,
      completedSteps: _completed.map(_stepId).toSet(),
      deferredSteps: _deferred.map(_stepId).toSet(),
      flowScopeKey: flowScopeKey,
    );
  }

  int _nextIncompleteIndex() {
    final index = _steps.indexWhere((step) => !_completed.contains(step));
    return index == -1 ? _steps.length - 1 : index;
  }

  void _setAuthBusy(bool busy) {
    if (mounted && busy != _authBusy) setState(() => _authBusy = busy);
  }

  Future<void> _goBackStep() async {
    if (!mounted || _authBusy || _primaryActionInFlight || _currentIndex <= 0) {
      return;
    }
    setState(() {
      _currentIndex = (_currentIndex - 1).clamp(0, _steps.length - 1);
    });
    _syncStepSideEffects();
  }

  void _startVerificationPollingIfNeeded({bool restartWindow = false}) {
    if (_steps.isEmpty) return;
    final pendingEmail = (_pendingVerificationEmail ?? '').trim();
    final shouldPoll =
        _currentStep == _OnboardingStep.verifyEmail && pendingEmail.isNotEmpty;
    if (!shouldPoll) {
      _verificationPollTimer?.cancel();
      _verificationPollTimer = null;
      _verificationPollStartedAt = null;
      return;
    }
    if (restartWindow || _verificationPollStartedAt == null) {
      _verificationPollStartedAt = DateTime.now();
    }
    if (_verificationPollTimer != null) return;

    _verificationPollTimer = Timer.periodic(
      _verificationPollInterval,
      (_) {
        final startedAt = _verificationPollStartedAt;
        if (startedAt != null &&
            DateTime.now().difference(startedAt) >
                _verificationPollMaxDuration) {
          _logVerificationRefresh('poll timeout reached; stopping timer');
          _verificationPollTimer?.cancel();
          _verificationPollTimer = null;
          return;
        }
        unawaited(_pollVerificationStatus(trigger: 'poll'));
      },
    );
    unawaited(_pollVerificationStatus(trigger: 'step_enter'));
  }

  Future<void> _pollVerificationStatus({required String trigger}) async {
    if (_verificationPollInFlight || !mounted) return;
    final email = (_pendingVerificationEmail ?? '').trim();
    if (email.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;

    _logVerificationRefresh('refresh start trigger=$trigger');
    setState(() {
      _verificationPollInFlight = true;
    });
    try {
      final status =
          await BackendApiService().getEmailVerificationStatus(email: email);
      final verified = status['verified'] == true;
      _logVerificationRefresh(
        'refresh result trigger=$trigger verified=$verified',
      );

      if (!mounted) return;
      if (_emailVerifiedConfirmed != verified) {
        setState(() {
          _emailVerifiedConfirmed = verified;
        });
      }

      if (!verified) {
        _finishSignInPromptShown = false;
        _verifiedSigningInMessageShown = false;
        return;
      }

      if (_autoAdvancingVerification) return;

      if (!_sessionMatchesPendingVerificationEmail()) {
        final pendingEmail = (_pendingVerificationEmail ?? '').trim();
        final capturedEmail = (_capturedVerificationEmail ?? '').trim();
        final canUseCapturedCredentials = pendingEmail.isNotEmpty &&
            (_capturedVerificationPassword ?? '').isNotEmpty &&
            capturedEmail.toLowerCase() == pendingEmail.toLowerCase();
        if (canUseCapturedCredentials && !_autoAdvancingVerification) {
          setState(() {
            _autoAdvancingVerification = true;
          });
          try {
            await _confirmVerificationAndContinue();
          } finally {
            if (mounted) {
              setState(() {
                _autoAdvancingVerification = false;
              });
            } else {
              _autoAdvancingVerification = false;
            }
          }
        } else {
          _verificationPollTimer?.cancel();
          _verificationPollTimer = null;
          _verificationPollStartedAt = null;
          if (!_finishSignInPromptShown) {
            _finishSignInPromptShown = true;
            _showVerificationSnack(
              l10n.onboardingFlowVerifySignInPrompt,
              tone: KubusSnackBarTone.warning,
            );
          }
        }
        return;
      }

      if (!_verifiedSigningInMessageShown) {
        _verifiedSigningInMessageShown = true;
        _showVerificationSnack(
          l10n.onboardingFlowVerifySigningIn,
          tone: KubusSnackBarTone.neutral,
        );
      }

      if (!mounted) return;
      setState(() {
        _autoAdvancingVerification = true;
      });
      try {
        await _confirmVerificationAndContinue();
      } finally {
        if (mounted) {
          setState(() {
            _autoAdvancingVerification = false;
          });
        } else {
          _autoAdvancingVerification = false;
        }
      }
    } catch (e) {
      _logVerificationRefresh('refresh failed trigger=$trigger error=$e');
      // Quietly retry on next tick/resume/manual action.
    } finally {
      if (mounted) {
        setState(() {
          _verificationPollInFlight = false;
        });
      } else {
        _verificationPollInFlight = false;
      }
    }
  }

  Future<void> _syncLocalProfileDraftToBackendIfPossible() async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final wallet = (profileProvider.heldProfile?.walletAddress ?? '').trim();
    if (wallet.isEmpty) return;

    final displayName = (_localProfileDraft['displayName'] ?? '').trim();
    final username = (_localProfileDraft['username'] ?? '').trim();
    final bio = (_localProfileDraft['bio'] ?? '').trim();
    final avatar = (_localProfileDraft['avatar'] ?? '').trim();

    final twitter = (_localProfileDraft['twitter'] ?? '').trim();
    final instagram = (_localProfileDraft['instagram'] ?? '').trim();
    final website = (_localProfileDraft['website'] ?? '').trim();
    final social = <String, String>{
      if (twitter.isNotEmpty) 'twitter': twitter,
      if (instagram.isNotEmpty) 'instagram': instagram,
      if (website.isNotEmpty) 'website': website,
    };

    final fieldOfWorkRaw = (_localProfileDraft['fieldOfWork'] ?? '').trim();
    final fieldOfWork = fieldOfWorkRaw
        .split(',')
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty)
        .toList(growable: false);
    final yearsActive =
        int.tryParse((_localProfileDraft['yearsActive'] ?? '').trim());
    final persona = _selectedPersona;

    await profileProvider.saveProfile(
      walletAddress: wallet,
      displayName: displayName.isEmpty ? null : displayName,
      username: username.isEmpty ? null : username,
      bio: bio.isEmpty ? null : bio,
      avatar: avatar.isEmpty ? null : avatar,
      social: social.isEmpty ? null : social,
      fieldOfWork: fieldOfWork.isEmpty ? null : fieldOfWork,
      yearsActive: yearsActive,
    );

    if (persona != null) {
      await profileProvider.setUserPersona(persona);
    }

    await _flushPendingAvatarUploadIfPossible();
  }

  /// Re-reads the account's verification standing from the server when the
  /// step is shown, so a request decided meanwhile is reflected immediately.
  Future<void> _syncVerificationStateIfNeeded() async {
    if (!_requiresVerificationStep ||
        _currentStep != _OnboardingStep.verification) {
      return;
    }
    await Provider.of<AccountVerificationProvider>(context, listen: false)
        .refresh();
  }

  /// Applies as an artist through the account-owned application API (the same
  /// call for every account, with or without a wallet). Institutions use the
  /// claim / request panel, so for them this only moves on. An application that
  /// is already pending or approved is never sent a second time.
  Future<void> _submitVerification() async {
    final l10n = AppLocalizations.of(context)!;
    final persona = _effectivePersona;
    final verification =
        Provider.of<AccountVerificationProvider>(context, listen: false);

    if (persona == UserPersona.institution) {
      await _markCompleted(_OnboardingStep.verification);
      return;
    }

    if (verification.isArtist ||
        verification.artistStatus == ArtistVerificationStatus.pending) {
      await _markCompleted(_OnboardingStep.verification);
      return;
    }

    final draft = _verificationDraft;
    final portfolio =
        normalizeArtistPortfolioUrl(draft?.portfolioUrl ?? '') ?? '';
    if (persona != UserPersona.creator ||
        draft == null ||
        !draft.isSubmittable ||
        portfolio.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(l10n.onboardingFlowDaoReviewCompleteFormError),
          ),
          tone: KubusSnackBarTone.warning,
        );
      }
      return;
    }

    ArtistApplicationSummary? sent;
    try {
      sent = await verification.submitArtistApplication(
        portfolioUrl: portfolio,
        medium: draft.medium,
        statement: draft.statement,
      );
    } on BackendApiRequestException catch (error) {
      // 409: an application already exists. Show its real state and move on.
      if (error.statusCode == 409) {
        await verification.refresh();
        if (mounted) await _markCompleted(_OnboardingStep.verification);
        return;
      }
    } catch (_) {
      sent = null;
    }

    if (sent == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.verificationSubmitFailed)),
          tone: KubusSnackBarTone.error,
        );
      }
      return;
    }

    if (!mounted) return;
    await _persistLocalDrafts();
    await _markCompleted(_OnboardingStep.verification);
  }

  void _refreshAuthDerivedSteps() {
    _steps = _buildSteps();
    if (!_requiresVerificationStep) {
      _verificationDraft = null;
    }
    _completed.removeWhere(
      (step) => !_steps.contains(step) && step != _OnboardingStep.verifyEmail,
    );
    _deferred.removeWhere((step) => !_steps.contains(step));
    if (_currentIndex >= _steps.length) {
      _currentIndex = _steps.isEmpty ? 0 : (_steps.length - 1);
    }
  }

  Future<void> _markCompleted(_OnboardingStep step) async {
    _completed.add(step);
    _deferred.remove(step);
    await _persistProgress();
    if (mounted) {
      setState(() {
        _refreshAuthDerivedSteps();
        _currentIndex = _nextIncompleteIndex();
      });
      _syncStepSideEffects();
      _finishScopedFlowIfSatisfied();
    }
  }

  Future<void> _deferCurrentStep() async {
    final step = _currentStep;
    if (step == _OnboardingStep.guestPermissions ||
        step == _OnboardingStep.accountPermissions) {
      await _markCompleted(step);
      return;
    }
    if (step == _OnboardingStep.verifyEmail) {
      _showSnack(
        AppLocalizations.of(context)!.authVerifyEmailStatusPending,
        tone: KubusSnackBarTone.neutral,
      );
      return;
    }

    _deferred.add(step);
    await _persistProgress();

    final next = _steps.indexWhere(
      (s) => !_completed.contains(s) && !_deferred.contains(s) && s != step,
    );
    if (!mounted) return;
    setState(() {
      _refreshAuthDerivedSteps();
      _currentIndex = next == -1 ? _steps.length - 1 : next;
    });
    _syncStepSideEffects();
    _finishScopedFlowIfSatisfied();
  }

  void _syncStepSideEffects() {
    if (_lastSideEffectStep != _currentStep) {
      FocusManager.instance.primaryFocus?.unfocus();
      _lastSideEffectStep = _currentStep;
    }
    _startVerificationPollingIfNeeded();
    if (_currentStep == _OnboardingStep.verification) {
      unawaited(_syncVerificationStateIfNeeded());
    }
  }

  Future<void> _selectGuestBranch() async {
    setState(() {
      _branch = _OnboardingBranch.guest;
      _steps = _buildSteps();
      _currentIndex = 0;
    });
    await _persistProgress();
  }

  Future<void> _selectAccountBranch() async {
    await _syncWalletBackupRequirement();
    setState(() {
      _branch = _OnboardingBranch.account;
      _steps = _buildSteps();
      _currentIndex = 0;
    });
    await _persistProgress();
  }

  Future<void> _requestPermission(Permission permission) async {
    if (_isRequestingPermission) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _isRequestingPermission = true;
    });

    try {
      if (permission == Permission.notification) {
        if (kIsWeb) {
          // Must be requested directly from a user gesture on web.
          try {
            if (webNotificationPermissionStateNow() == 'denied') {
              _showPermissionSettingsDialog(permission);
            } else {
              await requestWebNotificationPermission();
            }
          } catch (_) {}
        } else {
          try {
            await Permission.notification.request();
          } catch (_) {}
          try {
            await PushNotificationService().requestPermission();
          } catch (_) {}
        }
      } else if (kIsWeb && permission == Permission.camera) {
        // Camera permission is not requested from the web onboarding flow.
      } else if (permission == Permission.location) {
        final result = await GeolocatorWalkingLocationService.shared
            .acquireLiveFix(requestPermission: true);
        if (kIsWeb && result.isAvailable) {
          _webLocationGrantedOverride = true;
        }
      } else {
        try {
          await permission.request();
        } catch (_) {}
      }

      await _loadPermissionStatuses();
      if (!mounted) return;

      final granted = _isPermissionGrantedFor(permission);
      if (granted) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              l10n.permissionsPermissionGrantedToast(
                _permissionLabel(l10n, permission),
              ),
            ),
          ),
          tone: KubusSnackBarTone.success,
        );
      }

      final blocked = granted ? false : await _isPermissionBlocked(permission);
      if (!mounted) return;

      setState(() {
        _permissionHint = blocked
            ? l10n.permissionsOpenSettingsDialogContent(
                _permissionLabel(l10n, permission),
              )
            : null;
      });

      if (blocked) {
        _showPermissionSettingsDialog(permission);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRequestingPermission = false;
        });
      } else {
        _isRequestingPermission = false;
      }
    }
  }

  String _permissionLabel(AppLocalizations l10n, Permission permission) {
    if (permission == Permission.location) {
      return l10n.onboardingFlowPermissionLocation;
    }
    if (permission == Permission.notification) {
      return l10n.onboardingFlowPermissionNotifications;
    }
    if (permission == Permission.camera) {
      return l10n.onboardingFlowPermissionCamera;
    }
    return 'permission';
  }

  void _showPermissionSettingsDialog(Permission permission) {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surface,
        title: Text(
          l10n.permissionsPermissionRequiredTitle,
          style: Theme.of(dialogContext).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        content: Text(
          l10n.permissionsOpenSettingsDialogContent(
            _permissionLabel(l10n, permission),
          ),
          style: Theme.of(dialogContext).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.commonCancel),
          ),
          if (!kIsWeb)
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                unawaited(openAppSettings());
              },
              child: Text(l10n.permissionsOpenSettings),
            )
          else
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.commonOk),
            ),
        ],
      ),
    );
  }

  Future<void> _saveInlineProfile({
    required String displayName,
    required String username,
    required String bio,
    required String? avatar,
    required String website,
    required String fieldOfWork,
    required String yearsActive,
  }) async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final wallet = profileProvider.heldProfile?.walletAddress;
    _localProfileDraft = <String, String>{
      'displayName': displayName.trim(),
      'username': username.trim(),
      'bio': bio.trim(),
      'avatar': (avatar ?? '').trim(),
      'website': website.trim(),
      'fieldOfWork': fieldOfWork.trim(),
      'yearsActive': yearsActive.trim(),
    };
    _verificationDraft =
        _normalizeVerificationDraftForPersona(_effectivePersona);
    await _persistLocalDrafts();

    if (wallet != null && wallet.trim().isNotEmpty) {
      final specialties = fieldOfWork
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toList(growable: false);
      await profileProvider.saveProfile(
        walletAddress: wallet,
        displayName: displayName.trim().isEmpty ? null : displayName.trim(),
        username: username.trim().isEmpty ? null : username.trim(),
        bio: bio.trim().isEmpty ? null : bio.trim(),
        avatar: (avatar ?? '').trim().isEmpty ? null : avatar?.trim(),
        social: website.trim().isEmpty
            ? null
            : <String, String>{'website': website.trim()},
        fieldOfWork: specialties.isEmpty ? null : specialties,
        yearsActive: int.tryParse(yearsActive.trim()),
      );
      await _flushPendingAvatarUploadIfPossible();
    }

    // A staged avatar that failed to persist keeps the step open for retry.
    if (!mounted || _pendingAvatarBytes != null) return;
    await _markCompleted(_OnboardingStep.profile);
  }

  Future<void> _handleEmbeddedRegistrationSuccess(
    Map<String, dynamic> payload,
  ) async {
    await _mergeProfileDraftFromAuthPayloadIfMissing(payload);
    await _syncSessionProvidersAndProfile(authPayload: payload);
    await OnboardingStateService.clearGoogleOnboardingRegistrationGuard();
    if (!mounted) return;
    await _syncWalletBackupRequirement();
    _refreshAuthDerivedSteps();
    await _syncLocalProfileDraftToBackendIfPossible();
    await _flushPendingAvatarUploadIfPossible();
    // A staged avatar that failed to persist keeps the step open for retry.
    if (!mounted || _pendingAvatarBytes != null) return;
    if (_steps.contains(_OnboardingStep.account)) {
      await _markCompleted(_OnboardingStep.account);
    } else {
      setState(() {});
    }
  }

  Future<void> _handleEmbeddedVerificationRequired(String email) async {
    _setPendingEmailVerification(email);
    await _persistLocalDrafts();
    _refreshAuthDerivedSteps();
    if (!mounted) return;
    if (_steps.contains(_OnboardingStep.account)) {
      await _markCompleted(_OnboardingStep.account);
      await _jumpToVerifyStep();
    } else {
      setState(() {});
    }
  }

  Future<void> _handleEmbeddedEmailRegistrationAttempted(String email) async {
    if (!mounted) return;
    setState(() {
      _setPendingEmailVerification(email);
    });
    await _persistLocalDrafts();
    _syncStepSideEffects();
  }

  Future<void> _handleEmbeddedSignInNeedsVerification(String email) async {
    await _setPendingVerificationAndRoute(
      email,
      completeAccountStep: false,
    );
  }

  Future<void> _setPendingVerificationAndRoute(
    String email, {
    required bool completeAccountStep,
  }) async {
    _setPendingEmailVerification(email);
    await _persistLocalDrafts();
    _refreshAuthDerivedSteps();
    await _jumpToVerifyStep();
    if (completeAccountStep && _steps.contains(_OnboardingStep.account)) {
      await _markCompleted(_OnboardingStep.account);
    }
  }

  Future<void> _handleEmbeddedSignInSuccess(
      Map<String, dynamic> payload) async {
    final l10n = AppLocalizations.of(context)!;
    final data = (payload['data'] as Map<String, dynamic>?) ?? payload;
    final user = (data['user'] as Map<String, dynamic>?) ?? data;
    final signedInEmail = (user['email'] ?? '').toString().trim();
    final signedInWallet =
        (user['walletAddress'] ?? user['wallet_address'] ?? '')
            .toString()
            .trim();

    // Use OnboardingEmbeddedAuthService to validate email state.
    final authDecision = OnboardingEmbeddedAuthService.decide(
      signedInEmail: signedInEmail,
      pendingVerificationEmail: _pendingVerificationEmail,
    );

    // If email validation failed, block and stay in onboarding.
    if (!authDecision.canProceed) {
      _finishSignInPromptShown = false;
      if (authDecision.isEmailMismatch) {
        _showVerificationSnack(
          l10n.onboardingFlowVerificationDifferentAccountWarning(
              authDecision.normalizedPendingEmail ?? ''),
          tone: KubusSnackBarTone.warning,
        );
      } else if (authDecision.isMissingEmail) {
        _showVerificationSnack(
          l10n.onboardingFlowVerifySessionMismatch,
          tone: KubusSnackBarTone.warning,
        );
      }
      _refreshAuthDerivedSteps();
      await _persistLocalDrafts();
      if (mounted) {
        await _jumpToVerifyStep();
      }
      return;
    }

    // Email validation passed; proceed with auth step completion.
    var shouldPersistDrafts = false;
    if (authDecision.normalizedPendingEmail != null) {
      // Pending email matched; clear verification state.
      if (_steps.contains(_OnboardingStep.verifyEmail)) {
        _completed.add(_OnboardingStep.verifyEmail);
        _deferred.remove(_OnboardingStep.verifyEmail);
      }
      _clearPendingEmailVerificationState();
      shouldPersistDrafts = true;
    }

    await _mergeProfileDraftFromAuthPayloadIfMissing(payload);
    await _syncSessionProvidersAndProfile(
      authPayload: payload,
      preferredWalletAddress: signedInWallet.isEmpty ? null : signedInWallet,
    );
    if (!mounted) return;
    if (shouldPersistDrafts) {
      await _persistLocalDrafts();
    }
    await _syncLocalProfileDraftToBackendIfPossible();
    await _flushPendingAvatarUploadIfPossible();
    // A staged avatar that failed to persist keeps the step open for retry.
    if (!mounted || _pendingAvatarBytes != null) return;
    await _markCompleted(_OnboardingStep.account);
  }

  Future<void> _stageAvatarForLaterUpload({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    _pendingAvatarBytes = bytes;
    _pendingAvatarFileName = fileName;
    _pendingAvatarMimeType = mimeType;
  }

  /// Uploads any staged avatar bytes and persists the resulting URL.
  ///
  /// Returns the final displayable (resolved) avatar URL when an upload+save
  /// succeeds, or `null` when there is nothing staged / the upload fails. The
  /// staged bytes are only cleared after a successful upload so a failure can
  /// still be retried later in the flow.
  Future<String?> _flushPendingAvatarUploadIfPossible() async {
    final bytes = _pendingAvatarBytes;
    final fileName = (_pendingAvatarFileName ?? '').trim();
    if (bytes == null || fileName.isEmpty) return null;

    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    // Any signed-in account may set its avatar; the wallet is optional.
    if (profileProvider.heldProfile == null) return null;
    final wallet = (profileProvider.heldProfile?.walletAddress ?? '').trim();

    try {
      final uploadedUrl = await profileProvider.uploadAvatarBytes(
        fileBytes: bytes,
        fileName: fileName,
        walletAddress: wallet,
        mimeType: _pendingAvatarMimeType,
      );
      final resolvedUrl = uploadedUrl.trim();
      if (resolvedUrl.isEmpty) return null;

      final saved = await profileProvider.saveProfile(
        walletAddress: wallet,
        avatar: resolvedUrl,
      );
      if (!saved) {
        // saveProfile reports backend failures by returning false. Keep the
        // staged bytes so the step can retry instead of pinning the avatar
        // only in memory.
        _reportStagedAvatarSaveFailed();
        return null;
      }

      _localProfileDraft = <String, String>{
        ..._localProfileDraft,
        'avatar': resolvedUrl,
      };
      await _persistLocalDrafts();

      _pendingAvatarBytes = null;
      _pendingAvatarFileName = null;
      _pendingAvatarMimeType = null;
      return resolvedUrl;
    } catch (_) {
      // Keep staged avatar for retry after auth/session settles.
      _reportStagedAvatarSaveFailed();
      return null;
    }
  }

  /// Shows the existing avatar error copy when a staged avatar could not be
  /// persisted. The bytes stay staged so the step can be retried.
  void _reportStagedAvatarSaveFailed() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(l10n.messagesUpdateAvatarFailedToast)),
      tone: KubusSnackBarTone.error,
    );
  }

  /// Ensures the authenticated profile state carries a displayable avatar before
  /// the main shell mounts, so an avatar picked during onboarding shows
  /// immediately without a manual refresh.
  ///
  /// [uploadedAvatarUrl] is the URL produced by the most recent flush (may be
  /// `null` if the avatar was already flushed earlier in the flow). We rehydrate
  /// the profile from the backend, then — only if the reload surfaces no avatar
  /// — fall back to the best known uploaded URL so a brief backend lag right
  /// after upload cannot leave the shell without an avatar.
  Future<void> _ensureAvatarHydratedForMainShell(
    ProfileProvider profileProvider,
    String? uploadedAvatarUrl,
  ) async {
    // Best known displayable avatar before we rehydrate: the freshly uploaded
    // URL, then the in-memory profile, then the persisted local draft.
    final fallbackAvatar = <String>[
      (uploadedAvatarUrl ?? '').trim(),
      (profileProvider.heldProfile?.avatar ?? '').trim(),
      (_localProfileDraft['avatar'] ?? '').trim(),
    ].firstWhere((value) => value.isNotEmpty, orElse: () => '');

    final wallet = (profileProvider.heldProfile?.walletAddress ?? '').trim();
    try {
      await profileProvider
          .loadAuthenticatedProfile()
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      if (wallet.isNotEmpty) {
        try {
          await profileProvider
              .loadProfile(wallet)
              .timeout(const Duration(seconds: 6));
        } catch (_) {
          // Keep onboarding completion resilient if hydration is unavailable.
        }
      }
    }

    if (fallbackAvatar.isEmpty) return;
    final current = profileProvider.heldProfile;
    if (current == null) return;
    if (current.avatar.trim().isEmpty) {
      // Reload produced no avatar; pin the uploaded URL so it renders now. This
      // also emits a profile-updated event for any listening shell widgets.
      profileProvider.setCurrentUser(current.copyWith(avatar: fallbackAvatar));
    }
  }

  Future<void> _confirmVerificationAndContinue() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    if (_verificationConfirmInFlight) return;

    setState(() {
      _verificationConfirmInFlight = true;
    });

    try {
      _refreshAuthDerivedSteps();
      final hadVerifyEmailStep = _steps.contains(_OnboardingStep.verifyEmail);

      if (_verificationRequired) {
        var verified = _emailVerifiedConfirmed;
        var sessionSyncedAfterCapturedLogin = false;
        final emailToCheck = (_pendingVerificationEmail ?? '').trim();
        if (emailToCheck.isNotEmpty) {
          try {
            final status = await BackendApiService()
                .getEmailVerificationStatus(email: emailToCheck);
            verified = status['verified'] == true;
            if (mounted && _emailVerifiedConfirmed != verified) {
              setState(() {
                _emailVerifiedConfirmed = verified;
              });
            } else {
              _emailVerifiedConfirmed = verified;
            }
          } catch (_) {
            // Keep local confirmation state when backend is temporarily unavailable.
          }
        }

        if (!verified) {
          if (!mounted) return;
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.authVerifyEmailSignInHint)),
            tone: KubusSnackBarTone.warning,
          );
          return;
        }

        if (!_sessionMatchesPendingVerificationEmail()) {
          final pendingEmail = (_pendingVerificationEmail ?? '').trim();
          final capturedEmail = (_capturedVerificationEmail ?? '').trim();
          final capturedPassword = _capturedVerificationPassword ?? '';
          final canUseCapturedCredentials = pendingEmail.isNotEmpty &&
              capturedPassword.isNotEmpty &&
              capturedEmail.toLowerCase() == pendingEmail.toLowerCase();

          if (canUseCapturedCredentials) {
            if (!_verifiedSigningInMessageShown) {
              _verifiedSigningInMessageShown = true;
              messenger.showKubusSnackBar(
                SnackBar(content: Text(l10n.onboardingFlowVerifySigningIn)),
                tone: KubusSnackBarTone.neutral,
              );
            }
            try {
              final loginPayload = await BackendApiService()
                  .loginWithEmail(
                    email: pendingEmail,
                    password: capturedPassword,
                  )
                  .timeout(const Duration(seconds: 12));
              await _mergeProfileDraftFromAuthPayloadIfMissing(loginPayload);
              await _syncSessionProvidersAndProfile(authPayload: loginPayload);
              if (!mounted) return;
              sessionSyncedAfterCapturedLogin = true;
            } catch (error, stackTrace) {
              if (kDebugMode) {
                debugPrint(
                  'OnboardingFlowScreen._confirmVerificationAndContinue captured login failed: $error\n$stackTrace',
                );
              }
              _finishSignInPromptShown = true;
              messenger.showKubusSnackBar(
                SnackBar(content: Text(l10n.onboardingFlowVerifySignInPrompt)),
                tone: KubusSnackBarTone.warning,
              );
              return;
            }
          } else {
            _finishSignInPromptShown = true;
            messenger.showKubusSnackBar(
              SnackBar(
                content: Text(l10n.onboardingFlowVerifySignInPrompt),
              ),
              tone: KubusSnackBarTone.warning,
            );
            return;
          }
        }

        if (!_verifiedSigningInMessageShown) {
          _verifiedSigningInMessageShown = true;
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.onboardingFlowVerifySigningIn)),
            tone: KubusSnackBarTone.neutral,
          );
        }

        if (!sessionSyncedAfterCapturedLogin) {
          await _syncSessionProvidersAndProfile();
          if (!mounted) return;
        }

        if (!_sessionMatchesPendingVerificationEmail()) {
          messenger.showKubusSnackBar(
            SnackBar(
              content: Text(l10n.onboardingFlowVerifySessionMismatch),
            ),
            tone: KubusSnackBarTone.error,
          );
          return;
        }

        _clearPendingEmailVerificationState();
        await _persistLocalDrafts();
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.onboardingFlowVerifySignedInSuccess),
          ),
          tone: KubusSnackBarTone.success,
        );
      }

      if (!mounted) return;

      if (hadVerifyEmailStep || _steps.contains(_OnboardingStep.verifyEmail)) {
        _completed.add(_OnboardingStep.verifyEmail);
        _deferred.remove(_OnboardingStep.verifyEmail);
        await _persistProgress();
      }

      if (!mounted) return;
      setState(() {
        _refreshAuthDerivedSteps();
        _currentIndex = _nextIncompleteIndex();
      });
      _syncStepSideEffects();
      _finishScopedFlowIfSatisfied();
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint(
            'OnboardingFlowScreen._confirmVerificationAndContinue failed: $error\n$stackTrace');
      }
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) {
        setState(() {
          _verificationConfirmInFlight = false;
        });
      } else {
        _verificationConfirmInFlight = false;
      }
    }
  }

  Future<void> _jumpToVerifyStep() async {
    await _jumpToStepIfPresent(_OnboardingStep.verifyEmail);
  }

  Future<void> _handleManualVerificationRefresh() async {
    _startVerificationPollingIfNeeded(restartWindow: true);
    await _pollVerificationStatus(trigger: 'manual');
  }

  Future<void> _jumpToStepIfPresent(_OnboardingStep step) async {
    final target = _steps.indexOf(step);
    if (target < 0 || !mounted) return;
    setState(() {
      _currentIndex = target;
    });
    _syncStepSideEffects();
  }

  Future<void> _applyPersonaSelection(UserPersona persona) async {
    if (_personaSelectionInFlight != null) return;
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _selectedPersona = persona;
      _personaSelectionInFlight = persona;
      _verificationDraft = _normalizeVerificationDraftForPersona(persona);
    });
    try {
      await _persistLocalDrafts();
      final currentUser = profileProvider.heldProfile;
      final wallet = (currentUser?.walletAddress ?? '').trim();
      final accountKey = currentUser?.accountId ?? '';
      // A walletless (email/Google) account has no wallet but still has an
      // account id. Its role is saved against that id. A session with neither
      // (a guest walking the flow) keeps the choice in the local draft only,
      // exactly as before, and continues.
      if (wallet.isNotEmpty || accountKey.isNotEmpty) {
        await profileProvider
            .setUserPersona(
              persona,
              persistToBackend: true,
              throwOnBackendFailure: true,
            )
            .timeout(const Duration(seconds: 8));
      }
      if (wallet.isNotEmpty) {
        try {
          await profileProvider.loadProfile(wallet).timeout(
                const Duration(seconds: 6),
              );
        } catch (error) {
          if (kDebugMode) {
            debugPrint(
              'OnboardingFlowScreen._applyPersonaSelection profile refresh failed: $error',
            );
          }
        }
      }
      if (!mounted) return;
      await _markCompleted(_OnboardingStep.role);
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint(
          'OnboardingFlowScreen._applyPersonaSelection failed: $error\n$stackTrace',
        );
      }
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.onboardingFlowRoleSaveFailed)),
        tone: KubusSnackBarTone.error,
      );
      setState(() {
        _selectedPersona = persona;
        _verificationDraft = _normalizeVerificationDraftForPersona(persona);
      });
    } finally {
      if (mounted) {
        setState(() {
          _personaSelectionInFlight = null;
        });
      } else {
        _personaSelectionInFlight = null;
      }
    }
  }

  Future<void> _handleWalletBackupStep() async {
    final recoveryPhraseBackedUp = await _openMnemonicRevealFlow();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (recoveryPhraseBackedUp) {
      if (await _completeWalletBackupStepsIfReady()) {
        return;
      }
      await _jumpToStepIfPresent(_OnboardingStep.walletBackupIntro);
      return;
    }
    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.onboardingFlowWalletBackupContinueHint)),
      tone: KubusSnackBarTone.neutral,
    );
  }

  Future<void> _handleWalletConnectLinked(String walletAddress) async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final expectedUserId = profileProvider.heldProfile?.accountId ?? '';

    // Reaching this callback means AccountWalletLinkService already bound the
    // wallet AND verified through /api/profiles/me that the signed-in account
    // owns it — it throws (and this callback never runs) otherwise. So the
    // link is authoritative here.
    //
    // The refresh below is a best-effort convenience + a final consistency
    // guard. A transient failure to reload the profile (e.g. a post-bind read
    // that briefly 401s on a busy/HA backend) must NEVER strand a correctly
    // linked wallet on the WalletConnect step. We therefore only block
    // completion when the profile actually reloads AND positively reports a
    // different account or a different/missing wallet.
    var profileReloaded = false;
    try {
      await profileProvider
          .loadAuthenticatedProfile()
          .timeout(const Duration(seconds: 6));
      profileReloaded = true;
    } catch (error) {
      debugPrint(
        'OnboardingFlow: post-link profile refresh failed (non-fatal, link '
        'already verified): $error',
      );
    }

    try {
      await _syncWalletBackupRequirement();
    } catch (error) {
      debugPrint(
        'OnboardingFlow: wallet backup sync after link failed (non-fatal): '
        '$error',
      );
    }
    _refreshAuthDerivedSteps();
    if (!mounted) return;

    if (profileReloaded && profileProvider.hasHydratedProfile) {
      final linkedWallet =
          (profileProvider.heldProfile?.walletAddress ?? '').trim();
      final reloadedUserId = profileProvider.heldProfile?.accountId ?? '';
      final userIdStable = expectedUserId.isEmpty ||
          reloadedUserId.isEmpty ||
          reloadedUserId == expectedUserId;
      final walletMatches = linkedWallet.isNotEmpty &&
          WalletUtils.equals(linkedWallet, walletAddress);
      if (!walletMatches || !userIdStable) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.connectWalletWalletConnectFailedToast)),
          tone: KubusSnackBarTone.error,
        );
        return;
      }
    }

    // Verified link (by the link service) — complete the step regardless of a
    // transient profile-refresh hiccup.
    await OnboardingStateService.clearAccountLinkGuard();
    await _markCompleted(_OnboardingStep.walletConnect);
  }

  Future<bool> _openMnemonicRevealFlow() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (!_walletBackupOnboardingEnabled) {
      return true;
    }
    final walletAddress = await _resolveWalletForBackupCheck();
    if (!mounted) return false;

    if ((walletAddress ?? '').isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.onboardingFlowWalletBackupNoWallet)),
        tone: KubusSnackBarTone.warning,
      );
      return false;
    }

    final completed = await showKubusDialog<bool>(
      closesWithAccount: true,
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(KubusSpacing.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: LiquidGlassCard(
              padding: const EdgeInsets.all(KubusSpacing.lg),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      l10n.mnemonicRevealTitle,
                      style: KubusTextStyles.sectionTitle,
                    ),
                    const SizedBox(height: KubusSpacing.md),
                    MnemonicRevealContent(
                      embedded: true,
                      onCompleted: () => Navigator.of(dialogContext).pop(true),
                      onClose: () => Navigator.of(dialogContext).pop(false),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!mounted) return false;
    await _syncWalletBackupRequirement();
    _refreshAuthDerivedSteps();
    return !_walletBackupStatus.mnemonicBackupRequired || completed == true;
  }

  Future<void> _handleWalletBackupIntroRevealPhrase() async {
    // Voluntary action: refresh status and update the step's done states.
    // Never auto-advances — the user stays on the optional step and continues
    // with the bottom action when ready.
    await _openMnemonicRevealFlow();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _handleWalletBackupIntroCreateEncryptedBackup() async {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final recoveryPassword = await showWalletBackupPasswordPrompt(
      context: context,
      title: l10n.onboardingFlowWalletBackupCreateEncryptedTitle,
      description: l10n.onboardingFlowWalletBackupCreateEncryptedDescription,
      confirm: true,
      actionLabel: l10n.onboardingFlowWalletBackupCreateEncryptedAction,
    );
    if (!mounted || recoveryPassword == null) return;

    try {
      final definition = await walletProvider.createEncryptedWalletBackup(
        recoveryPassword: recoveryPassword,
      );
      if (definition == null) return;
      await _syncWalletBackupRequirement();
      _refreshAuthDerivedSteps();
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.onboardingFlowWalletBackupEncryptedSaved),
        ),
        tone: KubusSnackBarTone.success,
      );
      // Voluntary action: refresh status only; the user continues via the
      // bottom action. No auto-advance / gate.
      setState(() {});
    } catch (error) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(error.toString())),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<void> _handleWalletBackupIntroAddPasskey() async {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final nickname = await showWalletBackupTextPrompt(
      context: context,
      title: l10n.onboardingFlowWalletBackupPasskeyDialogTitle,
      label: l10n.onboardingFlowWalletBackupPasskeyDialogLabel,
      description: l10n.onboardingFlowWalletBackupPasskeyDialogDescription,
      initialValue: l10n.onboardingFlowWalletBackupPasskeyDialogDefaultName,
      actionLabel: l10n.onboardingFlowWalletBackupPasskeyDialogAction,
    );
    if (!mounted || nickname == null) return;

    try {
      final passkey = await walletProvider.enrollEncryptedWalletBackupPasskey(
        nickname: nickname,
      );
      if (passkey == null) return;
      await _syncWalletBackupRequirement();
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.onboardingFlowWalletBackupPasskeyAdded(
              passkey.nickname ?? passkey.credentialId,
            ),
          ),
        ),
        tone: KubusSnackBarTone.success,
      );
      setState(() {});
    } catch (error) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(error.toString())),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<bool> _completeWalletBackupStepsIfReady() async {
    if (!_walletBackupOnboardingEnabled || !_hasAllRequiredWalletBackups) {
      return false;
    }

    _completed.add(_OnboardingStep.walletBackupIntro);
    _completed.add(_OnboardingStep.walletBackup);
    _deferred.remove(_OnboardingStep.walletBackupIntro);
    _deferred.remove(_OnboardingStep.walletBackup);
    await _persistProgress();
    if (!mounted) return true;
    setState(() {
      _refreshAuthDerivedSteps();
      _currentIndex = _nextIncompleteIndex();
    });
    _syncStepSideEffects();
    return true;
  }

  Future<void> _finishOnboarding({String reason = 'step_flow_complete'}) async {
    if (_isFinishingOnboarding) return;
    setState(() => _isFinishingOnboarding = true);

    try {
      final profileProvider =
          Provider.of<ProfileProvider>(context, listen: false);
      final api = BackendApiService();
      _clearPendingEmailVerificationState();
      await _persistLocalDrafts();
      await api.restoreExistingSession(allowRefresh: false);
      await _syncWalletSessionIntoProviders();
      _refreshAuthDerivedSteps();

      if (!profileProvider.isSignedIn) {
        final authToken = (api.getAuthToken() ?? '').trim();
        if (authToken.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          final storedWallet = AppConfig.web3Enabled
              ? (_currentSessionWalletAddress().isNotEmpty
                  ? _currentSessionWalletAddress()
                  : StoredWalletAddress.read(prefs,
                          const <String>['wallet_address', 'walletAddress']) ??
                      '')
              : '';
          if (storedWallet.isNotEmpty) {
            try {
              await profileProvider
                  .loadProfile(storedWallet)
                  .timeout(const Duration(seconds: 6));
            } catch (_) {
              // Keep onboarding completion resilient even when profile hydration
              // is temporarily unavailable.
            }
            _refreshAuthDerivedSteps();
          }
        }
      }

      if (profileProvider.isSignedIn) {
        await _syncLocalProfileDraftToBackendIfPossible();
        final uploadedAvatarUrl = await _flushPendingAvatarUploadIfPossible();
        if (!mounted) return;
        // Rehydrate the profile (and pin the uploaded avatar if needed) so the
        // main shell renders the onboarding-selected avatar immediately.
        await _ensureAvatarHydratedForMainShell(
          profileProvider,
          uploadedAvatarUrl,
        );
        if (!mounted) return;
      }

      await _persistLocalDrafts();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('has_seen_permissions', true);
      await OnboardingStateService.markCompleted(
        prefs: prefs,
        authOnboardingScopeKey: _flowScopeKey,
      );
      await _persistProgress();
      unawaited(TelemetryService().trackOnboardingComplete(reason: reason));

      if (!mounted) return;
      _navigateToCompletion();
    } finally {
      if (mounted) {
        setState(() => _isFinishingOnboarding = false);
      }
    }
  }

  Future<void> _skipForNow() async {
    if (_isSkippingFlow || _authBusy) return;
    _refreshAuthDerivedSteps();
    setState(() => _isSkippingFlow = true);

    try {
      _clearPendingEmailVerificationState();
      await _persistLocalDrafts();
      final prefs = await SharedPreferences.getInstance();
      await OnboardingStateService.markCompleted(
        prefs: prefs,
        authOnboardingScopeKey: _flowScopeKey,
      );
      await _persistProgress();
      unawaited(
        TelemetryService().trackOnboardingComplete(reason: 'skip_for_now'),
      );

      if (!mounted) return;
      _navigateToCompletion();
    } finally {
      if (mounted) {
        setState(() => _isSkippingFlow = false);
      }
    }
  }

  Future<void> _onPrimaryAction() async {
    if (_primaryActionInFlight) return;
    _primaryActionInFlight = true;
    try {
      await _performPrimaryAction();
    } finally {
      _primaryActionInFlight = false;
    }
  }

  Future<void> _performPrimaryAction() async {
    switch (_currentStep) {
      case _OnboardingStep.welcome:
        return;
      case _OnboardingStep.guestPermissions:
        await _markCompleted(_OnboardingStep.guestPermissions);
        return;
      case _OnboardingStep.account:
        if (Provider.of<ProfileProvider>(context, listen: false).isSignedIn) {
          await _markCompleted(_OnboardingStep.account);
        } else {
          await _deferCurrentStep();
        }
        return;
      case _OnboardingStep.verifyEmail:
        await _confirmVerificationAndContinue();
        return;
      case _OnboardingStep.role:
        if (_personaSelectionInFlight != null) {
          _showVerificationSnack(
            AppLocalizations.of(context)!.onboardingFlowRoleSaving,
            tone: KubusSnackBarTone.neutral,
          );
          return;
        }
        final persona = _selectedPersona ?? _trustedProviderPersona;
        if (persona != null && !_completed.contains(_OnboardingStep.role)) {
          await _applyPersonaSelection(persona);
          return;
        }
        _showVerificationSnack(
          AppLocalizations.of(context)!.onboardingFlowRoleRequiredHint,
          tone: KubusSnackBarTone.warning,
        );
        return;
      case _OnboardingStep.profile:
        if (_completed.contains(_OnboardingStep.profile)) {
          await _markCompleted(_OnboardingStep.profile);
        } else {
          await _deferCurrentStep();
        }
        return;
      case _OnboardingStep.walletConnect:
        _showVerificationSnack(
          AppLocalizations.of(context)!.connectWalletChooseDescription,
          tone: KubusSnackBarTone.neutral,
        );
        return;
      case _OnboardingStep.walletBackupIntro:
        // Optional, non-blocking: continuing acknowledges the recommendation
        // and proceeds whether or not backups were completed. Voluntary backup
        // actions live inside the step card itself.
        await _markCompleted(_OnboardingStep.walletBackupIntro);
        return;
      case _OnboardingStep.walletBackup:
        // Legacy step — never inserted into `_steps`, retained only for resume
        // safety. Kept here so a stale current-step value stays handled.
        await _handleWalletBackupStep();
        return;
      case _OnboardingStep.verification:
        if (_completed.contains(_OnboardingStep.verification)) {
          await _markCompleted(_OnboardingStep.verification);
        } else {
          await _deferCurrentStep();
        }
        return;
      case _OnboardingStep.accountPermissions:
        await _markCompleted(_OnboardingStep.accountPermissions);
        return;
      case _OnboardingStep.done:
        await _finishOnboarding();
        return;
    }
  }

  /// Light header: small logo, contextual "Step x of y · Stage" label, the
  /// auth entry controls, and a quiet skip action. No card, no gradient box —
  /// the step content owns the page.
  Widget _buildHeader(
    AppLocalizations l10n,
    ColorScheme scheme, {
    bool compact = false,
  }) {
    final stages = _visibleStages;
    final currentStage = _stageForStep(_currentStep);
    final stageIndex = stages.indexOf(currentStage);
    final safeStageIndex = stageIndex < 0 ? 0 : stageIndex;
    final showProgressLabel = stages.length > 1;

    final skipButton = TextButton(
      onPressed: _isSkippingFlow || _authBusy ? null : _skipForNow,
      style: TextButton.styleFrom(
        foregroundColor: scheme.onSurface.withValues(alpha: 0.75),
        padding: const EdgeInsets.symmetric(
          horizontal: KubusSpacing.sm,
          vertical: 6,
        ),
        minimumSize: const Size(44, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
      child: Text(
        l10n.commonSkip,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.78),
              fontWeight: FontWeight.w600,
              // R64. Ink, not blue: it stands on the step's gradient.
              decoration: _isSkippingFlow || _authBusy
                  ? TextDecoration.none
                  : TextDecoration.underline,
            ),
      ),
    );

    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: compact ? KubusSpacing.xs : KubusSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AppLogo(
            width: compact ? 26 : 30,
            height: compact ? 26 : 30,
          ),
          const SizedBox(width: KubusSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _stageLabel(l10n, currentStage),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                ),
                if (showProgressLabel)
                  Text(
                    l10n.onboardingStageProgress(
                      safeStageIndex + 1,
                      stages.length,
                    ),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.62),
                          fontWeight: FontWeight.w500,
                        ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: KubusSpacing.sm),
          const AuthEntryControls(compact: true),
          const SizedBox(width: KubusSpacing.xs),
          skipButton,
        ],
      ),
    );
  }

  /// Minimal stage dots: one dot per user-facing stage, the active stage
  /// stretched into a short line. Internal steps are intentionally not
  /// exposed here.
  Widget _buildProgress(ColorScheme scheme) {
    final stages = _visibleStages;
    if (stages.length <= 1) return const SizedBox.shrink();
    final currentStage = _stageForStep(_currentStep);
    final palette = _paletteForStep(_currentStep);
    final duration =
        _reduceMotion ? Duration.zero : const Duration(milliseconds: 220);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < stages.length; i++) ...[
          if (i > 0) const SizedBox(width: KubusSpacing.xs),
          AnimatedContainer(
            duration: duration,
            curve: Curves.easeOut,
            width: stages[i] == currentStage ? 26 : 7,
            height: 7,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: stages[i] == currentStage
                  ? palette.accent
                  : _stageCompleted(stages[i])
                      ? palette.accent.withValues(alpha: 0.55)
                      : scheme.onSurface.withValues(alpha: 0.18),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStepCard(AppLocalizations l10n, ColorScheme scheme) {
    final step = _currentStep;
    final palette = _paletteForStep(step);

    Widget content;
    switch (step) {
      case _OnboardingStep.welcome:
        content = const SizedBox.shrink();
        break;
      case _OnboardingStep.guestPermissions:
        content = _PermissionsStep(
          title: l10n.onboardingFlowPermissionsTitle,
          body: l10n.onboardingFlowPermissionsBody,
          hint: _permissionHint,
          locationEnabled: _locationEnabled,
          cameraEnabled: _cameraEnabled,
          notificationEnabled: _notificationEnabled,
          onRequestLocation: () => _requestPermission(Permission.location),
          onRequestCamera: () => _requestPermission(Permission.camera),
          onRequestNotification: () =>
              _requestPermission(Permission.notification),
        );
        break;
      case _OnboardingStep.account:
        final currentProfile =
            Provider.of<ProfileProvider>(context, listen: false).heldProfile;
        content = _AccountStep(
          title: l10n.onboardingFlowAccountTitle,
          body: _accountBody(l10n),
          verifyHint: l10n.onboardingFlowAccountVerifyHint,
          profileDisplayName: (_localProfileDraft['displayName'] ??
                  currentProfile?.displayName ??
                  '')
              .trim(),
          onAuthCompleted: _handleEmbeddedRegistrationSuccess,
          onEmailRegistrationAttempted:
              _handleEmbeddedEmailRegistrationAttempted,
          onEmailRegistrationCaptured: _handleEmbeddedEmailRegistrationCaptured,
          onEmailCredentialsCaptured: _handleEmbeddedEmailCredentialsCaptured,
          onVerificationRequired: _handleEmbeddedVerificationRequired,
          onSignInSuccess: _handleEmbeddedSignInSuccess,
          onSignInNeedsVerification: _handleEmbeddedSignInNeedsVerification,
          onBusyChanged: _setAuthBusy,
          preferredAuthMethod: _pendingPreferredAuthMethod,
          onPreferredAuthMethodConsumed: () {
            if (_pendingPreferredAuthMethod == null) return;
            setState(() => _pendingPreferredAuthMethod = null);
          },
        );
        break;
      case _OnboardingStep.verifyEmail:
        content = _VerifyEmailStep(
          title: l10n.onboardingFlowVerifyLastTitle,
          body: _verificationMailNotSent
              ? l10n.authVerifyEmailNotSent
              : l10n.onboardingFlowVerifyLastBody,
          email: _pendingVerificationEmail,
          isVerified: _emailVerifiedConfirmed,
          isSignedIn: Provider.of<ProfileProvider>(context).isSignedIn,
          requiresFinishSignIn: _verificationRequired &&
              _emailVerifiedConfirmed &&
              !_sessionMatchesPendingVerificationEmail(),
          isRefreshingVerification: _verificationPollInFlight ||
              _verificationConfirmInFlight ||
              _autoAdvancingVerification,
          onRefreshVerification: _handleManualVerificationRefresh,
          onAuthSuccess: _handleEmbeddedSignInSuccess,
          onVerificationRequired: _handleEmbeddedSignInNeedsVerification,
          onBusyChanged: _setAuthBusy,
          onResent: () => setState(() => _verificationMailNotSent = false),
        );
        break;
      case _OnboardingStep.role:
        final personaSelection = _selectedPersona ?? _trustedProviderPersona;
        content = _RoleStep(
          title: l10n.onboardingFlowRoleTitle,
          body: l10n.onboardingFlowRoleBody,
          selectedPersona: personaSelection,
          loadingPersona: _personaSelectionInFlight,
          enabled: _personaSelectionInFlight == null,
          onSelectPersona: _applyPersonaSelection,
        );
        break;
      case _OnboardingStep.profile:
        final user =
            Provider.of<ProfileProvider>(context, listen: false).heldProfile;
        content = _InlineProfileStep(
          title: l10n.onboardingFlowProfileTitle,
          body: l10n.onboardingFlowProfileBody,
          persona: _effectivePersona,
          initialDisplayName:
              (_localProfileDraft['displayName'] ?? user?.displayName ?? ''),
          initialUsername:
              (_localProfileDraft['username'] ?? user?.username ?? ''),
          initialBio: (user?.bio ?? _localProfileDraft['bio'] ?? ''),
          initialAvatarUrl:
              (user?.avatar ?? _localProfileDraft['avatar'] ?? ''),
          initialWebsite: _localProfileDraft['website'] ?? '',
          initialFieldOfWork: _localProfileDraft['fieldOfWork'] ?? '',
          initialYearsActive: _localProfileDraft['yearsActive'] ?? '',
          onSave: _saveInlineProfile,
          onAvatarStaged: _stageAvatarForLaterUpload,
        );
        break;
      case _OnboardingStep.walletConnect:
        // The step renders its own calm headline/copy; no extra title row.
        content = OnboardingWalletConnectStep(
          onWalletLinked: _handleWalletConnectLinked,
        );
        break;
      case _OnboardingStep.walletBackupIntro:
        content = _WalletBackupIntroStep(
          title: l10n.onboardingFlowWalletBackupIntroTitle,
          body: l10n.onboardingFlowWalletBackupIntroBody,
          web3Warning: l10n.onboardingFlowWalletBackupIntroWeb3Warning,
          secretWarning: l10n.onboardingFlowWalletBackupIntroSecretWarning,
          recoveryPhraseLabel:
              l10n.onboardingFlowWalletBackupIntroRecoveryPhraseLabel,
          recoveryPhraseBody:
              l10n.onboardingFlowWalletBackupIntroRecoveryPhraseBody,
          encryptedBackupLabel:
              l10n.onboardingFlowWalletBackupIntroEncryptedBackupLabel,
          encryptedBackupBody:
              l10n.onboardingFlowWalletBackupIntroEncryptedBackupBody,
          passkeyLabel: l10n.onboardingFlowWalletBackupIntroPasskeyLabel,
          passkeyBody: l10n.onboardingFlowWalletBackupIntroPasskeyBody,
          hasRecoveryPhraseBackup: _hasRecoveryPhraseBackup,
          hasEncryptedServerBackup:
              _walletBackupStatus.hasEncryptedServerBackup,
          hasPasskeyProtection: _walletBackupStatus.hasPasskeyProtection,
          showIncompleteBackupBanner: _hasPartialWalletBackupProgress,
          showPasskeyAction: _walletBackupStatus.hasEncryptedServerBackup &&
              kIsWeb &&
              AppConfig.isFeatureEnabled('walletBackupPasskeyWeb'),
          onRevealRecoveryPhrase: _handleWalletBackupIntroRevealPhrase,
          onCreateEncryptedBackup:
              _handleWalletBackupIntroCreateEncryptedBackup,
          onAddPasskey: _handleWalletBackupIntroAddPasskey,
        );
        break;
      case _OnboardingStep.walletBackup:
        content = _WalletBackupStep(
          title: l10n.onboardingFlowWalletBackupTitle,
          body: l10n.onboardingFlowWalletBackupBody,
          privacyWarning: l10n.onboardingFlowWalletBackupPrivacyWarning,
          lossWarning: l10n.onboardingFlowWalletBackupLossWarning,
          actionLabel: l10n.onboardingFlowWalletBackupAction,
          completed: _completed.contains(_OnboardingStep.walletBackup) ||
              !_requiresWalletBackupStep,
          onRevealMnemonic: _handleWalletBackupStep,
        );
        break;
      case _OnboardingStep.verification:
        content = _VerificationStep(
          title: l10n.verificationOnboardingTitle,
          body: _effectivePersona == UserPersona.institution
              ? l10n.verificationOnboardingInstitutionBody
              : l10n.verificationOnboardingArtistBody,
          persona: _effectivePersona,
          draft: _verificationDraft,
          onSaveDraft: (draft) async {
            _verificationDraft = draft;
            await _persistLocalDrafts();
            if (mounted) {
              setState(() {});
            }
          },
          onSubmit: _submitVerification,
        );
        break;
      case _OnboardingStep.accountPermissions:
        content = _PermissionsStep(
          title: l10n.onboardingFlowPermissionsTitle,
          body: l10n.onboardingFlowPermissionsBody,
          hint: _permissionHint,
          locationEnabled: _locationEnabled,
          cameraEnabled: _cameraEnabled,
          notificationEnabled: _notificationEnabled,
          onRequestLocation: () => _requestPermission(Permission.location),
          onRequestCamera: () => _requestPermission(Permission.camera),
          onRequestNotification: () =>
              _requestPermission(Permission.notification),
        );
        break;
      case _OnboardingStep.done:
        content = _DoneStep(
          title: l10n.onboardingFlowDoneTitle,
          body: l10n.onboardingFlowDoneBody,
        );
        break;
    }

    if (_isDesktop) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        padding: const EdgeInsets.fromLTRB(
          KubusSpacing.lg,
          KubusSpacing.lg,
          KubusSpacing.lg,
          KubusSpacing.lg,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KubusRadius.xl),
          color: scheme.surface.withValues(alpha: 0.12),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.14),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 3,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  colors: [palette.start, palette.accent, palette.end],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.sm,
        vertical: KubusSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 2,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(
                colors: [palette.start, palette.accent, palette.end],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: content,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions(AppLocalizations l10n, {required bool compact}) {
    if (_currentStep == _OnboardingStep.account) {
      if (_currentIndex == 0) {
        return const SizedBox.shrink();
      }
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final backForeground = isDark
          ? Colors.white.withValues(alpha: 0.85)
          : Colors.white.withValues(alpha: 0.95);
      return Align(
        alignment: Alignment.center,
        child: TextButton(
          onPressed: _authBusy ? null : _goBackStep,
          style: TextButton.styleFrom(
            foregroundColor: backForeground,
            padding: const EdgeInsets.symmetric(
              horizontal: KubusSpacing.lg,
              vertical: KubusSpacing.sm,
            ),
            minimumSize: const Size(48, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(l10n.commonBack),
        ),
      );
    }

    if (_currentStep == _OnboardingStep.role ||
        _currentStep == _OnboardingStep.profile ||
        _currentStep == _OnboardingStep.walletConnect ||
        _currentStep == _OnboardingStep.walletBackup ||
        _currentStep == _OnboardingStep.verification) {
      if (_currentIndex == 0) {
        return const SizedBox.shrink();
      }
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final backForeground = isDark
          ? Colors.white.withValues(alpha: 0.85)
          : Colors.white.withValues(alpha: 0.95);
      return Align(
        alignment: Alignment.center,
        child: TextButton(
          onPressed: _authBusy ? null : _goBackStep,
          style: TextButton.styleFrom(
            foregroundColor: backForeground,
            padding: const EdgeInsets.symmetric(
              horizontal: KubusSpacing.lg,
              vertical: KubusSpacing.sm,
            ),
            minimumSize: const Size(48, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(l10n.commonBack),
        ),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Back button text: white to be readable against gradient background
    final backForeground = isDark
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.white.withValues(alpha: 0.95);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        KubusButton(
          onPressed:
              _isPrimaryActionEnabled && !_authBusy ? _onPrimaryAction : null,
          label: _primaryLabelForStep(l10n),
          isFullWidth: true,
        ),
        if (_currentIndex > 0)
          Padding(
            padding: EdgeInsets.only(top: compact ? 6 : 8),
            child: TextButton(
              onPressed: _authBusy ? null : _goBackStep,
              style: TextButton.styleFrom(
                foregroundColor: backForeground,
                padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpacing.lg,
                  vertical: KubusSpacing.sm,
                ),
                minimumSize: const Size(48, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(l10n.commonBack),
            ),
          ),
      ],
    );
  }

  /// Desktop stage rail: lists the user-facing stages only — internal steps
  /// stay hidden so the journey reads as a handful of calm moves.
  Widget _buildDesktopStepRail(AppLocalizations l10n, ColorScheme scheme) {
    final stages = _visibleStages;
    final currentStage = _stageForStep(_currentStep);
    final duration =
        _reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

    return Container(
      key: const Key('onboarding_desktop_step_rail'),
      width: 232,
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.sm,
        vertical: KubusSpacing.md,
      ),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(KubusRadius.lg),
        border: KubusBorders.onDark(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              KubusSpacing.xs,
              0,
              KubusSpacing.xs,
              KubusSpacing.md,
            ),
            child: Text(
              l10n.onboardingFlowTitle,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          for (var i = 0; i < stages.length; i++) ...[
            if (i > 0) const SizedBox(height: KubusSpacing.xs),
            Builder(builder: (context) {
              final stage = stages[i];
              final isActive = stage == currentStage;
              final isDone = !isActive && _stageCompleted(stage);
              final palette = _paletteForStep(_currentStep);
              return AnimatedContainer(
                duration: duration,
                padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpacing.sm,
                  vertical: KubusSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? palette.accent.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(KubusRadius.md),
                ),
                child: Row(
                  children: [
                    Icon(
                      isDone ? Icons.check_circle_outline : _stageIcon(stage),
                      size: 18,
                      color: isActive
                          ? Colors.white
                          : Colors.white.withValues(alpha: isDone ? 0.8 : 0.5),
                    ),
                    const SizedBox(width: KubusSpacing.sm),
                    Expanded(
                      child: Text(
                        _stageLabel(l10n, stage),
                        maxLines: 2,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: Colors.white.withValues(
                                alpha: isActive ? 0.98 : 0.66,
                              ),
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                            ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildWelcomeScreen(AppLocalizations l10n, ColorScheme scheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compactMobileHeight =
        !_isDesktop && MediaQuery.sizeOf(context).height < 700;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _isDesktop
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AppLogo(width: 46, height: 46),
                      const Spacer(),
                      const AuthEntryControls(compact: false),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const AppLogo(width: 38, height: 38),
                      const SizedBox(width: KubusSpacing.sm),
                      Expanded(
                        child: KubusFamilyBrandText(
                          l10n.onboardingWelcomeTitle,
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: scheme.onSurface,
                                    height: 1.05,
                                  ),
                        ),
                      ),
                      const SizedBox(width: KubusSpacing.sm),
                      const AuthEntryControls(compact: true),
                    ],
                  ),
            SizedBox(height: _isDesktop ? KubusSpacing.xl : KubusSpacing.md),
            Expanded(
              child: _isDesktop
                  ? Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 1120,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _WelcomeHeroColumn(
                                title: l10n.onboardingWelcomeTitle,
                                subtitle: l10n.onboardingWelcomeDescription,
                                details: [
                                  l10n.onboardingFlowWelcomeInfoAccount,
                                  l10n.onboardingFlowWelcomeInfoCreate,
                                  l10n.onboardingFlowWelcomeInfoFollow,
                                  l10n.onboardingFlowWelcomeInfoTime,
                                ],
                              ),
                            ),
                            const SizedBox(width: KubusSpacing.xl),
                            SizedBox(
                              width: 440,
                              child: _WelcomeDecisionPanel(
                                isDark: isDark,
                                scheme: scheme,
                                discoverTitle: l10n.commonDiscoverArt,
                                discoverBody:
                                    l10n.onboardingWelcomeDiscoverBody,
                                createTitle: l10n.commonCreateAccount,
                                createBody: _accountBody(l10n),
                                onSelectGuest: _selectGuestBranch,
                                onSelectAccount: _selectAccountBranch,
                                onSignIn: () {
                                  Navigator.of(context)
                                      .pushReplacementNamed('/sign-in');
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : compactMobileHeight
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.only(
                            bottom: KubusSpacing.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                l10n.onboardingWelcomeDescription,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: scheme.onSurface.withValues(
                                        alpha: 0.74,
                                      ),
                                      height: 1.45,
                                    ),
                              ),
                              const SizedBox(height: KubusSpacing.md),
                              _WelcomeDecisionPanel(
                                isDark: isDark,
                                scheme: scheme,
                                compact: true,
                                discoverTitle: l10n.commonDiscoverArt,
                                discoverBody:
                                    l10n.onboardingWelcomeDiscoverBody,
                                createTitle: l10n.commonCreateAccount,
                                createBody: _accountBody(l10n),
                                onSelectGuest: _selectGuestBranch,
                                onSelectAccount: _selectAccountBranch,
                                onSignIn: () {
                                  Navigator.of(context)
                                      .pushReplacementNamed('/sign-in');
                                },
                              ),
                            ],
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.onboardingWelcomeDescription,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: scheme.onSurface.withValues(
                                      alpha: 0.74,
                                    ),
                                    height: 1.45,
                                  ),
                            ),
                            const SizedBox(height: KubusSpacing.md),
                            Expanded(
                              child: _WelcomeDecisionPanel(
                                isDark: isDark,
                                scheme: scheme,
                                compact: true,
                                discoverTitle: l10n.commonDiscoverArt,
                                discoverBody:
                                    l10n.onboardingWelcomeDiscoverBody,
                                createTitle: l10n.commonCreateAccount,
                                createBody: _accountBody(l10n),
                                onSelectGuest: _selectGuestBranch,
                                onSelectAccount: _selectAccountBranch,
                                onSignIn: () {
                                  Navigator.of(context)
                                      .pushReplacementNamed('/sign-in');
                                },
                              ),
                            ),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopContent(AppLocalizations l10n, ColorScheme scheme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDesktopStepRail(l10n, scheme),
        const SizedBox(width: KubusSpacing.md),
        Expanded(child: _buildStepCard(l10n, scheme)),
      ],
    );
  }

  /// Subtle fade + slight upward slide between steps. Collapses to an
  /// instant switch when the platform requests reduced motion.
  Widget _animatedStepShell(Widget child) {
    final keyed = KeyedSubtree(
      key: ValueKey<_OnboardingStep>(_currentStep),
      child: child,
    );
    if (_reduceMotion) {
      return keyed;
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // Only the incoming step participates in layout and interaction.
          // Reattaching a rapidly revisited form beside its outgoing copy
          // shares controllers/focus nodes and exposes stale step actions.
          if (currentChild != null) currentChild,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.015),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: keyed,
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_authBusy,
        child: _buildFlow(context),
      );

  Widget _buildFlow(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final scheme = theme.colorScheme;
    final themeProvider = Provider.of<ThemeProvider>(context);
    final accent = themeProvider.accentColor;
    final stepPalette = _paletteForStep(_currentStep);
    final onboardingTheme = theme.copyWith(
      // R64: the flow sets its own button theme, so it says the look itself.
      textButtonTheme: TextButtonThemeData(
        style: authTextActionStyle(
          context,
          text: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ).merge(theme.textButtonTheme.style),
      ),
    );

    final bgStart = stepPalette.start.withValues(alpha: 0.76);
    final bgEnd = stepPalette.end.withValues(alpha: 0.68);
    final bgMid = Color.lerp(bgStart, bgEnd, 0.45) ?? bgEnd;
    final bgAccent =
        Color.lerp(stepPalette.accent, accent, 0.3)?.withValues(alpha: 0.58) ??
            accent.withValues(alpha: 0.58);
    final isWidgetTestBinding = WidgetsBinding.instance.runtimeType
        .toString()
        .contains('TestWidgetsFlutterBinding');

    if (_isInitializing) {
      return AnimatedGradientBackground(
        animate: !isWidgetTestBinding,
        colors: [bgStart, bgMid, bgEnd, bgStart],
        intensity: 0.3,
        child: Theme(
          data: onboardingTheme,
          child: const Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(child: InlineLoading(width: 40, height: 40)),
          ),
        ),
      );
    }

    return AnimatedGradientBackground(
      animate: !isWidgetTestBinding,
      colors: [bgStart, bgMid, bgAccent, bgEnd, bgStart],
      intensity: 0.3,
      child: Theme(
        data: onboardingTheme,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            child: KeyboardInsetPadding(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compactHeight =
                      !_isDesktop && constraints.maxHeight < 760;
                  final compactLayout = compactHeight;
                  final hideProgress =
                      !_isDesktop && constraints.maxHeight < 700;

                  if (_isWelcomePhase) {
                    return Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: _isDesktop
                            ? KubusSpacing.lg
                            : (compactLayout
                                ? KubusSpacing.sm
                                : KubusSpacing.md),
                        vertical: compactLayout ? 8 : 10,
                      ),
                      child: _buildWelcomeScreen(l10n, scheme),
                    );
                  }

                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: _isDesktop
                          ? KubusSpacing.lg
                          : (compactLayout ? KubusSpacing.sm : KubusSpacing.md),
                      vertical: compactLayout ? 8 : 10,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: _isDesktop ? 1280 : double.infinity,
                        ),
                        child: Column(
                          children: [
                            _buildHeader(
                              l10n,
                              scheme,
                              compact: compactLayout,
                            ),
                            SizedBox(
                              height: compactLayout
                                  ? KubusSpacing.xs
                                  : KubusSpacing.sm,
                            ),
                            if (!hideProgress) ...[
                              _buildProgress(scheme),
                              SizedBox(
                                height: compactLayout ? KubusSpacing.xs : 12,
                              ),
                            ],
                            Expanded(
                              child: Column(
                                children: [
                                  Expanded(
                                    child: _animatedStepShell(
                                      _isDesktop
                                          ? _buildDesktopContent(l10n, scheme)
                                          : _buildStepCard(l10n, scheme),
                                    ),
                                  ),
                                  SizedBox(
                                    height: compactLayout
                                        ? KubusSpacing.sm
                                        : KubusSpacing.md,
                                  ),
                                  _buildBottomActions(
                                    l10n,
                                    compact: compactLayout,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _primaryLabelForStep(AppLocalizations l10n) {
    switch (_currentStep) {
      case _OnboardingStep.welcome:
      case _OnboardingStep.guestPermissions:
      case _OnboardingStep.account:
      case _OnboardingStep.role:
      case _OnboardingStep.profile:
      case _OnboardingStep.walletConnect:
      case _OnboardingStep.walletBackupIntro:
      case _OnboardingStep.verification:
      case _OnboardingStep.accountPermissions:
        return l10n.commonContinue;
      case _OnboardingStep.walletBackup:
        return l10n.onboardingFlowWalletBackupAction;
      case _OnboardingStep.verifyEmail:
        return l10n.onboardingFlowVerifyContinue;
      case _OnboardingStep.done:
        return l10n.commonGetStarted;
    }
  }

  bool get _isPrimaryActionEnabled {
    switch (_currentStep) {
      case _OnboardingStep.verifyEmail:
        return !_verificationConfirmInFlight;
      case _OnboardingStep.walletConnect:
        return false;
      default:
        return true;
    }
  }
}

class _AccountStep extends StatefulWidget {
  const _AccountStep({
    required this.title,
    required this.body,
    required this.verifyHint,
    required this.profileDisplayName,
    required this.onAuthCompleted,
    required this.onEmailRegistrationAttempted,
    required this.onEmailRegistrationCaptured,
    required this.onEmailCredentialsCaptured,
    required this.onVerificationRequired,
    required this.onSignInSuccess,
    required this.onSignInNeedsVerification,
    required this.onBusyChanged,
    this.preferredAuthMethod,
    this.onPreferredAuthMethodConsumed,
  });

  final String title;
  final String body;
  final String verifyHint;
  final String profileDisplayName;
  final Future<void> Function(Map<String, dynamic> payload) onAuthCompleted;
  final Future<void> Function(String email) onEmailRegistrationAttempted;
  final Future<void> Function(AuthEmailRegistrationCapture capture)
      onEmailRegistrationCaptured;
  final Future<void> Function(String email, String password)
      onEmailCredentialsCaptured;
  final Future<void> Function(String email) onVerificationRequired;
  final Future<void> Function(Map<String, dynamic>) onSignInSuccess;
  final Future<void> Function(String email) onSignInNeedsVerification;
  final ValueChanged<bool> onBusyChanged;
  final PreferredAuthMethod? preferredAuthMethod;
  final VoidCallback? onPreferredAuthMethodConsumed;

  @override
  State<_AccountStep> createState() => _AccountStepState();
}

class _AccountStepState extends State<_AccountStep> {
  bool _showSignIn = false;
  bool _busy = false;

  void _setBusy(bool busy) {
    widget.onBusyChanged(busy);
    if (mounted && busy != _busy) setState(() => _busy = busy);
  }

  void _show({required bool signIn}) {
    if (!_busy) setState(() => _showSignIn = signIn);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 620;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AuthTitleRow(
              title: widget.title,
              subtitle: widget.body,
              compact: compact,
              foregroundColor: Colors.white,
              subtitleColor: Colors.white.withValues(alpha: 0.85),
            ),
            if (!compact) ...[
              const SizedBox(height: KubusSpacing.xs),
              Text(
                widget.verifyHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
              ),
            ],
            const SizedBox(height: KubusSpacing.sm),
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(KubusRadius.lg),
                border: KubusBorders.onDark(),
              ),
              padding: const EdgeInsets.all(KubusSpacing.xs),
              child: _OnboardingAuthModeSwitch(
                showSignIn: _showSignIn,
                compact: compact,
                onShowCreateAccount: () => _show(signIn: false),
                onShowSignIn: () => _show(signIn: true),
              ),
            ),
            SizedBox(height: compact ? KubusSpacing.xs : KubusSpacing.sm),
            Expanded(
              child: _showSignIn
                  ? SignInScreen(
                      embedded: true,
                      googleAuthOrigin: 'onboarding',
                      onAuthSuccess: widget.onSignInSuccess,
                      onVerificationRequired: (email) => unawaited(
                        widget.onSignInNeedsVerification(email),
                      ),
                      onSwitchToRegister: () => _show(signIn: false),
                      onBusyChanged: _setBusy,
                    )
                  : AuthMethodsPanel(
                      embedded: true,
                      googleAuthOrigin: 'onboarding',
                      onAuthSuccess: widget.onAuthCompleted,
                      requireUsernameForEmailRegistration: true,
                      preferredAuthMethod: widget.preferredAuthMethod,
                      onPreferredAuthMethodConsumed:
                          widget.onPreferredAuthMethodConsumed,
                      preferredEmailGreetingName:
                          widget.profileDisplayName.trim().isEmpty
                              ? null
                              : widget.profileDisplayName.trim(),
                      onEmailRegistrationAttempted: (email) =>
                          unawaited(widget.onEmailRegistrationAttempted(email)),
                      onEmailRegistrationCaptured:
                          widget.onEmailRegistrationCaptured,
                      onEmailCredentialsCaptured:
                          widget.onEmailCredentialsCaptured,
                      onVerificationRequired: widget.onVerificationRequired,
                      onSwitchToSignIn: () => _show(signIn: true),
                      onBusyChanged: _setBusy,
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _OnboardingAuthModeSwitch extends StatelessWidget {
  const _OnboardingAuthModeSwitch({
    required this.showSignIn,
    required this.compact,
    required this.onShowCreateAccount,
    required this.onShowSignIn,
  });

  final bool showSignIn;
  final bool compact;
  final VoidCallback onShowCreateAccount;
  final VoidCallback onShowSignIn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(KubusSpacing.xxs),
      child: Row(
        children: [
          Expanded(
            child: _OnboardingAuthModeButton(
              label: l10n.commonCreateAccount,
              selected: !showSignIn,
              compact: compact,
              onTap: onShowCreateAccount,
            ),
          ),
          const SizedBox(width: KubusSpacing.xxs),
          Expanded(
            child: _OnboardingAuthModeButton(
              label: l10n.commonSignIn,
              selected: showSignIn,
              compact: compact,
              onTap: onShowSignIn,
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingAuthModeButton extends StatelessWidget {
  const _OnboardingAuthModeButton({
    required this.label,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color:
          selected ? Colors.white.withValues(alpha: 0.16) : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        splashFactory: NoSplash.splashFactory,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: KubusSpacing.sm,
            vertical: compact ? 10 : 12,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color:
                        Colors.white.withValues(alpha: selected ? 0.96 : 0.78),
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeHeroColumn extends StatelessWidget {
  const _WelcomeHeroColumn({
    required this.title,
    required this.subtitle,
    required this.details,
  });

  final String title;
  final String subtitle;
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KubusHeroIcon(Icons.explore_outlined),
        const SizedBox(height: KubusSpacing.xl),
        KubusFamilyBrandText(
          title,
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
                color: scheme.onSurface,
                height: 1.02,
              ),
        ),
        const SizedBox(height: KubusSpacing.md),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.76),
                height: 1.55,
              ),
        ),
        const SizedBox(height: KubusSpacing.xl),
        Wrap(
          spacing: KubusSpacing.sm,
          runSpacing: KubusSpacing.sm,
          children: details
              .map(
                (detail) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Text(
                      detail,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.84),
                          ),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ],
    );
  }
}

class _WelcomeDecisionPanel extends StatelessWidget {
  const _WelcomeDecisionPanel({
    required this.isDark,
    required this.scheme,
    this.compact = false,
    required this.discoverTitle,
    required this.discoverBody,
    required this.createTitle,
    required this.createBody,
    required this.onSelectGuest,
    required this.onSelectAccount,
    required this.onSignIn,
  });

  final bool isDark;
  final ColorScheme scheme;
  final bool compact;
  final String discoverTitle;
  final String discoverBody;
  final String createTitle;
  final String createBody;
  final Future<void> Function() onSelectGuest;
  final Future<void> Function() onSelectAccount;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final decisionContent = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.onboardingFlowWelcomeDecisionHint,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.74),
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: KubusSpacing.md),
            _WelcomeChoiceCard(
              compact: compact,
              icon: Icons.travel_explore_rounded,
              title: discoverTitle,
              body: discoverBody,
              action: KubusButton(
                onPressed: () => unawaited(onSelectGuest()),
                label: discoverTitle,
                isFullWidth: true,
              ),
            ),
            const SizedBox(height: KubusSpacing.md),
            _WelcomeChoiceCard(
              compact: compact,
              icon: Icons.person_add_alt_1_rounded,
              title: createTitle,
              body: createBody,
              action: KubusOutlineButton(
                onPressed: () => unawaited(onSelectAccount()),
                label: createTitle,
                isFullWidth: true,
              ),
            ),
            SizedBox(height: compact ? KubusSpacing.md : KubusSpacing.lg),
            Center(
              child: TextButton(
                onPressed: onSignIn,
                child: Text(AppLocalizations.of(context)!.commonSignIn),
              ),
            ),
            Center(
                child: TextButton(
              onPressed: () =>
                  Navigator.of(context).pushNamed('/account-closure'),
              child: Text(l10n.accountClosureStatusTitle),
            )),
          ],
        );

        return DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: isDark ? 0.18 : 0.84),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color:
                  scheme.outlineVariant.withValues(alpha: isDark ? 0.18 : 0.12),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.08),
                blurRadius: 28,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.all(
              constraints.maxWidth < 600
                  ? KubusSpacing.md
                  : (compact ? KubusSpacing.lg : KubusSpacing.xl),
            ),
            child: compact
                ? SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: KubusSpacing.xs),
                    child: decisionContent,
                  )
                : decisionContent,
          ),
        );
      },
    );
  }
}

class _WelcomeChoiceCard extends StatelessWidget {
  const _WelcomeChoiceCard({
    required this.compact,
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
  });

  final bool compact;
  final IconData icon;
  final String title;
  final String body;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(KubusRadius.xl),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? KubusSpacing.md : KubusSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: scheme.onSurface, size: compact ? 22 : 26),
            const SizedBox(height: KubusSpacing.sm),
            Text(
              title,
              style: (compact
                      ? Theme.of(context).textTheme.titleMedium
                      : Theme.of(context).textTheme.titleLarge)
                  ?.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: KubusSpacing.xs),
            Text(
              body,
              maxLines: compact ? 3 : null,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.72),
                    height: 1.45,
                  ),
            ),
            const SizedBox(height: KubusSpacing.md),
            action,
          ],
        ),
      ),
    );
  }
}

class _VerifyEmailStep extends StatelessWidget {
  const _VerifyEmailStep({
    required this.title,
    required this.body,
    required this.email,
    required this.isVerified,
    required this.isSignedIn,
    required this.requiresFinishSignIn,
    required this.isRefreshingVerification,
    required this.onRefreshVerification,
    required this.onAuthSuccess,
    required this.onVerificationRequired,
    required this.onBusyChanged,
    required this.onResent,
  });

  final String title;
  final String body;
  final String? email;
  final bool isVerified;
  final bool isSignedIn;
  final bool requiresFinishSignIn;
  final bool isRefreshingVerification;
  final Future<void> Function() onRefreshVerification;
  final Future<void> Function(Map<String, dynamic>) onAuthSuccess;
  final Future<void> Function(String email) onVerificationRequired;
  final ValueChanged<bool> onBusyChanged;
  final VoidCallback onResent;

  @override
  Widget build(BuildContext context) {
    final normalizedEmail = (email ?? '').trim();
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < 260 &&
            !isSignedIn &&
            !requiresFinishSignIn) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700, color: Colors.white),
                maxLines: 3,
                overflow: TextOverflow.visible,
              ),
              const SizedBox(height: KubusSpacing.sm),
              Text(body,
                  style: Theme.of(context)
                      .textTheme
                      .bodyLarge
                      ?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: KubusSpacing.sm),
              Text(
                AppLocalizations.of(context)!.commonSignIn,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: Colors.white.withValues(alpha: 0.7)),
              ),
              const Spacer(),
            ],
          );
        }
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: _InlineVerificationPanel(
              title: title,
              body: body,
              email: normalizedEmail,
              isVerified: isVerified,
              isSignedIn: isSignedIn,
              requiresFinishSignIn: requiresFinishSignIn,
              isRefreshingVerification: isRefreshingVerification,
              onRefreshVerification: onRefreshVerification,
              onAuthSuccess: onAuthSuccess,
              onVerificationRequired: onVerificationRequired,
              onBusyChanged: onBusyChanged,
              onResent: onResent,
            ),
          ),
        );
      },
    );
  }
}

class _InlineVerificationPanel extends StatefulWidget {
  const _InlineVerificationPanel({
    required this.title,
    required this.body,
    required this.email,
    required this.isVerified,
    required this.isSignedIn,
    required this.requiresFinishSignIn,
    required this.isRefreshingVerification,
    required this.onRefreshVerification,
    required this.onAuthSuccess,
    required this.onVerificationRequired,
    required this.onBusyChanged,
    required this.onResent,
  });

  final String title;
  final String body;
  final String email;
  final bool isVerified;
  final bool isSignedIn;
  final bool requiresFinishSignIn;
  final bool isRefreshingVerification;
  final Future<void> Function() onRefreshVerification;
  final Future<void> Function(Map<String, dynamic>) onAuthSuccess;
  final Future<void> Function(String email) onVerificationRequired;
  final ValueChanged<bool> onBusyChanged;
  final VoidCallback onResent;

  @override
  State<_InlineVerificationPanel> createState() =>
      _InlineVerificationPanelState();
}

class _InlineVerificationPanelState extends State<_InlineVerificationPanel> {
  bool _sending = false;
  String? _inlineMessage;

  Future<void> _resend() async {
    final email = widget.email;
    if (email.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _inlineMessage = null;
    });
    final busyChanged = widget.onBusyChanged..call(true);
    try {
      final response =
          await BackendApiService().resendEmailVerification(email: email);
      if (!mounted) return;
      final payload = response['data'] is Map ? response['data'] : response;
      final failed = (payload as Map)['emailVerificationSent'] == false;
      if (!failed) widget.onResent();
      setState(() {
        final l10n = AppLocalizations.of(context)!;
        _inlineMessage = failed
            ? l10n.authVerifyEmailResendFailedInline
            : l10n.authVerifyEmailResendToast;
      });
    } catch (e) {
      if (!mounted) return;
      final minutes =
          e is BackendApiRequestException ? e.retryAfterMinutes : null;
      setState(() {
        final l10n = AppLocalizations.of(context)!;
        _inlineMessage = minutes == null
            ? l10n.authVerifyEmailResendFailedInline
            : l10n.authSendAgainInMinutes(minutes);
      });
    } finally {
      busyChanged(false);
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
            maxLines: 3,
            overflow: TextOverflow.visible),
        const SizedBox(height: KubusSpacing.sm),
        Text(widget.body,
            style: Theme.of(context)
                .textTheme
                .bodyLarge
                ?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
        const SizedBox(height: 12),
        if (widget.email.isNotEmpty)
          Text(
            '${AppLocalizations.of(context)!.commonEmail}: ${widget.email}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.8),
                ),
          ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: widget.isVerified
                ? Colors.green.withValues(alpha: 0.2)
                : Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(KubusRadius.md),
            border: Border.all(
              color: widget.isVerified
                  ? Colors.green.withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.isVerified
                    ? Icons.check_circle_outline
                    : Icons.mark_email_unread_outlined,
                size: 18,
                color: widget.isVerified
                    ? KubusColors.successOnDark
                    : Colors.white.withValues(alpha: 0.85),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.isVerified
                      ? AppLocalizations.of(context)!
                          .authVerifyEmailStatusVerified
                      : AppLocalizations.of(context)!
                          .authVerifyEmailStatusPending,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: widget.isVerified
                            ? KubusColors.successOnDark
                            : Colors.white.withValues(alpha: 0.85),
                      ),
                ),
              ),
            ],
          ),
        ),
        if (!widget.isVerified) ...[
          const SizedBox(height: 12),
          KubusButton(
            onPressed: _sending || widget.email.isEmpty ? null : _resend,
            isLoading: _sending,
            label: AppLocalizations.of(context)!.authVerifyEmailResendButton,
            isFullWidth: true,
          ),
          const SizedBox(height: KubusSpacing.sm),
          KubusButton(
            onPressed: widget.isRefreshingVerification || widget.email.isEmpty
                ? null
                : () => unawaited(widget.onRefreshVerification()),
            isLoading: widget.isRefreshingVerification,
            label: AppLocalizations.of(context)!.onboardingFlowVerifyContinue,
            isFullWidth: true,
          ),
        ] else ...[
          const SizedBox(height: KubusSpacing.sm),
          Text(
            AppLocalizations.of(context)!
                .onboardingFlowVerifyEmailConfirmedHint,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.76),
                ),
          ),
        ],
        if (widget.requiresFinishSignIn && widget.email.isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.md),
          Text(
            AppLocalizations.of(context)!.onboardingFlowVerifySignInTitle,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: KubusSpacing.xs),
          Text(
            AppLocalizations.of(context)!.onboardingFlowVerifySignInDescription,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.78),
                ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          _FinishVerificationSignInPanel(
            email: widget.email,
            onAuthSuccess: widget.onAuthSuccess,
            onVerificationRequired: widget.onVerificationRequired,
            onBusyChanged: widget.onBusyChanged,
          ),
        ],
        if ((_inlineMessage ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.sm),
          Text(
            _inlineMessage!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.75),
                ),
          ),
        ],
        const SizedBox(height: KubusSpacing.xs),
      ],
    );
  }
}

class _FinishVerificationSignInPanel extends StatefulWidget {
  const _FinishVerificationSignInPanel({
    required this.email,
    required this.onAuthSuccess,
    required this.onVerificationRequired,
    required this.onBusyChanged,
  });

  final ValueChanged<bool> onBusyChanged;
  final String email;
  final Future<void> Function(Map<String, dynamic>) onAuthSuccess;
  final Future<void> Function(String email) onVerificationRequired;

  @override
  State<_FinishVerificationSignInPanel> createState() =>
      _FinishVerificationSignInPanelState();
}

class _FinishVerificationSignInPanelState
    extends State<_FinishVerificationSignInPanel> {
  final TextEditingController _passwordController = TextEditingController();
  bool _submitting = false;
  String? _inlineError;

  bool _isEmailPasswordNotConfigured(BackendApiRequestException error) {
    if (error.statusCode != 400) {
      return false;
    }
    try {
      final decoded = jsonDecode((error.body ?? '').toString().trim());
      if (decoded is Map<String, dynamic>) {
        final code =
            (decoded['errorCode'] ?? '').toString().trim().toUpperCase();
        if (code == 'EMAIL_PASSWORD_NOT_CONFIGURED') {
          return true;
        }
        final rawError =
            (decoded['error'] ?? '').toString().trim().toLowerCase();
        if (rawError.contains('password not set for this account')) {
          return true;
        }
      }
    } catch (_) {
      // Ignore parse errors and fall back to false.
    }
    return false;
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final password = _passwordController.text;
    if (password.length < 8) {
      setState(() {
        _inlineError = l10n.authEnterValidEmailPassword;
      });
      return;
    }

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.onBusyChanged(true);
    final busyChanged = widget.onBusyChanged;
    try {
      final result = await BackendApiService().loginWithEmail(
        email: widget.email,
        password: password,
      );
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.onboardingFlowSignedInFinishing)),
        tone: KubusSnackBarTone.success,
      );
      await widget.onAuthSuccess(result);
    } on BackendApiRequestException catch (error) {
      if (!mounted) return;
      final minutes = error.retryAfterMinutes;
      if (minutes != null) {
        setState(() {
          _inlineError = l10n.authSendAgainInMinutes(minutes);
        });
        return;
      }
      // As on sign-in: never which of the two, nor whether there is a password.
      if (error.statusCode == 401 || _isEmailPasswordNotConfigured(error)) {
        setState(() {
          _inlineError = AuthEmailSignInAlternatives.fromConfig()
              .refusedEmailSignInMessage(l10n);
        });
        return;
      }
      var requiresVerification = false;
      if (error.statusCode == 403) {
        try {
          final decoded = jsonDecode((error.body ?? '').trim());
          if (decoded is Map<String, dynamic>) {
            requiresVerification = decoded['requiresEmailVerification'] == true;
          }
        } catch (_) {
          requiresVerification = false;
        }
      }
      if (requiresVerification) {
        await widget.onVerificationRequired(widget.email);
        if (!mounted) return;
        setState(() {
          _inlineError = l10n.authEmailNotVerifiedToast;
        });
        return;
      }
      setState(() {
        _inlineError = l10n.authEmailSignInFailed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError = l10n.authEmailSignInFailed;
      });
    } finally {
      busyChanged(false);
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KubusSpacing.sm),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(KubusRadius.md),
        border: Border.all(
          color: scheme.outline.withValues(alpha: 0.24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.email,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          TextField(
            controller: _passwordController,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: l10n.commonPassword,
              border: const OutlineInputBorder(),
            ),
          ),
          if ((_inlineError ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: KubusSpacing.xs),
            Text(
              _inlineError!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
            ),
          ],
          const SizedBox(height: KubusSpacing.sm),
          KubusButton(
            onPressed: _submitting ? null : _submit,
            isLoading: _submitting,
            label: l10n.commonSignIn,
            isFullWidth: true,
          ),
          TextButton(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).pushNamed(
                      '/forgot-password',
                      arguments: {'email': widget.email},
                    ),
            child: Text(l10n.authForgotPasswordLink),
          ),
        ],
      ),
    );
  }
}

class _InlineProfileStep extends StatefulWidget {
  const _InlineProfileStep({
    required this.title,
    required this.body,
    required this.persona,
    required this.initialDisplayName,
    required this.initialUsername,
    required this.initialBio,
    required this.initialAvatarUrl,
    required this.initialWebsite,
    required this.initialFieldOfWork,
    required this.initialYearsActive,
    required this.onSave,
    required this.onAvatarStaged,
  });

  final String title;
  final String body;
  final UserPersona? persona;
  final String initialDisplayName;
  final String initialUsername;
  final String initialBio;
  final String initialAvatarUrl;
  final String initialWebsite;
  final String initialFieldOfWork;
  final String initialYearsActive;
  final Future<void> Function({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) onAvatarStaged;
  final Future<void> Function({
    required String displayName,
    required String username,
    required String bio,
    required String? avatar,
    required String website,
    required String fieldOfWork,
    required String yearsActive,
  }) onSave;

  @override
  State<_InlineProfileStep> createState() => _InlineProfileStepState();
}

class _InlineProfileStepState extends State<_InlineProfileStep> {
  late final TextEditingController _displayName;
  late final TextEditingController _username;
  late final TextEditingController _bio;
  late final TextEditingController _website;
  late final TextEditingController _fieldOfWork;
  late final TextEditingController _yearsActive;
  final _displayNameFocusNode = FocusNode();
  final _usernameFocusNode = FocusNode();
  final _bioFocusNode = FocusNode();
  final ImagePicker _picker = ImagePicker();
  String? _avatarUrl;
  Uint8List? _localAvatarBytes;
  bool _saving = false;
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    _displayName = TextEditingController(text: widget.initialDisplayName);
    _username = TextEditingController(text: widget.initialUsername);
    _bio = TextEditingController(text: widget.initialBio);
    _website = TextEditingController(text: widget.initialWebsite);
    _fieldOfWork = TextEditingController(text: widget.initialFieldOfWork);
    _yearsActive = TextEditingController(text: widget.initialYearsActive);
    _avatarUrl = widget.initialAvatarUrl;
  }

  @override
  void dispose() {
    _displayName.dispose();
    _username.dispose();
    _bio.dispose();
    _website.dispose();
    _fieldOfWork.dispose();
    _yearsActive.dispose();
    _displayNameFocusNode.dispose();
    _usernameFocusNode.dispose();
    _bioFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    if (_uploadingAvatar) return;
    setState(() => _uploadingAvatar = true);
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 768,
        maxHeight: 768,
        imageQuality: 85,
      );
      if (image == null) return;

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() => _localAvatarBytes = bytes);

      final fileName = image.name.trim().isNotEmpty
          ? image.name.trim()
          : 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await widget.onAvatarStaged(
        bytes: bytes,
        fileName: fileName,
        mimeType: image.mimeType,
      );
    } catch (_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.onboardingFlowProfileAvatarPickFailed)),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) {
        setState(() => _uploadingAvatar = false);
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        displayName: _displayName.text,
        username: _username.text,
        bio: _bio.text,
        avatar: _avatarUrl,
        website: _website.text,
        fieldOfWork: _fieldOfWork.text,
        yearsActive: _yearsActive.text,
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  String _resolvedAvatarUrl() {
    final resolved = MediaUrlResolver.resolveDisplayUrl(_avatarUrl) ??
        MediaUrlResolver.resolve(_avatarUrl);
    return (resolved ?? '').trim();
  }

  Widget _buildAvatarPreview(ColorScheme scheme) {
    if (_localAvatarBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.memory(
          _localAvatarBytes!,
          width: 88,
          height: 88,
          fit: BoxFit.cover,
        ),
      );
    }

    final avatarUrl = _resolvedAvatarUrl();
    if (avatarUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          avatarUrl,
          width: 88,
          height: 88,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Icon(
            Icons.person_outline,
            size: 36,
            color: scheme.onSurface.withValues(alpha: 0.75),
          ),
        ),
      );
    }

    return Icon(
      Icons.person_outline,
      size: 36,
      color: scheme.onSurface.withValues(alpha: 0.75),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isInstitution = widget.persona == UserPersona.institution;
    final isCreator = widget.persona == UserPersona.creator;
    final introBody = isInstitution
        ? l10n.onboardingFlowProfileInstitutionIntro
        : isCreator
            ? l10n.onboardingFlowProfileCreatorIntro
            : widget.body;
    final displayNameLabel = isInstitution
        ? l10n.onboardingFlowProfileOrganizationNameLabel
        : l10n.desktopSettingsDisplayNameLabel;
    final bioLabel = isInstitution
        ? l10n.onboardingFlowProfileInstitutionBioLabel
        : l10n.desktopSettingsBioLabel;
    const fieldGap = KubusSpacing.sm;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
            maxLines: 3,
            overflow: TextOverflow.visible),
        const SizedBox(height: KubusSpacing.sm),
        Text(introBody,
            style: Theme.of(context)
                .textTheme
                .bodyLarge
                ?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
        const SizedBox(height: 12),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Column(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: scheme.surface.withValues(alpha: 0.45),
                          border: Border.all(
                            color: scheme.outline.withValues(alpha: 0.32),
                          ),
                        ),
                        child: Center(child: _buildAvatarPreview(scheme)),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed:
                            (_saving || _uploadingAvatar) ? null : _pickAvatar,
                        icon: _uploadingAvatar
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: InlineLoading(tileSize: 4),
                              )
                            : const Icon(Icons.photo_camera_outlined),
                        label: Text(_uploadingAvatar
                            ? l10n.onboardingFlowProfileSelectingAvatar
                            : l10n.commonUpload),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: KubusSpacing.sm),
                TextField(
                  controller: _displayName,
                  focusNode: _displayNameFocusNode,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _usernameFocusNode.requestFocus(),
                  onTapOutside: (_) =>
                      FocusManager.instance.primaryFocus?.unfocus(),
                  decoration: InputDecoration(
                    labelText: displayNameLabel,
                  ),
                ),
                const SizedBox(height: fieldGap),
                TextField(
                  controller: _username,
                  focusNode: _usernameFocusNode,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _bioFocusNode.requestFocus(),
                  onTapOutside: (_) =>
                      FocusManager.instance.primaryFocus?.unfocus(),
                  decoration: InputDecoration(
                    labelText: l10n.desktopSettingsUsernameLabel,
                  ),
                ),
                const SizedBox(height: fieldGap),
                TextField(
                  controller: _bio,
                  focusNode: _bioFocusNode,
                  minLines: 2,
                  maxLines: 4,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  onTapOutside: (_) =>
                      FocusManager.instance.primaryFocus?.unfocus(),
                  decoration: InputDecoration(
                    labelText: bioLabel,
                  ),
                ),
                if (isInstitution) ...[
                  const SizedBox(height: fieldGap),
                  TextField(
                    controller: _website,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _save(),
                    onTapOutside: (_) =>
                        FocusManager.instance.primaryFocus?.unfocus(),
                    decoration: InputDecoration(
                      labelText: l10n.profileEditSocialWebsiteLabel,
                      hintText: l10n.profileEditSocialWebsiteHint,
                    ),
                  ),
                ],
                if (isCreator) ...[
                  const SizedBox(height: fieldGap),
                  TextField(
                    controller: _fieldOfWork,
                    textInputAction: TextInputAction.next,
                    onTapOutside: (_) =>
                        FocusManager.instance.primaryFocus?.unfocus(),
                    decoration: InputDecoration(
                      labelText: l10n.profileEditArtistSpecialtiesLabel,
                      helperText: l10n.profileEditArtistSpecialtiesHelper,
                    ),
                  ),
                  const SizedBox(height: fieldGap),
                  TextField(
                    controller: _yearsActive,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _save(),
                    onTapOutside: (_) =>
                        FocusManager.instance.primaryFocus?.unfocus(),
                    decoration: InputDecoration(
                      labelText: l10n.profileEditArtistYearsActiveLabel,
                      hintText: l10n.profileEditArtistYearsActiveHint,
                    ),
                  ),
                ],
                const SizedBox(height: KubusSpacing.md),
                KubusButton(
                  onPressed: (_saving || _uploadingAvatar) ? null : _save,
                  isLoading: _saving,
                  label: l10n.commonSave,
                  isFullWidth: true,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _VerificationStep extends StatefulWidget {
  const _VerificationStep({
    required this.title,
    required this.body,
    required this.persona,
    required this.draft,
    required this.onSaveDraft,
    required this.onSubmit,
  });

  final String title;
  final String body;
  final UserPersona? persona;
  final _VerificationDraftRecord? draft;
  final Future<void> Function(_VerificationDraftRecord draft) onSaveDraft;
  final Future<void> Function() onSubmit;

  @override
  State<_VerificationStep> createState() => _VerificationStepState();
}

class _VerificationStepState extends State<_VerificationStep> {
  late final TextEditingController _portfolioUrl;
  late final TextEditingController _medium;
  late final TextEditingController _statement;

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    _portfolioUrl = TextEditingController(text: draft?.portfolioUrl ?? '');
    _medium = TextEditingController(text: draft?.medium ?? '');
    _statement = TextEditingController(text: draft?.statement ?? '');
  }

  @override
  void dispose() {
    _portfolioUrl.dispose();
    _medium.dispose();
    _statement.dispose();
    super.dispose();
  }

  Future<void> _saveDraft() async {
    await widget.onSaveDraft(
      _VerificationDraftRecord(
        portfolioUrl: _portfolioUrl.text.trim(),
        medium: _medium.text.trim(),
        statement: _statement.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final verification = context.watch<AccountVerificationProvider>();
    final isInstitution = widget.persona == UserPersona.institution;
    final status = verification.artistStatus;
    final isSatisfied = isInstitution
        ? verification.hasInstitutionAccess ||
            verification.hasOpenInstitutionRequest
        : verification.isArtist || status == ArtistVerificationStatus.pending;
    final String? statusLabel = isInstitution
        ? (verification.hasInstitutionAccess
            ? l10n.verificationOnboardingApproved
            : (verification.hasOpenInstitutionRequest
                ? l10n.verificationOnboardingPending
                : null))
        : switch (status) {
            ArtistVerificationStatus.approved =>
              l10n.verificationOnboardingApproved,
            ArtistVerificationStatus.pending =>
              l10n.verificationOnboardingPending,
            ArtistVerificationStatus.rejected =>
              l10n.verificationStatusRejected,
            ArtistVerificationStatus.revoked => l10n.verificationStatusRevoked,
            ArtistVerificationStatus.notApplied => null,
          };
    const fieldGap = KubusSpacing.sm;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
        ),
        const SizedBox(height: KubusSpacing.sm),
        Text(
          widget.body,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Colors.white.withValues(alpha: 0.85),
              ),
        ),
        const SizedBox(height: 12),
        if (verification.isLoading) ...[
          const Center(child: InlineLoading(width: 40, height: 40)),
          const SizedBox(height: 12),
        ] else if (statusLabel != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(KubusSpacing.sm),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(KubusRadius.lg),
              border: Border.all(
                color: scheme.outline.withValues(alpha: 0.22),
              ),
            ),
            child: Text(
              statusLabel,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: SingleChildScrollView(
            child: isInstitution
                ? const InstitutionVerificationPanel()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _portfolioUrl,
                        keyboardType: TextInputType.url,
                        enabled: !isSatisfied,
                        decoration: InputDecoration(
                          labelText:
                              l10n.artistStudioApplicationFieldPortfolioLabel,
                        ),
                        onChanged: (_) => unawaited(_saveDraft()),
                      ),
                      const SizedBox(height: fieldGap),
                      TextField(
                        controller: _medium,
                        enabled: !isSatisfied,
                        decoration: InputDecoration(
                          labelText:
                              l10n.artistStudioApplicationFieldMediumLabel,
                        ),
                        onChanged: (_) => unawaited(_saveDraft()),
                      ),
                      const SizedBox(height: fieldGap),
                      TextField(
                        controller: _statement,
                        enabled: !isSatisfied,
                        minLines: 3,
                        maxLines: 5,
                        decoration: InputDecoration(
                          labelText:
                              l10n.artistStudioApplicationFieldStatementLabel,
                        ),
                        onChanged: (_) => unawaited(_saveDraft()),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: KubusSpacing.sm),
        KubusButton(
          onPressed: verification.isLoading ? null : widget.onSubmit,
          label: (isSatisfied || isInstitution)
              ? l10n.commonContinue
              : l10n.verificationArtistCtaApply,
          isFullWidth: true,
        ),
      ],
    );
  }
}

class _RoleStep extends StatefulWidget {
  const _RoleStep({
    required this.title,
    required this.body,
    required this.selectedPersona,
    required this.loadingPersona,
    required this.enabled,
    required this.onSelectPersona,
  });

  final String title;
  final String body;
  final UserPersona? selectedPersona;
  final UserPersona? loadingPersona;
  final bool enabled;
  final Future<void> Function(UserPersona persona) onSelectPersona;

  @override
  State<_RoleStep> createState() => _RoleStepState();
}

class _RoleStepState extends State<_RoleStep> {
  UserPersona? _selectedPersona;

  @override
  void initState() {
    super.initState();
    _selectedPersona = widget.selectedPersona;
  }

  @override
  void didUpdateWidget(covariant _RoleStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedPersona != oldWidget.selectedPersona) {
      _selectedPersona = widget.selectedPersona;
    }
  }

  Future<void> _selectPersona(UserPersona persona) async {
    setState(() {
      _selectedPersona = persona;
    });
    await widget.onSelectPersona(persona);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final minContentHeight =
            constraints.maxHeight > 64 ? constraints.maxHeight - 64 : 0.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: KubusSpacing.sm),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minContentHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white),
                          maxLines: 3,
                          overflow: TextOverflow.visible),
                      const SizedBox(height: KubusSpacing.sm),
                      Text(
                        widget.body,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: Colors.white.withValues(alpha: 0.85)),
                      ),
                      const SizedBox(height: 12),
                      UserPersonaPickerContent(
                        selectedPersona: _selectedPersona,
                        loadingPersona: widget.loadingPersona,
                        enabled: widget.enabled,
                        onSelect: _selectPersona,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PermissionsStep extends StatelessWidget {
  const _PermissionsStep({
    required this.title,
    required this.body,
    required this.hint,
    required this.locationEnabled,
    required this.cameraEnabled,
    required this.notificationEnabled,
    required this.onRequestLocation,
    required this.onRequestCamera,
    required this.onRequestNotification,
  });

  final String title;
  final String body;
  final String? hint;
  final bool locationEnabled;
  final bool cameraEnabled;
  final bool notificationEnabled;
  final Future<void> Function() onRequestLocation;
  final Future<void> Function() onRequestCamera;
  final Future<void> Function() onRequestNotification;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
            maxLines: 3,
            overflow: TextOverflow.visible),
        const SizedBox(height: KubusSpacing.sm),
        Text(body,
            style: Theme.of(context)
                .textTheme
                .bodyLarge
                ?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
        const SizedBox(height: 12),
        _PermissionTile(
          label: l10n.onboardingFlowPermissionLocation,
          enabled: locationEnabled,
          onTap: onRequestLocation,
        ),
        if (!kIsWeb)
          _PermissionTile(
            label: l10n.onboardingFlowPermissionCamera,
            enabled: cameraEnabled,
            onTap: onRequestCamera,
          ),
        _PermissionTile(
          label: l10n.onboardingFlowPermissionNotifications,
          enabled: notificationEnabled,
          onTap: onRequestNotification,
        ),
        if ((hint ?? '').trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              hint!,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Colors.white.withValues(alpha: 0.6)),
            ),
          ),
        const Spacer(),
      ],
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: Colors.white)),
      trailing: enabled
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle,
                    color: KubusColors.successOnDark),
                const SizedBox(width: KubusSpacing.xs),
                Text(
                  l10n.permissionsGrantedLabel,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: KubusColors.successOnDark,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            )
          : OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: KubusBorders.onDarkSide(strong: true),
                padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpacing.md,
                  vertical: KubusSpacing.sm,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(KubusRadius.sm),
                ),
              ),
              child: Text(l10n.commonEnable),
            ),
    );
  }
}

class _WalletBackupStep extends StatelessWidget {
  const _WalletBackupStep({
    required this.title,
    required this.body,
    required this.privacyWarning,
    required this.lossWarning,
    required this.actionLabel,
    required this.completed,
    required this.onRevealMnemonic,
  });

  final String title;
  final String body;
  final String privacyWarning;
  final String lossWarning;
  final String actionLabel;
  final bool completed;
  final Future<void> Function() onRevealMnemonic;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 380;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AuthTitleRow(
              title: title,
              subtitle: body,
              compact: compact,
              foregroundColor: Colors.white,
              subtitleColor: Colors.white.withValues(alpha: 0.85),
            ),
            const SizedBox(height: KubusSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(KubusSpacing.md),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(KubusRadius.md),
                border: KubusBorders.onDark(),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(Icons.privacy_tip_outlined,
                            color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: KubusSpacing.sm),
                      Expanded(
                        child: Text(
                          privacyWarning,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KubusSpacing.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(Icons.warning_amber_rounded,
                            color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: KubusSpacing.sm),
                      Expanded(
                        child: Text(
                          lossWarning,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: KubusSpacing.md),
            if (completed)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpacing.sm),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_outline,
                        color: KubusColors.successOnDark),
                    const SizedBox(width: KubusSpacing.xs),
                    Expanded(
                      child: Text(
                        l10n.onboardingFlowWalletBackupCompleted,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: KubusColors.successOnDark,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            KubusButton(
              onPressed: () => unawaited(onRevealMnemonic()),
              label: actionLabel,
              icon: Icons.visibility_outlined,
              isFullWidth: true,
            ),
            const Spacer(),
          ],
        );
      },
    );
  }
}

class _WalletBackupIntroStep extends StatefulWidget {
  const _WalletBackupIntroStep({
    required this.title,
    required this.body,
    required this.web3Warning,
    required this.secretWarning,
    required this.recoveryPhraseLabel,
    required this.recoveryPhraseBody,
    required this.encryptedBackupLabel,
    required this.encryptedBackupBody,
    required this.passkeyLabel,
    required this.passkeyBody,
    required this.hasRecoveryPhraseBackup,
    required this.hasEncryptedServerBackup,
    required this.hasPasskeyProtection,
    required this.showIncompleteBackupBanner,
    required this.showPasskeyAction,
    required this.onRevealRecoveryPhrase,
    required this.onCreateEncryptedBackup,
    required this.onAddPasskey,
  });

  final String title;
  final String body;
  final String web3Warning;
  final String secretWarning;
  final String recoveryPhraseLabel;
  final String recoveryPhraseBody;
  final String encryptedBackupLabel;
  final String encryptedBackupBody;
  final String passkeyLabel;
  final String passkeyBody;
  final bool hasRecoveryPhraseBackup;
  final bool hasEncryptedServerBackup;
  final bool hasPasskeyProtection;
  final bool showIncompleteBackupBanner;
  final bool showPasskeyAction;
  final Future<void> Function() onRevealRecoveryPhrase;
  final Future<void> Function() onCreateEncryptedBackup;
  final Future<void> Function() onAddPasskey;

  @override
  State<_WalletBackupIntroStep> createState() => _WalletBackupIntroStepState();
}

class _WalletBackupIntroStepState extends State<_WalletBackupIntroStep> {
  bool _busy = false;
  bool _passkeySupported = false;

  @override
  void initState() {
    super.initState();
    if (widget.showPasskeyAction) {
      unawaited(_loadPasskeySupport());
    }
  }

  @override
  void didUpdateWidget(covariant _WalletBackupIntroStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.showPasskeyAction && widget.showPasskeyAction) {
      unawaited(_loadPasskeySupport());
    }
  }

  Future<void> _loadPasskeySupport() async {
    final supported = await isWalletBackupPasskeySupported();
    if (!mounted) return;
    setState(() {
      _passkeySupported = supported;
    });
  }

  Future<void> _runAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _buildActionCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String body,
    required String actionLabel,
    required Future<void> Function() onPressed,
    bool completed = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KubusSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(KubusRadius.md),
        border: KubusBorders.onDark(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: KubusSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: KubusSpacing.xs),
                    Text(
                      body,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.white.withValues(alpha: 0.82),
                            height: 1.4,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: KubusSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: completed
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        color: KubusColors.successOnDark,
                        size: 18,
                      ),
                      const SizedBox(width: KubusSpacing.xs),
                      Text(
                        actionLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: KubusColors.successOnDark,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  )
                : OutlinedButton.icon(
                    onPressed:
                        _busy ? null : () => unawaited(_runAction(onPressed)),
                    icon: const Icon(Icons.arrow_forward_outlined, size: 18),
                    label: Text(actionLabel),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: KubusBorders.onDarkSide(strong: true),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncompleteBackupBanner(BuildContext context) {
    final phraseActionLabel = AppLocalizations.of(context)!
        .onboardingFlowWalletBackupIntroRevealAction;
    final encryptedActionLabel = widget.hasEncryptedServerBackup
        ? AppLocalizations.of(context)!
            .onboardingFlowWalletBackupIntroEncryptedDone
        : AppLocalizations.of(context)!
            .onboardingFlowWalletBackupIntroEncryptedAction;
    final needsRecoveryPhrase = !widget.hasRecoveryPhraseBackup;
    final actionTitle = needsRecoveryPhrase
        ? widget.recoveryPhraseLabel
        : widget.encryptedBackupLabel;
    final actionBody = needsRecoveryPhrase
        ? widget.recoveryPhraseBody
        : widget.encryptedBackupBody;
    final actionLabel =
        needsRecoveryPhrase ? phraseActionLabel : encryptedActionLabel;
    final action = needsRecoveryPhrase
        ? widget.onRevealRecoveryPhrase
        : widget.onCreateEncryptedBackup;

    return Container(
      key: const Key('onboarding_wallet_backup_missing_banner'),
      width: double.infinity,
      padding: const EdgeInsets.all(KubusSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(KubusRadius.md),
        border: KubusBorders.onDark(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.shield_outlined,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: KubusSpacing.sm),
              Expanded(
                child: Text(
                  widget.secretWarning,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: KubusSpacing.sm),
          Text(
            actionTitle,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: KubusSpacing.xs),
          Text(
            actionBody,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.84),
                  height: 1.4,
                ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => unawaited(_runAction(action)),
            icon: const Icon(Icons.arrow_forward_outlined, size: 18),
            label: Text(actionLabel),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: KubusBorders.onDarkSide(strong: true),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final passkeyVisible = widget.showPasskeyAction && _passkeySupported;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 520;
        return ListView(
          children: [
            AuthTitleRow(
              title: widget.title,
              subtitle: widget.body,
              compact: compact,
              foregroundColor: Colors.white,
              subtitleColor: Colors.white.withValues(alpha: 0.85),
            ),
            const SizedBox(height: KubusSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(KubusSpacing.md),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(KubusRadius.md),
                border: KubusBorders.onDark(),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.web3Warning,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          height: 1.4,
                        ),
                  ),
                  const SizedBox(height: KubusSpacing.sm),
                  Text(
                    widget.secretWarning,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.84),
                          height: 1.4,
                        ),
                  ),
                ],
              ),
            ),
            if (widget.showIncompleteBackupBanner) ...[
              const SizedBox(height: KubusSpacing.md),
              _buildIncompleteBackupBanner(context),
            ],
            const SizedBox(height: KubusSpacing.md),
            _buildActionCard(
              context: context,
              icon: Icons.vpn_key_outlined,
              title: widget.recoveryPhraseLabel,
              body: widget.recoveryPhraseBody,
              actionLabel: widget.hasRecoveryPhraseBackup
                  ? AppLocalizations.of(context)!.commonDone
                  : AppLocalizations.of(context)!
                      .onboardingFlowWalletBackupIntroRevealAction,
              onPressed: widget.onRevealRecoveryPhrase,
              completed: widget.hasRecoveryPhraseBackup,
            ),
            const SizedBox(height: KubusSpacing.sm),
            _buildActionCard(
              context: context,
              icon: Icons.cloud_upload_outlined,
              title: widget.encryptedBackupLabel,
              body: widget.encryptedBackupBody,
              actionLabel: widget.hasEncryptedServerBackup
                  ? AppLocalizations.of(context)!
                      .onboardingFlowWalletBackupIntroEncryptedDone
                  : AppLocalizations.of(context)!
                      .onboardingFlowWalletBackupIntroEncryptedAction,
              onPressed: widget.onCreateEncryptedBackup,
              completed: widget.hasEncryptedServerBackup,
            ),
            if (passkeyVisible) ...[
              const SizedBox(height: KubusSpacing.sm),
              _buildActionCard(
                context: context,
                icon: Icons.phishing_outlined,
                title: widget.passkeyLabel,
                body: widget.passkeyBody,
                actionLabel: widget.hasPasskeyProtection
                    ? AppLocalizations.of(context)!
                        .onboardingFlowWalletBackupIntroPasskeyDone
                    : AppLocalizations.of(context)!
                        .onboardingFlowWalletBackupIntroPasskeyAction,
                onPressed: widget.onAddPasskey,
                completed: widget.hasPasskeyProtection,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _DoneStep extends StatelessWidget {
  const _DoneStep({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 500;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: isWide ? 28 : null,
                      color: Colors.white,
                    ),
                maxLines: 3,
                overflow: TextOverflow.visible),
            const SizedBox(height: KubusSpacing.sm),
            Text(body,
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
            const Spacer(),
          ],
        );
      },
    );
  }
}
