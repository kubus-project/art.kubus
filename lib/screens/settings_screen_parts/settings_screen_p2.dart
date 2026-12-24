part of '../settings_screen.dart';

extension _SettingsScreenStatePart2 on _SettingsScreenState {
  Future<void> _showBackupDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);

    if (!walletProvider.hasWalletIdentity) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.settingsConnectWalletFirstToast)),
      );
      return;
    }
    await _navigateToRecoveryReveal(walletProvider);
  }

  Future<void> _navigateToRecoveryReveal(WalletProvider walletProvider) async {
    final generation = _generation;
    final l10n = AppLocalizations.of(context)!;
    final hasWallet = walletProvider.wallet != null ||
        (walletProvider.currentWalletAddress ?? '').isNotEmpty;
    if (!hasWallet) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.settingsConnectOrCreateWalletFirstToast)),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const WalletBackupProtectionScreen()),
    );
    if (!mounted || !_stillCurrent(generation)) return;
    await _loadAllSettings(_generation);
  }

  /// A message at the end of a long dialog must not stay below its fold.
  void _bringIntoView(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = key.currentContext;
      if (shown != null && shown.mounted) {
        Scrollable.ensureVisible(shown,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      }
    });
  }

  void _showAutoLockDialog() {
    final generation = _generation;
    final l10n = AppLocalizations.of(context)!;

    final options = <Map<String, dynamic>>[
      {'label': 'Immediately', 'display': l10n.settingsAutoLockImmediately},
      {'label': '10 seconds', 'display': l10n.settingsAutoLock10Seconds},
      {'label': '30 seconds', 'display': l10n.settingsAutoLock30Seconds},
      {'label': '1 minute', 'display': l10n.settingsAutoLock1Minute},
      {'label': '5 minutes', 'display': l10n.settingsAutoLock5Minutes},
      {'label': '15 minutes', 'display': l10n.settingsAutoLock15Minutes},
      {'label': '30 minutes', 'display': l10n.settingsAutoLock30Minutes},
      {'label': '1 hour', 'display': l10n.settingsAutoLock1Hour},
      {'label': '3 hours', 'display': l10n.settingsAutoLock3Hours},
      {'label': '6 hours', 'display': l10n.settingsAutoLock6Hours},
      {'label': '12 hours', 'display': l10n.settingsAutoLock12Hours},
      {'label': '1 day', 'display': l10n.settingsAutoLock1Day},
      {'label': 'Never', 'display': l10n.settingsAutoLockNever},
    ];

    // Said in the dialog: a notice would be behind it.
    String? failure;
    final failureKey = GlobalKey();
    _accountDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => KubusAlertDialog(
          shape: const RoundedRectangleBorder(),
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Text(
            l10n.settingsAutoLockTimerDialogTitle,
            style: KubusTypography.inter(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ...options.map((opt) {
                final label = opt['label'] as String;
                final displayLabel = opt['display'] as String;
                final isSelected = _autoLockTime == label;
                final tile = ListTile(
                  title: Text(
                    displayLabel,
                    style: KubusTypography.inter(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  trailing: isSelected
                      ? KubusIcon(KubusGlyph.check, color: colors.active)
                      : null,
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    final gate = context.read<SecurityGateProvider>();
                    void say(String message) {
                      if (kubusRouteIsOpen(context)) {
                        setDialogState(() => failure = message);
                        _bringIntoView(failureKey);
                        return;
                      }
                      messenger.showKubusSnackBar(
                        SnackBar(content: Text(message)),
                        tone: KubusSnackBarTone.error,
                      );
                    }

                    setDialogState(() => failure = null);
                    final nextSeconds = SettingsService.autoLockSecondsForLabel(
                      label,
                    );
                    if (nextSeconds == null) return;
                    final stored = await SettingsService.loadSettings();
                    // Lengthening the lock or switching it off needs verification;
                    // shortening it does not.
                    if (SettingsService.isAutoLockLoosening(
                          stored.autoLockSeconds,
                          nextSeconds,
                        ) &&
                        !await gate.requireSensitiveActionVerification()) {
                      say(l10n.securityHubAuthenticationFailed);
                      return;
                    }
                    if (!mounted || !_stillCurrent(generation)) return;
                    final readBack = await SettingsService.updateStoredSettings(
                      (current) => current.copyWith(
                        autoLockTime: label,
                        autoLockSeconds: nextSeconds,
                      ),
                    );
                    await gate.reloadSettings();
                    if (!mounted || !_stillCurrent(generation)) return;
                    if (readBack.autoLockSeconds != nextSeconds) {
                      say(l10n.securityHubActionFailed);
                      return;
                    }
                    _applyState(() {
                      _autoLockTime = label;
                    });
                    if (!context.mounted ||
                        ModalRoute.of(context)?.isCurrent != true) {
                      return;
                    }
                    navigator.pop();
                    messenger.showKubusSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.settingsAutoLockSetToToast(displayLabel),
                        ),
                      ),
                    );
                  },
                );
                return tile;
              }),
              if (failure != null) const SizedBox(height: KubusSpace.s13),
              if (failure != null) CreatorProblem(failure!, key: failureKey),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleBiometric(bool value) async {
    final generation = _generation;
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final gate = context.read<SecurityGateProvider>();
    if (!value) {
      // Switching biometric unlock off weakens the lock: verify first.
      if (!await gate.requireSensitiveActionVerification()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l10n.securityHubAuthenticationFailed)),
            tone: KubusSnackBarTone.error,
          );
        }
        return;
      }
    }
    if (value) {
      if (!AppConfig.web3Enabled && !await walletProvider.hasPin()) {
        await _showSetPinDialog();
      }
      final hasPin = await walletProvider.hasPin();
      if (!mounted || !_stillCurrent(generation)) return;

      if (!hasPin) {
        if (mounted) {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(
              content: Text(
                AppConfig.web3Enabled
                    ? l10n.settingsConnectOrCreateWalletFirstToast
                    : l10n.settingsPinSetFailedToast,
              ),
            ),
          );
        }
        _applyState(() => _biometricAuth = false);
        await SettingsService.updateStoredSettings(
          (current) => current.copyWith(biometricAuth: false),
        );
        await gate.reloadSettings();
        return;
      }
      final canUse = await walletProvider.canUseBiometrics();
      if (!mounted || !_stillCurrent(generation)) return;
      if (!canUse) {
        if (mounted) {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l10n.settingsBiometricUnavailableToast)),
          );
        }
        _applyState(() => _biometricAuth = false);
        await SettingsService.updateStoredSettings(
          (current) => current.copyWith(biometricAuth: false),
        );
        await gate.reloadSettings();
        return;
      }
      // Optional: require one successful auth when enabling
      final ok = await walletProvider.authenticateWithBiometrics(
        localizedReason: l10n.biometricIdentityPromptReason,
      );
      if (!mounted || !_stillCurrent(generation)) return;
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l10n.settingsBiometricFailedToast)),
          );
        }
        _applyState(() => _biometricAuth = false);
        await SettingsService.updateStoredSettings(
          (current) => current.copyWith(biometricAuth: false),
        );
        await gate.reloadSettings();
        return;
      }
    }
    if (!mounted || !_stillCurrent(generation)) return;
    final stored = await SettingsService.updateStoredSettings(
      (current) => current.copyWith(
        biometricAuth: value,
        useBiometricsOnUnlock: value ? current.useBiometricsOnUnlock : true,
        biometricsDeclined: value ? false : current.biometricsDeclined,
      ),
    );
    await gate.reloadSettings();
    if (!mounted || !_stillCurrent(generation)) return;
    if (stored.biometricAuth != value) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubActionFailed)),
        tone: KubusSnackBarTone.error,
      );
      return;
    }
    _applyState(() {
      _biometricAuth = value;
      if (!value) {
        _useBiometricsOnUnlock = true;
      }
    });
  }

  Future<void> _toggleRequirePin(bool value) async {
    final generation = _generation;
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final gate = context.read<SecurityGateProvider>();

    if (value) {
      final hasPin = await walletProvider.hasPin();
      if (!mounted || !_stillCurrent(generation)) return;
      if (!hasPin) {
        await _showSetPinDialog();
      }
      final nowHasPin = await walletProvider.hasPin();
      if (!mounted || !_stillCurrent(generation)) return;
      if (!nowHasPin) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.settingsPinSetFailedToast)),
        );
        _applyState(() => _requirePin = false);
        await SettingsService.updateStoredSettings(
          (current) => current.copyWith(requirePin: false),
        );
        await gate.reloadSettings();
        return;
      }
      if (!mounted || !_stillCurrent(generation)) return;
      final stored = await SettingsService.updateStoredSettings(
        (current) => current.copyWith(requirePin: true),
      );
      if (!mounted || !_stillCurrent(generation)) return;
      if (!stored.requirePin) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.securityHubActionFailed)),
          tone: KubusSnackBarTone.error,
        );
        return;
      }
      _applyState(() => _requirePin = true);
      await gate.reloadSettings();
      return;
    }

    // Disabling requires a local verification.
    // Only a local PIN or biometric check may switch the requirement off; a
    // sign-in that resolves an already-pending token lock proves nothing.
    if (!await gate.requireSensitiveActionVerification()) {
      if (!mounted || !_stillCurrent(generation)) return;
      _applyState(() => _requirePin = true);
      return;
    }

    if (!mounted || !_stillCurrent(generation)) return;
    final stored = await SettingsService.updateStoredSettings(
      (current) => current.copyWith(requirePin: false),
    );
    if (!mounted || !_stillCurrent(generation)) return;
    if (stored.requirePin) {
      _applyState(() => _requirePin = true);
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubActionFailed)),
        tone: KubusSnackBarTone.error,
      );
      return;
    }
    _applyState(() => _requirePin = false);
    await gate.reloadSettings();
  }

  void _showRecoveryWarningDialog() {
    final l10n = AppLocalizations.of(context)!;
    _accountDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        shape: const RoundedRectangleBorder(),
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Row(
          children: [
            KubusIcon(
              KubusGlyph.shield,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.settingsExportRecoveryPhraseDialogTitle,
                style: KubusTypography.inter(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settingsExportRecoveryPhraseDialogBody,
              style: KubusTypography.inter(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.settingsSecurityWarningBullets,
              style: KubusTypography.inter(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                KubusIcon(
                  KubusGlyph.lock,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.settingsExportRecoveryPhraseDialogConfirm,
                    style: KubusTypography.inter(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const WalletBackupProtectionScreen(),
                ),
              );
            },
            child: Text(l10n.settingsOpenWalletBackupProtectionButton),
          ),
        ],
      ),
    );
  }

  void _showImportWarningDialog() {
    final l10n = AppLocalizations.of(context)!;
    _accountDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        shape: const RoundedRectangleBorder(),
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Row(
          children: [
            KubusIcon(
              KubusGlyph.warning,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.settingsImportWalletDialogTitle,
                style: KubusTypography.inter(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settingsImportWalletDialogBody,
              style: KubusTypography.inter(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                KubusIcon(
                  KubusGlyph.shield,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.settingsImportWalletDialogConfirm,
                    style: KubusTypography.inter(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ConnectWallet(initialStep: 1),
                ),
              );
            },
            child: Text(l10n.commonProceed),
          ),
        ],
      ),
    );
  }

  Future<void> _showSetPinDialog() async {
    final generation = _generation;
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final gate = context.read<SecurityGateProvider>();
    var enteredPin = '';
    var confirmation = '';
    // Said in the dialog: a notice would be behind it.
    String? failure;
    final failureKey = GlobalKey();
    await _accountDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => KubusAlertDialog(
          shape: const RoundedRectangleBorder(),
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Text(
            l10n.settingsSetPinDialogTitle,
            style: KubusTypography.inter(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                onChanged: (v) => enteredPin = v,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.commonPinLabel),
              ),
              const SizedBox(height: 8),
              TextField(
                onChanged: (v) => confirmation = v,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l10n.settingsConfirmPinLabel,
                ),
              ),
              if (failure != null) const SizedBox(height: KubusSpace.s13),
              if (failure != null) CreatorProblem(failure!, key: failureKey),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                final messenger = ScaffoldMessenger.of(context);
                void say(String message) {
                  if (kubusRouteIsOpen(context)) {
                    setDialogState(() => failure = message);
                    _bringIntoView(failureKey);
                    return;
                  }
                  messenger.showKubusSnackBar(SnackBar(content: Text(message)));
                }

                setDialogState(() => failure = null);
                // Clearing PIN requires verification. If the user forgot it, they
                // must logout and re-login.
                final result = await PinManagement(
                  wallet: walletProvider,
                  gate: gate,
                ).removePin();
                if (!mounted || !_stillCurrent(generation)) return;
                if (result.outcome ==
                    PinManagementOutcome.authenticationFailed) {
                  return;
                }
                if (!result.isSuccess) {
                  say(l10n.settingsPinClearFailedToast);
                  return;
                }
                _applyState(() {
                  _requirePin = false;
                  _biometricAuth = false;
                  _useBiometricsOnUnlock = true;
                  _hasPin = false;
                });
                if (!context.mounted ||
                    ModalRoute.of(context)?.isCurrent != true) {
                  return;
                }
                navigator.pop();
                messenger.showKubusSnackBar(
                  SnackBar(content: Text(l10n.settingsPinClearedToast)),
                );
              },
              child: Text(
                l10n.settingsClearPinButton,
                style: KubusTypography.inter(
                  color: KubusColorRoles.of(context).destructive,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                final messenger = ScaffoldMessenger.of(context);
                void say(String message) {
                  if (kubusRouteIsOpen(context)) {
                    setDialogState(() => failure = message);
                    _bringIntoView(failureKey);
                    return;
                  }
                  messenger.showKubusSnackBar(SnackBar(content: Text(message)));
                }

                setDialogState(() => failure = null);
                final pin = enteredPin.trim();
                final confirm = confirmation.trim();
                final result = await PinManagement(
                  wallet: walletProvider,
                  gate: gate,
                ).setOrReplacePin(pin, confirm);
                if (!mounted || !_stillCurrent(generation)) return;
                if (!result.isSuccess) {
                  final message = switch (result.outcome) {
                    PinManagementOutcome.invalid => switch (result.issue) {
                        PinFormatIssue.tooShort =>
                          l10n.settingsPinMinLengthError,
                        PinFormatIssue.mismatch =>
                          l10n.settingsPinMismatchError,
                        _ => l10n.settingsPinInvalidFormatError,
                      },
                    PinManagementOutcome.authenticationFailed => null,
                    _ => l10n.settingsPinSetFailedToast,
                  };
                  if (message != null) {
                    say(message);
                  }
                  return;
                }
                final hasPin = await walletProvider.hasPin();
                if (!mounted || !_stillCurrent(generation)) return;
                final biometricsSupported =
                    await walletProvider.canUseBiometrics();
                final settings = await SettingsService.loadSettings();
                if (!mounted || !_stillCurrent(generation)) return;
                _applyState(() {
                  _hasPin = hasPin;
                  _requirePin = settings.requirePin;
                  _biometricsSupported = biometricsSupported;
                });
                if (!context.mounted ||
                    ModalRoute.of(context)?.isCurrent != true) {
                  return;
                }
                navigator.pop();
                messenger.showKubusSnackBar(
                  SnackBar(content: Text(l10n.settingsPinSetSuccessToast)),
                );
              },
              child: Text(l10n.commonSave),
            ),
          ],
        ),
      ),
    );
  }

  void _showDataExportDialog() {
    showAccountDataExportDialog(context);
  }
}
