part of '../settings_screen.dart';

extension _SettingsScreenStatePart3 on _SettingsScreenState {
  Future<bool> _togglePushNotifications(bool value) async {
    final l10n = AppLocalizations.of(context)!;
    final previous = _pushNotifications;
    if (_pushNotificationsUpdating || previous == null) return false;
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
          return false;
        }
        await SettingsService.setPushNotificationsEnabled(true);
        await notificationProvider.initialize(force: true);
      } else {
        await SettingsService.setPushNotificationsEnabled(false);
        await PushNotificationService().cancelAllNotifications();
        notificationProvider.reset();
      }
      if (!mounted) return false;
      _applyState(() => _pushNotifications = value);
      return true;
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
      return false;
    } finally {
      if (mounted) {
        _applyState(() => _pushNotificationsUpdating = false);
      }
    }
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
  Future<void> _loadAllSettings(int generation) async {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final isSignedIn = context.read<ProfileProvider>().isSignedIn;
    final keepsAccount = _keepsAccount(isSignedIn);
    final push = await isDeviceNotificationEnabled();
    if (!mounted || generation != _generation) return;
    _applyState(() => _pushNotifications ??= push);
    final legacyChoiceResolvedFor =
        await SettingsService.legacyPrivateProfileResolvedAccounts();
    if (!mounted || generation != _generation) return;
    _applyState(
      () => _legacyPrivateChoiceResolvedFor = legacyChoiceResolvedFor,
    );
    _syncWalletBackupStatus(force: true);
    if (isSignedIn) unawaited(_loadSecureAccountStatus(generation));
    final hasPin = keepsAccount ? await walletProvider.hasPin() : false;
    final biometricsSupported =
        keepsAccount ? await walletProvider.canUseBiometrics() : false;
    // The security checks above may outlive a settings change. Read the
    // persisted values immediately before applying this initial snapshot.
    final settings = await SettingsService.loadSettings();
    if (!mounted || generation != _generation) return;

    _applyState(() {
      _loaded = true;

      _autoLockTime = settings.autoLockTime;
      _requirePin = settings.requirePin;
      _biometricAuth = settings.biometricAuth && hasPin && biometricsSupported;
      _useBiometricsOnUnlock = settings.useBiometricsOnUnlock;
      _hasPin = hasPin;
      _biometricsSupported = biometricsSupported;

      _skipOnboardingForReturningUsers = settings.skipOnboarding;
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

  Future<Map<String, dynamic>> _loadSecureAccountStatus(int generation) async {
    final api = BackendApiService();
    Map<String, dynamic> status;
    var live = true;
    try {
      status = await api.getAccountSecurityStatus();
    } catch (_) {
      live = false;
      status = await api.getCachedSecureAccountStatus();
    }
    if (mounted && generation == _generation && !_changing) {
      _applyState(() {
        _statusKnown = status.containsKey('hasEmail');
        _secureAccountHasEmail = status['hasEmail'] == true;
        _secureAccountHasPassword = status['hasPassword'] == true;
        _secureAccountEmail =
            _secureAccountHasEmail ? status['email']?.toString() : null;
        _emailUnverified = live &&
            (_secureAccountEmail ?? '').trim().isNotEmpty &&
            status['emailVerified'] == false;
        _verified = live &&
            (_secureAccountEmail ?? '').trim().isNotEmpty &&
            status['emailVerified'] == true;
      });
    }
    return status;
  }

  // Wallet dialog methods
  void _showTransactionHistoryDialog() {
    final l10n = AppLocalizations.of(context)!;
    final transactions =
        Provider.of<Web3Provider?>(context, listen: false)?.transactions ??
            const <WalletTransaction>[];

    _accountDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        shape: const RoundedRectangleBorder(),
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
          child: transactions.isNotEmpty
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
                        itemCount: transactions.length,
                        itemBuilder: (context, index) {
                          final tx = transactions[index];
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
      useBackdropFilterOverride: false,
      builder: (context) => KubusAlertDialog(
        shape: const RoundedRectangleBorder(),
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
      useBackdropFilterOverride: false,
      builder: (context) => KubusAlertDialog(
        shape: const RoundedRectangleBorder(),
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
      useBackdropFilterOverride: false,
      builder: (context) => KubusAlertDialog(
        shape: const RoundedRectangleBorder(),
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
}
