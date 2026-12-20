part of '../settings_screen.dart';

// Extracted from settings_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _SettingsScreenStatePart3 on _SettingsScreenState {
  // Save all settings
  // Security fields (PIN requirement, biometrics, auto-lock) are not written
  // from widget state: they are kept as stored and written only by their own
  // change handlers, so a stale screen cannot undo a Security Hub change.
  Future<void> _saveAllSettings() async {
    final stored = await SettingsService.loadSettings();
    await SettingsService.saveSettings(
      SettingsService.withStoredSecurityFields(_buildSettingsState(), stored),
    );
  }

  SettingsState _buildSettingsState() {
    return SettingsState(
      pushNotifications: _pushNotifications,
      marketingEmails: _marketingEmails,
      autoLockTime: _autoLockTime,
      autoLockSeconds:
          SettingsService.tryAutoLockSecondsForLabel(_autoLockTime) ??
              SettingsService.defaultAutoLockSeconds,
      requirePin: _requirePin,
      biometricAuth: _biometricAuth,
      biometricsDeclined: _biometricsDeclined,
      useBiometricsOnUnlock: _useBiometricsOnUnlock,
      skipOnboarding: _skipOnboardingForReturningUsers,
      autoBackup: _autoBackup,
    );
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
          await _saveAllSettings();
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
      _applyState(() => _pushNotifications = value);
      await _saveAllSettings();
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
                style: KubusTypography.inter(
                  color: Theme.of(dialogContext).colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    hasWallet
                        ? l10n.settingsLogoutDialogBody
                        : l10n.settingsLogoutDialogBodyAccountOnly,
                    style: KubusTypography.inter(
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
                    style: KubusTypography.inter(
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

  /// Keeps the backup row in step with the live wallet inputs and the profile
  /// sign-in state. A change drops the row to its neutral pending state and
  /// re-resolves; a result from a superseded resolve is ignored. [force]
  /// re-resolves regardless.
  void _syncWalletBackupStatus({bool force = false}) {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final isSignedIn = context.read<ProfileProvider>().isSignedIn;
    // Profile loading can fail while WalletProvider already holds a valid
    // account session (and its linked wallet). Keep the backup row grounded in
    // that authority instead of treating the profile fallback as signed out.
    final hasAccountContext = isSignedIn || walletProvider.hasWalletIdentity;
    final inputs = WalletBackupStatusInputs.of(
      walletProvider,
      profileSignedIn: hasAccountContext,
    );
    if (!force && !_walletBackupTracker.needsResolve(inputs)) return;
    final token = _walletBackupTracker.begin(inputs);
    _applyState(
      () => _walletBackupStatus = const WalletBackupStatusSnapshot.pending(),
    );
    final resolved = hasAccountContext
        ? WalletBackupStatusResolver.resolve(
            walletProvider: walletProvider,
            isSignedIn: isSignedIn,
            refreshRemote: true,
          )
        : Future<WalletBackupStatusSnapshot>.value(
            const WalletBackupStatusSnapshot.noWallet(),
          );
    resolved.then((snapshot) {
      if (!mounted || !_walletBackupTracker.isCurrent(token)) return;
      _applyState(() => _walletBackupStatus = snapshot);
    });
  }

  // Load all settings
  Future<void> _loadAllSettings() async {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final isSignedIn = context.read<ProfileProvider>().isSignedIn;
    final legacyChoiceResolvedFor =
        await SettingsService.legacyPrivateProfileResolvedAccounts();
    if (!mounted) return;
    _applyState(
      () => _legacyPrivateChoiceResolvedFor = legacyChoiceResolvedFor,
    );
    _syncWalletBackupStatus(force: true);
    final secureAccountStatus = isSignedIn
        ? await _loadSecureAccountStatus()
        : const <String, dynamic>{};
    final hasPin = isSignedIn ? await walletProvider.hasPin() : false;
    final biometricsSupported =
        isSignedIn ? await walletProvider.canUseBiometrics() : false;
    // The security checks above may outlive a settings change. Read the
    // persisted values immediately before applying this initial snapshot.
    final settings = await SettingsService.loadSettings();
    if (!mounted) return;

    _applyState(() {
      _pushNotifications = settings.pushNotifications;
      _marketingEmails = settings.marketingEmails;
      _legacyPrivateChoiceResolvedFor = legacyChoiceResolvedFor;

      _autoLockTime = settings.autoLockTime;
      _requirePin = settings.requirePin;
      _biometricAuth = settings.biometricAuth && hasPin && biometricsSupported;
      _biometricsDeclined = settings.biometricsDeclined;
      _useBiometricsOnUnlock = settings.useBiometricsOnUnlock;
      _hasPin = hasPin;
      _biometricsSupported = biometricsSupported;

      _skipOnboardingForReturningUsers = settings.skipOnboarding;

      _autoBackup = settings.autoBackup;

      _secureAccountHasEmail = secureAccountStatus['hasEmail'] == true;
      _secureAccountHasPassword = secureAccountStatus['hasPassword'] == true;
      _secureAccountEmail = secureAccountStatus['hasEmail'] == true
          ? secureAccountStatus['email']?.toString()
          : null;
    });
  }

  String _walletBackupSummary(AppLocalizations l10n) {
    // The linkage flag is read live so the row settles on its own state when
    // the wallet provider finishes linking, not on the state at load time.
    return _walletBackupStatus.settingsSummary(
      l10n,
      linkagePending: WalletPresentationStateResolver.linkagePendingFor(
        Provider.of<WalletProvider>(context),
      ),
    );
  }

  Future<Map<String, dynamic>> _loadSecureAccountStatus() async {
    final api = BackendApiService();
    try {
      final status = await api.getAccountSecurityStatus();
      if (mounted) {
        _applyState(() {
          _secureAccountHasEmail = status['hasEmail'] == true;
          _secureAccountHasPassword = status['hasPassword'] == true;
          _secureAccountEmail =
              status['hasEmail'] == true ? status['email']?.toString() : null;
        });
      }
      return status;
    } catch (_) {
      final status = await api.getCachedSecureAccountStatus();
      if (mounted) {
        _applyState(() {
          _secureAccountHasEmail = status['hasEmail'] == true;
          _secureAccountHasPassword = status['hasPassword'] == true;
          _secureAccountEmail =
              status['hasEmail'] == true ? status['email']?.toString() : null;
        });
      }
      return status;
    }
  }

  // Wallet dialog methods
  void _showTransactionHistoryDialog() {
    final l10n = AppLocalizations.of(context)!;
    final web3Provider = Provider.of<Web3Provider>(context, listen: false);

    showKubusDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          l10n.settingsTransactionHistoryDialogTitle,
          style: KubusTypography.inter(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: SizedBox(
          width: MediaQuery.of(context).size.width * 0.8,
          height: MediaQuery.of(context).size.height * 0.5,
          child: web3Provider.transactions.isNotEmpty
              ? Column(
                  children: [
                    Text(
                      l10n.settingsRecentTransactionsTitle,
                      style: KubusTypography.inter(
                        fontSize: 14,
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: ListView.builder(
                        itemCount: web3Provider.transactions.length,
                        itemBuilder: (context, index) {
                          final tx = web3Provider.transactions[index];
                          return _buildWalletTransactionItem(tx);
                        },
                      ),
                    ),
                  ],
                )
              : Center(
                  child: EmptyStateCard(
                    icon: Icons.receipt_long,
                    title: l10n.settingsNoTransactionsTitle,
                    description: l10n.settingsNoTransactionsDescription,
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.commonClose,
              style: KubusTypography.inter(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletTransactionItem(WalletTransaction tx) {
    final l10n = AppLocalizations.of(context)!;
    final isIncoming = tx.type == TransactionType.receive;
    final amount = tx.amount;
    final token = tx.token;
    final timestamp = tx.timestamp.toString();
    final from = tx.fromAddress ?? l10n.commonUnknown;
    final to = tx.toAddress ?? l10n.commonUnknown;

    return Container(
      margin: const EdgeInsets.only(bottom: KubusSpacing.sm),
      padding: const EdgeInsets.all(KubusSpacing.md),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(KubusRadius.sm),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: isIncoming
                  ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.1)
                  : Theme.of(context).colorScheme.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(
              isIncoming ? Icons.call_received : Icons.call_made,
              color: isIncoming
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
              size: 16,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isIncoming
                      ? l10n.settingsTxReceivedLabel
                      : l10n.settingsTxSentLabel,
                  style: KubusTypography.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                Text(
                  l10n.settingsTxFromToLabel(
                    isIncoming
                        ? l10n.settingsTxFromLabel
                        : l10n.settingsTxToLabel,
                    (isIncoming ? from : to).substring(0, 8),
                  ),
                  style: KubusTypography.inter(
                    fontSize: 10,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                Text(
                  timestamp,
                  style: KubusTypography.inter(
                    fontSize: 9,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${isIncoming ? '+' : '-'}$amount $token',
            style: KubusTypography.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isIncoming
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ),
    );
  }

  // About dialog methods
  void _showVersionDialog() {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          l10n.settingsAppVersionDialogTitle,
          style: KubusTypography.inter(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KubusFamilyBrandText(
              'art.kubus',
              style: KubusTypography.inter(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.settingsVersionValue(AppInfo.version),
              style: KubusTypography.inter(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            Text(
              l10n.settingsBuildValue(AppInfo.buildNumber),
              style: KubusTypography.inter(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '\u00A9 2026 kubus',
              style: KubusTypography.inter(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            Text(
              l10n.settingsAllRightsReserved,
              style: KubusTypography.inter(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.commonClose,
              style: KubusTypography.inter(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showTermsDialog() {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          l10n.settingsTermsDialogTitle,
          style: KubusTypography.inter(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            l10n.settingsTermsDialogBody,
            style: KubusTypography.inter(
              height: 1.5,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        actions: [
          const LegalDocumentLinkAction(document: LegalDocument.termsOfUse),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.commonClose,
              style: KubusTypography.inter(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicyDialog() {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          l10n.settingsPrivacyPolicyDialogTitle,
          style: KubusTypography.inter(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            l10n.settingsPrivacyPolicyDialogBody,
            style: KubusTypography.inter(
              height: 1.5,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        actions: [
          const LegalDocumentLinkAction(document: LegalDocument.privacyPolicy),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.commonClose,
              style: KubusTypography.inter(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showSupportDialog() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SupportCenterScreen()));
  }

  void _showLicensesDialog() {
    final l10n = AppLocalizations.of(context)!;
    showLicensePage(
      context: context,
      applicationName: l10n.appTitle,
      applicationVersion: AppInfo.version,
    );
  }

  // Helper methods for dialog components
  Widget _buildSwitchTile(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged, {
    bool enabled = true,
    Key? tileKey,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpacing.xs),
      child: _buildSettingsPanel(
        padding: const EdgeInsets.symmetric(
          horizontal: KubusSpacing.md,
          vertical: KubusSpacing.xs,
        ),
        child: _buildPreferenceRow(
          title,
          subtitle,
          value,
          onChanged,
          enabled: enabled,
          switchKey: tileKey,
        ),
      ),
    );
  }

  /// A flat preference row for grouped lists ([SharedSettingsGroup]), where
  /// the group owns the rhythm and rules rather than a card per row.
  Widget _buildPreferenceRow(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool>? onChanged, {
    bool enabled = true,
    bool mandatory = false,
    Key? switchKey,
  }) {
    final roles = KubusColorRoles.of(context);
    return SharedSettingsToggleRow(
      switchKey: switchKey,
      title: title,
      subtitle: subtitle,
      value: value,
      onChanged: enabled ? onChanged : null,
      enabled: enabled,
      mandatory: mandatory,
      titleStyle: KubusTypography.inter(
        fontWeight: FontWeight.w500,
        color: roles.foreground,
      ),
      subtitleStyle: KubusTypography.inter(
        fontSize: 12,
        color: roles.foregroundMuted,
      ),
    );
  }

  /// A dialog action that goes somewhere or does something: the dense
  /// destination tile, never a bordered card with an icon box.
  Widget _buildActionTile(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap, {
    bool isDestructive = false,
  }) {
    return SharedSettingsDestinationTile(
      title: title,
      subtitle: subtitle,
      icon: icon,
      onTap: onTap,
      isDestructive: isDestructive,
      bottomGap: KubusSpacing.xs,
    );
  }

  Future<void> _showPrivacySettingsDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = context.read<ProfileProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final accountKey = BackendApiService().authAccountKey;

    bool isCurrentSession() =>
        mounted &&
        SettingsService.isCurrentAccountProfileSession(
          profileProvider,
          accountKey: accountKey,
        );
    if (!isCurrentSession()) return;
    final initialPrefs = profileProvider.preferences;
    var hasLegacyPrivateChoice =
        await SettingsService.hasLegacyPrivateProfileChoiceForSession(
      profileProvider,
      accountKey: accountKey,
    );
    if (!isCurrentSession()) return;
    if (hasLegacyPrivateChoice &&
        profileProvider.confirmedPrivateProfile == true) {
      final cleared =
          await SettingsService.resolveLegacyPrivateProfileChoiceForSession(
        profileProvider,
        accountKey: accountKey,
        expectedPrivate: true,
      );
      if (!isCurrentSession()) return;
      if (cleared) {
        hasLegacyPrivateChoice = false;
        _markLegacyPrivateChoiceResolved(accountKey);
      }
    }

    bool privateProfile = initialPrefs.isPrivate;
    bool showActivityStatus = initialPrefs.showActivityStatus;
    bool showAchievements = initialPrefs.showAchievements;
    bool shareLastVisitedLocation = initialPrefs.shareLastVisitedLocation;
    bool showCollection = initialPrefs.showCollection;
    bool allowMessages = initialPrefs.allowMessages;
    int pendingWrites = 0;
    Route<dynamic>? dialogRoute;
    NavigatorState? dialogNavigator;
    StateSetter? refreshDialog;

    void syncDialogWithProfile() {
      if (isCurrentSession()) {
        refreshDialog?.call(() {});
        return;
      }
      final route = dialogRoute;
      final navigator = dialogNavigator;
      if (route != null && route.isActive && navigator != null) {
        navigator.removeRoute(route);
      }
    }

    profileProvider.addListener(syncDialogWithProfile);
    // Announced when another sign-in starts, before its profile arrives.
    AccountIdentity.addListener(syncDialogWithProfile);

    try {
      if (!mounted) return;
      await showKubusDialog(
        context: context,
        builder: (dialogContext) {
          dialogRoute = ModalRoute.of(dialogContext);
          dialogNavigator = Navigator.of(dialogContext);
          return StatefulBuilder(
            builder: (innerContext, setDialogState) {
              refreshDialog = setDialogState;
              final controlsDisabled = pendingWrites > 0 ||
                  profileProvider.isLoading ||
                  profileProvider.isSavingPreferences;
              Future<bool> changePreference({
                required void Function() apply,
                required void Function() rollback,
                required Future<bool> Function() save,
                bool resolvesLegacyVisibility = false,
              }) async {
                if (pendingWrites > 0 ||
                    profileProvider.isLoading ||
                    profileProvider.isSavingPreferences) {
                  return false;
                }
                if (!isCurrentSession()) return false;
                setDialogState(() {
                  pendingWrites += 1;
                  apply();
                });
                try {
                  final saved = await save();
                  if (!mounted ||
                      !dialogContext.mounted ||
                      !isCurrentSession()) {
                    return false;
                  }
                  if (saved &&
                      resolvesLegacyVisibility &&
                      hasLegacyPrivateChoice &&
                      profileProvider.confirmedPrivateProfile != null) {
                    final cleared = await SettingsService
                        .resolveLegacyPrivateProfileChoiceForSession(
                      profileProvider,
                      accountKey: accountKey,
                      expectedPrivate: profileProvider.confirmedPrivateProfile!,
                    );
                    if (!mounted ||
                        !dialogContext.mounted ||
                        !isCurrentSession()) {
                      return false;
                    }
                    if (cleared) {
                      setDialogState(() => hasLegacyPrivateChoice = false);
                      _markLegacyPrivateChoiceResolved(accountKey);
                    }
                  }
                  if (!saved) setDialogState(rollback);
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
                  return saved;
                } finally {
                  if (pendingWrites > 0) pendingWrites -= 1;
                  if (mounted && dialogContext.mounted && isCurrentSession()) {
                    setDialogState(() {});
                  }
                }
              }

              return KubusAlertDialog(
                backgroundColor: Theme.of(innerContext).colorScheme.surface,
                title: Text(
                  l10n.settingsPrivacySettingsDialogTitle,
                  style: KubusTypography.inter(
                    color: Theme.of(innerContext).colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (controlsDisabled)
                          Semantics(
                            liveRegion: true,
                            label: l10n.settingsPreferenceSaving,
                            child: const InlineLoading(
                              height: 2,
                              borderRadius:
                                  BorderRadius.all(Radius.circular(2)),
                            ),
                          ),
                        if (profileProvider.isSignedIn) ...[
                          const SizedBox(height: KubusSpacing.sm),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              l10n.settingsProfilePrivacySectionTitle,
                              style: KubusTypography.inter(
                                fontWeight: FontWeight.w600,
                                color: Theme.of(innerContext)
                                    .colorScheme
                                    .onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(height: KubusSpacing.sm),
                          if (hasLegacyPrivateChoice &&
                              profileProvider.confirmedPrivateProfile == false)
                            MaterialBanner(
                              leading: Icon(
                                Icons.info_outline,
                                color:
                                    Theme.of(innerContext).colorScheme.primary,
                              ),
                              content:
                                  Text(l10n.settingsLegacyPrivateProfileNotice),
                              forceActionsBelow: true,
                              actions: [
                                TextButton(
                                  onPressed: controlsDisabled ||
                                          profileProvider
                                                  .confirmedPrivateProfile !=
                                              false
                                      ? null
                                      : () => unawaited(
                                            changePreference(
                                              apply: () =>
                                                  privateProfile = true,
                                              rollback: () =>
                                                  privateProfile = false,
                                              save: () => profileProvider
                                                  .updatePreferences(
                                                privateProfile: true,
                                                rollbackOnFailure: true,
                                              ),
                                              resolvesLegacyVisibility: true,
                                            ),
                                          ),
                                  child: Text(
                                    l10n.settingsLegacyPrivateProfileMakePrivateButton,
                                  ),
                                ),
                                TextButton(
                                  onPressed: controlsDisabled ||
                                          profileProvider
                                                  .confirmedPrivateProfile !=
                                              false
                                      ? null
                                      : () async {
                                          final cleared = await SettingsService
                                              .resolveLegacyPrivateProfileChoiceForSession(
                                            profileProvider,
                                            accountKey: accountKey,
                                            expectedPrivate: false,
                                          );
                                          if (!isCurrentSession() ||
                                              !dialogContext.mounted) {
                                            return;
                                          }
                                          if (!cleared) {
                                            messenger.showKubusSnackBar(
                                              SnackBar(
                                                content: Text(l10n
                                                    .settingsPreferenceUpdateFailedToast),
                                                backgroundColor: errorColor,
                                              ),
                                            );
                                            return;
                                          }
                                          setDialogState(
                                            () =>
                                                hasLegacyPrivateChoice = false,
                                          );
                                          _markLegacyPrivateChoiceResolved(
                                              accountKey);
                                        },
                                  child: Text(
                                    l10n.settingsLegacyPrivateProfileKeepPublicButton,
                                  ),
                                ),
                              ],
                            ),
                          if (hasLegacyPrivateChoice &&
                              profileProvider.confirmedPrivateProfile == false)
                            const SizedBox(height: KubusSpacing.sm),
                          _buildSwitchTile(
                            l10n.settingsPrivateProfileTitle,
                            l10n.settingsPrivateProfileSubtitle,
                            privateProfile,
                            (value) => unawaited(
                              changePreference(
                                apply: () => privateProfile = value,
                                rollback: () => privateProfile = !value,
                                save: () => profileProvider.updatePreferences(
                                  privateProfile: value,
                                  rollbackOnFailure: true,
                                ),
                                resolvesLegacyVisibility: true,
                              ),
                            ),
                            enabled: !controlsDisabled,
                            tileKey:
                                const Key('settings_privacy_private_profile'),
                          ),
                          _buildSwitchTile(
                            l10n.settingsShowActivityStatusTitle,
                            l10n.settingsShowActivityStatusSubtitle,
                            showActivityStatus,
                            (value) {
                              final previous = showActivityStatus;
                              final previousShare = shareLastVisitedLocation;
                              unawaited(
                                changePreference(
                                  apply: () {
                                    showActivityStatus = value;
                                    if (!value) {
                                      shareLastVisitedLocation = false;
                                    }
                                  },
                                  rollback: () {
                                    showActivityStatus = previous;
                                    shareLastVisitedLocation = previousShare;
                                  },
                                  save: () => profileProvider.updatePreferences(
                                    showActivityStatus: value,
                                    shareLastVisitedLocation: value
                                        ? shareLastVisitedLocation
                                        : false,
                                    rollbackOnFailure: true,
                                  ),
                                ),
                              );
                            },
                            enabled: !controlsDisabled,
                            tileKey: const Key(
                              'settings_privacy_show_activity_status',
                            ),
                          ),
                          _buildSwitchTile(
                            l10n.settingsShareLastVisitedLocationTitle,
                            l10n.settingsShareLastVisitedLocationSubtitle,
                            shareLastVisitedLocation,
                            (value) => unawaited(
                              changePreference(
                                apply: () => shareLastVisitedLocation = value,
                                rollback: () =>
                                    shareLastVisitedLocation = !value,
                                save: () => profileProvider.updatePreferences(
                                  shareLastVisitedLocation: value,
                                  rollbackOnFailure: true,
                                ),
                              ),
                            ),
                            enabled: !controlsDisabled && showActivityStatus,
                            tileKey: const Key(
                              'settings_privacy_share_last_visited_location',
                            ),
                          ),
                          _buildSwitchTile(
                            l10n.settingsShowCollectionTitle,
                            l10n.settingsShowCollectionSubtitle,
                            showCollection,
                            (value) => unawaited(
                              changePreference(
                                apply: () => showCollection = value,
                                rollback: () => showCollection = !value,
                                save: () => profileProvider.updatePreferences(
                                  showCollection: value,
                                  rollbackOnFailure: true,
                                ),
                              ),
                            ),
                            enabled: !controlsDisabled,
                            tileKey:
                                const Key('settings_privacy_show_collection'),
                          ),
                          _buildSwitchTile(
                            l10n.desktopSettingsShowAchievementsTitle,
                            l10n.desktopSettingsShowAchievementsSubtitle,
                            showAchievements,
                            (value) => unawaited(
                              changePreference(
                                apply: () => showAchievements = value,
                                rollback: () => showAchievements = !value,
                                save: () => profileProvider.updatePreferences(
                                  showAchievements: value,
                                  rollbackOnFailure: true,
                                ),
                              ),
                            ),
                            enabled: !controlsDisabled,
                            tileKey: const Key(
                              'settings_privacy_show_achievements',
                            ),
                          ),
                          _buildSwitchTile(
                            l10n.settingsAllowMessagesTitle,
                            l10n.settingsAllowMessagesSubtitle,
                            allowMessages,
                            (value) => unawaited(
                              changePreference(
                                apply: () => allowMessages = value,
                                rollback: () => allowMessages = !value,
                                save: () => profileProvider.updatePreferences(
                                  allowMessages: value,
                                  rollbackOnFailure: true,
                                ),
                              ),
                            ),
                            enabled: !controlsDisabled,
                            tileKey:
                                const Key('settings_privacy_allow_messages'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(
                      l10n.commonClose,
                      style: KubusTypography.inter(
                        color: Theme.of(innerContext).colorScheme.outline,
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      profileProvider.removeListener(syncDialogWithProfile);
      AccountIdentity.removeListener(syncDialogWithProfile);
    }
  }
}
