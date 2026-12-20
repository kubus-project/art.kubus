part of '../desktop_settings_screen.dart';

// Extracted from desktop_settings_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopSettingsScreenStatePart3 on _DesktopSettingsScreenState {
  Widget _buildPrivacySettings(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = Provider.of<ProfileProvider>(context);
    final prefs = profileProvider.preferences;
    final bool privateProfile = prefs.isPrivate;
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final accountKey = BackendApiService().authAccountKey;
    bool isCurrentPrivacySession() =>
        mounted &&
        SettingsService.isCurrentAccountProfileSession(
          profileProvider,
          accountKey: accountKey,
        );

    Future<void> saveProfilePreference(
      Future<bool> Function() save, {
      bool resolvesLegacyVisibility = false,
    }) async {
      if (_isSavingPrivacyPreference) return;
      if (!isCurrentPrivacySession()) return;
      _applyState(() => _savingPrivacyAccountKey = accountKey);
      try {
        final saved = await save();
        bool isCurrentSession() => isCurrentPrivacySession();
        if (!isCurrentSession()) return;
        if (saved &&
            resolvesLegacyVisibility &&
            _legacyPrivateProfileChoice &&
            profileProvider.confirmedPrivateProfile != null) {
          final cleared =
              await SettingsService.resolveLegacyPrivateProfileChoiceForSession(
            profileProvider,
            accountKey: accountKey,
            expectedPrivate: profileProvider.confirmedPrivateProfile!,
          );
          if (!isCurrentSession()) return;
          if (cleared) {
            _markLegacyPrivateChoiceResolved(accountKey);
          }
        }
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
      } finally {
        if (mounted && _savingPrivacyAccountKey == accountKey) {
          _applyState(() => _savingPrivacyAccountKey = null);
        }
      }
    }

    void resolveLegacyChoiceOfPrivateAccount() {
      if (!_legacyPrivateProfileChoice ||
          _clearingLegacyPrivateProfileChoice ||
          !isCurrentPrivacySession() ||
          profileProvider.confirmedPrivateProfile != true) {
        return;
      }
      _clearingLegacyPrivateProfileChoice = true;
      unawaited(() async {
        try {
          final cleared =
              await SettingsService.resolveLegacyPrivateProfileChoiceForSession(
            profileProvider,
            accountKey: accountKey,
            expectedPrivate: true,
          );
          if (cleared && isCurrentPrivacySession()) {
            _markLegacyPrivateChoiceResolved(accountKey);
          }
        } catch (_) {
          // Keep the notice hidden while the server account is private.
        } finally {
          if (mounted) _clearingLegacyPrivateProfileChoice = false;
        }
      }());
    }

    resolveLegacyChoiceOfPrivateAccount();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xl),
      child: SingleChildScrollView(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.settingsPrivacySettingsTileTitle,
            style: KubusTextStyles.screenTitle.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 24),
          DesktopCard(
            child: Column(
              children: [
                if (profileProvider.isLoading ||
                    profileProvider.hasPendingPreferenceSync)
                  Semantics(
                    liveRegion: true,
                    label: l10n.settingsPreferenceSaving,
                    child: const InlineLoading(
                      height: 2,
                      borderRadius: BorderRadius.all(Radius.circular(2)),
                    ),
                  ),
                if (profileProvider.isSignedIn) ...[
                  if (isCurrentPrivacySession() &&
                      _legacyPrivateProfileChoice &&
                      profileProvider.confirmedPrivateProfile == false)
                    MaterialBanner(
                      leading: Icon(
                        Icons.info_outline,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      content: Text(l10n.settingsLegacyPrivateProfileNotice),
                      forceActionsBelow: true,
                      actions: [
                        TextButton(
                          onPressed: profileProvider.isLoading ||
                                  profileProvider.isSavingPreferences ||
                                  _isSavingPrivacyPreference ||
                                  _accountIsChanging
                              ? null
                              : () => unawaited(
                                    saveProfilePreference(
                                      () => profileProvider.updatePreferences(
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
                          onPressed: profileProvider.isLoading ||
                                  _isSavingPrivacyPreference ||
                                  _accountIsChanging ||
                                  profileProvider.confirmedPrivateProfile !=
                                      false
                              ? null
                              : () async {
                                  if (_isSavingPrivacyPreference) return;
                                  final cleared = await SettingsService
                                      .resolveLegacyPrivateProfileChoiceForSession(
                                    profileProvider,
                                    accountKey: accountKey,
                                    expectedPrivate: false,
                                  );
                                  if (!isCurrentPrivacySession()) return;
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
                                  _markLegacyPrivateChoiceResolved(accountKey);
                                },
                          child: Text(
                            l10n.settingsLegacyPrivateProfileKeepPublicButton,
                          ),
                        ),
                      ],
                    ),
                  if (isCurrentPrivacySession() &&
                      _legacyPrivateProfileChoice &&
                      profileProvider.confirmedPrivateProfile == false)
                    const SizedBox(height: KubusSpacing.sm),
                  _buildToggleSetting(
                    l10n.settingsPrivateProfileTitle,
                    l10n.settingsPrivateProfileSubtitle,
                    privateProfile,
                    saveAfterToggle: false,
                    onChanged: (value) {
                      if (_isSavingPrivacyPreference) return;
                      unawaited(saveProfilePreference(
                        () => profileProvider.updatePreferences(
                          privateProfile: value,
                          rollbackOnFailure: true,
                        ),
                        resolvesLegacyVisibility: true,
                      ));
                    },
                    enabled: !profileProvider.isSavingPreferences &&
                        !profileProvider.isLoading &&
                        !_isSavingPrivacyPreference &&
                        !_accountIsChanging,
                    switchKey: const Key(
                      'desktop_settings_privacy_private_profile',
                    ),
                  ),
                  const Divider(height: 32),
                  _buildToggleSetting(
                    l10n.settingsShowActivityStatusTitle,
                    l10n.settingsShowActivityStatusSubtitle,
                    prefs.showActivityStatus,
                    saveAfterToggle: false,
                    onChanged: (value) {
                      if (_isSavingPrivacyPreference) return;
                      unawaited(saveProfilePreference(
                        () => profileProvider.updatePreferences(
                          showActivityStatus: value,
                          shareLastVisitedLocation:
                              value ? prefs.shareLastVisitedLocation : false,
                          rollbackOnFailure: true,
                        ),
                      ));
                    },
                    enabled: !profileProvider.isSavingPreferences &&
                        !profileProvider.isLoading &&
                        !_isSavingPrivacyPreference &&
                        !_accountIsChanging,
                    switchKey: const Key(
                      'desktop_settings_privacy_show_activity_status',
                    ),
                  ),
                  const Divider(height: 32),
                  _buildToggleSetting(
                    l10n.settingsShareLastVisitedLocationTitle,
                    l10n.settingsShareLastVisitedLocationSubtitle,
                    prefs.shareLastVisitedLocation,
                    saveAfterToggle: false,
                    onChanged: (value) {
                      if (_isSavingPrivacyPreference) return;
                      unawaited(saveProfilePreference(
                        () => profileProvider.updatePreferences(
                          shareLastVisitedLocation: value,
                          rollbackOnFailure: true,
                        ),
                      ));
                    },
                    enabled: !profileProvider.isSavingPreferences &&
                        !profileProvider.isLoading &&
                        !_isSavingPrivacyPreference &&
                        !_accountIsChanging &&
                        prefs.showActivityStatus,
                    switchKey: const Key(
                      'desktop_settings_privacy_share_last_visited_location',
                    ),
                  ),
                  const Divider(height: 32),
                  _buildToggleSetting(
                    l10n.settingsShowCollectionTitle,
                    l10n.settingsShowCollectionSubtitle,
                    prefs.showCollection,
                    saveAfterToggle: false,
                    onChanged: (value) {
                      if (_isSavingPrivacyPreference) return;
                      unawaited(saveProfilePreference(
                        () => profileProvider.updatePreferences(
                          showCollection: value,
                          rollbackOnFailure: true,
                        ),
                      ));
                    },
                    enabled: !profileProvider.isSavingPreferences &&
                        !profileProvider.isLoading &&
                        !_isSavingPrivacyPreference &&
                        !_accountIsChanging,
                    switchKey: const Key(
                      'desktop_settings_privacy_show_collection',
                    ),
                  ),
                  const Divider(height: 32),
                  _buildToggleSetting(
                    l10n.settingsAllowMessagesTitle,
                    l10n.settingsAllowMessagesSubtitle,
                    prefs.allowMessages,
                    saveAfterToggle: false,
                    onChanged: (value) {
                      if (_isSavingPrivacyPreference) return;
                      unawaited(saveProfilePreference(
                        () => profileProvider.updatePreferences(
                          allowMessages: value,
                          rollbackOnFailure: true,
                        ),
                      ));
                    },
                    enabled: !profileProvider.isSavingPreferences &&
                        !profileProvider.isLoading &&
                        !_isSavingPrivacyPreference &&
                        !_accountIsChanging,
                    switchKey: const Key(
                      'desktop_settings_privacy_allow_messages',
                    ),
                  ),
                  const Divider(height: 32),
                  _buildToggleSetting(
                    l10n.desktopSettingsShowAchievementsTitle,
                    l10n.desktopSettingsShowAchievementsSubtitle,
                    prefs.showAchievements,
                    onChanged: (value) {
                      if (_isSavingPrivacyPreference) return;
                      unawaited(saveProfilePreference(
                        () => profileProvider.updatePreferences(
                          showAchievements: value,
                          rollbackOnFailure: true,
                        ),
                      ));
                    },
                    enabled: !profileProvider.isSavingPreferences &&
                        !profileProvider.isLoading &&
                        !_isSavingPrivacyPreference &&
                        !_accountIsChanging,
                  ),
                  const Divider(height: 32),
                ],
                const Divider(height: 32),
                _buildToggleSetting(
                  l10n.settingsAnalyticsTileTitle,
                  l10n.settingsAnalyticsTileSubtitle,
                  context.watch<ConfigProvider>().enableAnalytics,
                  onChanged: context.read<ConfigProvider>().setEnableAnalytics,
                ),
                if (SettingsDevControls.visible) ...[
                  const Divider(height: 32),
                  _buildToggleSetting(
                    l10n.settingsSkipOnboardingTileTitle,
                    l10n.settingsSkipOnboardingTileSubtitle,
                    _skipOnboardingForReturningUsers,
                    onChanged: (value) => _applyState(
                      () => _skipOnboardingForReturningUsers = value,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      )),
    );
  }

  Widget _buildSecuritySettings(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = context.watch<ProfileProvider>();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xl),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settingsSecuritySettingsDialogTitle,
              style: KubusTextStyles.screenTitle.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 24),
            // Destinations first, as their own tiles; the card below groups the
            // switches, so no tile sits inside a card.
            _buildSettingsRow(
              l10n.authSecureAccountTitle,
              _secureAccountSubtitle(l10n),
              Icons.verified_user_outlined,
              status: const EmailVerificationStatusBadge(
                dense: true,
                alignment: Alignment.centerRight,
              ),
              onTap: () async {
                final shellScope = DesktopShellScope.of(context);
                if (shellScope != null) {
                  shellScope.pushScreen(const SecureAccountScreen());
                } else {
                  await Navigator.of(context).pushNamed('/secure-account');
                }
                if (!mounted) return;
                await _loadSecureAccountStatus();
              },
            ),
            const SizedBox(height: KubusSpacing.sm),
            if (AppConfig.enableEmailAuth &&
                profileProvider.accountSignInMethod == AuthSignInMethod.email)
              _buildSettingsRow(
                l10n.settingsPasswordResetTileTitle,
                l10n.settingsPasswordResetTileSubtitle,
                Icons.email_outlined,
                tileKey: const Key('desktop_settings_password_reset'),
                onTap: _openPasswordResetFlow,
              ),
            const SizedBox(height: KubusSpacing.sm),
            _buildSettingsRow(
              l10n.settingsSetPinTileTitle,
              l10n.settingsSetPinTileSubtitle,
              Icons.pin,
              onTap: _showSetPinDialog,
            ),
            const SizedBox(height: KubusSpacing.lg),
            DesktopCard(
              child: Column(
                children: [
                  _buildToggleSetting(
                    l10n.settingsRequirePinTileTitle,
                    l10n.settingsRequirePinTileSubtitle,
                    _requirePin,
                    saveAfterToggle: false,
                    onChanged: (value) {
                      _applyState(() => _requirePin = value);
                      _toggleRequirePin(value);
                    },
                  ),
                  if (_hasPin && _biometricsSupported)
                    const Divider(height: 32),
                  if (_hasPin && _biometricsSupported)
                    _buildToggleSetting(
                      l10n.settingsBiometricTileTitle,
                      l10n.settingsBiometricTileSubtitle,
                      _biometricAuth,
                      saveAfterToggle: false,
                      onChanged: (value) {
                        _applyState(() => _biometricAuth = value);
                        _toggleBiometric(value);
                      },
                    )
                  else if (_hasPin && !_biometricsSupported) ...[
                    const Divider(height: 32),
                    _buildSettingsRow(
                      l10n.settingsBiometricTileTitle,
                      l10n.settingsBiometricUnavailableToast,
                      Icons.fingerprint,
                    ),
                  ],
                  if (_biometricAuth && _hasPin && _biometricsSupported) ...[
                    const Divider(height: 32),
                    _buildToggleSetting(
                      l10n.settingsUseBiometricsOnUnlockTitle,
                      l10n.settingsUseBiometricsOnUnlockSubtitle,
                      _useBiometricsOnUnlock,
                      onChanged: (value) =>
                          _applyState(() => _useBiometricsOnUnlock = value),
                    ),
                  ],
                  const Divider(height: 32),
                  _buildAutoLockDropdown(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAchievementsSettings() {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<TaskProvider>(
      builder: (context, taskProvider, _) {
        final definitions = achievement_svc
            .AchievementService.achievementDefinitions.values
            .toList(growable: false);
        final progressById = <String, AchievementProgress>{
          for (final progress in taskProvider.achievementProgress)
            progress.achievementId: progress,
        };

        bool isCompleted(achievement_svc.AchievementDefinition achievement) {
          final progress = progressById[achievement.id];
          if (progress == null) return false;
          final required =
              achievement.requiredCount > 0 ? achievement.requiredCount : 1;
          return progress.isCompleted || progress.currentProgress >= required;
        }

        int currentProgressFor(
          achievement_svc.AchievementDefinition achievement,
        ) {
          return progressById[achievement.id]?.currentProgress ?? 0;
        }

        int maxProgressForTypes(Set<achievement_svc.AchievementType> types) {
          var maxProgress = 0;
          for (final achievement in definitions) {
            if (!types.contains(achievement.type)) continue;
            final value = currentProgressFor(achievement);
            if (value > maxProgress) {
              maxProgress = value;
            }
          }
          return maxProgress;
        }

        final discoveryCount = maxProgressForTypes({
          achievement_svc.AchievementType.firstDiscovery,
          achievement_svc.AchievementType.artExplorer,
          achievement_svc.AchievementType.artMaster,
          achievement_svc.AchievementType.artLegend,
        });
        final arViews = maxProgressForTypes({
          achievement_svc.AchievementType.firstARView,
          achievement_svc.AchievementType.arEnthusiast,
          achievement_svc.AchievementType.arPro,
        });
        final eventCount = maxProgressForTypes({
          achievement_svc.AchievementType.eventAttendee,
          achievement_svc.AchievementType.galleryVisitor,
          achievement_svc.AchievementType.workshopParticipant,
        });

        final completedCount =
            definitions.where((achievement) => isCompleted(achievement)).length;
        // KUB8 actually recorded by the backend achievement summary (same
        // source as mobile), not a local sum of configured rewards.
        final kub8Earned = taskProvider.totalKub8Earned.round();
        final previewAchievements = definitions.take(9).toList(growable: false);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(KubusSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SharedSectionHeader(
                title: l10n.desktopSettingsAchievementsTitle,
                subtitle: l10n.userProfileAchievementsProgressLabel(
                  completedCount,
                  definitions.length,
                ),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(height: KubusSpacing.lg),
              DesktopGrid(
                minCrossAxisCount: 2,
                maxCrossAxisCount: 4,
                mainAxisExtent: KubusStatCard.centeredExtent(context),
                spacing: KubusSpacing.md,
                children: [
                  KubusStatCard(
                    title:
                        l10n.desktopSettingsAchievementsStatArtworksDiscovered,
                    value: discoveryCount.toString(),
                    icon: Icons.explore_outlined,
                    layout: KubusStatCardLayout.centered,
                    accent: KubusColorRoles.of(context).statBlue,
                    titleMaxLines: 2,
                  ),
                  KubusStatCard(
                    title: l10n.desktopSettingsAchievementsStatArViews,
                    value: arViews.toString(),
                    icon: Icons.view_in_ar,
                    layout: KubusStatCardLayout.centered,
                    accent: KubusColorRoles.of(context).statTeal,
                    titleMaxLines: 2,
                  ),
                  KubusStatCard(
                    title: l10n.desktopSettingsAchievementsStatEventsAttended,
                    value: eventCount.toString(),
                    icon: Icons.event_available,
                    layout: KubusStatCardLayout.centered,
                    accent: KubusColorRoles.of(context).web3InstitutionAccent,
                    titleMaxLines: 2,
                  ),
                  KubusStatCard(
                    title: l10n.achievementsStatKub8Earned,
                    value: kub8Earned.toString(),
                    icon: Icons.token,
                    layout: KubusStatCardLayout.centered,
                    accent: KubusColorRoles.of(context).web3MarketplaceAccent,
                    titleMaxLines: 2,
                  ),
                ],
              ),
              const SizedBox(height: KubusSpacing.xl),
              Text(
                l10n.userProfileAchievementsTitle,
                style: KubusTextStyles.sectionTitle.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: KubusSpacing.md),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final maxColumns = width >= 1650
                      ? 5
                      : width >= 1320
                          ? 4
                          : 3;
                  final spacing =
                      width >= 1320 ? KubusSpacing.lg : KubusSpacing.md;
                  final columns = (width / 300).floor().clamp(1, maxColumns);
                  final cardWidth =
                      (width - (spacing * (columns - 1))) / columns;
                  final childAspectRatio =
                      columns == 1 ? 2.45 : (cardWidth >= 280 ? 1.12 : 1.22);

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: spacing,
                      mainAxisSpacing: spacing,
                      childAspectRatio: childAspectRatio,
                    ),
                    itemCount: previewAchievements.length,
                    itemBuilder: (context, index) {
                      final achievement = previewAchievements[index];
                      final required = achievement.requiredCount > 0
                          ? achievement.requiredCount
                          : 1;
                      final progress = currentProgressFor(achievement);
                      final unlocked = isCompleted(achievement);
                      // KUB8 is named only when the BACKEND definition
                      // carries a reward; the local catalogue's configured
                      // numbers are never shown as earned KUB8.
                      final backendReward = taskProvider
                              .backendDefinitionFor(achievement.id)
                              ?.kub8Reward ??
                          0;
                      final progressLabel = !unlocked
                          ? '$progress/$required'
                          : backendReward > 0
                              ? '+${backendReward.round()} KUB8'
                              : l10n.achievementUnlockedLabel;
                      final roomyCard = cardWidth >= 280;

                      return KubusStatCard(
                        title: achievement.title,
                        value: progressLabel,
                        icon: AchievementUi.iconFor(achievement),
                        layout: KubusStatCardLayout.centered,
                        accent: AchievementUi.accentFor(context, achievement),
                        minHeight: 0,
                        padding: EdgeInsets.all(
                          roomyCard
                              ? KubusChromeMetrics.cardPadding
                              : KubusSpacing.md,
                        ),
                        titleMaxLines: roomyCard ? 3 : 2,
                        titleStyle: KubusTextStyles.detailCaption.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: roomyCard ? 13 : 12,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: unlocked ? 0.84 : 0.7),
                        ),
                        valueStyle: KubusTextStyles.detailCardTitle.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: roomyCard ? 15 : 14,
                          fontWeight: FontWeight.w700,
                        ),
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: KubusSpacing.lg),
              Align(
                alignment: Alignment.centerRight,
                child: DesktopActionButton(
                  label: l10n.commonViewAll,
                  icon: Icons.arrow_forward,
                  onPressed: () {
                    final shellScope = DesktopShellScope.of(context);
                    if (shellScope != null) {
                      shellScope.pushScreen(const AchievementsPage());
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AchievementsPage(),
                      ),
                    );
                  },
                  isPrimary: false,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHelpSettings() {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(KubusSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusHeaderText(
            title: l10n.desktopSettingsHelpSupportTitle,
            subtitle: l10n.desktopSettingsHelpSupportSubtitle,
          ),
          const SizedBox(height: 32),
          _buildSettingsRow(
            l10n.supportCenterTitle,
            l10n.supportCenterEntrySubtitle,
            Icons.help_outline,
            onTap: _showSupportDialog,
          ),
        ],
      ),
    );
  }

  Widget _buildAboutSettings() {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(KubusSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusHeaderText(
            title: l10n.settingsAboutSectionTitle,
            subtitle: l10n.desktopSettingsAboutSubtitle,
          ),
          const SizedBox(height: 32),

          // Version Info
          _buildSettingsRow(
            l10n.settingsAboutVersionTileTitle,
            AppInfo.version,
            Icons.app_registration,
            onTap: _showVersionDialog,
          ),
          const SizedBox(height: 12),

          // Features Section
          Text(
            l10n.desktopSettingsFeaturesSectionTitle,
            style: KubusTextStyles.sectionTitle.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: KubusSpacing.md),

          _buildFeatureItem(
            Icons.view_in_ar,
            l10n.desktopSettingsFeatureArDiscoveryTitle,
            l10n.desktopSettingsFeatureArDiscoveryDescription,
          ),
          const SizedBox(height: KubusSpacing.md),
          if (AppConfig.allowsDestination('web3')) ...[
            _buildFeatureItem(
              Icons.account_balance_wallet,
              l10n.desktopSettingsFeatureWeb3IntegrationTitle,
              l10n.desktopSettingsFeatureWeb3IntegrationDescription,
            ),
            const SizedBox(height: KubusSpacing.md),
            _buildFeatureItem(
              Icons.auto_awesome,
              l10n.desktopSettingsFeatureNftMintingTitle,
              l10n.desktopSettingsFeatureNftMintingDescription,
            ),
            const SizedBox(height: KubusSpacing.md),
          ],
          _buildFeatureItem(
            Icons.groups,
            l10n.desktopSettingsFeatureCommunityTitle,
            l10n.desktopSettingsFeatureCommunityDescription,
          ),
          const SizedBox(height: KubusSpacing.md),
          _buildFeatureItem(
            Icons.museum,
            l10n.desktopSettingsFeatureInstitutionsTitle,
            l10n.desktopSettingsFeatureInstitutionsDescription,
          ),

          const SizedBox(height: KubusSpacing.xl),

          // Legal Links
          Text(
            l10n.desktopSettingsLegalSectionTitle,
            style: KubusTextStyles.sectionTitle.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: KubusSpacing.md),

          _buildSettingsRow(
            l10n.settingsAboutTermsTileTitle,
            l10n.settingsAboutTermsTileSubtitle,
            Icons.description,
            onTap: _showTermsDialog,
          ),
          const SizedBox(height: 12),

          _buildSettingsRow(
            l10n.settingsAboutPrivacyTileTitle,
            l10n.settingsAboutPrivacyTileSubtitle,
            Icons.privacy_tip,
            onTap: _showPrivacyPolicyDialog,
          ),
          const SizedBox(height: 12),

          _buildSettingsRow(
            l10n.settingsAboutLicensesTileTitle,
            l10n.settingsAboutLicensesTileSubtitle,
            Icons.code,
            onTap: _showLicensesDialog,
          ),

          const SizedBox(height: KubusSpacing.xl),

          // Copyright
          Center(
            child: Text(
              '\u00A9 2026 kubus \u2022 ${l10n.settingsAllRightsReserved}',
              style: KubusTextStyles.navMetaLabel.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
          const SizedBox(height: KubusSpacing.xl),
        ],
      ),
    );
  }

  Widget _buildFeatureItem(IconData icon, String title, String description) {
    final accentColor = Provider.of<ThemeProvider>(context).accentColor;
    final scheme = Theme.of(context).colorScheme;
    return SharedSettingsRowTile(
      title: title,
      subtitle: description,
      icon: icon,
      showChevron: false,
      padding: EdgeInsets.zero,
      leadingBoxSize: KubusHeaderMetrics.searchBarHeight,
      leadingIconSize: KubusHeaderMetrics.actionIcon,
      leadingBackgroundColor: accentColor.withValues(alpha: 0.1),
      leadingIconColor: accentColor,
      titleStyle: KubusTextStyles.sectionTitle.copyWith(
        color: scheme.onSurface,
      ),
      subtitleStyle: KubusTextStyles.sectionSubtitle.copyWith(
        color: scheme.onSurface.withValues(alpha: 0.6),
      ),
    );
  }

  /// One settings row. A row that goes somewhere or does something is a
  /// destination ([SharedSettingsDestinationTile]); a row that states a fact
  /// or carries its own control ([trailing]) is a flat information row.
  Widget _buildSettingsRow(
    String title,
    String subtitle,
    IconData icon, {
    bool isDestructive = false,
    VoidCallback? onTap,
    Widget? trailing,
    Widget? status,
    Key? tileKey,
  }) {
    assert(
      status == null || (onTap != null && trailing == null),
      'A status belongs to a destination tile (onTap, no trailing control).',
    );
    if (onTap != null && trailing == null) {
      return SharedSettingsDestinationTile(
        key: tileKey,
        title: title,
        subtitle: subtitle,
        icon: icon,
        onTap: onTap,
        isDestructive: isDestructive,
        status: status,
        // Callers space desktop rows themselves.
        bottomGap: 0,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final errorColor = scheme.error;
    return SharedSettingsRowTile(
      tileKey: tileKey,
      title: title,
      subtitle: subtitle,
      icon: icon,
      onTap: onTap,
      trailing: trailing,
      isDestructive: isDestructive,
      showChevron: false,
      showLeadingIcon: false,
      padding: const EdgeInsets.symmetric(vertical: KubusSpacing.xs),
      borderRadius: BorderRadius.circular(KubusRadius.sm),
      leadingBoxSize: KubusHeaderMetrics.actionHitArea,
      leadingIconSize: KubusHeaderMetrics.actionIcon,
      titleStyle: KubusTextStyles.sectionTitle.copyWith(
        color: isDestructive ? errorColor : scheme.onSurface,
      ),
      subtitleStyle: KubusTextStyles.sectionSubtitle.copyWith(
        color: scheme.onSurface.withValues(alpha: 0.5),
      ),
      chevronColor: scheme.onSurface.withValues(alpha: 0.3),
    );
  }

  Widget _buildToggleSetting(
    String title,
    String subtitle,
    bool initialValue, {
    bool saveAfterToggle = true,
    ValueChanged<bool>? onChanged,
    bool enabled = true,
    bool mandatory = false,
    Key? switchKey,
  }) {
    return SharedSettingsToggleRow(
      switchKey: switchKey,
      title: title,
      subtitle: subtitle,
      value: initialValue,
      enabled: enabled,
      mandatory: mandatory,
      onChanged: enabled
          ? (value) {
              onChanged?.call(value);
              if (saveAfterToggle) {
                _saveSettings();
              }
            }
          : null,
      titleStyle: KubusTextStyles.sectionTitle.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      ),
      subtitleStyle: KubusTextStyles.sectionSubtitle.copyWith(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
      ),
    );
  }

  Widget _buildAutoLockDropdown() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final storedSeconds = SettingsService.tryAutoLockSecondsForLabel(
      _autoLockTime,
    );
    final selectedStoredLabel = storedSeconds == null ? null : _autoLockTime;
    final options = <Map<String, dynamic>>[
      {
        'storedLabel': 'Immediately',
        'displayLabel': l10n.settingsAutoLockImmediately,
      },
      {
        'storedLabel': '10 seconds',
        'displayLabel': l10n.settingsAutoLock10Seconds,
      },
      {
        'storedLabel': '30 seconds',
        'displayLabel': l10n.settingsAutoLock30Seconds,
      },
      {'storedLabel': '1 minute', 'displayLabel': l10n.settingsAutoLock1Minute},
      {
        'storedLabel': '5 minutes',
        'displayLabel': l10n.settingsAutoLock5Minutes,
      },
      {
        'storedLabel': '15 minutes',
        'displayLabel': l10n.settingsAutoLock15Minutes,
      },
      {
        'storedLabel': '30 minutes',
        'displayLabel': l10n.settingsAutoLock30Minutes,
      },
      {'storedLabel': '1 hour', 'displayLabel': l10n.settingsAutoLock1Hour},
      {'storedLabel': '3 hours', 'displayLabel': l10n.settingsAutoLock3Hours},
      {'storedLabel': '6 hours', 'displayLabel': l10n.settingsAutoLock6Hours},
      {'storedLabel': '12 hours', 'displayLabel': l10n.settingsAutoLock12Hours},
      {'storedLabel': '1 day', 'displayLabel': l10n.settingsAutoLock1Day},
      {'storedLabel': 'Never', 'displayLabel': l10n.settingsAutoLockNever},
    ];

    String displayLabelForStored(String storedLabel) {
      final match = options.cast<Map<String, dynamic>?>().firstWhere(
            (opt) => opt?['storedLabel'] == storedLabel,
            orElse: () => null,
          );
      return (match?['displayLabel'] as String?) ?? storedLabel;
    }

    return SharedSettingsRowTile(
      icon: Icons.lock_clock,
      title: l10n.settingsAutoLockTimeTitle,
      subtitle: displayLabelForStored(_autoLockTime),
      showChevron: false,
      showLeadingIcon: false,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      leadingBoxSize: KubusHeaderMetrics.actionHitArea,
      leadingIconSize: KubusHeaderMetrics.actionIcon,
      titleStyle: KubusTextStyles.sectionTitle.copyWith(
        fontSize: KubusChromeMetrics.profileName + 1,
        color: scheme.onSurface,
      ),
      subtitleStyle: KubusTextStyles.detailCaption.copyWith(
        color: scheme.onSurface.withValues(alpha: 0.5),
      ),
      trailing: DropdownButton<String>(
        value: selectedStoredLabel,
        underline: const SizedBox.shrink(),
        dropdownColor: scheme.surface,
        items: options
            .map(
              (opt) => DropdownMenuItem<String>(
                value: opt['storedLabel'] as String,
                child: Text(opt['displayLabel'] as String),
              ),
            )
            .toList(),
        onChanged: (value) async {
          if (value == null) return;
          final l10n = AppLocalizations.of(context)!;
          final messenger = ScaffoldMessenger.of(context);
          final gate = Provider.of<SecurityGateProvider>(
            context,
            listen: false,
          );
          final nextSeconds = SettingsService.autoLockSecondsForLabel(value);
          if (nextSeconds == null) return;
          final stored = await SettingsService.loadSettings();
          // Lengthening the lock or switching it off needs verification;
          // shortening it does not.
          if (SettingsService.isAutoLockLoosening(
                stored.autoLockSeconds,
                nextSeconds,
              ) &&
              !await gate.requireSensitiveActionVerification()) {
            messenger.showKubusSnackBar(
              SnackBar(content: Text(l10n.securityHubAuthenticationFailed)),
              tone: KubusSnackBarTone.error,
            );
            return;
          }
          final readBack = await SettingsService.updateStoredSettings(
            (current) => current.copyWith(
              autoLockTime: value,
              autoLockSeconds: nextSeconds,
            ),
          );
          await gate.reloadSettings();
          if (!mounted) return;
          if (readBack.autoLockSeconds != nextSeconds) {
            messenger.showKubusSnackBar(
              SnackBar(content: Text(l10n.securityHubActionFailed)),
              tone: KubusSnackBarTone.error,
            );
            return;
          }
          _applyState(() {
            _autoLockTime = value;
          });
        },
      ),
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
    );
  }
}
