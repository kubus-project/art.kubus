part of '../settings_screen.dart';

extension _SettingsScreenStatePart2 on _SettingsScreenState {
  void _showSessionLifetimeDialog(AccountSecurityProvider provider) {
    if (_sessionControlsBusy || !provider.hasSessionControls) return;
    final generation = _generation;
    final l10n = AppLocalizations.of(context)!;
    final sessions = provider.model?.sessions;
    final current = sessions?.lifetime;
    // While Standard is on its way, it is the person's choice; 1 day takes it
    // back.
    final waiting = sessions?.standardIsPending ?? false;
    final chosen = waiting ? AccountSessionLifetime.standard : current;
    final selected = _accountDialog<AccountSessionLifetime>(
      context: context,
      builder: (dialogContext) => SettingsChoice<AccountSessionLifetime>(
        title: l10n.securityHubSignInLengthTitle,
        selected: chosen,
        onSelect: (value) => Navigator.of(dialogContext).pop(value),
        options: [
          SettingsChoiceOption(
            AccountSessionLifetime.standard,
            l10n.securityHubSignInLengthStandard,
            [
              l10n.securityHubSignInLengthStandardHint,
              if (current == AccountSessionLifetime.oneDay)
                l10n.securityHubSignInLengthStandardChangeHint,
            ].join('\n'),
          ),
          SettingsChoiceOption(
            AccountSessionLifetime.oneDay,
            l10n.securityHubSignInLength1Day,
            l10n.securityHubSignInLength1DayHint,
          ),
        ],
      ),
    );
    unawaited(selected.then((value) async {
      if (!mounted ||
          generation != _generation ||
          value == null ||
          value == chosen) {
        return;
      }
      // Taking Standard back changes nothing on any device: no question.
      if (value == AccountSessionLifetime.oneDay && !waiting) {
        final agreed = await showSettingsConfirmation<bool>(
          context,
          (dialogContext) => SettingsConfirmation(
            title: l10n.securityHubSignInLengthShortenTitle,
            body: l10n.securityHubSignInLengthShortenConfirm,
            icon: KubusGlyph.time,
            confirm: l10n.commonContinue,
            onConfirm: () => Navigator.of(dialogContext).pop(true),
          ),
        );
        if (!mounted || generation != _generation || agreed != true) return;
      }
      _applyState(() => _sessionControlsBusy = true);
      try {
        await provider.setSessionLifetime(value);
      } finally {
        if (mounted && generation == _generation) {
          _applyState(() => _sessionControlsBusy = false);
        }
      }
    }));
  }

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

    final options = _autoLockTimes(l10n);
    var saving = false;

    // Said in the dialog: a notice would be behind it.
    String? failure;
    final failureKey = GlobalKey();
    _accountDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => SettingsChoice<String>(
          problem: failure == null
              ? null
              : CreatorProblem(failure!, key: failureKey),
          title: l10n.settingsAutoLockTimerDialogTitle,
          selected: _autoLockTime,
          options: [
            for (final option in options.entries)
              SettingsChoiceOption(option.key, option.value),
          ],
          onSelect: (label) async {
            if (saving) return;
            saving = true;
            try {
              final displayLabel = options[label]!;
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
            } finally {
              saving = false;
            }
          },
        ),
      ),
    );
  }

  /// The stored names of the auto-lock times and how they are shown.
  Map<String, String> _autoLockTimes(AppLocalizations l10n) => {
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
      };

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
