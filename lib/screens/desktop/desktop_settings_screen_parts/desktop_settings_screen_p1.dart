part of '../desktop_settings_screen.dart';

// Extracted from desktop_settings_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopSettingsScreenStatePart1 on _DesktopSettingsScreenState {
  String _secureAccountSubtitle(AppLocalizations l10n) =>
      _secureAccountHasEmail && !_secureAccountHasPassword
          ? l10n.authSecureAccountSettingsAddPasswordSubtitle
          : l10n.authSecureAccountSettingsAddEmailPasswordSubtitle;

  Future<void> _handleReadOnlyWalletReconnect(
    WalletProvider walletProvider,
  ) async {
    await WalletReconnectAction.handleReadOnlyReconnect(
      context: context,
      walletProvider: walletProvider,
      refreshBackendSession: true,
    );
  }

  Future<void> _openWalletBackupProtection() async {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        WalletBackupProtectionScreen(onBackupStateChanged: _loadSettings),
      );
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const WalletBackupProtectionScreen()),
    );
    if (!mounted) return;
    await _loadSettings();
  }

  /// Keeps the backup row in step with the live wallet inputs. A change drops
  /// the row to its neutral pending state and re-resolves; a result from a
  /// superseded resolve is ignored. [force] re-resolves regardless.
  void _syncWalletBackupStatus({bool force = false}) {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final isSignedIn = Provider.of<ProfileProvider>(
      context,
      listen: false,
    ).isSignedIn;
    final inputs = WalletBackupStatusInputs.of(
      walletProvider,
      profileSignedIn: isSignedIn,
    );
    if (!force && !_walletBackupTracker.needsResolve(inputs)) return;
    final token = _walletBackupTracker.begin(inputs);
    _applyState(
      () => _walletBackupStatus = const WalletBackupStatusSnapshot.pending(),
    );
    WalletBackupStatusResolver.resolve(
      walletProvider: walletProvider,
      isSignedIn: isSignedIn,
      refreshRemote: true,
    ).then((snapshot) {
      if (!mounted || !_walletBackupTracker.isCurrent(token)) return;
      _applyState(() => _walletBackupStatus = snapshot);
    });
  }

  Future<void> _loadSettings() async {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    _syncWalletBackupStatus(force: true);
    final legacyChoiceResolvedFor =
        await SettingsService.legacyPrivateProfileResolvedAccounts();
    if (!mounted) return;
    _applyState(
      () => _legacyPrivateChoiceResolvedFor = legacyChoiceResolvedFor,
    );
    final hasPin = await walletProvider.hasPin();
    final biometricsSupported = await walletProvider.canUseBiometrics();
    final secureAccountStatus = await _loadSecureAccountStatus();
    // The account checks above may outlive a settings change. Read the
    // persisted values immediately before applying this initial snapshot.
    final settings = await SettingsService.loadSettings();
    if (!mounted) return;

    _applyState(() {
      _autoLockTime = settings.autoLockTime;
      _requirePin = settings.requirePin;
      _biometricAuth = settings.biometricAuth && hasPin && biometricsSupported;
      _biometricsDeclined = settings.biometricsDeclined;
      _useBiometricsOnUnlock = settings.useBiometricsOnUnlock;
      _hasPin = hasPin;
      _biometricsSupported = biometricsSupported;

      _pushNotifications = settings.pushNotifications;
      _marketingEmails = settings.marketingEmails;
      _legacyPrivateChoiceResolvedFor = legacyChoiceResolvedFor;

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

  // Security fields are kept as stored; their own change handlers write them.
  Future<void> _saveSettings() async {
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

  List<_SettingsItem> _settingsItems(AppLocalizations l10n) => [
        if (AppConfig.allowsDestination('wallet'))
          _SettingsItem(
            l10n.settingsWalletSectionTitle,
            Icons.account_balance_wallet_outlined,
            0,
          ),
        if (!AppConfig.allowsDestination('wallet') &&
            AppConfig.isFeatureEnabled('availabilityNodes'))
          _SettingsItem(l10n.availabilityNodeNavTitle, Icons.dns_outlined, 10),
        _SettingsItem(
          l10n.settingsAppearanceSectionTitle,
          Icons.palette_outlined,
          1,
        ),
        _SettingsItem(
          l10n.permissionsNotificationsTitle,
          Icons.notifications_outlined,
          2,
        ),
        _SettingsItem(
            l10n.settingsSecuritySettingsTileTitle, Icons.security, 3),
        _SettingsItem(
            l10n.settingsPrivacySettingsTileTitle, Icons.lock_outline, 4),
        _SettingsItem(
          l10n.userProfileAchievementsTitle,
          Icons.emoji_events_outlined,
          5,
        ),
        if (SettingsDevControls.visible)
          _SettingsItem(
            l10n.settingsPlatformFeaturesSectionTitle,
            Icons.phone_android_outlined,
            6,
          ),
        _SettingsItem(l10n.settingsSupportDialogTitle, Icons.help_outline, 7),
        _SettingsItem(l10n.settingsAboutSectionTitle, Icons.info_outline, 8),
        _SettingsItem(
          l10n.settingsDangerZoneSectionTitle,
          Icons.warning_outlined,
          9,
        ),
      ];

  Widget _buildSettingsBackButton(AppLocalizations l10n) => IconButton(
        onPressed: () => popDesktopShellAware(context),
        icon: Icon(
          Icons.arrow_back,
          size: KubusHeaderMetrics.actionIcon,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        tooltip: l10n.commonBack,
      );

  Widget _buildSettingsSidebar(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    final errorColor = Theme.of(context).colorScheme.error;
    return ListView(
      padding: const EdgeInsets.all(KubusSpacing.lg),
      children: [
        if (!widget.embeddedInShell) ...[
          Padding(
            padding: const EdgeInsets.all(KubusSpacing.lg),
            child: KubusScreenHeaderBar(
              title: l10n.settingsTitle,
              compact: true,
              minHeight: KubusHeaderMetrics.actionHitArea,
              leading: _buildSettingsBackButton(l10n),
              padding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: KubusSpacing.sm),
        ],

        // Settings items
        ..._settingsItems(
          l10n,
        ).map((item) => _buildSettingsSidebarItem(item, themeProvider)),

        const SizedBox(height: KubusSpacing.xl),
        const Divider(),
        const SizedBox(height: KubusSpacing.lg),

        // Logout button
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _handleLogout,
            borderRadius: BorderRadius.circular(DetailRadius.md),
            child: Padding(
              padding: const EdgeInsets.all(KubusSpacing.lg),
              child: Row(
                children: [
                  Icon(
                    Icons.logout,
                    size: KubusHeaderMetrics.actionIcon,
                    color: errorColor,
                  ),
                  const SizedBox(width: KubusSpacing.lg),
                  Text(
                    l10n.settingsLogoutButton,
                    style: KubusTextStyles.sectionTitle.copyWith(
                      color: errorColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactSettingsMenu() {
    const logoutIndex = -1;
    final l10n = AppLocalizations.of(context)!;
    final items = _settingsItems(l10n);
    final selected = items.firstWhere(
      (item) => item.index == _selectedSettingsIndex,
    );
    return Padding(
      padding: const EdgeInsets.all(KubusSpacing.lg),
      child: Row(
        children: [
          if (!widget.embeddedInShell) _buildSettingsBackButton(l10n),
          Expanded(
            child: PopupMenuButton<int>(
              key: const ValueKey('desktop_settings_section_menu'),
              tooltip: l10n.settingsTitle,
              initialValue: selected.index,
              popUpAnimationStyle: MediaQuery.disableAnimationsOf(context)
                  ? AnimationStyle.noAnimation
                  : null,
              onSelected: (index) {
                if (index == logoutIndex) {
                  unawaited(_handleLogout());
                } else {
                  _selectSettingsPage(index);
                }
              },
              itemBuilder: (context) => [
                for (final item in items)
                  PopupMenuItem(
                    value: item.index,
                    child: KubusFamilyBrandText(
                      item.title,
                      semanticsLabel: item.title,
                    ),
                  ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: logoutIndex,
                  child: Text(
                    l10n.settingsLogoutButton,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.all(KubusSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: KubusFamilyBrandText(
                        selected.title,
                        semanticsLabel: selected.title,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One structural selection language for every section: a teal indicator,
  /// a restrained teal wash and a weight change. Only the Danger Zone keeps
  /// the destructive red, because that is what it is.
  Widget _buildSettingsSidebarItem(
    _SettingsItem item,
    ThemeProvider themeProvider,
  ) {
    final isSelected = _selectedSettingsIndex == item.index;
    final roles = KubusColorRoles.of(context);
    final isDanger = item.index == 9;
    final accent = isDanger ? roles.destructive : roles.active;
    final radius = BorderRadius.circular(DetailRadius.md);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpacing.xxs),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            _selectSettingsPage(item.index);
          },
          borderRadius: radius,
          hoverColor: roles.active.withValues(alpha: 0.06),
          focusColor: roles.focus.withValues(alpha: 0.12),
          child: Semantics(
            selected: isSelected,
            button: true,
            child: Container(
              key: ValueKey('desktop_settings_sidebar_item_${item.index}'),
              padding: const EdgeInsets.symmetric(
                horizontal: KubusSpacing.md,
                vertical: KubusSpacing.sm + KubusSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: isSelected
                    ? accent.withValues(alpha: 0.10)
                    : Colors.transparent,
                borderRadius: radius,
                border: Border(
                  left: KubusBorders.indicatorSide(accent, visible: isSelected),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    item.icon,
                    size: KubusHeaderMetrics.actionIcon,
                    color:
                        isSelected || isDanger ? accent : roles.foregroundMuted,
                  ),
                  const SizedBox(width: KubusSpacing.md),
                  Expanded(
                    child: KubusFamilyBrandText(
                      item.title,
                      semanticsLabel: item.title,
                      style: DetailTypography.body(context).copyWith(
                        color: isSelected
                            ? roles.foreground
                            : roles.foregroundMuted,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent(ThemeProvider themeProvider, bool isLarge) {
    return CustomScrollView(
      slivers: [
        if (!isLarge) SliverToBoxAdapter(child: _buildCompactSettingsMenu()),
        // Header
        SliverToBoxAdapter(child: _buildHeader(themeProvider)),

        // Content based on selected setting
        SliverFillRemaining(child: _buildSelectedContent(themeProvider)),
      ],
    );
  }

  Widget _buildHeader(ThemeProvider themeProvider) {
    return Consumer<ProfileProvider>(
      builder: (context, profileProvider, _) {
        final statsProvider = Provider.of<StatsProvider?>(
          context,
          listen: true,
        );
        final l10n = AppLocalizations.of(context)!;
        final user = profileProvider.currentUser;
        final wallet = (user?.walletAddress ?? '').trim();
        final roles = KubusColorRoles.of(context);

        const metrics = <String>['artworks', 'followers', 'following'];
        if (wallet.isNotEmpty && statsProvider != null) {
          statsProvider.ensureSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: metrics,
            scope: 'public',
          );
        }

        final snapshot = wallet.isEmpty || statsProvider == null
            ? null
            : statsProvider.getSnapshot(
                entityType: 'user',
                entityId: wallet,
                metrics: metrics,
                scope: 'public',
              );
        final isLoading = wallet.isNotEmpty &&
            statsProvider != null &&
            statsProvider.isSnapshotLoading(
              entityType: 'user',
              entityId: wallet,
              metrics: metrics,
              scope: 'public',
            ) &&
            snapshot == null;
        final counters = snapshot?.counters ?? const <String, int>{};

        final artworks = wallet.isEmpty
            ? 0
            : (counters['artworks'] ?? user?.stats?.artworksCreated ?? 0);
        final followers = wallet.isEmpty
            ? 0
            : (counters['followers'] ?? user?.stats?.followersCount ?? 0);
        final following = wallet.isEmpty
            ? 0
            : (counters['following'] ?? user?.stats?.followingCount ?? 0);
        String displayCount(int value) =>
            isLoading ? '\u2026' : value.toString();

        return Container(
          padding: const EdgeInsets.all(KubusSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile identity: a flat structural card, not a colour banner.
              DesktopCard(
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(KubusSpacing.xl),
                  child: Row(
                    children: [
                      KubusIdentityAvatar(
                        avatarUrl: user?.avatar,
                        wallet: user?.walletAddress ?? '',
                        isArtist: user?.isArtist ?? false,
                        isInstitution: user?.isInstitution ?? false,
                        radius:
                            KubusChromeMetrics.heroIconBox - KubusSpacing.xxs,
                        // On the flat card the avatar needs its own edge.
                        borderWidth: KubusSizes.hairline,
                        borderColor: roles.ruleStrong,
                        allowFabricatedFallback: true,
                      ),
                      const SizedBox(width: KubusSpacing.xl),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user?.displayName ?? l10n.settingsGuestUserName,
                              style: KubusTextStyles.heroTitle.copyWith(
                                color: roles.foreground,
                              ),
                            ),
                            if (user?.bio != null) ...[
                              const SizedBox(height: KubusSpacing.xs),
                              Text(
                                user!.bio,
                                style: KubusTextStyles.heroSubtitle.copyWith(
                                  color: roles.foregroundMuted,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            const SizedBox(height: KubusSpacing.md),
                            Row(
                              children: [
                                _buildProfileStat(
                                  l10n.userProfileArtworksTitle,
                                  displayCount(artworks),
                                ),
                                const SizedBox(width: KubusSpacing.xl),
                                _buildProfileStat(
                                  l10n.userProfileFollowersStatLabel,
                                  displayCount(followers),
                                ),
                                const SizedBox(width: KubusSpacing.xl),
                                _buildProfileStat(
                                  l10n.userProfileFollowingStatLabel,
                                  displayCount(following),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProfileStat(String label, String value) {
    final roles = KubusColorRoles.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: KubusTextStyles.statValue.copyWith(color: roles.foreground),
        ),
        const SizedBox(height: KubusSpacing.xs),
        Text(
          label,
          style: KubusTextStyles.statLabel.copyWith(
            color: roles.foregroundMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedContent(ThemeProvider themeProvider) {
    switch (_selectedSettingsIndex) {
      case 0:
        return _buildWalletSettings(themeProvider);
      case 1:
        return _buildAppearanceSettings(themeProvider);
      case 2:
        return _buildNotificationSettings(themeProvider);
      case 3:
        return _buildSecuritySettings(themeProvider);
      case 4:
        return _buildPrivacySettings(themeProvider);
      case 5:
        return _buildAchievementsSettings();
      case 6:
        // Developer-only page: without the control the index is not in the
        // list, and a stale selection falls back to Appearance.
        return SettingsDevControls.visible
            ? _buildPlatformCapabilitiesSection()
            : _buildAppearanceSettings(themeProvider);
      case 7:
        return _buildHelpSettings();
      case 8:
        return _buildAboutSettings();
      case 9:
        return _buildDangerZoneSettings();
      case 10:
        return _buildSettingsRow(
          _availabilityNodeNavTitle(context),
          _availabilityNodeNavSubtitle(context),
          Icons.dns_outlined,
          onTap: () =>
              Navigator.of(context).pushNamed('/settings/availability-node'),
        );
      default:
        return _buildAppearanceSettings(themeProvider);
    }
  }

  void _selectSettingsPage(int index) {
    final previousIndex = _selectedSettingsIndex;
    _applyState(() => _selectedSettingsIndex = index);
    if (index == 2 && previousIndex != 2) {
      final emailPreferences = context.read<EmailPreferencesProvider>();
      if (emailPreferences.canManage &&
          !emailPreferences.initialized &&
          !emailPreferences.isLoading) {
        unawaited(emailPreferences.initialize());
      }
    }
  }

  Widget _buildWalletSettings(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xl),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KubusHeaderText(
              title: l10n.settingsWalletSectionTitle,
              subtitle: l10n.desktopSettingsWalletSectionSubtitle,
            ),
            const SizedBox(height: KubusSpacing.lg),

            DesktopCard(
              child: _buildSettingsRow(
                l10n.settingsNetworkDevnetTitle,
                l10n.settingsNetworkDevnetSubtitle,
                Icons.network_check,
              ),
            ),

            const SizedBox(height: 24),

            // Security options
            if (walletProvider.hasWalletIdentity) ...[
              Text(
                l10n.desktopSettingsSecuritySectionTitle,
                style: KubusTextStyles.sectionTitle.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              _buildSettingsRow(
                l10n.settingsBackupSettingsTileTitle,
                _walletBackupSummary(l10n),
                Icons.backup_outlined,
                onTap: () {
                  unawaited(_openWalletBackupProtection());
                },
              ),
              const SizedBox(height: KubusSpacing.sm),
              _buildSettingsRow(
                l10n.settingsExportRecoveryPhraseTileTitle,
                l10n.settingsExportRecoveryPhraseTileSubtitle,
                Icons.vpn_key,
                onTap: () => _showRecoveryWarning(),
              ),
              if (AppConfig.isFeatureEnabled('availabilityNodes')) ...[
                const SizedBox(height: KubusSpacing.sm),
                _buildSettingsRow(
                  _availabilityNodeNavTitle(context),
                  _availabilityNodeNavSubtitle(context),
                  Icons.dns_outlined,
                  onTap: () => Navigator.of(
                    context,
                  ).pushNamed('/wallet/availability-node'),
                ),
              ],
              const SizedBox(height: KubusSpacing.sm),
              _buildSettingsRow(
                walletProvider.isReadOnlySession
                    ? l10n.commonReconnect
                    : l10n.desktopSettingsDisconnectWalletTileTitle,
                walletProvider.isReadOnlySession
                    ? l10n.walletReconnectManualRequiredToast
                    : l10n.desktopSettingsDisconnectWalletTileSubtitle,
                walletProvider.isReadOnlySession ? Icons.link : Icons.logout,
                isDestructive: !walletProvider.isReadOnlySession,
                tileKey: const Key('desktop_settings_wallet_disconnect'),
                onTap: walletProvider.isReadOnlySession
                    ? () => unawaited(
                          _handleReadOnlyWalletReconnect(walletProvider),
                        )
                    : () => _showDisconnectConfirmation(),
              ),
            ],
            const SizedBox(height: 24),
            WalletCustodyStatusPanel(
              authority: walletProvider.authority,
              onRestoreSigner:
                  walletProvider.authority.canRestoreFromEncryptedBackup
                      ? () => unawaited(
                            _handleReadOnlyWalletReconnect(walletProvider),
                          )
                      : null,
              onConnectExternalWallet: !walletProvider.authority.canTransact
                  ? () => WalletActionGuard.ensureSignerAccess(
                        context: context,
                        profileProvider: context.read<ProfileProvider>(),
                        walletProvider: walletProvider,
                        returnRoute: '/settings',
                      )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  String _availabilityNodeNavTitle(BuildContext context) {
    return AppLocalizations.of(context)!.availabilityNodeNavTitle;
  }

  String _availabilityNodeNavSubtitle(BuildContext context) {
    return AppLocalizations.of(context)!.availabilityNodeNavSubtitle;
  }

  void _showRecoveryWarning() {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KubusRadius.xl),
        ),
        title: Row(
          children: [
            Icon(
              Icons.warning_amber,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: KubusSpacing.sm),
            Text(
              l10n.settingsSecurityWarningTitle,
              style: KubusTextStyles.sheetTitle.copyWith(
                fontSize: KubusHeaderMetrics.sectionTitle + KubusSpacing.xxs,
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
              style: KubusTextStyles.detailBody.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: KubusSpacing.sm),
            Text(
              l10n.settingsSecurityWarningBullets,
              style: KubusTextStyles.detailCaption.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              unawaited(_openWalletBackupProtection());
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Provider.of<ThemeProvider>(
                context,
                listen: false,
              ).accentColor,
              foregroundColor: Colors.white,
            ),
            child: Text(l10n.settingsOpenWalletBackupProtectionButton),
          ),
        ],
      ),
    );
  }

  void _showDisconnectConfirmation() {
    final l10n = AppLocalizations.of(context)!;
    final errorColor = Theme.of(context).colorScheme.error;
    var isDisconnecting = false;
    Route<dynamic>? dialogRoute;
    NavigatorState? dialogNavigator;

    void closeDialog() {
      final route = dialogRoute;
      final navigator = dialogNavigator;
      if (route != null && route.isActive && navigator != null) {
        navigator.removeRoute(route);
      }
    }

    showKubusDialog(
      context: context,
      builder: (dialogContext) {
        dialogRoute = ModalRoute.of(dialogContext);
        dialogNavigator = Navigator.of(dialogContext);
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => PopScope(
            canPop: !isDisconnecting,
            child: KubusAlertDialog(
              size: KubusDialogSize.compact,
              backgroundColor: Theme.of(dialogContext).colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KubusRadius.xl),
              ),
              title: Text(
                l10n.desktopSettingsDisconnectWalletDialogTitle,
                style: KubusTextStyles.sheetTitle,
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.desktopSettingsDisconnectWalletDialogBody,
                    style: KubusTextStyles.detailBody.copyWith(
                      color: Theme.of(dialogContext)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.8),
                    ),
                  ),
                  if (isDisconnecting) ...[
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
                  onPressed: isDisconnecting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: Text(l10n.commonCancel),
                ),
                ElevatedButton(
                  onPressed: isDisconnecting
                      ? null
                      : () async {
                          setDialogState(() => isDisconnecting = true);
                          final messenger = ScaffoldMessenger.of(context);
                          final walletProvider = Provider.of<WalletProvider>(
                            context,
                            listen: false,
                          );
                          try {
                            await walletProvider.disconnectWallet();
                            if (!mounted || !dialogContext.mounted) return;
                            closeDialog();
                            messenger.showKubusSnackBar(
                              SnackBar(
                                content: Text(
                                  l10n.desktopSettingsWalletDisconnectedToast,
                                ),
                              ),
                            );
                          } catch (_) {
                            if (!mounted || !dialogContext.mounted) return;
                            closeDialog();
                            messenger.showKubusSnackBar(
                              SnackBar(
                                content: Text(l10n.commonActionFailedToast),
                                backgroundColor: errorColor,
                              ),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: errorColor,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(l10n.desktopSettingsDisconnectButton),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Dialog Methods from Mobile Settings
  void _showVersionDialog() {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          l10n.settingsAppVersionDialogTitle,
          style: KubusTextStyles.sectionTitle.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KubusFamilyBrandText(
              l10n.appTitle,
              style: KubusTextStyles.sheetTitle.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.settingsVersionValue(AppInfo.version),
              style: KubusTextStyles.sectionSubtitle.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            Text(
              l10n.settingsBuildValue(AppInfo.buildNumber),
              style: KubusTextStyles.sectionSubtitle.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            KubusFamilyBrandText(
              l10n.settingsCopyright(DateTime.now().year),
              style: KubusTextStyles.sectionSubtitle.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            Text(
              l10n.settingsAllRightsReserved,
              style: KubusTextStyles.sectionSubtitle.copyWith(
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
            child: Text(l10n.commonClose),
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
          style: KubusTextStyles.sheetTitle.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            l10n.settingsTermsDialogBody,
            style: KubusTextStyles.detailBody.copyWith(
              height: 1.5,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        actions: [
          const LegalDocumentLinkAction(document: LegalDocument.termsOfUse),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonClose),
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
          style: KubusTextStyles.sheetTitle.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            l10n.settingsPrivacyPolicyDialogBody,
            style: KubusTextStyles.detailBody.copyWith(
              height: 1.5,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        actions: [
          const LegalDocumentLinkAction(document: LegalDocument.privacyPolicy),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonClose),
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

  void _openPasswordResetFlow() {
    final shellScope = DesktopShellScope.of(context);
    final initialEmail =
        _secureAccountEmail ?? context.read<ProfileProvider>().accountEmail;
    final screen = ForgotPasswordScreen(initialEmail: initialEmail);
    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _showResetDialog() {
    final l10n = AppLocalizations.of(context)!;
    final errorColor = Theme.of(context).colorScheme.error;
    var isResetting = false;
    Route<dynamic>? dialogRoute;
    NavigatorState? dialogNavigator;

    void closeDialog() {
      final route = dialogRoute;
      final navigator = dialogNavigator;
      if (route != null && route.isActive && navigator != null) {
        navigator.removeRoute(route);
      }
    }

    showKubusDialog(
      context: context,
      builder: (dialogContext) {
        dialogRoute = ModalRoute.of(dialogContext);
        dialogNavigator = Navigator.of(dialogContext);
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => PopScope(
            canPop: !isResetting,
            child: KubusAlertDialog(
              size: KubusDialogSize.compact,
              backgroundColor: Theme.of(dialogContext).colorScheme.surface,
              title: Text(
                l10n.settingsResetAppDialogTitle,
                style: KubusTextStyles.sheetTitle.copyWith(
                  color: Theme.of(dialogContext).colorScheme.onSurface,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settingsResetAppDialogBody,
                    style: KubusTextStyles.detailBody.copyWith(
                      color: Theme.of(dialogContext).colorScheme.onSurface,
                    ),
                  ),
                  if (isResetting) ...[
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
                      isResetting ? null : () => Navigator.pop(dialogContext),
                  child: Text(l10n.commonCancel),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: errorColor,
                    foregroundColor:
                        Theme.of(dialogContext).colorScheme.onError,
                  ),
                  onPressed: isResetting
                      ? null
                      : () async {
                          setDialogState(() => isResetting = true);
                          final messenger = ScaffoldMessenger.of(context);
                          final walletProvider = Provider.of<WalletProvider>(
                            context,
                            listen: false,
                          );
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
                                await SettingsService.resetApp(
                              walletProvider: walletProvider,
                              backendApi: BackendApiService(),
                              notificationProvider: notificationProvider,
                              profileProvider: profileProvider,
                            );
                            if (!mounted || !dialogContext.mounted) return;
                            closeDialog();
                            _restartToOnboarding();
                            messenger.showKubusSnackBar(
                              SnackBar(
                                content: Text(
                                  browserSessionRevoked
                                      ? l10n.settingsAppResetSuccessToast
                                      : l10n
                                          .settingsAppResetSessionPendingToast,
                                ),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                          } catch (_) {
                            if (!mounted || !dialogContext.mounted) return;
                            closeDialog();
                            messenger.showKubusSnackBar(
                              SnackBar(
                                content: Text(l10n.commonActionFailedToast),
                                backgroundColor: errorColor,
                              ),
                            );
                          }
                        },
                  child: Text(l10n.settingsResetButton),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Account closure runs through the shared flow in widgets/account_closure_flow.dart.
  void _showDeleteAccountDialog() {
    unawaited(confirmAndCloseAccount(context));
  }
}
