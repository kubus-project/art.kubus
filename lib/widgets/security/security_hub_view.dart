import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'recent_sign_in_sheet.dart';
import '../inline_loading.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/profile_provider.dart';
import '../../providers/security_gate_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../screens/web3/wallet/mnemonic_reveal_screen.dart';
import '../../services/backend_api_service.dart';
import '../../services/auth/two_factor_required.dart';
import '../../services/encrypted_wallet_backup_service.dart';
import '../../services/passkey_error_mapper.dart';
import '../../services/passkey_protection_service.dart';
import '../../services/security/pin_management.dart';
import '../../services/settings_service.dart';
import '../../services/wallet_backup_passkey_service.dart';
import '../../services/wallet_recovery_flow_service.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_problem_line.dart';
import '../common/kubus_sheet.dart';
import '../forms/kubus_form.dart';
import '../glass_components.dart';
import '../home/home_parts.dart';
import '../kubus_button.dart';
import '../kubus_snackbar.dart';
import '../navigation/kubus_page.dart';
import '../navigation/kubus_place.dart';
import '../wallet_backup_prompts.dart';
import 'security_danger_zone.dart';
import 'security_method_row.dart';

enum SecurityHubMode {
  requiredSetup,
  manage,
}

enum SecuritySection {
  localDevice,
  account,
  wallet,
  danger,
}

enum _RequiredSetupStep {
  pin,
  biometrics,
}

class SecurityHubView extends StatefulWidget {
  const SecurityHubView({
    super.key,
    required this.mode,
    this.initialSection = SecuritySection.account,
    this.onRequiredSetupComplete,
    this.onBackupStateChanged,
  });

  final SecurityHubMode mode;
  final SecuritySection initialSection;
  final VoidCallback? onRequiredSetupComplete;
  final Future<void> Function()? onBackupStateChanged;

  @override
  State<SecurityHubView> createState() => _SecurityHubViewState();
}

class _SecurityHubViewState extends State<SecurityHubView> {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  late final _passkeyProtectionService =
      context.read<PasskeyProtectionService?>() ??
          const PasskeyProtectionService();

