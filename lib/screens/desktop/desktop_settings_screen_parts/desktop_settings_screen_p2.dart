part of '../desktop_settings_screen.dart';

// Extracted from desktop_settings_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopSettingsScreenStatePart2 on _DesktopSettingsScreenState {
  void _showDataExportDialog() {
    showAccountDataExportDialog(context);
  }

  Widget _buildPlatformCapabilitiesSection() {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<PlatformProvider>(
      builder: (context, platformProvider, child) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xl),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusHeaderText(
                  title: l10n.settingsPlatformFeaturesSectionTitle,
                  subtitle: l10n.desktopSettingsPlatformSubtitle,
                ),
                const SizedBox(height: KubusSpacing.lg),
                ...platformProvider.capabilities.entries.map((entry) {
                  final capability = entry.key;
                  final isAvailable = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: KubusSpacing.md),
                    child: Row(
                      children: [
                        Icon(
                          isAvailable ? Icons.check_circle : Icons.cancel,
                          color: isAvailable
                              ? Theme.of(context).colorScheme.tertiary
                              : Theme.of(context).colorScheme.error,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _getCapabilityDisplayName(l10n, capability),
                                style: KubusTextStyles.sectionTitle.copyWith(
                                  fontSize: KubusHeaderMetrics.screenSubtitle,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                isAvailable
                                    ? l10n.commonAvailable
                                    : l10n.commonNotAvailable,
                                style: KubusTextStyles.navMetaLabel.copyWith(
                                  color: isAvailable
                                      ? Theme.of(context).colorScheme.tertiary
                                      : Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  String _getCapabilityDisplayName(
    AppLocalizations l10n,
    PlatformCapability capability,
  ) {
    switch (capability) {
      case PlatformCapability.camera:
        return l10n.settingsCapabilityCamera;
      case PlatformCapability.ar:
        return l10n.settingsCapabilityAr;
      case PlatformCapability.nfc:
        return l10n.settingsCapabilityNfc;
      case PlatformCapability.gps:
        return l10n.settingsCapabilityGps;
      case PlatformCapability.biometrics:
        return l10n.settingsCapabilityBiometrics;
      case PlatformCapability.notifications:
        return l10n.settingsCapabilityNotifications;
      case PlatformCapability.fileSystem:
        return l10n.settingsCapabilityFileSystem;
      case PlatformCapability.bluetooth:
        return l10n.settingsCapabilityBluetooth;
      case PlatformCapability.vibration:
        return l10n.settingsCapabilityVibration;
      case PlatformCapability.orientation:
        return l10n.settingsCapabilityOrientation;
      case PlatformCapability.background:
        return l10n.settingsCapabilityBackground;
    }
  }

  Future<void> _togglePushNotifications(bool value) async {
    final l10n = AppLocalizations.of(context)!;
    if (_pushNotificationsUpdating) return;
    final previous = _pushNotifications;
    final notificationProvider = Provider.of<NotificationProvider>(
      context,
      listen: false,
    );
    _applyState(() {
      _pushNotificationsUpdating = true;
      _pushNotifications = value;
    });
    try {
      if (value) {
        final granted = await PushNotificationService().requestPermission();
        if (!granted) {
          await SettingsService.setPushNotificationsEnabled(false);
          if (mounted) {
            _applyState(() => _pushNotifications = false);
            ScaffoldMessenger.of(context).showKubusSnackBar(
              SnackBar(
                content: Text(l10n.settingsEnableNotificationsInSystemToast),
              ),
            );
          }
          await _saveSettings();
          return;
        }
        await SettingsService.setPushNotificationsEnabled(true);
        await notificationProvider.initialize(force: true);
      } else {
        await SettingsService.setPushNotificationsEnabled(false);
        await PushNotificationService().cancelAllNotifications();
        notificationProvider.reset();
      }
      if (!mounted) return;
      await _saveSettings();
    } catch (_) {
      if (mounted) {
        _applyState(() => _pushNotifications = previous);
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(l10n.commonActionFailedToast),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
      try {
        await SettingsService.setPushNotificationsEnabled(previous);
      } catch (_) {
        // Not restored: the switch says what the alert gate will do.
        final stored = await isDeviceNotificationEnabled();
        if (mounted) _applyState(() => _pushNotifications = stored);
      }
    } finally {
      if (mounted) {
        _applyState(() => _pushNotificationsUpdating = false);
      }
    }
  }

  Future<void> _toggleBiometric(bool value) async {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final gate = Provider.of<SecurityGateProvider>(context, listen: false);
    if (!value) {
      // Switching biometric unlock off weakens the lock: verify first.
      if (!await gate.requireSensitiveActionVerification()) {
        if (mounted) {
          _applyState(() => _biometricAuth = true);
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l10n.securityHubAuthenticationFailed)),
            tone: KubusSnackBarTone.error,
          );
        }
        return;
      }
    }
    if (value) {
      final hasPin = await walletProvider.hasPin();
      if (!hasPin) {
        if (mounted) {
          _applyState(() => _biometricAuth = false);
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l10n.settingsPinSetFailedToast)),
          );
        }
        await SettingsService.updateStoredSettings(
          (current) => current.copyWith(biometricAuth: false),
        );
        await gate.reloadSettings();
        return;
      }
      final canUse = await walletProvider.canUseBiometrics();
      if (!canUse) {
        if (mounted) {
          _applyState(() => _biometricAuth = false);
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l10n.settingsBiometricUnavailableToast)),
          );
        }
        await SettingsService.updateStoredSettings(
          (current) => current.copyWith(biometricAuth: false),
        );
        await gate.reloadSettings();
        return;
      }
      final ok = await walletProvider.authenticateWithBiometrics(
        localizedReason: l10n.biometricIdentityPromptReason,
      );
      if (!ok) {
        if (mounted) {
          _applyState(() => _biometricAuth = false);
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l10n.settingsBiometricFailedToast)),
          );
        }
        await SettingsService.updateStoredSettings(
          (current) => current.copyWith(biometricAuth: false),
        );
        await gate.reloadSettings();
        return;
      }
    }
    final stored = await SettingsService.updateStoredSettings(
      (current) => current.copyWith(
        biometricAuth: value,
        useBiometricsOnUnlock: value ? current.useBiometricsOnUnlock : true,
        biometricsDeclined: value ? false : current.biometricsDeclined,
      ),
    );
    await gate.reloadSettings();
    if (!mounted) return;
    if (stored.biometricAuth != value) {
      _applyState(() => _biometricAuth = !value);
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
      if (value) {
        _biometricsDeclined = false;
      }
    });
  }

  Future<void> _toggleRequirePin(bool value) async {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final gate = Provider.of<SecurityGateProvider>(context, listen: false);

    if (value) {
      final hasPin = await walletProvider.hasPin();
      if (!hasPin) {
        await _showSetPinDialog();
      }
      final nowHasPin = await walletProvider.hasPin();
      if (!mounted) return;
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
      final stored = await SettingsService.updateStoredSettings(
        (current) => current.copyWith(requirePin: true),
      );
      if (!mounted) return;
      if (!stored.requirePin) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.securityHubActionFailed)),
          tone: KubusSnackBarTone.error,
        );
        _applyState(() => _requirePin = false);
        return;
      }
      _applyState(() => _requirePin = true);
      await gate.reloadSettings();
      return;
    }

    // Only a local PIN or biometric check may switch the requirement off; a
    // sign-in that resolves an already-pending token lock proves nothing.
    if (!await gate.requireSensitiveActionVerification()) {
      if (mounted) _applyState(() => _requirePin = true);
      return;
    }

    final stored = await SettingsService.updateStoredSettings(
      (current) => current.copyWith(requirePin: false),
    );
    if (!mounted) return;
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

  Future<void> _showSetPinDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final gate = Provider.of<SecurityGateProvider>(context, listen: false);
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final pinController = TextEditingController();
    final confirmController = TextEditingController();

    await showKubusDialog<void>(
      context: context,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          l10n.settingsSetPinDialogTitle,
          style: KubusTextStyles.sheetTitle.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l10n.commonPinLabel),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: confirmController,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.settingsConfirmPinLabel,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.commonCancel,
              style: KubusTextStyles.navLabel.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              final navigator = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);

              final result = await PinManagement(
                wallet: walletProvider,
                gate: gate,
              ).removePin();
              if (!mounted) return;
              if (result.outcome == PinManagementOutcome.authenticationFailed) {
                return;
              }
              if (!result.isSuccess) {
                messenger.showKubusSnackBar(
                  SnackBar(content: Text(l10n.settingsPinClearFailedToast)),
                );
                return;
              }
              _applyState(() {
                _requirePin = false;
                _biometricAuth = false;
                _useBiometricsOnUnlock = true;
                _hasPin = false;
              });
              navigator.pop();
              messenger.showKubusSnackBar(
                SnackBar(content: Text(l10n.settingsPinClearedToast)),
              );
            },
            child: Text(
              l10n.settingsClearPinButton,
              style: KubusTextStyles.navLabel.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: themeProvider.accentColor,
            ),
            onPressed: () async {
              final navigator = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);
              final pin = pinController.text.trim();
              final confirm = confirmController.text.trim();
              final result = await PinManagement(
                wallet: walletProvider,
                gate: gate,
              ).setOrReplacePin(pin, confirm);
              if (!mounted) return;
              if (!result.isSuccess) {
                final message = switch (result.outcome) {
                  PinManagementOutcome.invalid => switch (result.issue) {
                      PinFormatIssue.tooShort => l10n.settingsPinMinLengthError,
                      PinFormatIssue.mismatch => l10n.settingsPinMismatchError,
                      _ => l10n.settingsPinInvalidFormatError,
                    },
                  PinManagementOutcome.authenticationFailed => null,
                  _ => l10n.settingsPinSetFailedToast,
                };
                if (message != null) {
                  messenger.showKubusSnackBar(SnackBar(content: Text(message)));
                }
                return;
              }
              final hasPin = await walletProvider.hasPin();
              final biometricsSupported =
                  await walletProvider.canUseBiometrics();
              final settings = await SettingsService.loadSettings();
              if (!mounted) return;
              _applyState(() {
                _hasPin = hasPin;
                _requirePin = settings.requirePin;
                _biometricsSupported = biometricsSupported;
              });
              navigator.pop();
              messenger.showKubusSnackBar(
                SnackBar(content: Text(l10n.settingsPinSetSuccessToast)),
              );
            },
            child: Text(
              l10n.commonSave,
              style: KubusTextStyles.navLabel.copyWith(
                color: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleLogout() async {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    // A walletless account has no wallet to disconnect; the copy must not say so.
    final hasWallet = walletProvider.hasWalletIdentity;
    var isLoggingOut = false;
    Route<dynamic>? dialogRoute;
    NavigatorState? dialogNavigator;

    void closeDialog() {
      final route = dialogRoute;
      final navigator = dialogNavigator;
      if (route != null && route.isActive && navigator != null) {
        navigator.removeRoute(route);
      }
    }

    await showKubusDialog<void>(
      context: context,
      builder: (dialogContext) {
        dialogRoute = ModalRoute.of(dialogContext);
        dialogNavigator = Navigator.of(dialogContext);
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => PopScope(
            canPop: !isLoggingOut,
            child: KubusAlertDialog(
              size: KubusDialogSize.compact,
              backgroundColor: Theme.of(dialogContext).colorScheme.surface,
              title: Text(
                l10n.settingsLogoutDialogTitle,
                style: KubusTextStyles.sheetTitle.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(dialogContext).colorScheme.onSurface,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    hasWallet
                        ? l10n.settingsLogoutDialogBody
                        : l10n.settingsLogoutDialogBodyAccountOnly,
                    style: KubusTextStyles.detailBody.copyWith(
                      color: Theme.of(dialogContext).colorScheme.onSurface,
                    ),
                  ),
                  if (isLoggingOut) ...[
                    const SizedBox(height: KubusSpacing.md),
                    Semantics(
                      liveRegion: true,
                      label: l10n.settingsPreferenceSaving,
                      child: const InlineLoading(
                        height: 2,
                        borderRadius: BorderRadius.all(Radius.circular(2)),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed:
                      isLoggingOut ? null : () => Navigator.pop(dialogContext),
                  child: Text(
                    l10n.commonCancel,
                    style: KubusTextStyles.navLabel.copyWith(
                      color: Theme.of(dialogContext).colorScheme.outline,
                    ),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(dialogContext).colorScheme.error,
                    foregroundColor:
                        Theme.of(dialogContext).colorScheme.onError,
                  ),
                  onPressed: isLoggingOut
                      ? null
                      : () async {
                          setDialogState(() => isLoggingOut = true);
                          final messenger = ScaffoldMessenger.of(context);
                          final notificationProvider =
                              Provider.of<NotificationProvider>(
                            context,
                            listen: false,
                          );
                          final profileProvider = Provider.of<ProfileProvider>(
                            context,
                            listen: false,
                          );
                          try {
                            final browserSessionRevoked =
                                await SettingsService.logout(
                              walletProvider: walletProvider,
                              backendApi: BackendApiService(),
                              notificationProvider: notificationProvider,
                              profileProvider: profileProvider,
                              savedItemsProvider:
                                  Provider.of<SavedItemsProvider>(
                                context,
                                listen: false,
                              ),
                            );
                            if (!mounted || !dialogContext.mounted) return;
                            closeDialog();
                            if (!browserSessionRevoked) {
                              messenger.showKubusSnackBar(
                                SnackBar(
                                  content:
                                      Text(l10n.settingsBrowserLogoutPending),
                                ),
                              );
                            }
                            _restartToOnboarding();
                          } catch (_) {
                            if (!mounted || !dialogContext.mounted) return;
                            closeDialog();
                            messenger.showKubusSnackBar(
                              SnackBar(
                                content: Text(l10n.commonActionFailedToast),
                                backgroundColor:
                                    Theme.of(context).colorScheme.error,
                              ),
                            );
                          }
                        },
                  child: Text(l10n.settingsLogoutButton),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _restartToOnboarding() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const OnboardingFlowScreen()),
      (route) => false,
    );
  }

  Widget _buildDangerZoneSettings() {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xl),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KubusHeaderText(
              title: l10n.settingsDangerZoneSectionTitle,
              subtitle: l10n.desktopSettingsDangerZoneSubtitle,
              titleColor: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: KubusSpacing.lg),
            const SizedBox(height: 12),
            _buildSettingsRow(
              l10n.settingsDataExportTileTitle,
              l10n.settingsDataExportTileSubtitle,
              Icons.mail_outline,
              onTap: _showDataExportDialog,
            ),
            const SizedBox(height: 12),
            _buildSettingsRow(
              l10n.moderationScreenTitle,
              l10n.moderationEntrySubtitle,
              Icons.flag_outlined,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MyReportsScreen(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildSettingsRow(
              l10n.settingsResetAppTileTitle,
              l10n.settingsResetAppTileSubtitle,
              Icons.refresh,
              isDestructive: true,
              onTap: _showResetDialog,
            ),
            const SizedBox(height: 12),
            _buildSettingsRow(
              l10n.settingsDeleteAccountTileTitle,
              l10n.settingsDeleteAccountTileSubtitle,
              Icons.delete_forever,
              isDestructive: true,
              onTap: _showDeleteAccountDialog,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppearanceSettings(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    final localeProvider = context.watch<LocaleProvider>();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusHeaderText(
            title: l10n.settingsAppearanceSectionTitle,
            subtitle: l10n.desktopSettingsAppearanceSubtitle,
          ),
          const SizedBox(height: KubusSpacing.lg),

          // Theme mode
          DesktopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsThemeModeTitle,
                  style: KubusTextStyles.sectionTitle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: KubusSpacing.md),
                Row(
                  children: [
                    _buildThemeModeOption(
                      l10n.settingsThemeModeLight,
                      Icons.light_mode,
                      !themeProvider.isDarkMode && !themeProvider.isSystemMode,
                      () {
                        themeProvider.setThemeMode(ThemeMode.light);
                      },
                    ),
                    const SizedBox(width: 12),
                    _buildThemeModeOption(
                      l10n.settingsThemeModeDark,
                      Icons.dark_mode,
                      themeProvider.isDarkMode && !themeProvider.isSystemMode,
                      () {
                        themeProvider.setThemeMode(ThemeMode.dark);
                      },
                    ),
                    const SizedBox(width: 12),
                    _buildThemeModeOption(
                      l10n.settingsThemeModeSystem,
                      Icons.settings_suggest,
                      themeProvider.isSystemMode,
                      () {
                        themeProvider.setThemeMode(ThemeMode.system);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: KubusSpacing.lg),

          // Accent color
          DesktopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsAccentColorTitle,
                  style: KubusTextStyles.sectionTitle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: KubusSpacing.md),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: ThemeProvider.availableAccentColors.map((color) {
                    final isSelected =
                        themeProvider.selectedAccentChoice == color;
                    return GestureDetector(
                      onTap: () {
                        themeProvider.setAccentColor(color);
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color:
                                isSelected ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: color.withValues(alpha: 0.5),
                                    blurRadius: 8,
                                  ),
                                ]
                              : null,
                        ),
                        child: isSelected
                            ? const Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 20,
                              )
                            : null,
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          DesktopCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.settingsLanguageTitle,
                        style: KubusTextStyles.sectionTitle.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(
                        height: KubusSpacing.sm - KubusSpacing.xxs,
                      ),
                      Text(
                        l10n.settingsLanguageDescription,
                        style: KubusTextStyles.sectionSubtitle.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: localeProvider.languageCode,
                    items: [
                      DropdownMenuItem(
                        value: 'sl',
                        child: Text(l10n.languageSlovenian),
                      ),
                      DropdownMenuItem(
                        value: 'en',
                        child: Text(l10n.languageEnglish),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      unawaited(localeProvider.setLanguageCode(value));
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: KubusSpacing.lg),

          // Reduce effects
          Builder(
            builder: (context) {
              final glassProv = context.watch<GlassCapabilitiesProvider>();
              final isOn = glassProv.reduceEffects;
              final autoDetected = glassProv.autoReduceEffectsApplied;

              return DesktopCard(
                child: Row(
                  children: [
                    Icon(
                      Icons.blur_off,
                      color: Theme.of(context).colorScheme.tertiary,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocalizations.of(
                              context,
                            )!
                                .settingsReduceEffectsTitle,
                            style: KubusTextStyles.sectionTitle.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: KubusSpacing.xs),
                          Text(
                            autoDetected
                                ? AppLocalizations.of(
                                    context,
                                  )!
                                    .settingsReduceEffectsAutoSubtitle
                                : AppLocalizations.of(
                                    context,
                                  )!
                                    .settingsReduceEffectsSubtitle,
                            style: KubusTextStyles.detailCaption.copyWith(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: isOn,
                      onChanged: (value) {
                        glassProv.setReduceEffects(value);
                      },
                      activeTrackColor: Provider.of<ThemeProvider>(
                        context,
                        listen: false,
                      ).accentColor.withValues(alpha: 0.5),
                      thumbColor: WidgetStateProperty.resolveWith((states) {
                        if (states.contains(WidgetState.selected)) {
                          return Provider.of<ThemeProvider>(
                            context,
                            listen: false,
                          ).accentColor;
                        }
                        return null;
                      }),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildThemeModeOption(
    String label,
    IconData icon,
    bool isSelected,
    VoidCallback onTap,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final themeColor = scheme.tertiary;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(KubusRadius.md),
          child: Container(
            padding: const EdgeInsets.all(KubusChromeMetrics.cardPadding),
            decoration: BoxDecoration(
              color: isSelected
                  ? themeColor.withValues(alpha: 0.1)
                  : scheme.primaryContainer,
              borderRadius: BorderRadius.circular(KubusRadius.md),
              border: Border.all(
                color: isSelected ? themeColor : Colors.transparent,
                width: 2,
              ),
            ),
            child: Column(
              children: [
                Icon(
                  icon,
                  size: 32,
                  color: isSelected
                      ? themeColor
                      : scheme.onSurface.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: KubusTextStyles.navLabel.copyWith(
                    fontWeight:
                        isSelected ? FontWeight.w600 : FontWeight.normal,
                    color: isSelected ? themeColor : scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationSettings(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    final emailPreferencesProvider = context.watch<EmailPreferencesProvider>();
    final profileProvider = context.watch<ProfileProvider>();
    final notificationPreferences =
        profileProvider.preferences.notificationPreferences;
    final accountKey = BackendApiService().authAccountKey;
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    bool isCurrentSession() =>
        mounted &&
        SettingsService.isCurrentAccountProfileSession(
          profileProvider,
          accountKey: accountKey,
        );

    Future<void> persistEmailPreferences(EmailPreferences next) async {
      final ok = await emailPreferencesProvider.updatePreferences(next);
      if (isCurrentSession()) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? l10n.settingsPreferenceUpdatedToast
                  : l10n.settingsPreferenceUpdateFailedToast,
            ),
            backgroundColor: ok ? null : errorColor,
          ),
        );
      }
    }

    Future<void> persistNotificationPreferences(
      NotificationPreferenceSettings next,
    ) async {
      final saved = await profileProvider.updateNotificationPreferences(
        next,
        rollbackOnFailure: true,
      );
      if (!isCurrentSession()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            saved
                ? l10n.settingsPreferenceUpdatedToast
                : l10n.settingsPreferenceUpdateFailedToast,
          ),
          backgroundColor: saved ? null : errorColor,
        ),
      );
    }

    final roles = KubusColorRoles.of(context);
    final canEditEmail = emailPreferencesProvider.canEdit;
    final email = emailPreferencesProvider.preferences;

    Widget emailToggle(
      String title,
      String subtitle,
      bool value,
      EmailPreferences Function(bool value) next,
    ) {
      return _buildToggleSetting(
        title,
        subtitle,
        value,
        saveAfterToggle: false,
        enabled: canEditEmail,
        onChanged: (value) => unawaited(persistEmailPreferences(next(value))),
      );
    }

    Widget appToggle(
      String title,
      String subtitle,
      bool value,
      NotificationPreferenceSettings Function(bool value) next,
    ) {
      return _buildToggleSetting(
        title,
        subtitle,
        value,
        saveAfterToggle: false,
        enabled: notificationPreferences.enabled &&
            !profileProvider.isSavingPreferences &&
            !_accountIsChanging,
        onChanged: (value) =>
            unawaited(persistNotificationPreferences(next(value))),
      );
    }

    // Email preferences read as three groups (what you opted into, what your
    // activity sends, what is always on), then app notifications stand as
    // their own section. Backend keys and semantics are unchanged.
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.permissionsNotificationsTitle,
              style: KubusTextStyles.screenTitle.copyWith(
                color: roles.foreground,
              ),
            ),
            const SizedBox(height: KubusSpacing.lg),
            if (profileProvider.isSignedIn) ...[
              DesktopCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SharedSettingsSectionHeader(
                      title: l10n.settingsEmailPreferencesSectionTitle,
                      subtitle:
                          AppConfig.allowsDestination(AppDestination.wallet)
                              ? l10n.settingsEmailPreferencesTransactionalNote
                              : l10n.settingsStoreSecurityNote,
                    ),
                    if (emailPreferencesProvider.isLoading) ...[
                      const SizedBox(height: KubusSpacing.sm + KubusSpacing.xs),
                      InlineLoading(
                        height: 2,
                        borderRadius: BorderRadius.circular(2),
                        color: roles.active,
                      ),
                    ] else if (emailPreferencesProvider.lastErrorMessage !=
                        null) ...[
                      const SizedBox(height: KubusSpacing.sm + KubusSpacing.xs),
                      Text(l10n.settingsEmailPreferencesLoadFailed),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          key: const Key(
                            'settings_email_preferences_retry',
                          ),
                          onPressed: () => unawaited(
                            emailPreferencesProvider.initialize(),
                          ),
                          child: Text(l10n.commonRetry),
                        ),
                      ),
                    ],
                    const SizedBox(height: KubusSpacing.xl),
                    SharedSettingsGroup(
                      label: l10n.settingsEmailGroupMarketing,
                      children: [
                        emailToggle(
                          l10n.settingsEmailPreferencesProductUpdatesTitle,
                          l10n.settingsEmailPreferencesProductUpdatesSubtitle,
                          email.marketingProductUpdates,
                          (v) => email.copyWith(marketingProductUpdates: v),
                        ),
                        emailToggle(
                          l10n.settingsEmailPreferencesNewsletterTitle,
                          l10n.settingsEmailPreferencesNewsletterSubtitle,
                          email.marketingNewsletter,
                          (v) => email.copyWith(marketingNewsletter: v),
                        ),
                        emailToggle(
                          l10n.settingsEmailPreferencesCommunityDigestTitle,
                          l10n.settingsEmailPreferencesCommunityDigestSubtitle,
                          email.marketingCommunityDigest,
                          (v) => email.copyWith(marketingCommunityDigest: v),
                        ),
                      ],
                    ),
                    const SizedBox(height: KubusSpacing.xxl),
                    SharedSettingsGroup(
                      label: l10n.settingsEmailGroupActivity,
                      children: [
                        emailToggle(
                          l10n.settingsEmailPreferencesActivityArtTitle,
                          l10n.settingsEmailPreferencesActivityArtSubtitle,
                          email.activityArt,
                          (v) => email.copyWith(activityArt: v),
                        ),
                        emailToggle(
                          l10n.settingsEmailPreferencesActivityCommunityTitle,
                          l10n.settingsEmailPreferencesActivityCommunitySubtitle,
                          email.activityCommunity,
                          (v) => email.copyWith(activityCommunity: v),
                        ),
                        if (AppConfig.allowsDestination(
                          AppDestination.governance,
                        ))
                          emailToggle(
                            l10n.settingsEmailPreferencesActivityDaoTitle,
                            l10n.settingsEmailPreferencesActivityDaoSubtitle,
                            email.activityDao,
                            (v) => email.copyWith(activityDao: v),
                          ),
                        emailToggle(
                          l10n.settingsEmailPreferencesActivityArtistHubTitle,
                          l10n.settingsEmailPreferencesActivityArtistHubSubtitle,
                          email.activityArtistHub,
                          (v) => email.copyWith(activityArtistHub: v),
                        ),
                        emailToggle(
                          l10n.settingsEmailPreferencesActivityInstitutionHubTitle,
                          l10n.settingsEmailPreferencesActivityInstitutionHubSubtitle,
                          email.activityInstitutionHub,
                          (v) => email.copyWith(activityInstitutionHub: v),
                        ),
                        emailToggle(
                          l10n.settingsEmailPreferencesActivityPromotionTitle,
                          l10n.settingsEmailPreferencesActivityPromotionSubtitle,
                          email.activityPromotion,
                          (v) => email.copyWith(activityPromotion: v),
                        ),
                      ],
                    ),
                    const SizedBox(height: KubusSpacing.xxl),
                    SharedSettingsGroup(
                      label: l10n.settingsEmailGroupEssential,
                      note: AppConfig.allowsDestination(AppDestination.wallet)
                          ? l10n.settingsEmailGroupEssentialNote
                          : l10n.settingsStoreEssentialNote,
                      children: [
                        _buildToggleSetting(
                          l10n.settingsEmailPreferencesCriticalAccountSecurityTitle,
                          l10n.settingsEmailPreferencesCriticalAccountSecuritySubtitle,
                          true,
                          mandatory: true,
                        ),
                        if (AppConfig.allowsDestination(AppDestination.wallet))
                          _buildToggleSetting(
                            l10n.settingsEmailPreferencesCriticalWalletSecurityTitle,
                            l10n.settingsEmailPreferencesCriticalWalletSecuritySubtitle,
                            true,
                            mandatory: true,
                          ),
                        _buildToggleSetting(
                          l10n.settingsEmailPreferencesTransactionalTitle,
                          l10n.settingsEmailPreferencesTransactionalSubtitle,
                          true,
                          mandatory: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KubusSpacing.xl),
            ],
            DesktopCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SharedSettingsSectionHeader(
                    title: l10n.settingsAppNotificationsSectionTitle,
                    subtitle: l10n.settingsAppNotificationsSectionSubtitle,
                  ),
                  const SizedBox(height: KubusSpacing.xl),
                  SharedSettingsGroup(
                    children: [
                      _buildToggleSetting(
                        l10n.settingsPushNotificationsTitle,
                        l10n.settingsPushNotificationsSubtitle,
                        _pushNotifications,
                        saveAfterToggle: false,
                        enabled: !_pushNotificationsUpdating,
                        onChanged: (value) =>
                            unawaited(_togglePushNotifications(value)),
                      ),
                      if (profileProvider.isSignedIn) ...[
                        _buildToggleSetting(
                          l10n.settingsInAppNotificationsMasterTitle,
                          l10n.settingsInAppNotificationsMasterSubtitle,
                          notificationPreferences.enabled,
                          saveAfterToggle: false,
                          enabled: !_accountIsChanging,
                          onChanged: (value) {
                            final next = notificationPreferences.copyWith(
                              enabled: value,
                            );
                            unawaited(persistNotificationPreferences(next));
                          },
                        ),
                        appToggle(
                          l10n.settingsInAppNotificationsArtTitle,
                          l10n.settingsInAppNotificationsArtSubtitle,
                          notificationPreferences.art,
                          (v) => notificationPreferences.copyWith(art: v),
                        ),
                        appToggle(
                          l10n.settingsInAppNotificationsCommunityTitle,
                          l10n.settingsInAppNotificationsCommunitySubtitle,
                          notificationPreferences.community,
                          (v) => notificationPreferences.copyWith(community: v),
                        ),
                        if (AppConfig.allowsDestination(
                          AppDestination.governance,
                        ))
                          appToggle(
                            l10n.settingsInAppNotificationsDaoTitle,
                            l10n.settingsInAppNotificationsDaoSubtitle,
                            notificationPreferences.dao,
                            (v) => notificationPreferences.copyWith(dao: v),
                          ),
                        appToggle(
                          l10n.settingsInAppNotificationsArtistHubTitle,
                          l10n.settingsInAppNotificationsArtistHubSubtitle,
                          notificationPreferences.artistHub,
                          (v) => notificationPreferences.copyWith(artistHub: v),
                        ),
                        appToggle(
                          l10n.settingsInAppNotificationsInstitutionHubTitle,
                          l10n.settingsInAppNotificationsInstitutionHubSubtitle,
                          notificationPreferences.institutionHub,
                          (v) => notificationPreferences.copyWith(
                              institutionHub: v),
                        ),
                        appToggle(
                          l10n.settingsInAppNotificationsAccountTitle,
                          l10n.settingsInAppNotificationsAccountSubtitle,
                          notificationPreferences.account,
                          (v) => notificationPreferences.copyWith(account: v),
                        ),
                        appToggle(
                          l10n.settingsInAppNotificationsPromotionTitle,
                          l10n.settingsInAppNotificationsPromotionSubtitle,
                          notificationPreferences.promotion,
                          (v) => notificationPreferences.copyWith(promotion: v),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: KubusSpacing.xl),
          ],
        ),
      ),
    );
  }
}
