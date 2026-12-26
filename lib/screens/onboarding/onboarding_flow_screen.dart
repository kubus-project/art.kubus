import '../../services/walking_location_service.dart';
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/account_verification.dart';
import 'package:art_kubus/models/artist_application.dart';
import 'package:art_kubus/models/onboarding_completion_navigation.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/models/preferred_auth_method.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/services/auth_onboarding_service.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/notification_helper.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/onboarding_embedded_auth_service.dart';
import 'package:art_kubus/services/introduction_journey.dart';
import 'package:art_kubus/screens/introduction/allow_page.dart';
import 'package:art_kubus/screens/introduction/approval_page.dart';
import 'package:art_kubus/screens/introduction/backup_page.dart';
import 'package:art_kubus/screens/introduction/hello_after_action_page.dart';
import 'package:art_kubus/screens/introduction/hello_page.dart';
import 'package:art_kubus/screens/introduction/introduction_frame.dart';
import 'package:art_kubus/screens/introduction/profile_page.dart';
import 'package:art_kubus/screens/introduction/wallet_page.dart';
import 'package:art_kubus/screens/introduction/you_page.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:art_kubus/services/wallet_session_sync_dependencies.dart';
import 'package:art_kubus/services/wallet_session_sync_service.dart';
import 'package:art_kubus/services/stored_wallet_address.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/pending_action_copy.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';
import 'package:art_kubus/widgets/verification/artist_verification_panel.dart';
import 'package:art_kubus/widgets/verification/institution_verification_panel.dart';
import 'package:art_kubus/utils/media_url_resolver.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/utils/wallet_backup_status.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/common/keyboard_inset_padding.dart';
import 'package:art_kubus/widgets/common/artwork_cover_fallback.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/onboarding/onboarding_wallet_connect_step.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter/foundation.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/two_factor_challenge_screen.dart';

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
    this.isNewAccountJourney = false,
    this.hasKeptAction = false,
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

  /// Explicit account-creation answer from the auth server. Only a new account
  /// enters the full journey; an interrupted run uses this same route with a
  /// later [initialStepId].
  final bool isNewAccountJourney;

  /// The protected action that opened account creation still belongs to this
  /// account and is available to the action-result Hello page.
  final bool hasKeptAction;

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
  static const String _personaDraftKey = OnboardingStateService.personaDraftKey;
  static const String _profileDraftKey = OnboardingStateService.profileDraftKey;
  // Storage key kept as is so drafts written by older builds are still found.
  static const String _verificationDraftKey =
      OnboardingStateService.artistFormDraftKey;
  static const String _verificationEmailDraftKey =
      OnboardingStateService.verificationEmailDraftKey;
  static const String _verificationPendingFlagKey =
      OnboardingStateService.pendingEmailVerificationKey;
  static const String _verificationSignupMethodKey =
      OnboardingStateService.verificationSignupMethodKey;
  static const String _pendingAccountCreationForVerificationKey =
      OnboardingStateService.pendingAccountCreationForVerificationKey;
  static const String _emailSignupMethod = 'email';
  static const Duration _verificationPollInterval = Duration(seconds: 4);
  static const Duration _verificationPollMaxDuration = Duration(seconds: 75);

  List<_OnboardingStep> _steps = const <_OnboardingStep>[];
  final Set<_OnboardingStep> _completed = <_OnboardingStep>{};
  final Set<_OnboardingStep> _deferred = <_OnboardingStep>{};

  _OnboardingBranch _branch = _OnboardingBranch.none;
  bool _isFinishingOnboarding = false;
  bool _isNewAccountJourney = false;
  bool _hasKeptAction = false;

  /// Capability scope of this journey (see [OnboardingFlowScreen.requirements]),
  /// resolved in [_bootstrap]. Null means the full structured journey.
  ProtectedActionRequirements? _scope;

  int _currentIndex = 0;
  bool _primaryActionInFlight = false;
  _OnboardingStep? _lastSideEffectStep;
  bool _isInitializing = true;
  bool _locationEnabled = false;
  bool _notificationEnabled = false;
  bool _isRequestingPermission = false;
  int _permissionStatusEpoch = 0;
  bool _webLocationGrantedOverride = false;

  /// The embedded sign-in or registration has a request out: no way out of
  /// the step until it ends.
  bool _authBusy = false;

  /// The server said the registration mail did not leave.
  bool _verificationMailNotSent = false;
  bool _pendingEmailVerification = false;
  String? _pendingVerificationEmail;
  String _pendingVerificationSignupMethod = _emailSignupMethod;
  bool? _pendingAccountCreationForVerification;
  UserPersona? _selectedPersona;
  UserPersona? _personaSelectionInFlight;
  Map<String, String> _localProfileDraft = <String, String>{};
  _VerificationDraftRecord? _verificationDraft;
  Uint8List? _pendingAvatarBytes;
  String? _pendingAvatarFileName;
  String? _pendingAvatarMimeType;
  bool _pendingAvatarSaveRequested = false;
  Timer? _verificationPollTimer;
  DateTime? _verificationPollStartedAt;
  bool _verificationPollInFlight = false;
  bool _verificationConfirmInFlight = false;
  bool _emailVerifiedConfirmed = false;
  int _verificationGeneration = 0;
  AuthAttempt? _capturedAttempt;
  bool _finishSignInPromptShown = false;
  String? _capturedVerificationEmail;
  String? _capturedVerificationPassword;
  String? _flowScopeKey;
  String _draftOwnerAccountKey = '';
  String _journeyOwnerAccountKey = '';
  String _lastHydratedAccountKey = '';
  int _accountDraftLoadToken = 0;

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

  /// Whether the optional "Secure your wallet" step should be offered.
  ///
  /// Backup is a recommendation, not a gate — this only decides whether the
  /// single, skippable [_OnboardingStep.walletBackupIntro] page is inserted.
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

  /// The person pressed a last button that names the map.
  bool _opensMap = false;

  String get _completionRoute {
    final route = (widget.completionRoute ?? '').trim();
    // The last button says "Open the map"; on a wide screen /main is Home.
    if (_opensMap && (route.isEmpty || route == ShellRoutes.main)) {
      return ShellRoutes.map;
    }
    return route.isEmpty ? ShellRoutes.main : route;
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
  bool get debugIsNewAccountJourney => _isNewAccountJourney;

  @visibleForTesting
  Future<void> debugHandleEmbeddedSignInSuccess(
    Map<String, dynamic> payload,
  ) =>
      _handleEmbeddedSignInSuccess(payload);

  @visibleForTesting
  Future<void> debugHandleEmbeddedRegistrationSuccess(
    Map<String, dynamic> payload,
  ) =>
      _handleEmbeddedRegistrationSuccess(payload);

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
  Future<void> debugTriggerPrimaryAction() async {
    if (_primaryActionInFlight) return;
    _primaryActionInFlight = true;
    try {
      switch (_currentStep) {
        case _OnboardingStep.guestPermissions:
        case _OnboardingStep.done:
          await _markCompleted(_currentStep);
        case _OnboardingStep.walletBackupIntro:
          await _deferCurrentStep();
        case _OnboardingStep.verifyEmail:
          await _confirmVerificationAndContinue();
        case _OnboardingStep.role:
          await _continueIntroductionPersona();
        case _OnboardingStep.welcome:
        case _OnboardingStep.account:
        case _OnboardingStep.profile:
        case _OnboardingStep.walletConnect:
        case _OnboardingStep.walletBackup:
        case _OnboardingStep.verification:
        case _OnboardingStep.accountPermissions:
          break;
      }
    } finally {
      _primaryActionInFlight = false;
    }
  }

  @visibleForTesting
  List<String> get debugDeferredStepIds =>
      _deferred.map(_stepId).toList(growable: false);

  @visibleForTesting
  Future<void> debugDeferCurrentStep() => _deferCurrentStep();

  @visibleForTesting
  Future<void> debugGoBackStep() => _goBackStep();

  @visibleForTesting
  Future<void> debugSaveInlineProfile({
    required String displayName,
    required String username,
    required String bio,
    required String? avatar,
    required String website,
    required String fieldOfWork,
    required String yearsActive,
  }) =>
      _saveInlineProfile(
        displayName: displayName,
        username: username,
        bio: bio,
        avatar: avatar,
        website: website,
        fieldOfWork: fieldOfWork,
        yearsActive: yearsActive,
      );

  @visibleForTesting
  Future<OnboardingFinishResult> debugFinishOnboarding() =>
      _finishOnboarding(reason: 'test');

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
    _flowRoute = ModalRoute.of(context);
    context
        .read<DeferredOnboardingProvider?>()
        ?.trackAccountStep(ModalRoute.of(context));
  }

  ModalRoute<dynamic>? _flowRoute;
  int _stepGeneration = 0;

  AuthAttempt _actionOwner({bool onStep = false}) {
    final load = _accountDraftLoadToken;
    final step = _stepGeneration;
    final account = AccountIdentity.accountKey;
    return AuthAttempt(
        accountHeld: () =>
            mounted &&
            (_flowRoute?.isActive ?? true) &&
            load == _accountDraftLoadToken &&
            account == AccountIdentity.accountKey &&
            (!onStep || step == _stepGeneration));
  }

  void _handleAccountIdentityChanged() {
    final accountKey = AccountIdentity.accountKey.trim();
    if (accountKey.isEmpty) {
      if (_draftOwnerAccountKey.isNotEmpty ||
          _lastHydratedAccountKey.isNotEmpty) {
        unawaited(_reloadDraftsForAccountIdentity(accountKey));
      }
      return;
    }
    if (accountKey == _draftOwnerAccountKey) {
      return;
    }
    unawaited(_reloadDraftsForAccountIdentity(accountKey));
  }

  void _handleAccountSessionStarted() {
    final accountKey = AccountIdentity.accountKey.trim();
    if (accountKey.isEmpty || accountKey == _draftOwnerAccountKey) {
      return;
    }
    unawaited(_reloadDraftsForAccountIdentity(accountKey));
  }

  void _clearAccountOwnedOnboardingState() {
    // Adoption reloads the new account's drafts synchronously. Its own
    // confirmation continues, but an unrelated session ends the operation.
    if (_capturedAttempt?.sameSession != true) _leaveVerification();
    _verificationPollTimer?.cancel();
    _verificationPollTimer = null;
    _primaryActionInFlight = false;
    _authBusy = false;
    _isFinishingOnboarding = false;
    _draftOwnerAccountKey = '';
    _personaSelectionInFlight = null;
    _pendingAvatarSaveRequested = false;
    _selectedPersona = null;
    _localProfileDraft = <String, String>{};
    _verificationDraft = null;
    _pendingAvatarBytes = null;
    _pendingAvatarFileName = null;
    _pendingAvatarMimeType = null;
    _clearPendingEmailVerificationState();
    _completed.clear();
    _deferred.clear();
    _lastSideEffectStep = null;
    _verificationMailNotSent = false;
    _hasKeptAction = false;
    _pendingPreferredAuthMethod = null;
    _walletBackupStatus = const WalletBackupStatusSnapshot.noWallet();
  }

  /// The latest reload for a changed account. A sign-in changes the account
  /// before its own answer is handled here, so whoever goes on from a sign-in
  /// waits for the new account's drafts first.
  Future<void>? _draftReload;

  Future<void> _accountDraftsSettled() async {
    Future<void>? waited;
    while (_draftReload != null && !identical(waited, _draftReload)) {
      waited = _draftReload;
      await waited;
    }
  }

  Future<void> _reloadDraftsForAccountIdentity(String accountKey) =>
      _draftReload = _runDraftReload(accountKey);

  Future<void> _runDraftReload(String accountKey) async {
    if (!mounted) return;
    final normalizedAccountKey = accountKey.trim();
    if (normalizedAccountKey == _draftOwnerAccountKey) return;

    final loadToken = ++_accountDraftLoadToken;
    final owner = _actionOwner();
    // Capture before clearing the guest form. Only the login that owns
    // this registration may take the entire draft, including the profile.
    final registration = _capturedAttempt?.current == true &&
        _pendingAccountCreationForVerification == true &&
        _isNewAccountJourney &&
        _draftOwnerAccountKey.isEmpty &&
        normalizedAccountKey.isNotEmpty &&
        _currentSessionEmailLower().isNotEmpty &&
        _currentSessionEmailLower() ==
            _pendingVerificationEmail?.trim().toLowerCase();
    if (registration) _journeyOwnerAccountKey = normalizedAccountKey;
    final journeyOwner = _journeyOwnerAccountKey;
    final returningToSameAccount = normalizedAccountKey.isNotEmpty &&
        _lastHydratedAccountKey == normalizedAccountKey;
    if (normalizedAccountKey.isNotEmpty &&
        journeyOwner.isNotEmpty &&
        journeyOwner != normalizedAccountKey) {
      _isNewAccountJourney = false;
    }
    if (!returningToSameAccount) _scope = null;
    setState(() {
      _clearAccountOwnedOnboardingState();
      _flowScopeKey = null;
      _isInitializing = _capturedAttempt == null;
    });

    if (normalizedAccountKey.isEmpty) {
      if (!mounted || loadToken != _accountDraftLoadToken) return;
      setState(() {
        _steps = <_OnboardingStep>[_OnboardingStep.account];
        _currentIndex = 0;
        _isInitializing = false;
      });
      _syncStepSideEffects();
      return;
    }

    try {
      // Guest hydration already obtained this store. Claim synchronously
      // before progress writes can yield to logout or another sign-in.
      final prefs = _guestPreferences ?? await SharedPreferences.getInstance();
      if (registration && owner.current) {
        await _adoptGuestLocalDrafts(prefs, accountKey: normalizedAccountKey);
      }
      if (!owner.current) return;
      final flowScopeKey = OnboardingStateService.buildAuthOnboardingScopeKey(
        walletAddress: _currentSessionWalletAddress(),
        userId: normalizedAccountKey,
      );
      if (returningToSameAccount) {
        await _resolveCapabilityScope(prefs);
      } else {
        _scope = null;
      }
      if (!owner.current) return;
      final ownsNewJourney =
          _isNewAccountJourney && journeyOwner == normalizedAccountKey;
      if (ownsNewJourney) {
        _journeyOwnerAccountKey = normalizedAccountKey;
        await OnboardingStateService.markFullIntroductionPending(
          isCurrent: () => owner.current,
          prefs: prefs,
          scopeKey: flowScopeKey,
        );
      }
      if (!owner.current) return;
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        isCurrent: () => owner.current,
        prefs: prefs,
        scopeKey: flowScopeKey,
        signedInEmail: _currentSessionEmailLower(),
        priorStoredAccountScopeKey: (prefs.getString('user_id') ?? '').trim(),
      );
      if (!owner.current) return;
      final guestDraftOwner =
          (prefs.getString(OnboardingStateService.guestDraftAdoptionOwnerKey) ??
                  '')
              .trim();
      if (!registration &&
          (ownsNewJourney || guestDraftOwner == normalizedAccountKey)) {
        await _adoptGuestLocalDrafts(
          prefs,
          accountKey: normalizedAccountKey,
        );
      } else if (!registration) {
        await OnboardingStateService.adoptGuestVerificationDraftIfMatches(
          isCurrent: () => owner.current,
          prefs: prefs,
          accountKey: normalizedAccountKey,
          signedInEmail: _currentSessionEmailLower(),
        );
      }
      if (!mounted ||
          !owner.current ||
          loadToken != _accountDraftLoadToken ||
          AccountIdentity.accountKey != normalizedAccountKey) {
        return;
      }
      _flowScopeKey = flowScopeKey;
      _hydrateLocalDrafts(prefs, accountKey: normalizedAccountKey);
      await _syncWalletBackupRequirement();
      if (!owner.current) return;
      final progress = await OnboardingStateService.loadFlowProgress(
        isCurrent: () => owner.current,
        prefs: prefs,
        onboardingVersion: _flowVersion,
        flowScopeKey: flowScopeKey,
      );
      if (!mounted ||
          !owner.current ||
          loadToken != _accountDraftLoadToken ||
          AccountIdentity.accountKey.trim() != normalizedAccountKey) {
        return;
      }
      final completed = progress.completedSteps
          .map(_stepFromId)
          .whereType<_OnboardingStep>()
          .toSet();
      final deferred = progress.deferredSteps
          .map(_stepFromId)
          .whereType<_OnboardingStep>()
          .toSet();
      setState(() {
        _completed
          ..clear()
          ..addAll(completed);
        _deferred
          ..clear()
          ..addAll(deferred);
        if (_capturedAttempt == null) {
          _steps = _buildSteps();
          _currentIndex = _nextIncompleteIndex();
        }
        _isInitializing = false;
      });
      _syncStepSideEffects();
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'OnboardingFlowScreen account draft reload failed: '
          '${error.runtimeType}',
        );
      }
      if (!owner.current) return;
      if (!mounted || loadToken != _accountDraftLoadToken) return;
      setState(() {
        if (_capturedAttempt == null) {
          _steps = _buildSteps();
          _currentIndex = _nextIncompleteIndex();
        }
        _isInitializing = false;
      });
      _syncStepSideEffects();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastHydratedAccountKey = AccountIdentity.accountKey.trim();
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountSessionStarted);
    _isNewAccountJourney = widget.isNewAccountJourney;
    _hasKeptAction = widget.hasKeptAction;
    _pendingPreferredAuthMethod = widget.preferredAuthMethod;
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountSessionStarted);
    _leaveVerification();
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
    final owner = _actionOwner();
    final accountDraftLoadToken = _accountDraftLoadToken;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!owner.current) return;
      await _syncWalletBackupRequirement();
      if (!owner.current) return;
      final flowScopeKey =
          _flowScopeKey ?? await _resolveFlowScopeKey(prefs: prefs);
      if (!owner.current) return;
      _flowScopeKey = flowScopeKey;
      final accountKey = AccountIdentity.accountKey.trim();
      if (_isNewAccountJourney && accountKey.isNotEmpty) {
        _journeyOwnerAccountKey = accountKey;
        await OnboardingStateService.markFullIntroductionPending(
          isCurrent: () => owner.current,
          prefs: prefs,
          scopeKey: flowScopeKey,
        );
      }
      if (!owner.current) return;
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        isCurrent: () => owner.current,
        prefs: prefs,
        scopeKey: flowScopeKey,
        signedInEmail: _currentSessionEmailLower(),
        priorStoredAccountScopeKey: (prefs.getString('user_id') ?? '').trim(),
      );
      if (!mounted ||
          !owner.current ||
          accountDraftLoadToken != _accountDraftLoadToken) {
        return;
      }
      await _resolveCapabilityScope(prefs);
      if (!owner.current) return;
      if (accountKey.isNotEmpty) {
        final guestDraftOwner = (prefs.getString(
                  OnboardingStateService.guestDraftAdoptionOwnerKey,
                ) ??
                '')
            .trim();
        if ((_isNewAccountJourney && _journeyOwnerAccountKey == accountKey) ||
            guestDraftOwner == accountKey) {
          await _adoptGuestLocalDrafts(prefs, accountKey: accountKey);
        } else {
          await OnboardingStateService.adoptGuestVerificationDraftIfMatches(
            prefs: prefs,
            isCurrent: () => owner.current,
            accountKey: accountKey,
            signedInEmail: _currentSessionEmailLower(),
          );
        }
      }
      if (!mounted ||
          !owner.current ||
          accountDraftLoadToken != _accountDraftLoadToken ||
          AccountIdentity.accountKey.trim() != accountKey) {
        return;
      }
      _hydrateLocalDrafts(prefs, accountKey: accountKey);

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
      if (_isNewAccountJourney) {
        _branch = _OnboardingBranch.account;
      } else if (initialStepId.isNotEmpty) {
        final accountStepIds = AuthOnboardingService.accountStepIds.toSet();
        const guestStepIds = {'guestPermissions'};
        if (accountStepIds.contains(initialStepId)) {
          _branch = _OnboardingBranch.account;
        } else if (guestStepIds.contains(initialStepId)) {
          _branch = _OnboardingBranch.guest;
        }
      }

      _steps = _buildSteps();
      final progress = await OnboardingStateService.loadFlowProgress(
        isCurrent: () => owner.current,
        prefs: prefs,
        onboardingVersion: _flowVersion,
        flowScopeKey: flowScopeKey,
      );

      if (!mounted ||
          !owner.current ||
          accountDraftLoadToken != _accountDraftLoadToken ||
          AccountIdentity.accountKey.trim() != accountKey) {
        return;
      }

      final completed = progress.completedSteps
          .map(_stepFromId)
          .whereType<_OnboardingStep>()
          .toSet();
      final deferred = progress.deferredSteps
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

      if (!owner.current) return;
      await _loadPermissionStatuses();
      if (!owner.current) return;
      _syncStepSideEffects();
      _finishScopedFlowIfSatisfied();
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
            'OnboardingFlowScreen._bootstrap failed: ${error.runtimeType}');
      }
      if (!owner.current) return;
      if (!mounted || accountDraftLoadToken != _accountDraftLoadToken) return;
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
    if (_isNewAccountJourney) {
      _scope = null;
      return;
    }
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
    if ((_pendingVerificationEmail ?? '').trim().toLowerCase() !=
        normalizedEmail.toLowerCase()) {
      _pendingAccountCreationForVerification = null;
    }
    _pendingVerificationEmail = normalizedEmail;
    _pendingEmailVerification = true;
    _pendingVerificationSignupMethod = signupMethod;
    _emailVerifiedConfirmed = false;
    _finishSignInPromptShown = false;
  }

  void _clearPendingEmailVerificationState() {
    _pendingVerificationEmail = null;
    _pendingEmailVerification = false;
    _pendingAccountCreationForVerification = null;
    _pendingVerificationSignupMethod = _emailSignupMethod;
    _emailVerifiedConfirmed = false;
    _finishSignInPromptShown = false;
    _capturedVerificationEmail = null;
    _capturedVerificationPassword = null;
  }

  void _clearPendingAccountCreationForVerification() {
    _pendingAccountCreationForVerification = null;
    unawaited(_persistLocalDrafts());
  }

  String _localDraftPreferenceKey(String baseKey, String accountKey) {
    final normalizedAccountKey = accountKey.trim();
    return AccountIdentity.scopedKey(
      baseKey,
      accountKey: normalizedAccountKey.isEmpty
          ? OnboardingStateService.guestDraftScopeKey
          : normalizedAccountKey,
    )!;
  }

  Future<void> _copyLocalDraftPreference(
    SharedPreferences prefs, {
    required String fromKey,
    required String toKey,
  }) async {
    if (prefs.containsKey(toKey) || !prefs.containsKey(fromKey)) return;
    final value = prefs.get(fromKey);
    if (value is String) {
      await prefs.setString(toKey, value);
    } else if (value is bool) {
      await prefs.setBool(toKey, value);
    }
  }

  Future<void> _adoptGuestLocalDrafts(
    SharedPreferences prefs, {
    required String accountKey,
  }) async {
    final owner = _actionOwner();
    final claimed = await OnboardingStateService.claimGuestDraftsForAccount(
      prefs: prefs,
      accountKey: accountKey,
    );
    if (!claimed || !owner.current) return;
    final guestVerificationEmail = (prefs.getString(
              _localDraftPreferenceKey(
                _verificationEmailDraftKey,
                OnboardingStateService.guestDraftScopeKey,
              ),
            ) ??
            '')
        .trim()
        .toLowerCase();
    final currentSessionEmail = _currentSessionEmailLower();
    final guestVerificationBelongsToAccount =
        guestVerificationEmail.isNotEmpty &&
            currentSessionEmail.isNotEmpty &&
            guestVerificationEmail == currentSessionEmail;
    const verificationKeys = <String>{
      _verificationEmailDraftKey,
      _verificationPendingFlagKey,
      _verificationSignupMethodKey,
      _pendingAccountCreationForVerificationKey,
    };
    for (final baseKey
        in OnboardingStateService.legacyLocalDraftPreferenceKeys) {
      if (!owner.current) return;
      final guestKey = _localDraftPreferenceKey(
        baseKey,
        OnboardingStateService.guestDraftScopeKey,
      );
      final accountScopedKey = _localDraftPreferenceKey(baseKey, accountKey);
      final isVerificationKey = verificationKeys.contains(baseKey);
      if (isVerificationKey && !guestVerificationBelongsToAccount) {
        await prefs.remove(guestKey);
        continue;
      } else if (prefs.containsKey(guestKey)) {
        await _copyLocalDraftPreference(
          prefs,
          fromKey: guestKey,
          toKey: accountScopedKey,
        );
      }
      if (!owner.current) return;
      await prefs.remove(guestKey);
    }
    if (owner.current) await _releaseGuestDraftClaimIfEmpty(prefs);
  }

  Future<void> _releaseGuestDraftClaimIfEmpty(SharedPreferences prefs) async {
    final hasGuestDraft =
        OnboardingStateService.legacyLocalDraftPreferenceKeys.any(
      (key) => prefs.containsKey(
        _localDraftPreferenceKey(
          key,
          OnboardingStateService.guestDraftScopeKey,
        ),
      ),
    );
    if (!hasGuestDraft) {
      await prefs.remove(OnboardingStateService.guestDraftAdoptionOwnerKey);
    }
  }

  Future<void> _loadDraftsForExistingAccount({String? walletAddress}) async {
    final owner = _actionOwner();
    final accountKey = AccountIdentity.accountKey.trim();
    if (accountKey.isEmpty) return;
    final loadToken = _accountDraftLoadToken;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted ||
        !owner.current ||
        loadToken != _accountDraftLoadToken ||
        AccountIdentity.accountKey.trim() != accountKey) {
      return;
    }
    final flowScopeKey = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: walletAddress,
      userId: accountKey,
    );
    _flowScopeKey = flowScopeKey;
    await OnboardingStateService.migrateLegacyIntroductionDrafts(
      isCurrent: () => owner.current,
      prefs: prefs,
      scopeKey: flowScopeKey,
      signedInEmail: _currentSessionEmailLower(),
      priorStoredAccountScopeKey: (prefs.getString('user_id') ?? '').trim(),
    );
    if (!owner.current) return;
    if (_journeyOwnerAccountKey == accountKey ||
        (prefs.getString(OnboardingStateService.guestDraftAdoptionOwnerKey) ??
                    '')
                .trim() ==
            accountKey) {
      await _adoptGuestLocalDrafts(prefs, accountKey: accountKey);
    } else {
      await OnboardingStateService.adoptGuestVerificationDraftIfMatches(
        isCurrent: () => owner.current,
        prefs: prefs,
        accountKey: accountKey,
        signedInEmail: _currentSessionEmailLower(),
      );
    }
    if (!mounted ||
        !owner.current ||
        loadToken != _accountDraftLoadToken ||
        AccountIdentity.accountKey.trim() != accountKey) {
      return;
    }
    _hydrateLocalDrafts(prefs, accountKey: accountKey);
  }

  SharedPreferences? _guestPreferences;

  void _hydrateLocalDrafts(
    SharedPreferences prefs, {
    required String accountKey,
  }) {
    _draftOwnerAccountKey = accountKey.trim();
    _lastHydratedAccountKey = accountKey.trim();
    if (accountKey.isEmpty) _guestPreferences = prefs;
    if (accountKey.isEmpty &&
        (prefs.getString(OnboardingStateService.guestDraftAdoptionOwnerKey) ??
                '')
            .isNotEmpty) {
      return;
    }
    final personaKey = _localDraftPreferenceKey(_personaDraftKey, accountKey);
    final profileKey = _localDraftPreferenceKey(_profileDraftKey, accountKey);
    final verificationKey =
        _localDraftPreferenceKey(_verificationDraftKey, accountKey);
    final verificationEmailKey =
        _localDraftPreferenceKey(_verificationEmailDraftKey, accountKey);
    final verificationPendingKey =
        _localDraftPreferenceKey(_verificationPendingFlagKey, accountKey);
    final verificationSignupMethodKey =
        _localDraftPreferenceKey(_verificationSignupMethodKey, accountKey);
    final pendingAccountCreationKey = _localDraftPreferenceKey(
      _pendingAccountCreationForVerificationKey,
      accountKey,
    );

    final rawPersona = (prefs.getString(personaKey) ?? '').trim();
    _selectedPersona = UserPersonaX.tryParse(rawPersona);

    final rawProfile = (prefs.getString(profileKey) ?? '').trim();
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

    final rawDraft = (prefs.getString(verificationKey) ?? '').trim();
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

    final pendingEmail = (prefs.getString(verificationEmailKey) ?? '').trim();
    final pendingFlag = prefs.getBool(verificationPendingKey) ?? false;
    final pendingMethod =
        (prefs.getString(verificationSignupMethodKey) ?? _emailSignupMethod)
            .trim();
    _pendingVerificationSignupMethod =
        pendingMethod.isEmpty ? _emailSignupMethod : pendingMethod;

    if (pendingEmail.isNotEmpty) {
      // Older builds stored the address without its matching flag.
      _setPendingEmailVerification(
        pendingEmail,
        signupMethod: _pendingVerificationSignupMethod,
      );
      _pendingAccountCreationForVerification =
          prefs.getBool(pendingAccountCreationKey);
    } else {
      _pendingAccountCreationForVerification = null;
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

  int _draftWrite = 0;

  Future<bool> _persistLocalDrafts([AuthAttempt? action]) {
    final owner = action ?? _actionOwner();
    final account = AccountIdentity.accountKey.trim();
    if (!owner.current || account != _draftOwnerAccountKey) {
      return Future.value(false);
    }
    return _writeLocalDrafts(owner: owner, accountKey: account);
  }

  Future<bool> _writeLocalDrafts({
    required AuthAttempt owner,
    required String accountKey,
    SharedPreferences? preferences,
  }) async {
    // Guest adoption deliberately saves the guest draft while the new
    // account is active. Both identities must remain as captured.
    final write = ++_draftWrite;
    bool current() =>
        owner.current &&
        write == _draftWrite &&
        accountKey == _draftOwnerAccountKey;
    final draft = _verificationDraft;
    final email = (_pendingVerificationEmail ?? '').trim();
    final values = <String, Object?>{
      _personaDraftKey: _selectedPersona?.storageValue,
      _profileDraftKey:
          _localProfileDraft.isEmpty ? null : jsonEncode(_localProfileDraft),
      _verificationDraftKey: draft == null || !draft.hasContent
          ? null
          : jsonEncode(draft.toJson()),
      _verificationEmailDraftKey: email.isEmpty ? null : email,
      _pendingAccountCreationForVerificationKey:
          email.isEmpty ? null : _pendingAccountCreationForVerification,
      _verificationPendingFlagKey: _pendingEmailVerification,
      _verificationSignupMethodKey:
          _pendingVerificationSignupMethod.trim().isEmpty
              ? null
              : _pendingVerificationSignupMethod,
    };
    final prefs = preferences ?? await SharedPreferences.getInstance();
    if (!current()) return false;
    if (accountKey.isEmpty) {
      _guestPreferences = prefs;
      if (!OnboardingStateService.canAdoptGuestDrafts(
          prefs: prefs, accountKey: accountKey)) {
        return false;
      }
    }
    for (final entry in values.entries) {
      if (!current()) return false;
      final key = _localDraftPreferenceKey(entry.key, accountKey);
      final value = entry.value;
      if (value is bool) {
        await prefs.setBool(key, value);
      } else if (value is String && value.isNotEmpty) {
        await prefs.setString(key, value);
      } else {
        await prefs.remove(key);
      }
    }
    return current();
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
    final userId = AccountIdentity.accountKey.trim();
    return OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: walletAddress,
      userId: userId,
    );
  }

  Future<void> _syncWalletBackupRequirement() async {
    final owner = _actionOwner();
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final isSignedIn =
        Provider.of<ProfileProvider>(context, listen: false).isSignedIn;
    final prefs = await SharedPreferences.getInstance();
    if (!owner.current) return;
    final walletAddress = await _resolveWalletForBackupCheck(prefs: prefs);
    if (!owner.current) return;
    final normalizedWalletAddress = (walletAddress ?? '').trim();
    // Onboarding-record scope key, not an identity source.
    final recordScope = AccountIdentity.accountKey.trim();
    _flowScopeKey = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: normalizedWalletAddress,
      userId: recordScope,
    );
    if (!_walletBackupOnboardingEnabled ||
        !AppConfig.web3Enabled ||
        !AppConfig.allowsDestination(AppDestination.wallet)) {
      _walletBackupStatus = const WalletBackupStatusSnapshot.noWallet();
      return;
    }
    if (normalizedWalletAddress.isEmpty) {
      _walletBackupStatus = const WalletBackupStatusSnapshot.noWallet();
      return;
    }
    final status = await owner.run(() => WalletBackupStatusResolver.resolve(
          walletProvider: walletProvider,
          isSignedIn: isSignedIn,
          walletAddress: normalizedWalletAddress,
          refreshRemote: true,
        ));
    if (owner.current) _walletBackupStatus = status;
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
    final owner = _actionOwner();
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
      expectedAccountKey: owner.account,
      isSessionCurrent: () => owner.current,
      providers: providers,
      walletAddress: sessionWallet,
      userId: userId,
      loadProfile: loadProfile,
    );
    if (!owner.current) return;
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
    final owner = _actionOwner();
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final response = capture.response;
    final isNewAccount = response == null
        ? true
        : AuthOnboardingService.accountCreationSignal(response) ?? true;
    if (isNewAccount) {
      final generation = _accountDraftLoadToken;
      if (!await _beginNewAccountJourney()) return;
      if (!owner.current || generation != _accountDraftLoadToken) return;
    } else {
      _isNewAccountJourney = false;
      _scope = widget.requirements;
    }
    final data = capture.response?['data'] ?? capture.response;
    _verificationMailNotSent =
        data is Map && data['emailVerificationSent'] == false;
    final email = capture.email.trim();
    if (email.isNotEmpty) {
      _setPendingEmailVerification(email);
    }
    _pendingAccountCreationForVerification = isNewAccount;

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
      profileProvider.heldProfile?.username,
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
    if (!await _persistLocalDrafts(owner) || !owner.current) return;
    if (mounted) {
      setState(() {});
    }
  }

  Future<bool> _beginNewAccountJourney({bool afterWelcome = false}) async {
    final owner = _actionOwner();
    final generation = _accountDraftLoadToken;
    _isNewAccountJourney = true;
    if (afterWelcome) {
      _completed.add(_OnboardingStep.welcome);
      _deferred.remove(_OnboardingStep.welcome);
    }
    final accountKey = AccountIdentity.accountKey.trim();
    if (accountKey.isNotEmpty) {
      _journeyOwnerAccountKey = accountKey;
    }
    _scope = null;
    _branch = _OnboardingBranch.account;
    try {
      final pendingActions = Provider.of<PendingActionProvider>(
        context,
        listen: false,
      );
      _hasKeptAction = _hasKeptAction || pendingActions.pending != null;
    } catch (_) {
      // A page without a captured action still starts the full journey.
    }
    final prefs = await SharedPreferences.getInstance();
    if (!owner.current) return false;
    final scope = _flowScopeKey ?? await _resolveFlowScopeKey(prefs: prefs);
    if (!owner.current) return false;
    _flowScopeKey = scope;
    await OnboardingStateService.markFullIntroductionPending(
      isCurrent: () => owner.current,
      prefs: prefs,
      scopeKey: _flowScopeKey,
    );
    if (!owner.current) return false;
    await OnboardingStateService.migrateLegacyIntroductionDrafts(
      isCurrent: () => owner.current,
      prefs: prefs,
      scopeKey: _flowScopeKey,
      signedInEmail: _currentSessionEmailLower(),
      priorStoredAccountScopeKey: (prefs.getString('user_id') ?? '').trim(),
    );
    bool current() =>
        owner.current &&
        generation == _accountDraftLoadToken &&
        accountKey == AccountIdentity.accountKey;
    if (!current()) return false;
    if (accountKey.isNotEmpty) {
      if (_draftOwnerAccountKey.isEmpty) {
        if (!await _writeLocalDrafts(
            owner: owner, preferences: prefs, accountKey: '')) {
          return false;
        }
        if (!current()) return false;
      }
      await _adoptGuestLocalDrafts(prefs, accountKey: accountKey);
      if (!current()) return false;
      _hydrateLocalDrafts(prefs, accountKey: accountKey);
    }
    if (afterWelcome) {
      if (!await _persistProgress()) return false;
    }
    if (!owner.current) return false;
    if (!mounted) return false;
    setState(() {
      _steps = _buildSteps();
      _currentIndex = _nextIncompleteIndex();
    });
    _syncStepSideEffects();
    return true;
  }

  Future<void> _executeKeptActionAfterAuthentication({
    required bool emailConfirmed,
  }) async {
    final owner = _actionOwner();
    try {
      final pendingActions = Provider.of<PendingActionProvider>(
        context,
        listen: false,
      );
      final action =
          await owner.run(() => pendingActions.resumeAfterAuthentication(
                emailConfirmed: emailConfirmed,
                artworkProvider:
                    Provider.of<ArtworkProvider>(context, listen: false),
                savedItemsProvider:
                    Provider.of<SavedItemsProvider>(context, listen: false),
              ));
      if (owner.current && action != null) _hasKeptAction = true;
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'OnboardingFlowScreen kept action execution skipped: ${error.runtimeType}',
        );
      }
    }
  }

  Future<bool> _mergeProfileDraftFromCurrentUserIfMissing() async {
    final user =
        Provider.of<ProfileProvider>(context, listen: false).heldProfile;
    if (user == null) return true;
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
    return !changed || await _persistLocalDrafts();
  }

  Future<bool> _mergeProfileDraftFromAuthPayloadIfMissing(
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
    return !changed || await _persistLocalDrafts();
  }

  Future<bool> _syncSessionProvidersAndProfile({
    Map<String, dynamic>? authPayload,
    String? preferredWalletAddress,
  }) async {
    final owner = _actionOwner();
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    await BackendApiService()
        .restoreExistingSession(allowRefresh: false)
        .timeout(const Duration(seconds: 3));
    if (!mounted || !owner.current) return false;
    final user = authPayload == null ? null : _userFromAuthPayload(authPayload);
    final payloadWallet =
        _cleanProfileValue(user?['walletAddress'] ?? user?['wallet_address']);
    await _syncWalletSessionIntoProviders(
      preferredWalletAddress: preferredWalletAddress ??
          (payloadWallet.isEmpty ? null : payloadWallet),
      userId: user?['id'],
      loadProfile: false,
    ).timeout(const Duration(seconds: 8));
    if (!mounted || !owner.current) return false;
    await _syncWalletBackupRequirement();
    if (!owner.current) return false;
    try {
      await owner
          .run(() => profileProvider.loadAuthenticatedProfile())
          .timeout(const Duration(seconds: 6));
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'OnboardingFlowScreen._syncSessionProvidersAndProfile authenticated profile refresh failed: ${error.runtimeType}',
        );
      }
    }
    if (!owner.current || !await _mergeProfileDraftFromCurrentUserIfMissing()) {
      return false;
    }
    if (!owner.current) return false;
    if (_capturedAttempt == null) _refreshAuthDerivedSteps();
    return owner.current;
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
        if (_isNewAccountJourney) return _buildIntroductionSteps();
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
          // The legacy walletBackup id is never inserted here. Bootstrap promotes
          // saved progress for that id to walletBackupIntro, then prunes stale ids.
          if (_shouldOfferWalletBackupIntro) _OnboardingStep.walletBackupIntro,
          if (_requiresVerificationStep) _OnboardingStep.verification,
          _OnboardingStep.accountPermissions,
          _OnboardingStep.done,
        ];
    }
  }

  bool get _isResumingIntroduction {
    if (!_isNewAccountJourney) return false;
    final initial = AuthOnboardingService.normalizeStepId(widget.initialStepId);
    return initial.isNotEmpty && initial != 'welcome';
  }

  List<_OnboardingStep> _buildIntroductionSteps() {
    return _describeIntroduction()
        .steps
        .map((item) => _flowStepForIntroduction(item.step))
        .toList(growable: false);
  }

  IntroductionJourneyPlan _describeIntroduction() {
    ProfileProvider? profile;
    try {
      profile = Provider.of<ProfileProvider>(context, listen: false);
    } catch (_) {
      profile = null;
    }
    final persona = _selectedPersona ?? profile?.userPersona;
    final approvalStatus = _introductionApprovalStatus(persona);
    return const IntroductionJourney().describe(
      IntroductionJourneyInput(
        accountState: _isResumingIntroduction
            ? IntroductionAccountState.existingAccount
            : IntroductionAccountState.newAccount,
        resumeInterruptedJourney: _isResumingIntroduction,
        hasKeptAction: _hasKeptAction,
        personKind: persona,
        approvalStatus: approvalStatus,
        walletNeeded: widget.requiresWalletSetup ||
            _accountRequiresWalletSetup ||
            _shouldOfferWalletBackupIntro,
        emailConfirmed: !_verificationRequired,
        web3Build: AppConfig.web3Enabled,
      ),
    );
  }

  _OnboardingStep _flowStepForIntroduction(IntroductionStep step) =>
      switch (step) {
        IntroductionStep.hello => _OnboardingStep.welcome,
        IntroductionStep.account => _OnboardingStep.account,
        IntroductionStep.verifyEmail => _OnboardingStep.verifyEmail,
        IntroductionStep.you => _OnboardingStep.role,
        IntroductionStep.profile => _OnboardingStep.profile,
        IntroductionStep.approval => _OnboardingStep.verification,
        IntroductionStep.wallet => _OnboardingStep.walletConnect,
        IntroductionStep.backup => _OnboardingStep.walletBackupIntro,
        IntroductionStep.allow => _OnboardingStep.accountPermissions,
      };

  IntroductionJourneyStep? _progressForCurrentStep() {
    if (!_isNewAccountJourney) return null;
    for (final item in _describeIntroduction().steps) {
      if (_flowStepForIntroduction(item.step) == _currentStep) return item;
    }
    return null;
  }

  IntroductionApprovalStatus _introductionApprovalStatus(
    UserPersona? persona,
  ) {
    if (persona == null || persona == UserPersona.lover) {
      return IntroductionApprovalStatus.notRequired;
    }
    AccountVerificationProvider? verification;
    try {
      verification = Provider.of<AccountVerificationProvider>(
        context,
        listen: false,
      );
    } catch (_) {
      verification = null;
    }
    if (verification == null || verification.isLoading) {
      return IntroductionApprovalStatus.loading;
    }
    if (verification.isUnavailable) {
      return IntroductionApprovalStatus.unavailable;
    }
    if (persona == UserPersona.creator) {
      final application = verification.artistApplication;
      if (verification.isArtist == true || application?.isApproved == true) {
        return IntroductionApprovalStatus.approved;
      }
      if (application?.isPending == true) {
        return IntroductionApprovalStatus.pending;
      }
      return IntroductionApprovalStatus.notSubmitted;
    }
    if (verification.hasInstitutionAccess == true) {
      return IntroductionApprovalStatus.approved;
    }
    if (verification.hasOpenInstitutionRequest == true) {
      return IntroductionApprovalStatus.pending;
    }
    return IntroductionApprovalStatus.notSubmitted;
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
    return false;
  }

  bool _isPermissionGrantedFor(Permission permission) {
    if (permission == Permission.location) {
      return _locationEnabled;
    }
    if (permission == Permission.notification) {
      return _notificationEnabled;
    }
    return false;
  }

  Future<void> _loadPermissionStatuses() async {
    final owner = _actionOwner(onStep: true);
    final requestEpoch = ++_permissionStatusEpoch;
    var locationEnabled = false;
    var notificationEnabled = false;
    try {
      locationEnabled = await _isLocationPermissionGranted();
    } catch (_) {}

    if (!owner.current || requestEpoch != _permissionStatusEpoch) return;
    if (kIsWeb) {
      notificationEnabled = await _isNotificationPermissionGranted();
    } else {
      try {
        notificationEnabled = await _isNotificationPermissionGranted();
      } catch (_) {
        notificationEnabled = false;
      }
    }

    if (!mounted || !owner.current || requestEpoch != _permissionStatusEpoch) {
      return;
    }
    setState(() {
      _locationEnabled = locationEnabled;
      _notificationEnabled = notificationEnabled;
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

  Future<bool> _persistProgress({
    _OnboardingStep? completing,
    _OnboardingStep? deferring,
  }) async {
    final owner = _actionOwner(onStep: true);
    final prefs = await SharedPreferences.getInstance();
    if (!owner.current) return false;
    final flowScopeKey =
        _flowScopeKey ?? await _resolveFlowScopeKey(prefs: prefs);
    if (!owner.current) return false;
    _flowScopeKey = flowScopeKey;
    await OnboardingStateService.saveFlowProgress(
      isCurrent: () => owner.current,
      prefs: prefs,
      onboardingVersion: _flowVersion,
      completedSteps: {
        ..._completed.map(_stepId),
        if (completing != null) _stepId(completing),
      },
      deferredSteps: {
        ..._deferred.where((step) => step != completing).map(_stepId),
        if (deferring != null) _stepId(deferring),
      },
      flowScopeKey: flowScopeKey,
    );
    return owner.current;
  }

  int _nextIncompleteIndex() {
    final index = _steps.indexWhere(
      (step) => !_completed.contains(step) && !_deferred.contains(step),
    );
    return index == -1 ? _steps.length - 1 : index;
  }

  void _setAuthBusy(bool busy) {
    if (mounted && busy != _authBusy) setState(() => _authBusy = busy);
  }

  Future<void> _goBackStep() async {
    if (!mounted || _authBusy || _primaryActionInFlight) {
      return;
    }
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    if (_isNewAccountJourney &&
        _currentStep == _OnboardingStep.role &&
        profile.isSignedIn) {
      _navigateToCompletion();
      return;
    }
    if (_currentIndex <= 0) {
      if (_hasKeptAction || (_isNewAccountJourney && profile.isSignedIn)) {
        _navigateToCompletion();
      }
      return;
    }
    // Back can precede the bootstrap permission reads and the first call
    // to _syncStepSideEffects. End the operation immediately in either case.
    if (_currentStep == _OnboardingStep.verifyEmail) {
      _leaveVerification();
      _lastSideEffectStep = null;
    }
    _stepGeneration++;
    setState(() {
      _currentIndex = (_currentIndex - 1).clamp(0, _steps.length - 1);
    });
    _syncStepSideEffects();
  }

  void _leaveVerification() {
    _verificationGeneration++;
    _capturedAttempt?.cancel();
    _capturedAttempt = null;
    _verificationPollInFlight = false;
    _verificationConfirmInFlight = false;
    _endCapturedSignIn();
  }

  void _startVerificationPollingIfNeeded({bool restartWindow = false}) {
    if (_verificationConfirmInFlight) return;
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
    if (!mounted ||
        _currentStep != _OnboardingStep.verifyEmail ||
        _verificationPollInFlight ||
        _verificationConfirmInFlight) {
      return;
    }
    final owner = _actionOwner(onStep: true);
    final generation = _verificationGeneration;
    final email = (_pendingVerificationEmail ?? '').trim();
    if (email.isEmpty) return;
    _logVerificationRefresh('refresh start trigger=$trigger');
    setState(() => _verificationPollInFlight = true);
    try {
      final status = await owner.run(
          () => BackendApiService().getEmailVerificationStatus(email: email));
      if (!mounted ||
          !owner.current ||
          generation != _verificationGeneration ||
          _currentStep != _OnboardingStep.verifyEmail ||
          _verificationConfirmInFlight ||
          email != _pendingVerificationEmail) {
        return;
      }
      final verified = status['verified'] == true;
      setState(() => _emailVerifiedConfirmed = verified);
      if (!verified) {
        _finishSignInPromptShown = false;
        return;
      }
      await _confirmVerificationAndContinue(verifiedByPoll: true);
    } catch (error) {
      _logVerificationRefresh(
          'refresh failed trigger=$trigger error=${error.runtimeType}');
    } finally {
      if (mounted && generation == _verificationGeneration) {
        setState(() => _verificationPollInFlight = false);
      }
    }
  }

  Future<bool> _syncLocalProfileDraftToBackendIfPossible() async {
    final owner = _actionOwner(onStep: true);
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final wallet = (profileProvider.heldProfile?.walletAddress ?? '').trim();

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

    final hasProfileDraft = <String>[
      displayName,
      username,
      bio,
      avatar,
      twitter,
      instagram,
      website,
      fieldOfWorkRaw,
      yearsActive?.toString() ?? '',
    ].any((value) => value.isNotEmpty);
    if (!hasProfileDraft) {
      if (_pendingAvatarBytes == null) return true;
      if (_pendingAvatarSaveRequested) {
        await _flushPendingAvatarUploadIfPossible();
        if (!owner.current) return false;
      }
      return !_pendingAvatarSaveRequested || _pendingAvatarBytes == null;
    }
    if (!profileProvider.isSignedIn || profileProvider.heldProfile == null) {
      _reportProfileSaveFailed();
      return false;
    }

    try {
      final saved = await owner.run(() => profileProvider.saveProfile(
            walletAddress: wallet,
            displayName: displayName.isEmpty ? null : displayName,
            username: username.isEmpty ? null : username,
            bio: bio.isEmpty ? null : bio,
            avatar: avatar.isEmpty ? null : avatar,
            social: social.isEmpty ? null : social,
            fieldOfWork: fieldOfWork.isEmpty ? null : fieldOfWork,
            yearsActive: yearsActive,
          ));
      if (!owner.current) return false;
      if (!saved) {
        _reportProfileSaveFailed();
        return false;
      }

      if (persona != null) {
        await owner.run(() => profileProvider.setUserPersona(persona));
        if (!owner.current) return false;
      }

      if (_pendingAvatarBytes != null && _pendingAvatarSaveRequested) {
        await _flushPendingAvatarUploadIfPossible();
        if (!owner.current) return false;
        if (_pendingAvatarBytes != null) return false;
      }
      return true;
    } catch (_) {
      if (!owner.current) return false;
      _reportProfileSaveFailed();
      return false;
    }
  }

  void _reportProfileSaveFailed() {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showKubusSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
      ),
      tone: KubusSnackBarTone.error,
    );
  }

  /// Re-reads the account's verification standing from the server when the
  /// step is shown, so a request decided meanwhile is reflected immediately.
  Future<void> _syncVerificationStateIfNeeded() async {
    if (!_requiresVerificationStep ||
        _currentStep != _OnboardingStep.verification) {
      return;
    }
    final verification = context.read<AccountVerificationProvider>();
    final owner = _actionOwner(onStep: true);
    if (owner.current) await owner.run(verification.refresh);
  }

  /// Applies as an artist through the account-owned application API (the same
  /// call for every account, with or without a wallet). Institutions use the
  /// claim / request panel, so for them this only moves on. An application that
  /// is already pending or approved is never sent a second time.
  Future<void> _submitVerification(AuthAttempt owner) async {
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
      sent = await owner.run(() => verification.submitArtistApplication(
            portfolioUrl: portfolio,
            medium: draft.medium,
            statement: draft.statement,
          ));
    } on BackendApiRequestException catch (error) {
      // 409: an application already exists. Show its real state and move on.
      if (error.statusCode == 409) {
        if (!owner.current) return;
        await owner.run(verification.refresh);
        if (owner.current) await _markCompleted(_OnboardingStep.verification);
        return;
      }
    } catch (_) {
      sent = null;
    }

    if (!owner.current) return;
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
    if (!await _persistLocalDrafts(owner) || !owner.current) return;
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
    final owner = _actionOwner(onStep: true);
    if (!await _persistProgress(completing: step) || !owner.current) return;
    _completed.add(step);
    _deferred.remove(step);
    if (mounted) {
      setState(() {
        _refreshAuthDerivedSteps();
        _currentIndex = _nextIncompleteIndex();
      });
      _syncStepSideEffects();
      if (step == _OnboardingStep.accountPermissions && _isNewAccountJourney) {
        await _finishOnboarding(reason: 'allow');
        return;
      }
      _finishScopedFlowIfSatisfied();
    }
  }

  Future<String?> _deferCurrentStep() async {
    final failure = AppLocalizations.of(context)!.introActionFailed;
    final owner = _actionOwner(onStep: true);
    final step = _currentStep;
    if (step == _OnboardingStep.guestPermissions ||
        step == _OnboardingStep.accountPermissions) {
      await _markCompleted(step);
      return _completed.contains(step) ? null : failure;
    }
    if (step == _OnboardingStep.verifyEmail) {
      _showSnack(
        AppLocalizations.of(context)!.authVerifyEmailStatusPending,
        tone: KubusSnackBarTone.neutral,
      );
      return AppLocalizations.of(context)!.authVerifyEmailStatusPending;
    }

    if (!await _persistProgress(deferring: step) || !owner.current) {
      return failure;
    }
    if (step == _OnboardingStep.profile && !_pendingAvatarSaveRequested) {
      _pendingAvatarBytes = null;
      _pendingAvatarFileName = null;
      _pendingAvatarMimeType = null;
    }

    _deferred.add(step);

    final next = _steps.indexWhere(
      (s) => !_completed.contains(s) && !_deferred.contains(s) && s != step,
    );
    if (!mounted) return failure;
    setState(() {
      _refreshAuthDerivedSteps();
      _currentIndex = next == -1 ? _steps.length - 1 : next;
    });
    _syncStepSideEffects();
    _finishScopedFlowIfSatisfied();
    return null;
  }

  void _syncStepSideEffects() {
    if (_lastSideEffectStep != _currentStep) {
      if (_lastSideEffectStep != null) _stepGeneration++;
      if (_lastSideEffectStep == _OnboardingStep.verifyEmail) {
        _leaveVerification();
      }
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

  Future<void> _requestPermission(Permission permission) async {
    if (_isRequestingPermission) return;
    final owner = _actionOwner(onStep: true);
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
          if (!owner.current) return;
          try {
            await PushNotificationService().requestPermission();
          } catch (_) {}
        }
      } else if (permission == Permission.location) {
        final result = await GeolocatorWalkingLocationService.shared
            .acquireLiveFix(requestPermission: true);
        if (!owner.current) return;
        if (kIsWeb && result.isAvailable) {
          _webLocationGrantedOverride = true;
        }
      } else {
        try {
          await permission.request();
        } catch (_) {}
      }

      if (!owner.current) return;
      await _loadPermissionStatuses();
      if (!mounted || !owner.current) return;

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
      if (!mounted || !owner.current) return;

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
    final owner = _actionOwner(onStep: true);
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
    if (!await _persistLocalDrafts(owner) || !owner.current) return;

    if (profileProvider.isSignedIn && profileProvider.heldProfile != null) {
      final specialties = fieldOfWork
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toList(growable: false);
      try {
        final saved = await owner.run(() => profileProvider.saveProfile(
              walletAddress: (wallet ?? '').trim(),
              displayName:
                  displayName.trim().isEmpty ? null : displayName.trim(),
              username: username.trim().isEmpty ? null : username.trim(),
              bio: bio.trim().isEmpty ? null : bio.trim(),
              avatar: (avatar ?? '').trim().isEmpty ? null : avatar?.trim(),
              social: website.trim().isEmpty
                  ? null
                  : <String, String>{'website': website.trim()},
              fieldOfWork: specialties.isEmpty ? null : specialties,
              yearsActive: int.tryParse(yearsActive.trim()),
            ));
        if (!owner.current) return;
        if (!saved) {
          _reportProfileSaveFailed();
          return;
        }
        if (_pendingAvatarBytes != null) {
          _pendingAvatarSaveRequested = true;
          await _flushPendingAvatarUploadIfPossible();
        }
      } catch (_) {
        if (!owner.current) return;
        _reportProfileSaveFailed();
        return;
      }
    } else {
      _reportProfileSaveFailed();
      return;
    }

    // A staged avatar that failed to persist keeps the step open for retry.
    if (!owner.current) return;
    if (!mounted || _pendingAvatarBytes != null) return;
    await _markCompleted(_OnboardingStep.profile);
  }

  Future<String?> _saveIntroductionProfile(
    IntroductionProfileDraft draft,
  ) async {
    final action = _actionOwner();
    final failed = AppLocalizations.of(context)!.introProfileSaveFailed;
    await _saveInlineProfile(
      displayName: draft.name,
      username: draft.username,
      bio: draft.about,
      avatar: _localProfileDraft['avatar'],
      website: draft.website,
      fieldOfWork: draft.practice,
      yearsActive: draft.yearsActive,
    );
    return action.current && _completed.contains(_OnboardingStep.profile)
        ? null
        : failed;
  }

  Future<String?> _chooseIntroductionPhoto() async {
    final owner = _actionOwner(onStep: true);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 768,
        maxHeight: 768,
        imageQuality: 85,
      );
      if (image == null || !owner.current) return null;
      final bytes = await image.readAsBytes();
      if (!owner.current) return null;
      if (!mounted) return null;
      await _stageAvatarForLaterUpload(
        bytes: bytes,
        fileName: image.name.trim().isNotEmpty
            ? image.name.trim()
            : 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
        mimeType: image.mimeType,
      );
      if (!owner.current) return null;
      setState(() {});
      return null;
    } catch (_) {
      if (!owner.current) return null;
      if (!mounted) return null;
      return AppLocalizations.of(context)!
          .onboardingFlowProfileAvatarPickFailed;
    }
  }

  void _selectIntroductionPersona(String id) {
    final persona = switch (id) {
      'look' => UserPersona.lover,
      'make' => UserPersona.creator,
      'show' => UserPersona.institution,
      _ => null,
    };
    if (persona == null || _personaSelectionInFlight != null) return;
    setState(() {
      _selectedPersona = persona;
      _verificationDraft = _normalizeVerificationDraftForPersona(persona);
    });
    unawaited(_persistLocalDrafts());
  }

  Future<String?> _continueIntroductionPersona() async {
    final action = _actionOwner();
    final l10n = AppLocalizations.of(context)!;
    final persona = _selectedPersona ?? _trustedProviderPersona;
    if (persona == null) return l10n.introYouRequired;
    await _applyPersonaSelection(persona);
    return action.current && _completed.contains(_OnboardingStep.role)
        ? null
        : l10n.introYouSaveFailed;
  }

  Future<void> _handleEmbeddedRegistrationSuccess(
    Map<String, dynamic> payload,
  ) async {
    final owner = _actionOwner();
    final isNewAccount =
        AuthOnboardingService.accountCreationSignal(payload) ?? true;
    _pendingAccountCreationForVerification = null;
    if (isNewAccount) {
      if (!await _beginNewAccountJourney()) return;
    } else {
      _isNewAccountJourney = false;
      _scope = widget.requirements;
      await _loadDraftsForExistingAccount(
        walletAddress: _currentSessionWalletAddress(),
      );
    }
    if (!owner.current) return;
    if (isNewAccount) {
      if (!await _mergeProfileDraftFromAuthPayloadIfMissing(payload)) return;
    }
    if (!owner.current) return;
    if (!await _syncSessionProvidersAndProfile(authPayload: payload)) return;
    if (!owner.current) return;
    await OnboardingStateService.clearGoogleOnboardingRegistrationGuard(
        isCurrent: () => owner.current);
    if (!mounted) return;
    if (!owner.current) return;
    await _syncWalletBackupRequirement();
    if (!owner.current) return;
    _refreshAuthDerivedSteps();
    final profileSaved =
        isNewAccount ? await _syncLocalProfileDraftToBackendIfPossible() : true;
    if (!owner.current) return;
    await _executeKeptActionAfterAuthentication(
      emailConfirmed:
          AuthOnboardingService.emailConfirmedSignal(payload) ?? true,
    );
    if (!owner.current) return;
    if (!isNewAccount) {
      if (mounted) _navigateToCompletion();
      return;
    }
    if (!profileSaved) return;
    // A staged avatar that failed to persist keeps the step open for retry.
    if (!mounted || _pendingAvatarBytes != null) return;
    if (_steps.contains(_OnboardingStep.account)) {
      await _markCompleted(_OnboardingStep.account);
    } else {
      setState(() {});
    }
  }

  Future<void> _handleEmbeddedVerificationRequired(String email) async {
    final owner = _actionOwner();
    _setPendingEmailVerification(email);
    _pendingAccountCreationForVerification ??= true;
    if (!await _persistLocalDrafts(owner) || !owner.current) return;
    _refreshAuthDerivedSteps();
    if (!mounted) return;
    if (_isNewAccountJourney) {
      if (_hasKeptAction) {
        try {
          await Provider.of<PendingActionProvider>(context, listen: false)
              .waitForEmailConfirmation();
        } catch (_) {}
      }
      if (!owner.current) return;
      if (_steps.contains(_OnboardingStep.account)) {
        await _markCompleted(_OnboardingStep.account);
      } else {
        setState(() => _currentIndex = _nextIncompleteIndex());
        _syncStepSideEffects();
      }
      return;
    }
    if (_steps.contains(_OnboardingStep.account)) {
      await _markCompleted(_OnboardingStep.account);
      if (!owner.current) return;
      await _jumpToVerifyStep();
    } else {
      setState(() {});
    }
  }

  Future<void> _handleEmbeddedEmailRegistrationAttempted(String email) async {
    if (!mounted) return;
    final owner = _actionOwner();
    setState(() {
      _setPendingEmailVerification(email);
    });
    if (!await _persistLocalDrafts(owner) || !owner.current) return;
    _syncStepSideEffects();
  }

  Future<void> _handleEmbeddedSignInNeedsVerification(String email) async {
    final owner = _actionOwner();
    await _setPendingVerificationAndRoute(
      email,
      completeAccountStep: false,
    );
    if (!owner.current) return;
    _pendingAccountCreationForVerification = false;
    if (!await _persistLocalDrafts(owner)) return;
  }

  Future<void> _setPendingVerificationAndRoute(
    String email, {
    required bool completeAccountStep,
  }) async {
    final owner = _actionOwner();
    _setPendingEmailVerification(email);
    if (!await _persistLocalDrafts(owner) || !owner.current) return;
    _refreshAuthDerivedSteps();
    await _jumpToVerifyStep();
    if (!owner.current) return;
    if (completeAccountStep && _steps.contains(_OnboardingStep.account)) {
      await _markCompleted(_OnboardingStep.account);
    }
  }

  Future<void> _handleEmbeddedSignInSuccess(
      Map<String, dynamic> payload) async {
    final owner = _actionOwner();
    await _accountDraftsSettled();
    if (!owner.current) return;
    if (!mounted) return;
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
      if (!await _persistLocalDrafts(owner) || !owner.current) return;
      if (mounted) {
        await _jumpToVerifyStep();
      }
      return;
    }

    final isNewAccount = AuthOnboardingService.accountCreationSignal(payload) ??
        _pendingAccountCreationForVerification ??
        false;
    _pendingAccountCreationForVerification = null;
    if (isNewAccount) {
      if (!await _beginNewAccountJourney()) return;
    } else {
      _isNewAccountJourney = false;
      _scope = widget.requirements;
      await _loadDraftsForExistingAccount(walletAddress: signedInWallet);
    }
    if (!owner.current) return;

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

    if (isNewAccount) {
      if (!await _mergeProfileDraftFromAuthPayloadIfMissing(payload)) return;
    }
    if (!owner.current) return;
    if (!await _syncSessionProvidersAndProfile(
      authPayload: payload,
      preferredWalletAddress: signedInWallet.isEmpty ? null : signedInWallet,
    )) {
      return;
    }
    if (!owner.current) return;
    if (!mounted) return;
    if (shouldPersistDrafts) {
      if (!await _persistLocalDrafts(owner) || !owner.current) return;
    }
    final profileSaved =
        isNewAccount ? await _syncLocalProfileDraftToBackendIfPossible() : true;
    if (!owner.current) return;
    await _executeKeptActionAfterAuthentication(emailConfirmed: true);
    if (!owner.current) return;
    if (!isNewAccount) {
      if (mounted) _navigateToCompletion();
      return;
    }
    if (!profileSaved) return;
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
    _pendingAvatarSaveRequested = false;
  }

  /// Uploads any staged avatar bytes and persists the resulting URL.
  ///
  /// Returns the final displayable (resolved) avatar URL when an upload+save
  /// succeeds, or `null` when there is nothing staged / the upload fails. The
  /// staged bytes are only cleared after a successful upload so a failure can
  /// still be retried later in the flow.
  Future<String?> _flushPendingAvatarUploadIfPossible() async {
    final owner = _actionOwner(onStep: true);
    final bytes = _pendingAvatarBytes;
    final fileName = (_pendingAvatarFileName ?? '').trim();
    if (bytes == null || fileName.isEmpty) return null;

    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    // Any signed-in account may set its avatar; the wallet is optional.
    if (profileProvider.heldProfile == null) return null;
    final wallet = (profileProvider.heldProfile?.walletAddress ?? '').trim();

    try {
      final uploadedUrl =
          await owner.run(() => profileProvider.uploadAvatarBytes(
                fileBytes: bytes,
                fileName: fileName,
                walletAddress: wallet,
                mimeType: _pendingAvatarMimeType,
              ));
      if (!owner.current) return null;
      final resolvedUrl = uploadedUrl.trim();
      if (resolvedUrl.isEmpty) return null;

      final saved = await owner.run(() => profileProvider.saveProfile(
            walletAddress: wallet,
            avatar: resolvedUrl,
          ));
      if (!owner.current) return null;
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
      if (!await _persistLocalDrafts(owner) || !owner.current) return null;

      _pendingAvatarBytes = null;
      _pendingAvatarFileName = null;
      _pendingAvatarMimeType = null;
      _pendingAvatarSaveRequested = false;
      return resolvedUrl;
    } catch (_) {
      if (!owner.current) return null;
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
    final owner = _actionOwner();
    // Best known displayable avatar before we rehydrate: the freshly uploaded
    // URL, then the in-memory profile, then the persisted local draft.
    final fallbackAvatar = <String>[
      (uploadedAvatarUrl ?? '').trim(),
      (profileProvider.heldProfile?.avatar ?? '').trim(),
      (_localProfileDraft['avatar'] ?? '').trim(),
    ].firstWhere((value) => value.isNotEmpty, orElse: () => '');

    final wallet = (profileProvider.heldProfile?.walletAddress ?? '').trim();
    try {
      await owner
          .run(() => profileProvider.loadAuthenticatedProfile())
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      if (owner.current && wallet.isNotEmpty) {
        try {
          await owner
              .run(() => profileProvider.loadProfile(wallet))
              .timeout(const Duration(seconds: 6));
        } catch (_) {
          // Keep onboarding completion resilient if hydration is unavailable.
        }
      }
    }

    if (!owner.current || fallbackAvatar.isEmpty) return;
    final current = profileProvider.heldProfile;
    if (current == null) return;
    if (current.avatar.trim().isEmpty) {
      // Reload produced no avatar; pin the uploaded URL so it renders now. This
      // also emits a profile-updated event for any listening shell widgets.
      profileProvider.setCurrentUser(current.copyWith(avatar: fallbackAvatar));
    }
  }

  /// Stops the poll from signing in again with the typed password, which would
  /// reopen the code page after every Back.
  void _endCapturedSignIn() {
    _verificationPollTimer?.cancel();
    _verificationPollTimer = null;
    _verificationPollStartedAt = null;
    _capturedVerificationPassword = null;
  }

  Future<void> _confirmVerificationAndContinue(
      {bool verifiedByPoll = false}) async {
    final generation = _verificationGeneration;
    final session = AuthAttempt();
    bool ownsStep() =>
        mounted &&
        generation == _verificationGeneration &&
        (_flowRoute?.isActive ?? true) &&
        (_capturedAttempt ?? session).sameSession;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    if (_verificationConfirmInFlight) return;
    var accountDraftLoadToken = _accountDraftLoadToken;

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
        if (!verifiedByPoll && emailToCheck.isNotEmpty) {
          try {
            final status = await session.run(
                () => BackendApiService()
                    .getEmailVerificationStatus(email: emailToCheck),
                open: ownsStep);
            if (!ownsStep() ||
                accountDraftLoadToken != _accountDraftLoadToken) {
              return;
            }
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

        if (!ownsStep() ||
            accountDraftLoadToken != _accountDraftLoadToken ||
            !verified) {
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
            if (!mounted) return;
            final route = ModalRoute.of(context);
            final attempt = _capturedAttempt = AuthAttempt(
                accountHeld: () =>
                    mounted &&
                    generation == _verificationGeneration &&
                    (route?.isActive ?? true));
            Map<String, dynamic>? loginPayload;
            try {
              // The first step ends at credential adoption or a challenge.
              // Neither code entry nor the signed-in continuation is timed.
              loginPayload = await signInThroughSecondStep(
                context,
                () => attempt
                    .run(() => BackendApiService().loginWithEmail(
                          email: pendingEmail,
                          password: capturedPassword,
                        ))
                    .timeout(const Duration(seconds: 12), onTimeout: () {
                  attempt.cancel();
                  throw TimeoutException('captured sign-in');
                }),
              );
            } catch (_) {
              // A refused or expired first step needs a manual sign-in.
            }
            if (!ownsStep() || !(route?.isActive ?? true)) return;
            _endCapturedSignIn();
            if (loginPayload == null) {
              if (!ownsStep() ||
                  accountDraftLoadToken != _accountDraftLoadToken) {
                return;
              }
              _finishSignInPromptShown = true;
              messenger.showKubusSnackBar(
                SnackBar(content: Text(l10n.onboardingFlowVerifySignInPrompt)),
                tone: KubusSnackBarTone.warning,
              );
              return;
            }
            await _accountDraftsSettled();
            if (!mounted ||
                !attempt.sameSession ||
                (_verificationRequired &&
                    _pendingVerificationEmail!.trim().toLowerCase() !=
                        pendingEmail.toLowerCase())) {
              return;
            }
            if (_currentSessionEmailLower() != pendingEmail.toLowerCase()) {
              _showSnack(l10n.onboardingFlowVerifySessionMismatch,
                  tone: KubusSnackBarTone.error);
              return;
            }
            accountDraftLoadToken = _accountDraftLoadToken;
            try {
              if (!await _mergeProfileDraftFromAuthPayloadIfMissing(
                  loginPayload)) {
                return;
              }
              if (!mounted || !attempt.sameSession) return;
              if (!await _syncSessionProvidersAndProfile(
                  authPayload: loginPayload)) {
                return;
              }
            } catch (_) {
              // A profile refresh cannot change the credential decision.
            }
            if (!mounted ||
                !attempt.sameSession ||
                accountDraftLoadToken != _accountDraftLoadToken) {
              return;
            }
            // Reloading the signed-in drafts replaced the guest progress.
            _completed.add(_OnboardingStep.account);
            _deferred.remove(_OnboardingStep.account);
            sessionSyncedAfterCapturedLogin = true;
          } else {
            _endCapturedSignIn();
            if (!_finishSignInPromptShown) {
              _finishSignInPromptShown = true;
              _showVerificationSnack(l10n.onboardingFlowVerifySignInPrompt,
                  tone: KubusSnackBarTone.warning);
            }
            return;
          }
        }

        if (!sessionSyncedAfterCapturedLogin) {
          if (!await _syncSessionProvidersAndProfile()) return;
          if (!ownsStep() || accountDraftLoadToken != _accountDraftLoadToken) {
            return;
          }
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
        await _executeKeptActionAfterAuthentication(emailConfirmed: true);
        if (!ownsStep() || accountDraftLoadToken != _accountDraftLoadToken) {
          return;
        }
        try {
          if (!await _persistLocalDrafts()
              .timeout(const Duration(seconds: 2))) {
            return;
          }
        } catch (_) {
          // The confirmed session can continue without a saved draft.
        }
        if (!ownsStep() || accountDraftLoadToken != _accountDraftLoadToken) {
          return;
        }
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
        try {
          if (!await _persistProgress().timeout(const Duration(seconds: 2))) {
            return;
          }
        } catch (_) {
          // Keep the completed step in memory.
        }
        if (!ownsStep() || accountDraftLoadToken != _accountDraftLoadToken) {
          return;
        }
      }

      if (!mounted) return;
      setState(() {
        _refreshAuthDerivedSteps();
        _currentIndex = _nextIncompleteIndex();
      });
      _syncStepSideEffects();
      _finishScopedFlowIfSatisfied();
    } catch (error) {
      if (!ownsStep() || accountDraftLoadToken != _accountDraftLoadToken) {
        return;
      }
      if (kDebugMode) {
        debugPrint(
            'OnboardingFlowScreen._confirmVerificationAndContinue failed: ${error.runtimeType}');
      }
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted && generation == _verificationGeneration) {
        _capturedAttempt = null;
        setState(() => _verificationConfirmInFlight = false);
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
    final load = _accountDraftLoadToken;
    final owner = _actionOwner(onStep: true);
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    setState(() {
      _selectedPersona = persona;
      _personaSelectionInFlight = persona;
      _verificationDraft = _normalizeVerificationDraftForPersona(persona);
    });
    try {
      if (!await _persistLocalDrafts(owner) || !owner.current) return;
      final currentUser = profileProvider.heldProfile;
      final wallet = (currentUser?.walletAddress ?? '').trim();
      final accountKey = currentUser?.accountId ?? '';
      // A walletless (email/Google) account has no wallet but still has an
      // account id. Its role is saved against that id. A session with neither
      // (a guest walking the flow) keeps the choice in the local draft only,
      // exactly as before, and continues.
      if (wallet.isNotEmpty || accountKey.isNotEmpty) {
        await owner
            .run(() => profileProvider.setUserPersona(
                  persona,
                  persistToBackend: true,
                  throwOnBackendFailure: true,
                ))
            .timeout(const Duration(seconds: 8));
      }
      if (!owner.current) return;
      if (wallet.isNotEmpty) {
        try {
          await owner.run(() => profileProvider.loadProfile(wallet)).timeout(
                const Duration(seconds: 6),
              );
        } catch (error) {
          if (kDebugMode) {
            debugPrint(
              'OnboardingFlowScreen._applyPersonaSelection profile refresh failed: ${error.runtimeType}',
            );
          }
        }
      }
      if (!owner.current) return;
      if (!mounted) return;
      await _markCompleted(_OnboardingStep.role);
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'OnboardingFlowScreen._applyPersonaSelection failed: ${error.runtimeType}',
        );
      }
      if (!owner.current) return;
      if (!mounted) return;
      setState(() {
        _selectedPersona = persona;
        _verificationDraft = _normalizeVerificationDraftForPersona(persona);
      });
    } finally {
      if (mounted && load == _accountDraftLoadToken) {
        setState(() {
          _personaSelectionInFlight = null;
        });
      }
    }
  }

  Future<void> _handleWalletConnectLinked(String walletAddress) async {
    final owner = _actionOwner(onStep: true);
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
      await owner
          .run(() => profileProvider.loadAuthenticatedProfile())
          .timeout(const Duration(seconds: 6));
      profileReloaded = true;
    } catch (error) {
      debugPrint(
        'OnboardingFlow: post-link profile refresh failed (non-fatal, link '
        'already verified): ${error.runtimeType}',
      );
    }

    if (!owner.current) return;
    try {
      await _syncWalletBackupRequirement();
    } catch (error) {
      debugPrint(
        'OnboardingFlow: wallet backup sync after link failed (non-fatal): '
        '${error.runtimeType}',
      );
    }
    if (!owner.current) return;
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

    // The verified widget already cleared this account's link guard.
    await _markCompleted(_OnboardingStep.walletConnect);
  }

  Future<bool> _openMnemonicRevealFlow() async {
    final owner = _actionOwner(onStep: true);
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (!_walletBackupOnboardingEnabled) {
      return true;
    }
    final walletAddress = await _resolveWalletForBackupCheck();
    if (!mounted || !owner.current) return false;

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
    if (!mounted || !owner.current) return false;
    await _syncWalletBackupRequirement();
    if (!owner.current) return false;
    _refreshAuthDerivedSteps();
    return !_walletBackupStatus.mnemonicBackupRequired || completed == true;
  }

  Future<void> _handleWalletBackupIntroRevealPhrase() async {
    // Voluntary action: refresh status and update the step's done states.
    // Never auto-advances — the user stays on the optional step and continues
    // with the bottom action when ready.
    final owner = _actionOwner(onStep: true);
    await _openMnemonicRevealFlow();
    if (!owner.current) return;
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _handleWalletBackupIntroCreateEncryptedBackup() async {
    final owner = _actionOwner(onStep: true);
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
    if (!mounted || !owner.current || recoveryPassword == null) return;

    try {
      final definition =
          await owner.run(() => walletProvider.createEncryptedWalletBackup(
                recoveryPassword: recoveryPassword,
              ));
      if (!owner.current || definition == null) return;
      await _syncWalletBackupRequirement();
      if (!owner.current) return;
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
    } catch (_) {
      if (!owner.current) return;
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<void> _handleWalletBackupIntroAddPasskey() async {
    final owner = _actionOwner(onStep: true);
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
    if (!mounted || !owner.current || nickname == null) return;

    try {
      final passkey = await owner
          .run(() => walletProvider.enrollEncryptedWalletBackupPasskey(
                nickname: nickname,
              ));
      if (!owner.current || passkey == null) return;
      await _syncWalletBackupRequirement();
      if (!owner.current) return;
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
    } catch (_) {
      if (!owner.current) return;
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<OnboardingFinishResult> _finishOnboarding({
    String reason = 'step_flow_complete',
  }) async {
    if (!mounted) {
      return const OnboardingFinishResult.failed(
        OnboardingFinishFailure.sessionRestoreFailed,
      );
    }
    if (_isFinishingOnboarding) {
      return const OnboardingFinishResult.failed(
        OnboardingFinishFailure.alreadyFinishing,
      );
    }
    final owner = _actionOwner();
    bool stillOwnsFinish() =>
        owner.current && _draftOwnerAccountKey == AccountIdentity.accountKey;
    setState(() => _isFinishingOnboarding = true);

    try {
      final profileProvider =
          Provider.of<ProfileProvider>(context, listen: false);
      final api = BackendApiService();
      if (!await _persistLocalDrafts(owner) || !stillOwnsFinish()) {
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      final sessionRestored =
          await api.restoreExistingSession(allowRefresh: false);
      if (!stillOwnsFinish()) {
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      if (_isNewAccountJourney && !sessionRestored) {
        _reportProfileSaveFailed();
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      _clearPendingEmailVerificationState();
      await _syncWalletSessionIntoProviders();
      if (!stillOwnsFinish()) {
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      _refreshAuthDerivedSteps();

      if (!profileProvider.isSignedIn) {
        final authToken = (api.getAuthToken() ?? '').trim();
        if (authToken.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          if (!stillOwnsFinish()) throw StateError('Onboarding stopped');
          final storedWallet = AppConfig.web3Enabled
              ? (_currentSessionWalletAddress().isNotEmpty
                  ? _currentSessionWalletAddress()
                  : StoredWalletAddress.read(prefs,
                          const <String>['wallet_address', 'walletAddress']) ??
                      '')
              : '';
          if (storedWallet.isNotEmpty) {
            try {
              await owner
                  .run(() => profileProvider.loadProfile(storedWallet))
                  .timeout(const Duration(seconds: 6));
            } catch (_) {
              // Keep onboarding completion resilient even when profile hydration
              // is temporarily unavailable.
            }
            if (!stillOwnsFinish()) {
              return const OnboardingFinishResult.failed(
                OnboardingFinishFailure.sessionRestoreFailed,
              );
            }
            _refreshAuthDerivedSteps();
          }
        }
      }

      if (_isNewAccountJourney && !profileProvider.isSignedIn) {
        _reportProfileSaveFailed();
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }

      if (profileProvider.isSignedIn) {
        final profileSaved = await _syncLocalProfileDraftToBackendIfPossible();
        if (!stillOwnsFinish()) {
          return const OnboardingFinishResult.failed(
            OnboardingFinishFailure.sessionRestoreFailed,
          );
        }
        if (!profileSaved) {
          return const OnboardingFinishResult.failed(
            OnboardingFinishFailure.profileSaveFailed,
          );
        }
        final uploadedAvatarUrl = _pendingAvatarSaveRequested
            ? await _flushPendingAvatarUploadIfPossible()
            : null;
        if (!stillOwnsFinish()) {
          return const OnboardingFinishResult.failed(
            OnboardingFinishFailure.sessionRestoreFailed,
          );
        }
        if (_pendingAvatarSaveRequested && _pendingAvatarBytes != null) {
          return const OnboardingFinishResult.failed(
            OnboardingFinishFailure.profileSaveFailed,
          );
        }
        if (!mounted) {
          return const OnboardingFinishResult.failed(
            OnboardingFinishFailure.sessionRestoreFailed,
          );
        }
        // Rehydrate the profile (and pin the uploaded avatar if needed) so the
        // main shell renders the onboarding-selected avatar immediately.
        await _ensureAvatarHydratedForMainShell(
          profileProvider,
          uploadedAvatarUrl,
        );
        if (!mounted || !stillOwnsFinish()) {
          return const OnboardingFinishResult.failed(
            OnboardingFinishFailure.sessionRestoreFailed,
          );
        }
      }

      if (!await _persistLocalDrafts(owner) || !stillOwnsFinish()) {
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      final prefs = await SharedPreferences.getInstance();
      if (!stillOwnsFinish()) throw StateError('Onboarding stopped');
      await prefs.setBool('has_seen_permissions', true);
      if (!stillOwnsFinish()) {
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      await OnboardingStateService.markCompleted(
        isCurrent: stillOwnsFinish,
        prefs: prefs,
        authOnboardingScopeKey: _flowScopeKey,
      );
      if (!stillOwnsFinish() ||
          !await _persistProgress() ||
          !stillOwnsFinish()) {
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      unawaited(TelemetryService().trackOnboardingComplete(reason: reason));

      if (!mounted) {
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      _navigateToCompletion();
      return const OnboardingFinishResult.completed();
    } catch (error) {
      if (!stillOwnsFinish()) {
        return const OnboardingFinishResult.failed(
          OnboardingFinishFailure.sessionRestoreFailed,
        );
      }
      if (kDebugMode) {
        debugPrint('Onboarding finish failed: ${error.runtimeType}');
      }
      _reportProfileSaveFailed();
      return const OnboardingFinishResult.failed(
        OnboardingFinishFailure.sessionRestoreFailed,
      );
    } finally {
      if (mounted && owner.current) {
        setState(() => _isFinishingOnboarding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_authBusy,
        child: _buildFlow(context),
      );

  Widget _buildFlow(BuildContext context) {
    context.watch<ProfileProvider>();
    context.watch<AccountVerificationProvider?>();
    context.watch<PendingActionProvider?>();
    if (_isInitializing) {
      return const Scaffold(
        body: Center(child: InlineLoading(width: 40, height: 40)),
      );
    }
    return KeyboardInsetPadding(
      child: _buildIntroductionPage(AppLocalizations.of(context)!),
    );
  }

  Widget _buildIntroductionPage(AppLocalizations l10n) {
    if (_isWelcomePhase ||
        _currentStep == _OnboardingStep.welcome && !_hasKeptAction) {
      return HelloPage(
        title: l10n.introHelloTitle,
        headline: l10n.introHelloHeadline,
        benefits: <IntroductionBenefit>[
          IntroductionBenefit(
            label: l10n.introHelloBenefitMap,
            modelCode: 'street_art_scout',
            category: 'street_art',
          ),
          IntroductionBenefit(
            label: l10n.introHelloBenefitWorks,
            modelCode: 'first_ar_view',
            category: 'ar',
          ),
          IntroductionBenefit(
            label: l10n.introHelloBenefitFeed,
            modelCode: 'community_builder',
            category: 'community',
          ),
        ],
        makeAccountLabel: l10n.introHelloMakeAccount,
        existingAccountLabel: l10n.introHelloExistingAccount,
        lookAroundLabel: l10n.introHelloLookAround,
        accountClosureLabel: l10n.introHelloCloseAccount,
        onMakeAccount: () => unawaited(
          _beginNewAccountJourney(afterWelcome: true),
        ),
        onExistingAccount: () => Navigator.of(context).pushNamed('/sign-in'),
        onLookAround: () => unawaited(_selectGuestBranch()),
        onAccountClosure: () =>
            Navigator.of(context).pushNamed('/account-closure'),
        desktopModels: _introductionModels(),
      );
    }

    if (_currentStep == _OnboardingStep.welcome &&
        _isNewAccountJourney &&
        _hasKeptAction) {
      return _buildHelloAfterAction(l10n);
    }

    final progress = _progressForCurrentStep();
    final stepIndex = progress?.progressIndex;
    final stepCount = progress?.progressTotal;
    final announcement = stepIndex == null || stepCount == null
        ? null
        : l10n.introStepAnnouncement(stepIndex, stepCount);
    final pendingAction = _keptActionIntent();
    final actionWaitLine = _hasKeptAction && pendingAction != null
        ? _actionWaitLine(l10n, pendingAction)
        : null;

    switch (_currentStep) {
      case _OnboardingStep.welcome:
        return _buildHelloAfterAction(l10n);
      case _OnboardingStep.account:
        final currentProfile =
            Provider.of<ProfileProvider>(context, listen: false).heldProfile;
        return IntroductionFrame(
          title: l10n.introNewAccountTitle,
          desktopContentTop: 120,
          desktopContentMaxWidth: 610,
          desktopContentX: 500,
          stepIndex: stepIndex,
          stepCount: stepCount,
          stepAnnouncement: announcement,
          onBack: _goBackStep,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (actionWaitLine != null) ...<Widget>[
                Text(actionWaitLine, style: KubusFamilyType.of(context).lede),
                const SizedBox(height: KubusSpace.s21),
              ],
              _AccountStep(
                newAccountOnly: _isNewAccountJourney,
                profileDisplayName: (_localProfileDraft['displayName'] ??
                        currentProfile?.displayName ??
                        '')
                    .trim(),
                onAuthCompleted: _handleEmbeddedRegistrationSuccess,
                onEmailRegistrationAttempted:
                    _handleEmbeddedEmailRegistrationAttempted,
                onEmailRegistrationCaptured:
                    _handleEmbeddedEmailRegistrationCaptured,
                onEmailCredentialsCaptured:
                    _handleEmbeddedEmailCredentialsCaptured,
                onVerificationRequired: _handleEmbeddedVerificationRequired,
                onSignInSuccess: _handleEmbeddedSignInSuccess,
                onSignInNeedsVerification:
                    _handleEmbeddedSignInNeedsVerification,
                onSwitchToSignIn: _clearPendingAccountCreationForVerification,
                onSwitchToRegister: _clearPendingAccountCreationForVerification,
                onBusyChanged: _setAuthBusy,
                preferredAuthMethod: _pendingPreferredAuthMethod,
                onPreferredAuthMethodConsumed: () {
                  if (_pendingPreferredAuthMethod == null) return;
                  setState(() => _pendingPreferredAuthMethod = null);
                },
              ),
            ],
          ),
        );
      case _OnboardingStep.verifyEmail:
        return IntroductionFrame(
          title: l10n.introAlmostTitle,
          desktopContentTop: 120,
          desktopContentMaxWidth: 610,
          desktopContentX: 500,
          stepIndex: stepIndex,
          stepCount: stepCount,
          stepAnnouncement: announcement,
          onBack: _goBackStep,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_verificationConfirmInFlight &&
                  (_capturedAttempt != null || _emailVerifiedConfirmed))
                Text(l10n.onboardingFlowVerifySigningIn,
                    style: KubusFamilyType.of(context).lede)
              else ...[
                if (actionWaitLine != null) ...<Widget>[
                  Text(actionWaitLine, style: KubusFamilyType.of(context).lede),
                  const SizedBox(height: KubusSpace.s21),
                ],
                _VerifyEmailStep(
                  body: _verificationMailNotSent
                      ? l10n.authVerifyEmailNotSent
                      : l10n.onboardingFlowVerifyLastBody,
                  email: _pendingVerificationEmail,
                  isVerified: _emailVerifiedConfirmed,
                  isSignedIn: Provider.of<ProfileProvider>(context).isSignedIn,
                  requiresFinishSignIn: _verificationRequired &&
                      _emailVerifiedConfirmed &&
                      !_sessionMatchesPendingVerificationEmail(),
                  isRefreshingVerification:
                      _verificationPollInFlight || _verificationConfirmInFlight,
                  onRefreshVerification: _handleManualVerificationRefresh,
                  onAuthSuccess: _handleEmbeddedSignInSuccess,
                  onVerificationRequired:
                      _handleEmbeddedSignInNeedsVerification,
                  onBusyChanged: _setAuthBusy,
                  onResent: () =>
                      setState(() => _verificationMailNotSent = false),
                ),
              ],
            ],
          ),
        );
      case _OnboardingStep.role:
        return YouPage(
          title: l10n.introYouTitle,
          groupLabel: l10n.introYouGroup,
          choices: _introductionChoices(l10n),
          selectedId: switch (_selectedPersona ?? _trustedProviderPersona) {
            UserPersona.lover => 'look',
            UserPersona.creator => 'make',
            UserPersona.institution => 'show',
            null => null,
          },
          settingsNote: l10n.introYouSettings,
          requiredReason: l10n.introYouRequired,
          continueLabel: l10n.introContinue,
          saveFailureFallback: l10n.introYouSaveFailed,
          onSelectionChanged: _selectIntroductionPersona,
          onContinue: _continueIntroductionPersona,
          stepIndex: stepIndex,
          stepCount: stepCount,
          stepAnnouncement: announcement,
          onBack: _goBackStep,
        );
      case _OnboardingStep.profile:
        return _buildProfilePage(l10n, stepIndex, stepCount, announcement);
      case _OnboardingStep.verification:
        return _buildApprovalPage(l10n, stepIndex, stepCount, announcement);
      case _OnboardingStep.walletConnect:
        return WalletIntroductionPage(
          title: l10n.introWalletTitle,
          rows: const <IntroductionOptionRow>[],
          actionFailureFallback: l10n.introWalletFailed,
          actionContent: OnboardingWalletConnectStep(
            onWalletLinked: _handleWalletConnectLinked,
          ),
          laterLabel: widget.requiresWalletSetup || _accountRequiresWalletSetup
              ? null
              : l10n.introWalletLater,
          onLater: widget.requiresWalletSetup || _accountRequiresWalletSetup
              ? null
              : _deferCurrentStep,
          stepIndex: stepIndex,
          stepCount: stepCount,
          stepAnnouncement: announcement,
          onBack: _goBackStep,
        );
      case _OnboardingStep.walletBackupIntro:
        return _buildBackupPage(l10n, stepIndex, stepCount, announcement);
      case _OnboardingStep.accountPermissions:
      case _OnboardingStep.guestPermissions:
        return _buildAllowPage(l10n, stepIndex, stepCount, announcement);
      case _OnboardingStep.walletBackup:
        return _buildBackupPage(l10n, stepIndex, stepCount, announcement);
      case _OnboardingStep.done:
        return _buildAllowPage(l10n, stepIndex, stepCount, announcement);
    }
  }

  List<IntroductionMapModel> _introductionModels() =>
      const <IntroductionMapModel>[
        IntroductionMapModel(
          id: 'look',
          modelCode: 'art_explorer',
          category: 'discovery',
        ),
        IntroductionMapModel(
          id: 'make',
          modelCode: 'street_art_curator',
          category: 'street_art',
        ),
        IntroductionMapModel(
          id: 'show',
          modelCode: 'art_museum',
          category: 'exhibition',
          steps: 2,
        ),
      ];

  List<IntroductionPersonaChoice> _introductionChoices(AppLocalizations l10n) =>
      <IntroductionPersonaChoice>[
        IntroductionPersonaChoice(
          id: 'look',
          modelCode: 'art_explorer',
          category: 'discovery',
          title: l10n.introYouLook,
          subtitle: l10n.introYouLookSubtitle,
          description: l10n.introYouLookDescription,
        ),
        IntroductionPersonaChoice(
          id: 'make',
          modelCode: 'street_art_curator',
          category: 'street_art',
          title: l10n.introYouMake,
          subtitle: l10n.introYouMakeSubtitle,
          description: l10n.introYouMakeDescription,
        ),
        IntroductionPersonaChoice(
          id: 'show',
          modelCode: 'art_museum',
          category: 'exhibition',
          title: l10n.introYouShow,
          subtitle: l10n.introYouShowSubtitle,
          description: l10n.introYouShowDescription,
          steps: 2,
        ),
      ];

  Widget _buildHelloAfterAction(AppLocalizations l10n) {
    final action = _keptActionIntent();
    final targetLabel = _keptActionTarget(l10n, action);
    final waiting = action == null ||
        action.status != PendingActionStatus.done &&
            action.status != PendingActionStatus.failed &&
            action.status != PendingActionStatus.entryRestored;
    final failure = action?.failureMessageId == null
        ? null
        : _pendingActionFailureSentence(l10n, action!);
    return HelloAfterActionPage(
      title: l10n.introHelloTitle,
      completedHeadline:
          _pendingActionCompletedSentence(l10n, action, targetLabel)
              .replaceFirstMapped(
        // A stand-in opens the sentence in lowercase; a name keeps its own.
        RegExp('^\\p{Ll}', unicode: true),
        (first) => (action?.targetLabel ?? '').trim().isEmpty
            ? first[0]!.toUpperCase()
            : first[0]!,
      ),
      completedDetail: action?.actionType == PendingActionType.save
          ? l10n.introHelloSavedDetail
          : '',
      waitingHeadline: l10n.introHelloWaitHeadline,
      waitingDetail: !waiting
          ? ''
          : action == null
              ? l10n.introHelloWaitHeadline
              : _actionWaitLine(l10n, action),
      failureSentence: failure,
      waiting: waiting,
      subjectLabel: targetLabel,
      subjectPicture: _actionSubjectPicture(action),
      continueLabel: failure == null
          ? l10n.introContinue
          : l10n.introHelloBackToWork(targetLabel),
      actionFailureFallback: l10n.introActionFailed,
      onContinue: () async {
        if (failure != null) {
          _navigateToCompletion();
          return null;
        }
        await _markCompleted(_OnboardingStep.welcome);
        return null;
      },
      onBack: _goBackStep,
    );
  }

  PendingActionIntent? _keptActionIntent() {
    try {
      final actions =
          Provider.of<PendingActionProvider>(context, listen: false);
      return actions.pending ?? actions.lastSettled;
    } catch (_) {
      return null;
    }
  }

  /// What the kept action is about: its recorded name, or what kind it is. A
  /// post has no title of its own.
  String _keptActionTarget(AppLocalizations l10n, PendingActionIntent? action) {
    final label = (action?.targetLabel ?? '').trim();
    if (label.isNotEmpty) return label;
    return action?.targetType == PendingActionTargetType.post
        ? l10n.introActionPostFallback
        : l10n.introActionTargetFallback;
  }

  String _actionWaitLine(AppLocalizations l10n, PendingActionIntent action) {
    final verb = switch (action.actionType) {
      PendingActionType.save => l10n.introActionSaving,
      PendingActionType.like => l10n.introActionLiking,
      PendingActionType.follow => l10n.introActionFollowing,
      PendingActionType.comment ||
      PendingActionType.contribute ||
      PendingActionType.claimInstitution ||
      PendingActionType.claimMarker ||
      PendingActionType.addMarker ||
      PendingActionType.supportContact ||
      PendingActionType.supportBug ||
      PendingActionType.supportReply =>
        '',
    };
    final emailWaitLine = l10n.introActionWaitLine(
      verb,
      _keptActionTarget(l10n, action),
    );
    return PendingActionCopy.accountStep(
      localeName: l10n.localeName,
      actionType: action.actionType,
      status: action.status,
      beforeMethodLine: l10n.introActionBeforeMethod,
      emailWaitLine: emailWaitLine,
    );
  }

  String _pendingActionCompletedSentence(
    AppLocalizations l10n,
    PendingActionIntent? action,
    String target,
  ) {
    if (action == null) return l10n.introHelloWaitHeadline;
    final readySentence = PendingActionCopy.ready(
      l10n.localeName,
      action.actionType,
    );
    if (readySentence != null) return readySentence;
    return switch (action.actionType) {
      PendingActionType.save => l10n.introHelloActionSaved(target),
      PendingActionType.like => l10n.introHelloActionLiked(target),
      PendingActionType.follow => l10n.introHelloActionFollowed(target),
      PendingActionType.comment || PendingActionType.contribute => '',
      PendingActionType.claimInstitution =>
        l10n.introHelloActionClaimInstitution,
      PendingActionType.claimMarker => l10n.introHelloActionClaimMarker,
      PendingActionType.addMarker => l10n.introHelloActionAddMarker,
      PendingActionType.supportContact ||
      PendingActionType.supportBug ||
      PendingActionType.supportReply =>
        '',
    };
  }

  String _pendingActionFailureSentence(
    AppLocalizations l10n,
    PendingActionIntent action,
  ) =>
      switch (action.actionType) {
        PendingActionType.save => l10n.pendingActionSaveFailed,
        PendingActionType.like => l10n.pendingActionLikeFailed,
        PendingActionType.follow => l10n.pendingActionFollowFailed,
        PendingActionType.comment => l10n.pendingActionCommentFailed,
        PendingActionType.contribute => l10n.pendingActionContributeFailed,
        PendingActionType.claimInstitution =>
          l10n.pendingActionClaimInstitutionFailed,
        PendingActionType.claimMarker => l10n.pendingActionClaimMarkerFailed,
        PendingActionType.addMarker => l10n.pendingActionAddMarkerFailed,
        PendingActionType.supportContact =>
          l10n.pendingActionSupportContactFailed,
        PendingActionType.supportBug => l10n.pendingActionSupportBugFailed,
        PendingActionType.supportReply => l10n.pendingActionSupportReplyFailed,
      };

  Widget _actionSubjectPicture(PendingActionIntent? action) {
    final targetId = action?.targetId ?? '';
    final fallback = action?.targetType == PendingActionTargetType.user ||
            action?.targetType == PendingActionTargetType.institution
        ? DefaultPortrait(
            subjectId: targetId,
            isInstitution:
                action?.targetType == PendingActionTargetType.institution,
            size: 96,
          )
        : ArtworkCoverFallback(recordId: targetId);
    final raw = action?.targetImageUrl;
    final resolved = MediaUrlResolver.resolveDisplayUrl(raw) ??
        MediaUrlResolver.resolve(raw);
    if ((resolved ?? '').trim().isEmpty) return fallback;
    return Image.network(
      resolved!,
      width: 96,
      height: 96,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback,
    );
  }

  Widget _buildProfilePage(
    AppLocalizations l10n,
    int? stepIndex,
    int? stepCount,
    String? announcement,
  ) {
    final user =
        Provider.of<ProfileProvider>(context, listen: false).heldProfile;
    final persona = _effectivePersona;
    final kind = switch (persona) {
      UserPersona.creator => IntroductionProfileKind.artist,
      UserPersona.institution => IntroductionProfileKind.institution,
      _ => IntroductionProfileKind.person,
    };
    final avatar = (_localProfileDraft['avatar'] ?? user?.avatar ?? '').trim();
    final resolvedAvatar = MediaUrlResolver.resolveDisplayUrl(avatar) ??
        MediaUrlResolver.resolve(avatar);
    final Widget photo = _pendingAvatarBytes != null
        ? Image.memory(_pendingAvatarBytes!,
            width: 97, height: 97, fit: BoxFit.cover)
        : (resolvedAvatar ?? '').trim().isEmpty
            ? DefaultPortrait(
                subjectId: user?.accountId ?? 'introduction-profile',
                isInstitution: kind == IntroductionProfileKind.institution,
                size: 97,
              )
            : Image.network(
                resolvedAvatar!,
                width: 97,
                height: 97,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => DefaultPortrait(
                  subjectId: user?.accountId ?? 'introduction-profile',
                  isInstitution: kind == IntroductionProfileKind.institution,
                  size: 97,
                ),
              );
    return ProfilePage(
      title: l10n.introProfileTitle,
      kind: kind,
      photo: photo,
      photoLabel: l10n.introProfilePhoto,
      addPhotoLabel: l10n.introProfileAddPhoto,
      nameLabel: l10n.introProfileName,
      usernameLabel: l10n.introProfileUsername,
      aboutLabel: l10n.introProfileAbout,
      aboutHint: l10n.introProfileAboutHint,
      practiceLabel: l10n.introProfilePractice,
      yearsLabel: l10n.introProfileYears,
      websiteLabel: l10n.introProfileWebsite,
      saveLabel: l10n.introProfileSave,
      laterLabel: l10n.introProfileLater,
      actionFailureFallback: l10n.introProfileSaveFailed,
      initialName: _localProfileDraft['displayName'] ?? user?.displayName ?? '',
      initialUsername: _localProfileDraft['username'] ?? user?.username ?? '',
      initialAbout: _localProfileDraft['bio'] ?? user?.bio ?? '',
      initialPractice: _localProfileDraft['fieldOfWork'] ?? '',
      initialYears: _localProfileDraft['yearsActive'] ?? '',
      initialWebsite: _localProfileDraft['website'] ?? '',
      onChoosePhoto: _chooseIntroductionPhoto,
      onSave: _saveIntroductionProfile,
      onLater: _deferCurrentStep,
      stepIndex: stepIndex,
      stepCount: stepCount,
      stepAnnouncement: announcement,
      onBack: _goBackStep,
    );
  }

  IntroductionApprovalState _approvalPageState(
    IntroductionApprovalStatus status,
  ) =>
      switch (status) {
        IntroductionApprovalStatus.loading => IntroductionApprovalState.loading,
        IntroductionApprovalStatus.unavailable =>
          IntroductionApprovalState.unavailable,
        IntroductionApprovalStatus.pending => IntroductionApprovalState.pending,
        IntroductionApprovalStatus.approved =>
          IntroductionApprovalState.approved,
        IntroductionApprovalStatus.notSubmitted ||
        IntroductionApprovalStatus.notRequired =>
          IntroductionApprovalState.needsReview,
      };

  Widget _buildApprovalPage(
    AppLocalizations l10n,
    int? stepIndex,
    int? stepCount,
    String? announcement,
  ) {
    final persona = _effectivePersona;
    final role = persona == UserPersona.institution
        ? IntroductionApprovalRole.institution
        : IntroductionApprovalRole.artist;
    final status = _introductionApprovalStatus(persona);
    final sentence = switch (status) {
      IntroductionApprovalStatus.pending => l10n.introApprovalPending,
      IntroductionApprovalStatus.approved => l10n.introApprovalApproved,
      IntroductionApprovalStatus.loading => l10n.commonLoading,
      IntroductionApprovalStatus.unavailable => l10n.introNotLoaded,
      IntroductionApprovalStatus.notRequired ||
      IntroductionApprovalStatus.notSubmitted =>
        l10n.introApprovalBody,
    };
    return ApprovalPage(
      title: l10n.introApprovalTitle,
      role: role,
      state: _approvalPageState(status),
      statusSentence: sentence,
      portfolioLabel: l10n.introApprovalPortfolio,
      focusLabel: l10n.introApprovalFocus,
      focusHint: l10n.introApprovalFocusHint,
      statementLabel: l10n.introApprovalStatement,
      sendLabel: l10n.introApprovalSend,
      continueLabel: l10n.introContinue,
      laterLabel: role == IntroductionApprovalRole.institution
          ? l10n.introApprovalInstitutionLater
          : l10n.introApprovalLater,
      failureFallback: l10n.introApprovalSendFailed,
      retryLabel: l10n.verificationCtaRetry,
      onRetry: () async {
        final owner = _actionOwner(onStep: true);
        final verification = context.read<AccountVerificationProvider>();
        await owner.run(verification.refresh);
        return owner.current ? null : l10n.introActionFailed;
      },
      onSend: _sendIntroductionApproval,
      onContinue: () async {
        final owner = _actionOwner();
        await _markCompleted(_OnboardingStep.verification);
        return owner.current &&
                _completed.contains(_OnboardingStep.verification)
            ? null
            : l10n.introActionFailed;
      },
      onLater: _deferCurrentStep,
      institutionClaimPanel: role == IntroductionApprovalRole.institution
          ? InstitutionVerificationPanel(
              onRequestSent: () => unawaited(
                Provider.of<AccountVerificationProvider>(context, listen: false)
                    .refresh(),
              ),
            )
          : null,
      initialPortfolio: _verificationDraft?.portfolioUrl ?? '',
      initialFocus: _verificationDraft?.medium ?? '',
      initialStatement: _verificationDraft?.statement ?? '',
      stepIndex: stepIndex,
      stepCount: stepCount,
      stepAnnouncement: announcement,
      onBack: _goBackStep,
    );
  }

  Future<String?> _sendIntroductionApproval(
    IntroductionApprovalDraft draft,
  ) async {
    final action = _actionOwner();
    final owner = _actionOwner(onStep: true);
    _verificationDraft = _VerificationDraftRecord(
      portfolioUrl: draft.portfolio.trim(),
      medium: draft.focus.trim(),
      statement: draft.statement.trim(),
    );
    final failure = AppLocalizations.of(context)!.introApprovalSendFailed;
    if (!await _persistLocalDrafts(owner) || !owner.current) return failure;
    await _submitVerification(owner);
    return action.current && _completed.contains(_OnboardingStep.verification)
        ? null
        : failure;
  }

  Widget _buildBackupPage(
    AppLocalizations l10n,
    int? stepIndex,
    int? stepCount,
    String? announcement,
  ) =>
      BackupIntroductionPage(
        title: l10n.introWalletBackupTitle,
        rows: <IntroductionOptionRow>[
          IntroductionOptionRow(
            id: 'recovery-phrase',
            title: l10n.onboardingFlowWalletBackupIntroRecoveryPhraseLabel,
            description: l10n.onboardingFlowWalletBackupIntroRecoveryPhraseBody,
            actionLabel: l10n.introWalletBackupShow,
            statusLabel: _hasRecoveryPhraseBackup
                ? l10n.introWalletBackupDone
                : l10n.introWalletBackupNotDone,
            onAction: () async {
              await _handleWalletBackupIntroRevealPhrase();
              return null;
            },
          ),
          IntroductionOptionRow(
            id: 'encrypted-backup',
            title: l10n.onboardingFlowWalletBackupIntroEncryptedBackupLabel,
            description:
                l10n.onboardingFlowWalletBackupIntroEncryptedBackupBody,
            actionLabel: l10n.introWalletCreate,
            statusLabel: _walletBackupStatus.hasEncryptedServerBackup
                ? l10n.introWalletBackupDone
                : l10n.introWalletBackupNotDone,
            onAction: () async {
              await _handleWalletBackupIntroCreateEncryptedBackup();
              return null;
            },
          ),
          if (_walletBackupStatus.hasEncryptedServerBackup &&
              kIsWeb &&
              AppConfig.isFeatureEnabled('walletBackupPasskeyWeb'))
            IntroductionOptionRow(
              id: 'passkey',
              title: l10n.onboardingFlowWalletBackupIntroPasskeyLabel,
              description: l10n.onboardingFlowWalletBackupIntroPasskeyBody,
              actionLabel: l10n.introWalletConnect,
              statusLabel: _walletBackupStatus.hasPasskeyProtection
                  ? l10n.introWalletBackupDone
                  : l10n.introWalletBackupNotDone,
              onAction: () async {
                await _handleWalletBackupIntroAddPasskey();
                return null;
              },
            ),
        ],
        laterLabel: l10n.introWalletBackupLater,
        actionFailureFallback: l10n.introWalletBackupFailed,
        onLater: _deferCurrentStep,
        stepIndex: stepIndex,
        stepCount: stepCount,
        stepAnnouncement: announcement,
        onBack: _goBackStep,
      );

  Widget _buildAllowPage(
    AppLocalizations l10n,
    int? stepIndex,
    int? stepCount,
    String? announcement,
  ) {
    final isGuest = _currentStep == _OnboardingStep.guestPermissions;
    final finalAction = isGuest
        ? IntroductionAllowAction.openMap
        : _hasKeptAction
            ? IntroductionAllowAction.backToWork
            : IntroductionAllowAction.openMap;
    return AllowPage(
      title: l10n.introAllowTitle,
      permissionRows: <IntroductionPermissionRow>[
        IntroductionPermissionRow(
          id: 'location',
          title: l10n.introAllowLocation,
          description: l10n.introAllowLocationDescription,
          icon: KubusGlyph.locate,
          status: _locationEnabled
              ? IntroductionPermissionStatus.allowed
              : IntroductionPermissionStatus.notAsked,
          statusLabel: _locationEnabled
              ? l10n.introAllowStateAllowed
              : l10n.introAllowStateNotAsked,
          actionLabel: l10n.introAllowAsk,
          failureSentence: l10n.introAllowLocationFailed,
          onAction: () async {
            await _requestPermission(Permission.location);
            return null;
          },
        ),
        IntroductionPermissionRow(
          id: 'notifications',
          title: l10n.introAllowNotifications,
          description: l10n.introAllowNotificationsDescription,
          icon: KubusGlyph.bell,
          status: _notificationEnabled
              ? IntroductionPermissionStatus.allowed
              : IntroductionPermissionStatus.notAsked,
          statusLabel: _notificationEnabled
              ? l10n.introAllowStateAllowed
              : l10n.introAllowStateNotAsked,
          actionLabel: l10n.introAllowAsk,
          failureSentence: l10n.introAllowNotificationsFailed,
          onAction: () async {
            await _requestPermission(Permission.notification);
            return null;
          },
        ),
      ],
      models: _introductionChoices(l10n),
      selectedModelId: switch (_selectedPersona ?? _trustedProviderPersona) {
        UserPersona.lover => 'look',
        UserPersona.creator => 'make',
        UserPersona.institution => 'show',
        null => null,
      },
      finalAction: finalAction,
      finalActionLabel: finalAction == IntroductionAllowAction.backToWork
          ? l10n.introAllowBackToWork(
              _keptActionTarget(l10n, _keptActionIntent()),
            )
          : l10n.introAllowOpenMap,
      actionFailureFallback: l10n.introAllowMapFailed,
      permissionNote: l10n.introAllowNotNeeded,
      mapDescription: l10n.introHelloHeadline,
      onFinish: () async {
        _opensMap = finalAction == IntroductionAllowAction.openMap;
        if (isGuest) {
          _navigateToCompletion();
          return null;
        }
        final owner = _actionOwner(onStep: true);
        final failure = AppLocalizations.of(context)!.introActionFailed;
        const step = _OnboardingStep.accountPermissions;
        if (!await _persistProgress(completing: step) || !owner.current) {
          return failure;
        }
        _completed.add(step);
        _deferred.remove(step);
        final result = await _finishOnboarding(reason: 'allow');
        return owner.current && result.didComplete ? null : failure;
      },
      stepIndex: stepIndex,
      stepCount: stepCount,
      stepAnnouncement: announcement,
      onBack: _goBackStep,
    );
  }
}

class _AccountStep extends StatefulWidget {
  const _AccountStep({
    required this.profileDisplayName,
    required this.onAuthCompleted,
    required this.onEmailRegistrationAttempted,
    required this.onEmailRegistrationCaptured,
    required this.onEmailCredentialsCaptured,
    required this.onVerificationRequired,
    required this.onSignInSuccess,
    required this.onSignInNeedsVerification,
    required this.onSwitchToSignIn,
    required this.onSwitchToRegister,
    required this.onBusyChanged,
    required this.newAccountOnly,
    this.preferredAuthMethod,
    this.onPreferredAuthMethodConsumed,
  });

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
  final VoidCallback onSwitchToSignIn;
  final VoidCallback onSwitchToRegister;
  final ValueChanged<bool> onBusyChanged;
  final bool newAccountOnly;
  final PreferredAuthMethod? preferredAuthMethod;
  final VoidCallback? onPreferredAuthMethodConsumed;

  @override
  State<_AccountStep> createState() => _AccountStepState();
}

class _AccountStepState extends State<_AccountStep> {
  late bool _showRegistration;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _showRegistration = widget.newAccountOnly;
  }

  @override
  void didUpdateWidget(_AccountStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.newAccountOnly != widget.newAccountOnly) {
      _showRegistration = widget.newAccountOnly;
    }
  }

  void _setBusy(bool busy) {
    widget.onBusyChanged(busy);
    if (mounted && busy != _busy) setState(() => _busy = busy);
  }

  @override
  Widget build(BuildContext context) {
    if (_showRegistration) {
      return AuthMethodsPanel(
        embedded: true,
        googleAuthOrigin: 'onboarding',
        onAuthSuccess: widget.onAuthCompleted,
        requireUsernameForEmailRegistration: true,
        preferredAuthMethod: widget.preferredAuthMethod,
        onPreferredAuthMethodConsumed: widget.onPreferredAuthMethodConsumed,
        preferredEmailGreetingName: widget.profileDisplayName.trim().isEmpty
            ? null
            : widget.profileDisplayName.trim(),
        onEmailRegistrationAttempted: (email) =>
            unawaited(widget.onEmailRegistrationAttempted(email)),
        onEmailRegistrationCaptured: widget.onEmailRegistrationCaptured,
        onEmailCredentialsCaptured: widget.onEmailCredentialsCaptured,
        onVerificationRequired: widget.onVerificationRequired,
        onSwitchToSignIn: () {
          if (!_busy) {
            widget.onSwitchToSignIn();
            setState(() => _showRegistration = false);
          }
        },
        onBusyChanged: _setBusy,
      );
    }
    return SignInScreen(
      embedded: true,
      googleAuthOrigin: 'onboarding',
      onAuthSuccess: widget.onSignInSuccess,
      onVerificationRequired: (email) =>
          unawaited(widget.onSignInNeedsVerification(email)),
      onSwitchToRegister: () {
        if (!_busy) {
          widget.onSwitchToRegister();
          setState(() => _showRegistration = true);
        }
      },
      onBusyChanged: _setBusy,
    );
  }
}

class _VerifyEmailStep extends StatelessWidget {
  const _VerifyEmailStep({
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
    return SingleChildScrollView(
      child: _InlineVerificationPanel(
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
    );
  }
}

class _InlineVerificationPanel extends StatefulWidget {
  const _InlineVerificationPanel({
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
    final route = ModalRoute.of(context);
    final owner =
        AuthAttempt(accountHeld: () => mounted && (route?.isActive ?? true));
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
      if (!owner.current) return;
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
      if (!owner.current) return;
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
        Text(widget.body,
            style: Theme.of(context)
                .textTheme
                .bodyLarge
                ?.copyWith(color: scheme.onSurface)),
        const SizedBox(height: KubusSpace.s13),
        if (widget.email.isNotEmpty)
          Text(
            '${AppLocalizations.of(context)!.commonEmail}: ${widget.email}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        const SizedBox(height: KubusSpace.s13),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: widget.isVerified
                ? scheme.primaryContainer
                : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(KubusRadius.md),
            border: Border.all(
              color: widget.isVerified ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.isVerified
                    ? Icons.check_circle_outline
                    : Icons.mark_email_unread_outlined,
                size: 18,
                color: widget.isVerified ? scheme.primary : scheme.onSurface,
              ),
              const SizedBox(width: KubusSpace.s8),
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
                            ? scheme.primary
                            : scheme.onSurface,
                      ),
                ),
              ),
            ],
          ),
        ),
        if (!widget.isVerified) ...[
          const SizedBox(height: KubusSpace.s13),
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
    final route = ModalRoute.of(context);
    final owner =
        AuthAttempt(accountHeld: () => mounted && (route?.isActive ?? true));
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
      final result = await signInThroughSecondStep(
        context,
        () => owner.run(() => BackendApiService().loginWithEmail(
              email: widget.email,
              password: password,
            )),
      );
      if (result == null || !mounted || !owner.current) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.onboardingFlowSignedInFinishing)),
        tone: KubusSnackBarTone.success,
      );
      await widget.onAuthSuccess(result);
    } on BackendApiRequestException catch (error) {
      if (!owner.current) return;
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
      if (!owner.current) return;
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