  _RequiredSetupStep _requiredStep = _RequiredSetupStep.pin;
  bool _busy = false;
  bool _biometricActionReserved = false;
  bool _loading = true;
  bool _hasPin = false;
  bool _biometricsAvailable = false;
  bool _backupPhraseRequired = false;
  bool _passkeysSupported = false;
  bool _allowRequiredPop = false;
  String? _statusError;
  // Which reads failed, so that the page never calls an unread state missing
  // or safe.
  bool _settingsReadFailed = false;
  bool _walletReadFailed = false;
  bool _backupReadFailed = false;
  bool _accountPasskeyReadFailed = false;
  String? _inlineError;
  AccountPasskeyStatus _accountPasskeyStatus = AccountPasskeyStatus.empty;
  WalletProvider? _wallet;
  String _shownWallet = '';
  ProfileProvider? _profile;
  bool _readSignedIn = false;
  int _readGeneration = 0;
  BuildContext? _pinSheet;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    if (!identical(profile, _profile)) {
      _profile?.removeListener(_profileChanged);
      _profile = profile..addListener(_profileChanged);
      _readSignedIn = profile.isSignedIn;
    }
    final wallet = Provider.of<WalletProvider>(context, listen: false);
    if (identical(wallet, _wallet)) return;
    _wallet?.removeListener(_walletChanged);
    _wallet = wallet..addListener(_walletChanged);
    _shownWallet = wallet.currentWalletAddress ?? '';
  }

  /// Another wallet while the page is open: its state is read, the held one was
  /// dropped with the wallet it belonged to.
  void _walletChanged() {
    final wallet = _wallet?.currentWalletAddress ?? '';
    if (!mounted || wallet == _shownWallet) return;
    final hadWallet = _shownWallet.isNotEmpty;
    _shownWallet = wallet;
    // An answer still on its way belongs to the wallet that left.
    _readGeneration++;
    scheduleMicrotask(() => _readAgainForNewIdentity(replaced: hadWallet));
  }

  /// The passkeys are read for a signed-in account only: when its profile
  /// arrives after the page, they are read then.
  void _profileChanged() {
    final signedIn = _profile?.isSignedIn ?? false;
    if (!mounted || signedIn == _readSignedIn) return;
    _readSignedIn = signedIn;
    if (!signedIn) return;
    _readGeneration++;
    scheduleMicrotask(() {
      if (mounted) unawaited(_refresh());
    });
  }

  /// Another account or wallet: nothing read for the one before stays on the
  /// page, and the new one's state is read.
  void _readAgainForNewIdentity({required bool replaced}) {
    if (!mounted) return;
    // A PIN typed for the one before is not offered to the next. An account or
    // wallet that only finished loading replaced nobody.
    if (replaced) {
      _pinController.clear();
      _confirmController.clear();
      final sheet = _pinSheet;
      if (sheet != null && sheet.mounted) closeKubusRoute(sheet);
    }
    setState(() {
      if (replaced) _requiredStep = _RequiredSetupStep.pin;
      _loading = true;
      _hasPin = false;
      _biometricsAvailable = false;
      _backupPhraseRequired = false;
      _accountPasskeyStatus = AccountPasskeyStatus.empty;
      _statusError = null;
      _inlineError = null;
    });
    unawaited(_refresh());
  }

  /// The account and wallet a step begins with. A question, a password or a
  /// fingerprint may take minutes: what was asked about one wallet is never
  /// done to the next.
  ({String wallet, bool Function() held, bool Function() sameOwner})
      _holdIdentity() {
    final provider = context.read<WalletProvider>();
    final wallet = (provider.currentWalletAddress ?? '').trim();
    final accountHeld = kubusAccountHeld(context);
    bool sameOwner() =>
        accountHeld() && (provider.currentWalletAddress ?? '').trim() == wallet;
    return (
      wallet: wallet,
      held: () => mounted && sameOwner(),
      sameOwner: sameOwner,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _wallet?.removeListener(_walletChanged);
    _profile?.removeListener(_profileChanged);
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  /// Without a wallet (the store version) this page is only the setup of the
  /// device lock; its other face lists what protects the wallet.
  bool get _isRequiredSetup =>
      !AppConfig.web3Enabled || widget.mode == SecurityHubMode.requiredSetup;

  bool get _isMobilePlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  Future<void> _refresh() async {
    final generation = ++_readGeneration;
    final walletProvider = context.read<WalletProvider>();
    final isSignedIn = context.read<ProfileProvider>().isSignedIn;
    final gate = context.read<SecurityGateProvider>();
    final passkeyProtectionService = _passkeyProtectionService;
    final l10n = AppLocalizations.of(context)!;
    String? statusError;
    var hasPin = false;
    var biometricsAvailable = false;
    var backupPhraseRequired = false;
    var passkeysSupported = false;
    var accountPasskeyStatus = AccountPasskeyStatus.empty;
    var settingsReadFailed = false;
    var walletReadFailed = false;
    var backupReadFailed = false;
    var accountPasskeyReadFailed = false;

    try {
      await gate.reloadSettings().timeout(const Duration(seconds: 3));
    } catch (_) {
      settingsReadFailed = true;
      statusError = l10n.securityHubLocalSecuritySettingsUnavailable;
    }

    // Each answer stands alone: a store that cannot be read is not "no PIN", and
    // it does not keep the server from being asked about the backup.
    Future<bool> read(Future<bool> Function() question) async {
      try {
        return await question().timeout(const Duration(seconds: 3));
      } catch (_) {
        walletReadFailed = true;
        statusError ??= l10n.securityHubWalletSecurityStatusRefreshFailed;
        return false;
      }
    }

    hasPin = await read(walletProvider.hasPinOrThrow);
    biometricsAvailable = await read(walletProvider.canUseBiometrics);
    backupPhraseRequired = await read(walletProvider.isMnemonicBackupRequired);
    if (AppConfig.isFeatureEnabled('encryptedWalletBackup')) {
      try {
        await walletProvider
            .refreshEncryptedWalletBackupStatus()
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        backupReadFailed = true;
        statusError ??= l10n.securityHubEncryptedBackupStatusRefreshFailed;
      }
    }
    if (AppConfig.isFeatureEnabled('walletBackupPasskeyWeb')) {
      if (isSignedIn) {
        try {
          await walletProvider.getWalletRecoveryPasskeys();
        } catch (_) {
          // WalletProvider owns this read error so the passkey row can show the
          // required failed-read state and retry action without exposing it.
        }
      }
      passkeysSupported = kIsWeb && await read(isWalletBackupPasskeySupported);
    }

    if (passkeyProtectionService.isAvailable && isSignedIn) {
      try {
        accountPasskeyStatus = await passkeyProtectionService
            .getAccountStatus(BackendApiService())
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        accountPasskeyReadFailed = true;
        statusError ??= l10n.securityHubAccountPasskeyStatusUnavailable;
      }
    }

    if (!mounted || generation != _readGeneration) return;
    setState(() {
      _hasPin = hasPin;
      _biometricsAvailable = biometricsAvailable;
      _backupPhraseRequired = backupPhraseRequired;
      _passkeysSupported = passkeysSupported;
      _accountPasskeyStatus = accountPasskeyStatus;
      _statusError = statusError;
      _settingsReadFailed = settingsReadFailed;
      _walletReadFailed = walletReadFailed;
      _backupReadFailed = backupReadFailed;
      _accountPasskeyReadFailed = accountPasskeyReadFailed;
      _loading = false;
    });
  }

  /// Says why the PIN or the fingerprint was not set: under the fields of the
  /// required setup, and as a notice where the sheet has already closed.
  void _sayLocalFailure(String? message) {
    if (message == null) return;
    if (_isRequiredSetup) {
      setState(() => _inlineError = message);
      return;
    }
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(message)),
      tone: KubusSnackBarTone.error,
    );
  }

  Future<void> _completeRequiredSetup() async {
    _allowRequiredPop = true;
    widget.onRequiredSetupComplete?.call();
  }

  Future<bool> _setLocalPin({String? pin, String? confirm}) async {
    if (_busy) return false;
    final walletProvider = context.read<WalletProvider>();
    final gate = context.read<SecurityGateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final resolvedPin = (pin ?? _pinController.text).trim();
    final resolvedConfirm = (confirm ?? _confirmController.text).trim();

    setState(() {
      _busy = true;
      _inlineError = null;
    });

    try {
      final result = await PinManagement(wallet: walletProvider, gate: gate)
          .setOrReplacePin(resolvedPin, resolvedConfirm);
      if (!mounted) return false;
      if (!result.isSuccess) {
        _sayLocalFailure(switch (result.outcome) {
          PinManagementOutcome.invalid => switch (result.issue) {
              PinFormatIssue.tooShort => l10n.settingsPinMinLengthError,
              PinFormatIssue.mismatch => l10n.settingsPinMismatchError,
              _ => l10n.settingsPinInvalidFormatError,
            },
          PinManagementOutcome.authenticationFailed => null,
          PinManagementOutcome.localSecurityCleanupPending =>
            l10n.settingsPinRecoveryPhraseRetainedToast,
          _ => l10n.settingsPinSetFailedToast,
        });
        return false;
      }
      _pinController.clear();
      _confirmController.clear();
      final current = await SettingsService.loadSettings();
      if (!mounted) return false;
      await _refresh();
      if (!mounted) return false;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.settingsPinSetSuccessToast)),
        tone: KubusSnackBarTone.success,
      );
      final canOfferBiometrics = _isRequiredSetup &&
          _isMobilePlatform &&
          !current.biometricsDeclined &&
          !current.biometricAuth &&
          await walletProvider.canUseBiometrics();
      if (!mounted) return false;
      if (canOfferBiometrics) {
        setState(() => _requiredStep = _RequiredSetupStep.biometrics);
      } else if (_isRequiredSetup) {
        await _completeRequiredSetup();
        if (!mounted) return false;
      }
      return true;
    } catch (_) {
      if (mounted) _sayLocalFailure(l10n.settingsPinSetFailedToast);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removePin() async {
    if (_busy) return;
    final walletProvider = context.read<WalletProvider>();
    final gate = context.read<SecurityGateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _inlineError = null;
    });
    try {
      final result =
          await PinManagement(wallet: walletProvider, gate: gate).removePin();
      if (!mounted) return;
      if (result.outcome == PinManagementOutcome.authenticationFailed) return;
      if (!result.isSuccess) {
        _sayLocalFailure(l10n.settingsPinClearFailedToast);
        return;
      }
      await _refresh();
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.settingsPinClearedToast)),
        tone: KubusSnackBarTone.success,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<({String pin, String confirm})?> _showPinSheet() async {
    final l10n = AppLocalizations.of(context)!;
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    final values = await showKubusSheet<({String pin, String confirm})>(
      context: context,
      title: l10n.securityHubSetLocalPin,
      builder: (sheetContext) {
        _pinSheet = sheetContext;
        return KubusDisposedWithSheet(
          onDispose: () {
            pinController.dispose();
            confirmController.dispose();
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PinField(
                label: l10n.commonPinLabel,
                controller: pinController,
              ),
              const SizedBox(height: KubusSpace.s13),
              _PinField(
                label: l10n.settingsConfirmPinLabel,
                controller: confirmController,
              ),
              const SizedBox(height: KubusSpace.s21),
              KubusButton(
                form: true,
                isFullWidth: true,
                onPressed: () {
                  final pin = pinController.text;
                  final confirm = confirmController.text;
                  Navigator.of(sheetContext).pop((pin: pin, confirm: confirm));
                },
                label: l10n.securityHubSavePin,
              ),
              const SizedBox(height: KubusSpace.s13),
              Text(
                l10n.securityHubPinStaysOnDevice,
                style: KubusFamilyType.of(sheetContext).small,
              ),
            ],
          ),
        );
      },
    );
    if (!mounted) return null;
    _pinSheet = null;
    return values;
  }

  Future<void> _promptToSetPin() async {
    final values = await _showPinSheet();
    if (!mounted || values == null) return;
    await _setLocalPin(pin: values.pin, confirm: values.confirm);
  }

  /// Enable and Skip answer one question: the first tap decides, and the other
  /// one waits until it is done.
  Future<void> _oneBiometricChoice(Future<void> Function() choice) async {
    if (_busy || _biometricActionReserved) return;
    setState(() {
      _biometricActionReserved = true;
      _inlineError = null;
    });
    try {
      await choice();
    } finally {
      _biometricActionReserved = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _enableBiometrics() async {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.read<WalletProvider>();
    final gate = context.read<SecurityGateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final hasPin = await walletProvider.hasPin();
    if (!mounted) return;
    if (!hasPin) {
      final values = await _showPinSheet();
      if (!mounted || values == null) return;
      final saved = await _setLocalPin(
        pin: values.pin,
        confirm: values.confirm,
      );
      if (!mounted || !saved) return;
      final nowHasPin = await walletProvider.hasPin();
      if (!mounted || !nowHasPin) return;
    }
    setState(() {
      _busy = true;
      _inlineError = null;
    });

    try {
      final canUse = await walletProvider.canUseBiometrics();
      if (!mounted) return;
      if (!canUse) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.securityHubBiometricsUnavailable)),
          tone: KubusSnackBarTone.neutral,
        );
        return;
      }
      final ok = await walletProvider.authenticateWithBiometrics(
        localizedReason: l10n.biometricIdentityPromptReason,
      );
      if (!mounted) return;
      if (!ok) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.securityHubBiometricApprovalFailed)),
          tone: KubusSnackBarTone.error,
        );
        return;
      }
      final current = await SettingsService.loadSettings();
      if (!mounted) return;
      await SettingsService.saveSettings(current.copyWith(
        requirePin: true,
        biometricAuth: true,
        biometricsDeclined: false,
        useBiometricsOnUnlock: true,
      ));
      if (!mounted) return;
      await gate.reloadSettings();
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubBiometricUnlockEnabled)),
        tone: KubusSnackBarTone.success,
      );
      if (_isRequiredSetup) {
        await _completeRequiredSetup();
        if (!mounted) return;
      }
    } catch (_) {
      if (!mounted) return;
      _sayLocalFailure(l10n.securityHubBiometricApprovalFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _skipBiometrics() async {
    final walletProvider = context.read<WalletProvider>();
    final gate = context.read<SecurityGateProvider>();
    final l10n = AppLocalizations.of(context)!;
    final hasPin = await walletProvider.hasPin();
    if (!mounted) return;
    if (!hasPin) {
      final values = await _showPinSheet();
      if (!mounted || values == null) return;
      final saved = await _setLocalPin(
        pin: values.pin,
        confirm: values.confirm,
      );
      if (!mounted || !saved) return;
      final nowHasPin = await walletProvider.hasPin();
      if (!mounted || !nowHasPin) return;
    }
    setState(() => _busy = true);
    try {
      final current = await SettingsService.loadSettings();
      if (!mounted) return;
      // Turning off biometric unlock that is currently on weakens the lock:
      // verify first. Skipping it while it is off only adds the PIN requirement.
      if (current.biometricAuth) {
        final verified = await gate.requireSensitiveActionVerification();
        if (!mounted) return;
        if (!verified) {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l10n.securityHubAuthenticationFailed)),
            tone: KubusSnackBarTone.error,
          );
          return;
        }
      }
      await SettingsService.saveSettings(current.copyWith(
        requirePin: true,
        biometricAuth: false,
        biometricsDeclined: true,
        useBiometricsOnUnlock: true,
      ));
      if (!mounted) return;
      await gate.reloadSettings();
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      await _completeRequiredSetup();
      if (!mounted) return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Adding or removing a passkey changes who can reach the account and, for a
  /// wallet recovery passkey, wraps the recovery phrase for a new key. It needs
  /// the same current local authentication as showing the phrase or changing the
  /// backup.
  Future<bool> _requireLocalAuthentication() async {
    final gate = context.read<SecurityGateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final verified = await gate.requireSensitiveActionVerification();
    if (!mounted || !kubusRouteIsOpen(context)) return false;
    if (!verified) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubAuthenticationFailed)),
        tone: KubusSnackBarTone.error,
      );
      return false;
    }
    return true;
  }

  Future<void> _createAccountPasskey() async {
    if (_busy) return;
    final attempt =
        AuthAttempt(accountHeld: () => mounted && kubusRouteIsOpen(context));
    if (!await _requireLocalAuthentication() || !mounted || !attempt.current) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await runWithRecentSignIn(
        context,
        () => _passkeyProtectionService.registerAccountPasskey(
          api: BackendApiService(),
          deviceLabel: l10n.walletBackupProtectionDefaultPasskeyName,
          purpose: 'account_sign_in',
        ),
        attempt: attempt,
      );
      if (!mounted || !attempt.current) return;
      await _refresh();
      if (!mounted || !attempt.current) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubAccountPasskeyAdded)),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (!mounted || !attempt.current || isRecentSignInRequired(error)) {
        return;
      }
      messenger.showKubusSnackBar(
        SnackBar(content: Text(_friendlySecurityError(error, l10n))),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeAccountPasskey(String id) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final accountHeld = kubusAccountHeld(context);
    final confirmed = await _confirmDestructive(
      title: l10n.securityHubRemoveAccountPasskeyTitle,
      body: l10n.securityHubRemoveAccountPasskeyBody,
      action: l10n.accountPasskeyRemoveAction,
    );
    if (!confirmed || !mounted || !accountHeld()) return;
    if (!await _requireLocalAuthentication() || !mounted || !accountHeld()) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await _passkeyProtectionService.revokeAccountPasskey(
        api: BackendApiService(),
        passkeyId: id,
      );
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubAccountPasskeyRemoved)),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(_friendlySecurityError(error, l10n))),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createWalletRecoveryPasskey() async {
    if (_busy) return;
    final step = _holdIdentity();
    if (!await _requireLocalAuthentication() || !step.held()) return;
    if (!mounted) return;
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final nickname = await showWalletBackupTextPrompt(
      context: context,
      title: l10n.securityHubAddWalletRecoveryPasskey,
      label: l10n.walletBackupProtectionPasskeyNameLabel,
      description: l10n.securityHubWalletRecoveryPasskeyDescription,
      initialValue: l10n.walletBackupProtectionDefaultPasskeyName,
      actionLabel: l10n.securityHubAddWalletRecoveryPasskey,
    );
    if (nickname == null || !step.held()) return;
    setState(() => _busy = true);
    try {
      final passkey = await walletProvider.enrollEncryptedWalletBackupPasskey(
        nickname: nickname,
        walletAddress: step.wallet,
      );
      if (passkey == null || !step.held()) return;
      await _refresh();
      if (!mounted || !step.held()) return;
      await widget.onBackupStateChanged?.call();
      if (!mounted || !step.held()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.securityHubWalletRecoveryPasskeyAdded(
              passkey.nickname ?? passkey.credentialId,
            ),
          ),
        ),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(_friendlySecurityError(error, l10n))),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeWalletRecoveryPasskey(String id) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final step = _holdIdentity();
    final confirmed = await _confirmDestructive(
      title: l10n.securityHubRemoveWalletRecoveryPasskeyTitle,
      body: l10n.securityHubRemoveWalletRecoveryPasskeyBody,
      action: l10n.securityHubRemoveRecoveryPasskeyAction,
    );
    if (!confirmed || !step.held()) return;
    if (!await _requireLocalAuthentication() || !step.held()) return;
    if (!mounted) return;
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final attempt = AuthAttempt(accountHeld: step.held);
    setState(() => _busy = true);
    try {
      await runWithRecentSignIn(
        context,
        () => walletProvider.revokeEncryptedWalletBackupPasskey(
          id,
          walletAddress: step.wallet,
        ),
        attempt: attempt,
      );
      if (!mounted || !step.held()) return;
      await _refresh();
      if (!mounted || !step.held()) return;
      await widget.onBackupStateChanged?.call();
      if (!mounted || !step.held()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.securityHubWalletRecoveryPasskeyRemovedToast,
          ),
        ),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (!mounted || !step.held() || isRecentSignInRequired(error)) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.securityHubWalletRecoveryPasskeyRemoveFailedToast,
          ),
        ),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showWalletRecoveryPasskeys() async {
    final l10n = AppLocalizations.of(context)!;
    final wallet = context.read<WalletProvider>().currentWalletAddress;
    var closing = false;
    await showKubusDialog<void>(
      context: context,
      builder: (dialogContext) {
        final current = dialogContext
            .select<WalletProvider, String?>((w) => w.currentWalletAddress);
        if (current != wallet && !closing) {
          closing = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          });
        }
        return KubusAlertDialog(
          title: Text(
            l10n.securityHubManageWalletRecoveryPasskeys,
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Consumer<WalletProvider>(
              builder: (context, walletProvider, _) {
                final passkeys = walletProvider.walletRecoveryPasskeys;
                if (passkeys.isEmpty) {
                  return Text(l10n.securityHubNoWalletRecoveryPasskeys);
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: passkeys
                      .map(_buildWalletRecoveryPasskeyItem)
                      .toList(growable: false),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.commonClose),
            ),
          ],
        );
      },
    );
  }

  Widget _buildWalletRecoveryPasskeyItem(
    WalletBackupPasskeyDefinition passkey,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final destructive = KubusColorRoles.of(context).destructive;
    final passkeyId = (passkey.id ?? '').trim();
    final lastActivity = passkey.lastUsedAt != null
        ? l10n.securityHubLastUsedOn(_formatDate(passkey.lastUsedAt, l10n))
        : passkey.lastVerifiedAt != null
            ? l10n.securityHubLastVerifiedOn(
                _formatDate(passkey.lastVerifiedAt, l10n),
              )
            : l10n.securityHubLastUsedNever;
    final canOpenBackup = _opensBackup(passkey);

    return Container(
      key: ValueKey<String>(
        'wallet-recovery-passkey-${passkeyId.isEmpty ? passkey.credentialId : passkeyId}',
      ),
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: KubusColorRoles.of(context).rule),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _walletRecoveryPasskeyLabel(passkey, l10n),
                  style: type.rowTitle,
                ),
                const SizedBox(height: KubusSpace.s8),
                Text(
                  l10n.securityHubCreatedOn(
                      _formatDate(passkey.createdAt, l10n)),
                  style: type.small,
                ),
                Text(lastActivity, style: type.small),
                if (!canOpenBackup) ...[
                  const SizedBox(height: KubusSpace.s8),
                  Text(
                    l10n.securityHubWalletRecoveryPasskeyUnfinished,
                    style: type.small
                        .copyWith(color: KubusFamilyColors.of(context).ink),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: KubusSpace.s8),
          IconButton(
            tooltip: l10n.commonDelete,
            onPressed: _busy || passkeyId.isEmpty
                ? null
                : () => _removeWalletRecoveryPasskey(passkeyId),
            icon: KubusIcon(KubusGlyph.trash, color: destructive),
          ),
        ],
      ),
    );
  }

  Future<void> _createOrUpdateBackup() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final gate = context.read<SecurityGateProvider>();
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final step = _holdIdentity();
    final verified = await gate.requireSensitiveActionVerification();
    if (!mounted || !step.held()) return;
    if (!verified) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubAuthenticationFailed)),
        tone: KubusSnackBarTone.error,
      );
      return;
    }
    final password = await showWalletBackupPasswordPrompt(
      context: context,
      title: l10n.walletBackupProtectionCreateBackupTitle,
      description: l10n.securityHubCreateBackupDescription,
      confirm: true,
      actionLabel: l10n.securityHubSaveEncryptedBackup,
    );
    if (!mounted || password == null || !step.held()) return;
    final attempt = AuthAttempt(accountHeld: step.held);
    setState(() => _busy = true);
    try {
      final definition = await runWithRecentSignIn(
        context,
        () => walletProvider.createEncryptedWalletBackup(
          recoveryPassword: password,
          walletAddress: step.wallet,
        ),
        attempt: attempt,
      );
      if (definition == null || !step.held()) return;
      await _refresh();
      if (!mounted || !step.held()) return;
      await widget.onBackupStateChanged?.call();
      if (!mounted || !step.held()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.walletBackupProtectionBackupSavedToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (!mounted || !step.held() || isRecentSignInRequired(error)) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(_friendlySecurityError(error, l10n))),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyBackup() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final step = _holdIdentity();
    var opened = false;
    Object? failure;
    // A password that does not fit keeps the window open and is said there.
    final password = await showWalletBackupPasswordPrompt(
      context: context,
      title: l10n.walletBackupProtectionVerifyBackupAction,
      description: l10n.securityHubVerifyBackupDescription,
      actionLabel: l10n.walletBackupProtectionVerifyBackupAction,
      incorrectPasswordMessage: l10n.walletBackupPasswordRefused,
      verifyPassword: (password) async {
        if (!step.held()) return true;
        failure = null;
        try {
          opened = await walletProvider.verifyEncryptedWalletBackup(
                recoveryPassword: password,
                walletAddress: step.wallet,
              ) !=
              null;
        } catch (error) {
          // A refusal for a wallet that has left meanwhile closes the window.
          if (step.held() &&
              error is EncryptedWalletBackupException &&
              error.problem == WalletBackupProblem.password) {
            return false;
          }
          failure = error;
        }
        return true;
      },
    );
    if (password == null || !mounted || !step.held()) return;
    setState(() => _busy = true);
    try {
      if (failure case final Object error) throw error;
      if (!opened) return;
      if (!step.held()) return;
      await _refresh();
      if (!mounted || !step.held()) return;
      await widget.onBackupStateChanged?.call();
      if (!mounted || !step.held()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.walletBackupProtectionBackupVerifiedToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(_friendlySecurityError(error, l10n))),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteBackup() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final step = _holdIdentity();
    final confirmed = await _confirmDestructive(
      title: l10n.walletBackupProtectionDeleteBackupTitle,
      body: l10n.securityHubDeleteBackupDialogBody,
      action: l10n.walletBackupProtectionDeleteBackupAction,
    );
    if (!confirmed || !mounted || !step.held()) return;
    final gate = context.read<SecurityGateProvider>();
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final verified = await gate.requireSensitiveActionVerification();
    if (!mounted || !step.held()) return;
    if (!verified) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubAuthenticationFailed)),
        tone: KubusSnackBarTone.error,
      );
      return;
    }
    final attempt = AuthAttempt(accountHeld: step.held);
    setState(() => _busy = true);
    try {
      await runWithRecentSignIn(
        context,
        () => walletProvider.deleteEncryptedWalletBackup(
          walletAddress: step.wallet,
        ),
        attempt: attempt,
      );
      if (!mounted || !step.held()) return;
      await _refresh();
      if (!mounted || !step.held()) return;
      await widget.onBackupStateChanged?.call();
      if (!mounted || !step.held()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.walletBackupProtectionBackupDeletedToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (!mounted || !step.held() || isRecentSignInRequired(error)) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(_friendlySecurityError(error, l10n))),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreSignerFromBackup() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.read<WalletProvider>();
    final gate = context.read<SecurityGateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final step = _holdIdentity();
    if (step.wallet.isEmpty) return;
    setState(() => _busy = true);
    try {
      final result =
          await const WalletRecoveryFlowService().recoverSignerForAccountWallet(
        context: context,
        walletAddress: step.wallet,
        walletProvider: walletProvider,
        securityGateProvider: gate,
        origin: WalletRecoveryOrigin.walletSecurityScreen,
      );
      if (!mounted || !step.held()) return;
      await _refresh();
      if (!mounted || !step.held()) return;
      final cleanupPending =
          result.error is LocalSecurityCleanupPendingException;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(cleanupPending
              ? l10n.settingsPinRecoveryPhraseRetainedToast
              : result.restored
                  ? l10n.walletBackupProtectionSignerRestoredToast
                  : l10n.walletBackupProtectionSignerStillMissingToast),
        ),
        tone: cleanupPending
            ? KubusSnackBarTone.error
            : result.restored
                ? KubusSnackBarTone.success
                : KubusSnackBarTone.neutral,
      );
    } catch (error) {
      if (!mounted || !step.held()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(_friendlySecurityError(error, l10n))),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revealRecoveryPhrase() async {
    final step = _holdIdentity();
    if (step.wallet.isEmpty) return;
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      // Inside the desktop shell the phrase opens in the content column like
      // the backup screen that hosts this action, so the sidebar and header
      // stay. The shell shows only its top screen, so this view is rebuilt (and
      // reloads the backup state itself) when the reveal is popped.
      final onBackupStateChanged = widget.onBackupStateChanged;
      shell.pushScreen(
        MnemonicRevealScreen(
          onShellExit: (_) {
            shell.popScreen();
            // This view is gone while the phrase stands in its place.
            if (step.sameOwner()) unawaited(onBackupStateChanged?.call());
          },
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MnemonicRevealScreen()),
    );
    if (!mounted || !step.held()) return;
    await _refresh();
    if (!mounted || !step.held()) return;
    await widget.onBackupStateChanged?.call();
  }

  Future<bool> _confirmDestructive({
    required String title,
    required String body,
    required String action,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(title),
        content: KubusFamilyBrandText(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: KubusColorRoles.of(dialogContext).destructive,
              foregroundColor: KubusColorRoles.of(dialogContext).onDestructive,
            ),
            child: Text(action),
          ),
        ],
      ),
    );
    return result == true;
  }

  String _friendlySecurityError(Object error, AppLocalizations l10n) {
    if (error is WalletRecoveryPhraseWalletMismatchException) {
      return l10n.walletRecoveryPhraseBelongsToWallet(
        _walletLabel(error.walletAddress, l10n),
      );
    }
    final raw = error.toString().trim();
    if (error is PasskeyAppException || error is BackendApiRequestException) {
      return localizedPasskeyUserMessage(error, l10n);
    }
    if (raw.contains('InvalidStateError') ||
        raw.contains('NotAllowedError') ||
        raw.contains('SecurityError')) {
      return localizedPasskeyUserMessage(error, l10n);
    }
    if (error is EncryptedWalletBackupException) {
      return switch (error.problem) {
        WalletBackupProblem.password => l10n.walletBackupPasswordRefused,
        WalletBackupProblem.noBackup => l10n.walletRecoveryNoBackupTitle,
        WalletBackupProblem.noPhrase => l10n.mnemonicRevealNotFound,
        WalletBackupProblem.passkeys =>
          l10n.passkeyProtectionWalletRecoveryUnavailable,
        WalletBackupProblem.other => l10n.securityHubActionFailed,
      };
    }
    // The words of an exception are for the log, never for the page.
    return l10n.securityHubActionFailed;
  }

  String _walletLabel(String? walletAddress, AppLocalizations l10n) {
    final value = (walletAddress ?? '').trim();
    if (value.isEmpty) return l10n.securityHubNoWallet;
    return WalletUtils.shortAddress(value);
  }

  String _walletRecoveryPasskeyLabel(
    WalletBackupPasskeyDefinition passkey,
    AppLocalizations l10n,
  ) {
    final nickname = (passkey.nickname ?? '').trim();
    if (nickname.isNotEmpty) return nickname;
    if (passkey.transports.contains('internal')) {
      return l10n.walletBackupProtectionDefaultPasskeyName;
    }
    if (passkey.transports.contains('hybrid')) {
      return l10n.securityHubLinkedDevice;
    }
    if (passkey.transports.contains('usb')) return l10n.securityHubSecurityKey;
    return l10n.securityHubWalletRecoveryPasskeyDefaultName;
  }

  String _formatDate(DateTime? date, AppLocalizations l10n) {
    if (date == null) return l10n.securityHubNever;
    return KubusDateFormat.dMMMy(l10n.localeName).format(date.toLocal());
  }

  Widget _buildRequiredSetupPanel() {
    final type = KubusFamilyType.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Column(
      key: const ValueKey('security-required-setup-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.securityHubSecureThisDevice, style: type.subheading),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          _requiredStep == _RequiredSetupStep.pin
              ? l10n.securityHubSetUpLocalUnlockDescription
              : l10n.securityHubBiometricUnlockPromptDescription,
          style: type.body,
        ),
        const SizedBox(height: KubusSpace.s21),
        if (_requiredStep == _RequiredSetupStep.pin) ...[
          _PinField(
            label: l10n.commonPinLabel,
            controller: _pinController,
            enabled: !_busy,
          ),
          const SizedBox(height: KubusSpace.s13),
          _PinField(
            label: l10n.settingsConfirmPinLabel,
            controller: _confirmController,
            enabled: !_busy,
          ),
          if (_inlineError != null) ...[
            const SizedBox(height: KubusSpace.s13),
            KubusProblemLine(_inlineError!),
          ],
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            form: true,
            onPressed: _busy ? null : () => _setLocalPin(),
            isLoading: _busy,
            label: l10n.commonContinue,
            isFullWidth: true,
          ),
        ] else ...[
          if (_inlineError != null) ...[
            KubusProblemLine(_inlineError!),
            const SizedBox(height: KubusSpace.s13),
          ],
          KubusButton(
            form: true,
            onPressed: _busy || _biometricActionReserved
                ? null
                : () => _oneBiometricChoice(_enableBiometrics),
            isLoading: _busy,
            label: l10n.securityHubEnableBiometrics,
            isFullWidth: true,
          ),
          const SizedBox(height: KubusSpace.s8),
          KubusFlatLink(
            onPressed: _busy || _biometricActionReserved
                ? null
                : () => _oneBiometricChoice(_skipBiometrics),
            label: l10n.commonSkipForNow,
          ),
        ],
        const SizedBox(height: KubusSpace.s8),
        KubusFlatLink(
          onPressed: _busy ? null : _logOut,
          label: l10n.settingsLogoutButton,
        ),
      ],
    );
  }

  Future<void> _logOut() async {
    final gate = context.read<SecurityGateProvider>();
    final step = _holdIdentity();
    if (!await showRecoveryPhraseDeletionConfirmation(
          context,
          context.read<WalletProvider>(),
        ) ||
        !step.held()) {
      return;
    }
    await gate.logout();
  }

  static bool _opensBackup(WalletBackupPasskeyDefinition passkey) =>
      passkey.prfSupported &&
      passkey.hasEncryptedRecoveryKey &&
      (passkey.wrappingAlgorithm ?? '').trim().isNotEmpty;

  /// Recovery passkeys are registered, and none of them can open the backup.
  bool _onlyUnfinishedRecoveryPasskeys(WalletProvider walletProvider) {
    if (!AppConfig.isFeatureEnabled('walletBackupPasskeyWeb')) return false;
    final passkeys = walletProvider.walletRecoveryPasskeys;
    return passkeys.isNotEmpty && !passkeys.any(_opensBackup);
  }

  /// The one thing that matters now: what is missing, said once, and the one
  /// action that mends it. A state that was not read is never called missing
  /// or safe.
  Widget? _buildLead(WalletProvider walletProvider) {
    final l10n = AppLocalizations.of(context)!;
    final authority = walletProvider.authority;
    final walletRead = !_walletReadFailed;
    final backupFeature = AppConfig.isFeatureEnabled('encryptedWalletBackup');
    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    String? sentence;
    String? action;
    VoidCallback? mend;
    if (authority.canRestoreFromEncryptedBackup) {
      sentence = l10n.securityLeadCannotSign;
      action = l10n.securityHubRestoreAccess;
      mend = _restoreSignerFromBackup;
    } else if (walletRead && _backupPhraseRequired) {
      sentence = l10n.securityLeadPhraseNotSaved;
      action = l10n.securityLeadSavePhrase;
      mend = _revealRecoveryPhrase;
    } else if (walletRead &&
        !_backupReadFailed &&
        backupFeature &&
        isSignedIn &&
        authority.hasWalletIdentity &&
        authority.hasLocalSigner &&
        !walletProvider.hasEncryptedWalletBackup) {
      sentence = l10n.securityLeadNoBackup;
      action = l10n.securityLeadMakeBackup;
      mend = _createOrUpdateBackup;
    } else if (walletRead && !_settingsReadFailed && !_hasPin) {
      sentence = l10n.securityLeadNoPin;
      action = l10n.securityLeadSetPin;
      mend = _promptToSetPin;
    } else if (authority.hasWalletIdentity && !authority.canTransact) {
      sentence = l10n.securityLeadCannotSign;
    } else if (_statusError == null &&
        !_walletReadFailed &&
        !_settingsReadFailed &&
        !_backupReadFailed &&
        !_accountPasskeyReadFailed &&
        !walletProvider.hasWalletRecoveryPasskeyLoadError &&
        !_onlyUnfinishedRecoveryPasskeys(walletProvider)) {
      sentence = l10n.securityLeadNothingMissing;
    }
    if (sentence == null) return null;
    final type = KubusFamilyType.of(context);
    return Column(
      key: const ValueKey('security-lead'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(sentence, style: type.subheading),
        if (action != null) ...[
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            form: true,
            onPressed: _busy ? null : mend,
            label: action,
            isFullWidth: true,
          ),
        ],
      ],
    );
  }

  String _autoLockLabel(String value, AppLocalizations l10n) =>
      <String, String>{
        'Immediately': l10n.settingsAutoLockImmediately,
        '10 seconds': l10n.settingsAutoLock10Seconds,
        '30 seconds': l10n.settingsAutoLock30Seconds,
        '1 minute': l10n.settingsAutoLock1Minute,
        '5 minutes': l10n.settingsAutoLock5Minutes,
        '15 minutes': l10n.settingsAutoLock15Minutes,
        '30 minutes': l10n.settingsAutoLock30Minutes,
        '1 hour': l10n.settingsAutoLock1Hour,
        '3 hours': l10n.settingsAutoLock3Hours,
        '6 hours': l10n.settingsAutoLock6Hours,
        '12 hours': l10n.settingsAutoLock12Hours,
        '1 day': l10n.settingsAutoLock1Day,
        'Never': l10n.settingsAutoLockNever,
      }[value] ??
      value;

  Future<void> _copyWalletAddress(String address) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    await Clipboard.setData(ClipboardData(text: address));
    if (!mounted) return;
    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.walletHomeAddressCopiedToast)),
      tone: KubusSnackBarTone.success,
    );
  }

  List<Widget> _walletRows(WalletProvider walletProvider) {
    final l10n = AppLocalizations.of(context)!;
    final authority = walletProvider.authority;
    final backupFeatureEnabled =
        AppConfig.isFeatureEnabled('encryptedWalletBackup');
    final passkeyRecoveryFeatureEnabled =
        AppConfig.isFeatureEnabled('walletBackupPasskeyWeb');
    final walletBackupReady =
        backupFeatureEnabled && walletProvider.hasEncryptedWalletBackup;
    final recoveryPasskeys = passkeyRecoveryFeatureEnabled
        ? walletProvider.walletRecoveryPasskeys
        : const <WalletBackupPasskeyDefinition>[];
    final unfinishedOnly = _onlyUnfinishedRecoveryPasskeys(walletProvider);
    // Without an answer the backup may exist: nothing here says or acts as if
    // there were none.
    final backupUnread = _backupReadFailed && !walletBackupReady;
    final needsSignerRestore = authority.canRestoreFromEncryptedBackup;
    final address = (authority.walletAddress ?? '').trim();

    return [
      SecurityMethodRow(
        title: l10n.walletSecurityWalletAddressLabel,
        description: authority.hasWalletIdentity
            ? _walletLabel(authority.walletAddress, l10n)
            : l10n.securityHubNoWalletConnectedOnDevice,
        descriptionSemanticsLabel: authority.hasWalletIdentity
            ? l10n.walletAddressSemantic(address)
            : null,
        trailing: !authority.hasWalletIdentity || address.isEmpty
            ? null
            : IconButton(
                tooltip: l10n.walletCopyAddressTooltip,
                onPressed: () => unawaited(_copyWalletAddress(address)),
                icon: KubusIcon(
                  KubusGlyph.copy,
                  color: KubusFamilyColors.of(context).ink,
                ),
              ),
      ),
      SecurityMethodRow(
        title: l10n.securityHubWalletAccessState,
        description: authority.canTransact
            ? l10n.securityHubThisDeviceCanSign
            : needsSignerRestore
                ? l10n.securityHubEncryptedBackupRestoreDescription
                : l10n.securityHubWalletAccessReadOnlyOrNotConnected,
        helper: authority.externalWalletConnected
            ? l10n.securityHubExternalWalletHelper(
                authority.externalWalletName ?? l10n.walletSecurityConnected,
              )
            : null,
        actions: needsSignerRestore
            ? [
                SecurityMethodAction(
                  label: l10n.securityHubRestoreAccess,
                  onPressed: _busy ? null : _restoreSignerFromBackup,
                ),
              ]
            : const <SecurityMethodAction>[],
      ),
      SecurityMethodRow(
        title: l10n.securityHubRecoveryPhrase,
        description: _walletReadFailed
            ? l10n.securityStateNotRead
            : _backupPhraseRequired
                ? l10n.securityHubRecoveryPhraseOfflineDescription
                : authority.recoveryNeeded
                    ? l10n.mnemonicRevealNotFound
                    : l10n.securityHubNoRecoveryPhraseActionRequired,
        actions: [
          // A phrase that is not on this device cannot be shown.
          if (_walletReadFailed ||
              _backupPhraseRequired ||
              !authority.recoveryNeeded)
            SecurityMethodAction(
              label: l10n.settingsShowPhraseButton,
              onPressed: _busy ? null : _revealRecoveryPhrase,
            ),
        ],
      ),
      SecurityMethodRow(
        title: l10n.securityHubEncryptedServerBackup,
        description: !backupFeatureEnabled
            ? l10n.securityHubEncryptedBackupDisabledDescription
            : backupUnread
                ? l10n.securityStateNotRead
                : walletBackupReady
                    ? l10n.securityHubEncryptedBackupAvailableDescription
                    : l10n.securityHubEncryptedBackupDescription,
        helper: walletProvider.encryptedWalletBackupLastVerifiedAt == null
            ? null
            : l10n.walletBackupProtectionLastVerifiedLabel(
                _formatDate(
                  walletProvider.encryptedWalletBackupLastVerifiedAt,
                  l10n,
                ),
              ),
        actions: backupFeatureEnabled && !backupUnread
            ? [
                SecurityMethodAction(
                  label: walletBackupReady
                      ? l10n.securityHubUpdateBackup
                      : l10n.walletBackupProtectionCreateBackupAction,
                  onPressed: _busy ? null : _createOrUpdateBackup,
                ),
                if (walletBackupReady)
                  SecurityMethodAction(
                    label: l10n.securityHubVerifyBackup,
                    onPressed: _busy ? null : _verifyBackup,
                  ),
              ]
            : const <SecurityMethodAction>[],
      ),
      if (passkeyRecoveryFeatureEnabled &&
          walletProvider.hasWalletRecoveryPasskeyLoadError)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.stateReadFailedTitle,
                  style: KubusFamilyType.of(context).body,
                ),
              ),
              KubusFlatLink(
                onPressed:
                    _busy || walletProvider.isWalletRecoveryPasskeyListLoading
                        ? null
                        : () => unawaited(_refresh()),
                label: l10n.commonRetry,
              ),
            ],
          ),
        )
      else if (passkeyRecoveryFeatureEnabled &&
          walletProvider.isWalletRecoveryPasskeyListLoading)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
          child: Text(
            l10n.commonLoading,
            style: KubusFamilyType.of(context).body,
          ),
        )
      else
        SecurityMethodRow(
          title: l10n.securityHubWalletRecoveryPasskey,
          description: !passkeyRecoveryFeatureEnabled
              ? l10n.commonDisabled
              : recoveryPasskeys.isNotEmpty
                  ? l10n.securityHubRegisteredCount(recoveryPasskeys.length)
                  : l10n.securityHubWalletRecoveryPasskeyDescription,
          helper: !passkeyRecoveryFeatureEnabled
              ? null
              : !_passkeysSupported && kIsWeb
                  ? l10n.securityHubPrfUnsupportedBrowser
                  : unfinishedOnly
                      ? l10n.securityHubWalletRecoveryPasskeyUnfinished
                      : recoveryPasskeys.isEmpty &&
                              !walletBackupReady &&
                              !backupUnread
                          ? l10n.securityHubSetUpBackupFirst
                          : null,
          actions: [
            if (recoveryPasskeys.isNotEmpty)
              SecurityMethodAction(
                label: l10n.securityHubManageWalletRecoveryPasskeys,
                onPressed: _busy ? null : _showWalletRecoveryPasskeys,
              ),
            if (passkeyRecoveryFeatureEnabled &&
                _passkeysSupported &&
                walletBackupReady)
              SecurityMethodAction(
                label: l10n.securityHubAddWalletRecoveryPasskey,
                onPressed: _busy ? null : _createWalletRecoveryPasskey,
              ),
          ],
        ),
    ];
  }

  List<Widget> _accountRows() {
    final l10n = AppLocalizations.of(context)!;
    final accountPasskeys = _accountPasskeyStatus.passkeys;
    final passkeyEnabled = _passkeyProtectionService.isAvailable &&
        context.watch<ProfileProvider>().isSignedIn;
    return [
      SecurityMethodRow(
        title: l10n.securityHubAccountSignInPasskey,
        description: _accountPasskeyReadFailed
            ? l10n.securityStateNotRead
            : _accountPasskeyStatus.accountSignInReady
                ? l10n.securityHubRegisteredCount(accountPasskeys.length)
                : passkeyEnabled
                    ? l10n.securityStateNoPasskey
                    : l10n.securityStateNotAvailableHere,
        helper: AppConfig.isFeatureEnabled('web3')
            ? l10n.securityHubAccountSignInDescription
            : l10n.securityHubAccountSignInStoreDescription,
        actions: passkeyEnabled
            ? [
                SecurityMethodAction(
                  label: l10n.securityHubAddAccountPasskey,
                  onPressed: _busy ? null : _createAccountPasskey,
                ),
              ]
            : const <SecurityMethodAction>[],
      ),
      for (final passkey in accountPasskeys)
        SecurityMethodRow(
          title: passkey.deviceLabel ?? l10n.securityHubAccountSignInPasskey,
          description: l10n.securityHubCreatedAndLastUsed(
            _formatDate(passkey.createdAt, l10n),
            _formatDate(passkey.lastUsedAt, l10n),
          ),
          actions: [
            SecurityMethodAction(
              label: l10n.commonRemove,
              destructive: true,
              onPressed: _busy ? null : () => _removeAccountPasskey(passkey.id),
            ),
          ],
        ),
    ];
  }

  List<Widget> _deviceRows() {
    final gate = context.watch<SecurityGateProvider>();
    final l10n = AppLocalizations.of(context)!;
    final pinUnread = _settingsReadFailed || _walletReadFailed;
    // The rule of the gate: it locks for an account on this device, and needs
    // something to open the lock with.
    final locksItself = gate.hasLocalAccount &&
        (gate.requirePin || gate.biometricsEnabled) &&
        (_hasPin || (gate.biometricsEnabled && _biometricsAvailable)) &&
        gate.autoLockSeconds != 0;
    return [
      SecurityMethodRow(
        title: l10n.securityHubPinLocalLock,
        description: pinUnread && !_hasPin
            ? l10n.securityStateNotRead
            : _hasPin
                ? l10n.securityStatePinSet
                : l10n.securityStateNoPin,
        helper: AppConfig.isFeatureEnabled('web3')
            ? l10n.securityHubPinDescription
            : l10n.securityHubPinStoreDescription,
        actions: _hasPin
            ? [
                SecurityMethodAction(
                  label: l10n.settingsSetPinDialogTitle,
                  onPressed: _busy ? null : _promptToSetPin,
                ),
                SecurityMethodAction(
                  label: l10n.settingsClearPinButton,
                  onPressed: _busy ? null : _removePin,
                ),
              ]
            : [
                SecurityMethodAction(
                  label: l10n.securityHubSetPin,
                  onPressed: _busy ? null : _promptToSetPin,
                ),
              ],
      ),
      SecurityMethodRow(
        title: l10n.securityHubBiometricUnlock,
        description: _settingsReadFailed || _walletReadFailed
            ? l10n.securityStateNotRead
            : gate.biometricsEnabled
                ? l10n.securityStateBiometricsOn
                : _biometricsAvailable
                    ? l10n.securityStateBiometricsOff
                    : l10n.securityStateNotAvailableHere,
        helper: l10n.securityHubBiometricUnlockDescription,
        actions: !_settingsReadFailed &&
                !gate.biometricsEnabled &&
                _biometricsAvailable
            ? [
                SecurityMethodAction(
                  label: l10n.commonEnable,
                  onPressed: _busy || _biometricActionReserved
                      ? null
                      : () => _oneBiometricChoice(_enableBiometrics),
                ),
              ]
            : const <SecurityMethodAction>[],
      ),
      SecurityMethodRow(
        title: l10n.settingsAutoLockTileTitle,
        description: pinUnread
            ? l10n.securityStateNotRead
            : locksItself
                ? _autoLockLabel(gate.settings.autoLockTime, l10n)
                : l10n.securityStateAutoLockOff,
        helper: !pinUnread && locksItself
            ? l10n.settingsAutoLockNotSignOutHint
            : null,
      ),
    ];
  }

  Widget _buildMethodsList(WalletProvider walletProvider) {
    final l10n = AppLocalizations.of(context)!;
    final walletBackupReady =
        AppConfig.isFeatureEnabled('encryptedWalletBackup') &&
            walletProvider.hasEncryptedWalletBackup;
    final dangerRows = <SecurityMethodRow>[
      if (walletBackupReady)
        SecurityMethodRow(
          title: l10n.walletBackupProtectionDeleteBackupAction,
          description: l10n.securityHubDeleteBackupRowDescription,
          actions: [
            SecurityMethodAction(
              label: l10n.securityHubDeleteBackupAction,
              destructive: true,
              onPressed: _busy ? null : _deleteBackup,
            ),
          ],
        ),
    ];

    return Column(
      key: const ValueKey('security-methods-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeHeading(l10n.securityGroupWallet),
        const SizedBox(height: KubusSpace.s8),
        ..._walletRows(walletProvider),
        const SizedBox(height: KubusSpace.s34),
        HomeHeading(l10n.securityGroupAccountPasskeys),
        const SizedBox(height: KubusSpace.s8),
        ..._accountRows(),
        const SizedBox(height: KubusSpace.s34),
        HomeHeading(l10n.securityGroupThisDevice),
        const SizedBox(height: KubusSpace.s8),
        ..._deviceRows(),
        if (dangerRows.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s34),
          SecurityDangerZone(rows: dangerRows),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletProvider = context.watch<WalletProvider>();
    final l10n = AppLocalizations.of(context)!;
    final canLeave = !_isRequiredSetup &&
        ((DesktopShellScope.of(context)?.canPop ?? false) ||
            Navigator.of(context).canPop());
    return PopScope(
      canPop: !_isRequiredSetup || _allowRequiredPop,
      child: KubusAccountWatch(
        onChanged: (_, hadAccount) {
          _readGeneration++;
          _readAgainForNewIdentity(replaced: hadAccount);
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final desktop = KubusGrid.forWidth(constraints.maxWidth).isDesktop;
            final side = <Widget>[
              if (!_loading) ...[
                if (_statusError != null) ...[
                  KubusProblemLine(
                    _statusError!,
                    retryLabel: l10n.commonRetry,
                    onRetry: () => unawaited(_refresh()),
                  ),
                  const SizedBox(height: KubusSpace.s21),
                ],
                if (_isRequiredSetup)
                  _buildRequiredSetupPanel()
                else
                  _buildLead(walletProvider) ?? const SizedBox.shrink(),
                // On a phone the groups follow straight under this column.
                if (!desktop) const SizedBox(height: KubusSpace.s34),
              ],
            ];
            return KubusPage(
              title: l10n.securityPageTitle,
              place: AppConfig.isFeatureEnabled('web3')
                  ? KubusPlace.wallet
                  : KubusPlace.settings,
              showBack: canLeave,
              onBack: () => popDesktopShellAware(context),
              island: !_isRequiredSetup,
              onRefresh: _refresh,
              side: side,
              slivers: [
                SliverToBoxAdapter(
                  child: KeyedSubtree(
                    key: ValueKey<String>(desktop
                        ? 'security-hub-desktop-layout'
                        : 'security-hub-mobile-layout'),
                    child: _loading
                        ? const Center(
                            child: InlineLoading(width: 40, height: 40))
                        : KeyedSubtree(
                            key: ValueKey<String>(_isRequiredSetup
                                ? desktop
                                    ? 'security-setup-desktop-layout'
                                    : 'security-setup-mobile-layout'
                                : desktop
                                    ? 'security-hub-manage-desktop-layout'
                                    : 'security-hub-manage-mobile-layout'),
                            child: _buildMethodsList(walletProvider),
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A PIN field under its own name, square like every family field.
class _PinField extends StatelessWidget {
  const _PinField({
    required this.label,
    required this.controller,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: KubusFamilyType.of(context).smallStrong),
          const SizedBox(height: KubusSpace.s8),
          TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            obscureText: true,
            enabled: enabled,
            style: kubusFlatFieldTextStyle(context),
            decoration: kubusFlatFieldDecoration(context),
          ),
        ],
      ),
    );
  }
}
