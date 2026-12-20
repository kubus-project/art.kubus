part of '../settings_screen.dart';

// Extracted from settings_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _SettingsScreenStatePart4 on _SettingsScreenState {
  Future<void> _showAccountManagementDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final profileProviderAtOpen = context.read<ProfileProvider>();
    final accountKey = BackendApiService().authAccountKey;
    bool isCurrentSession() =>
        mounted &&
        SettingsService.isCurrentAccountProfileSession(
          profileProviderAtOpen,
          accountKey: accountKey,
        );
    Route<dynamic>? dialogRoute;
    NavigatorState? dialogNavigator;

    void closeIfSessionChanged() {
      if (isCurrentSession()) return;
      final route = dialogRoute;
      final navigator = dialogNavigator;
      if (route != null && route.isActive && navigator != null) {
        navigator.removeRoute(route);
      }
    }

    profileProviderAtOpen.addListener(closeIfSessionChanged);
    // Announced when another sign-in starts, before its profile arrives.
    AccountIdentity.addListener(closeIfSessionChanged);
    final emailPreferencesProvider = context.read<EmailPreferencesProvider>();
    if (emailPreferencesProvider.canManage &&
        !emailPreferencesProvider.initialized &&
        !emailPreferencesProvider.isLoading) {
      unawaited(emailPreferencesProvider.initialize());
    }
    String? followUpAction;
    try {
      followUpAction = await showKubusDialog<String>(
        context: context,
        builder: (dialogContext) {
          dialogRoute = ModalRoute.of(dialogContext);
          dialogNavigator = Navigator.of(dialogContext);
          return StatefulBuilder(
            builder: (context, setDialogState) =>
                Consumer2<EmailPreferencesProvider, ProfileProvider>(
              builder: (context, emailPreferences, profileProvider, _) {
                final notificationPreferences =
                    profileProvider.preferences.notificationPreferences;

                Future<void> persistEmailPreferences(
                    EmailPreferences next) async {
                  final ok = await emailPreferences.updatePreferences(next);
                  if (mounted && isCurrentSession()) {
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
                  final saved =
                      await profileProvider.updateNotificationPreferences(
                    next,
                    rollbackOnFailure: true,
                  );
                  if (!mounted || !isCurrentSession()) return;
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

                final email = emailPreferences.preferences;
                final canEditEmail = emailPreferences.canEdit;

                Widget emailRow(
                  String title,
                  String subtitle,
                  bool value,
                  EmailPreferences Function(bool value) next,
                ) {
                  return _buildPreferenceRow(
                    title,
                    subtitle,
                    value,
                    (value) => unawaited(persistEmailPreferences(next(value))),
                    enabled: canEditEmail,
                  );
                }

                Widget appRow(
                  String title,
                  String subtitle,
                  bool value,
                  NotificationPreferenceSettings Function(bool value) next,
                ) {
                  return _buildPreferenceRow(
                    title,
                    subtitle,
                    value,
                    (value) =>
                        unawaited(persistNotificationPreferences(next(value))),
                    enabled: notificationPreferences.enabled &&
                        !profileProvider.isSavingPreferences,
                  );
                }

                return KubusAlertDialog(
                  key: const Key('settings_account_management_dialog'),
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  title: Text(
                    l10n.settingsAccountManagementDialogTitle,
                    style: KubusTypography.inter(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  content: SizedBox(
                    width: double.maxFinite,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Same hierarchy as desktop: Marketing / Activity /
                          // Essential email groups, then app notifications.
                          SharedSettingsSectionHeader(
                            title: l10n.settingsEmailPreferencesSectionTitle,
                            subtitle: AppConfig.allowsDestination(
                                    AppDestination.wallet)
                                ? l10n.settingsEmailPreferencesTransactionalNote
                                : l10n.settingsStoreSecurityNote,
                          ),
                          if (emailPreferences.isLoading) ...[
                            const SizedBox(height: KubusSpacing.sm),
                            InlineLoading(
                              height: 2,
                              borderRadius: BorderRadius.circular(2),
                              color: KubusColorRoles.of(context).active,
                            ),
                          ] else if (emailPreferences.lastErrorMessage !=
                              null) ...[
                            const SizedBox(height: KubusSpacing.sm),
                            Text(l10n.settingsEmailPreferencesLoadFailed),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                key: const Key(
                                  'settings_email_preferences_retry',
                                ),
                                onPressed: () => unawaited(
                                  emailPreferences.initialize(),
                                ),
                                child: Text(l10n.commonRetry),
                              ),
                            ),
                          ],
                          const SizedBox(height: KubusSpacing.lg),
                          SharedSettingsGroup(
                            label: l10n.settingsEmailGroupMarketing,
                            children: [
                              emailRow(
                                l10n.settingsEmailPreferencesProductUpdatesTitle,
                                l10n.settingsEmailPreferencesProductUpdatesSubtitle,
                                email.marketingProductUpdates,
                                (v) =>
                                    email.copyWith(marketingProductUpdates: v),
                              ),
                              emailRow(
                                l10n.settingsEmailPreferencesNewsletterTitle,
                                l10n.settingsEmailPreferencesNewsletterSubtitle,
                                email.marketingNewsletter,
                                (v) => email.copyWith(marketingNewsletter: v),
                              ),
                              emailRow(
                                l10n.settingsEmailPreferencesCommunityDigestTitle,
                                l10n.settingsEmailPreferencesCommunityDigestSubtitle,
                                email.marketingCommunityDigest,
                                (v) =>
                                    email.copyWith(marketingCommunityDigest: v),
                              ),
                            ],
                          ),
                          const SizedBox(height: KubusSpacing.xl),
                          SharedSettingsGroup(
                            label: l10n.settingsEmailGroupActivity,
                            children: [
                              emailRow(
                                l10n.settingsEmailPreferencesActivityArtTitle,
                                l10n.settingsEmailPreferencesActivityArtSubtitle,
                                email.activityArt,
                                (v) => email.copyWith(activityArt: v),
                              ),
                              emailRow(
                                l10n.settingsEmailPreferencesActivityCommunityTitle,
                                l10n.settingsEmailPreferencesActivityCommunitySubtitle,
                                email.activityCommunity,
                                (v) => email.copyWith(activityCommunity: v),
                              ),
                              if (AppConfig.allowsDestination(
                                AppDestination.governance,
                              ))
                                emailRow(
                                  l10n.settingsEmailPreferencesActivityDaoTitle,
                                  l10n.settingsEmailPreferencesActivityDaoSubtitle,
                                  email.activityDao,
                                  (v) => email.copyWith(activityDao: v),
                                ),
                              emailRow(
                                l10n.settingsEmailPreferencesActivityArtistHubTitle,
                                l10n.settingsEmailPreferencesActivityArtistHubSubtitle,
                                email.activityArtistHub,
                                (v) => email.copyWith(activityArtistHub: v),
                              ),
                              emailRow(
                                l10n.settingsEmailPreferencesActivityInstitutionHubTitle,
                                l10n.settingsEmailPreferencesActivityInstitutionHubSubtitle,
                                email.activityInstitutionHub,
                                (v) =>
                                    email.copyWith(activityInstitutionHub: v),
                              ),
                              emailRow(
                                l10n.settingsEmailPreferencesActivityPromotionTitle,
                                l10n.settingsEmailPreferencesActivityPromotionSubtitle,
                                email.activityPromotion,
                                (v) => email.copyWith(activityPromotion: v),
                              ),
                            ],
                          ),
                          const SizedBox(height: KubusSpacing.xl),
                          SharedSettingsGroup(
                            label: l10n.settingsEmailGroupEssential,
                            note: AppConfig.allowsDestination(
                                    AppDestination.wallet)
                                ? l10n.settingsEmailGroupEssentialNote
                                : l10n.settingsStoreEssentialNote,
                            children: [
                              _buildPreferenceRow(
                                l10n.settingsEmailPreferencesCriticalAccountSecurityTitle,
                                l10n.settingsEmailPreferencesCriticalAccountSecuritySubtitle,
                                true,
                                null,
                                mandatory: true,
                              ),
                              if (AppConfig.allowsDestination(
                                AppDestination.wallet,
                              ))
                                _buildPreferenceRow(
                                  l10n.settingsEmailPreferencesCriticalWalletSecurityTitle,
                                  l10n.settingsEmailPreferencesCriticalWalletSecuritySubtitle,
                                  true,
                                  null,
                                  mandatory: true,
                                ),
                              _buildPreferenceRow(
                                l10n.settingsEmailPreferencesTransactionalTitle,
                                l10n.settingsEmailPreferencesTransactionalSubtitle,
                                true,
                                null,
                                mandatory: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: KubusSpacing.xl),
                          Divider(
                            height: KubusSpacing.lg,
                            thickness: KubusSizes.hairline,
                            color: KubusColorRoles.of(context).ruleStrong,
                          ),
                          const SizedBox(height: KubusSpacing.sm),
                          SharedSettingsSectionHeader(
                            title: l10n.settingsAppNotificationsSectionTitle,
                            subtitle:
                                l10n.settingsAppNotificationsSectionSubtitle,
                          ),
                          if (profileProvider.hasPendingPreferenceSync) ...[
                            const SizedBox(height: KubusSpacing.sm),
                            Semantics(
                              liveRegion: true,
                              label: l10n.settingsPreferenceSaving,
                              child: const InlineLoading(
                                height: 2,
                                borderRadius:
                                    BorderRadius.all(Radius.circular(2)),
                              ),
                            ),
                          ],
                          const SizedBox(height: KubusSpacing.lg),
                          SharedSettingsGroup(
                            children: [
                              _buildPreferenceRow(
                                l10n.settingsInAppNotificationsMasterTitle,
                                l10n.settingsInAppNotificationsMasterSubtitle,
                                notificationPreferences.enabled,
                                (value) {
                                  final next = notificationPreferences.copyWith(
                                    enabled: value,
                                  );
                                  unawaited(
                                      persistNotificationPreferences(next));
                                },
                                enabled: !profileProvider.isSavingPreferences,
                              ),
                              appRow(
                                l10n.settingsInAppNotificationsArtTitle,
                                l10n.settingsInAppNotificationsArtSubtitle,
                                notificationPreferences.art,
                                (v) => notificationPreferences.copyWith(art: v),
                              ),
                              appRow(
                                l10n.settingsInAppNotificationsCommunityTitle,
                                l10n.settingsInAppNotificationsCommunitySubtitle,
                                notificationPreferences.community,
                                (v) => notificationPreferences.copyWith(
                                    community: v),
                              ),
                              if (AppConfig.allowsDestination(
                                AppDestination.governance,
                              ))
                                appRow(
                                  l10n.settingsInAppNotificationsDaoTitle,
                                  l10n.settingsInAppNotificationsDaoSubtitle,
                                  notificationPreferences.dao,
                                  (v) =>
                                      notificationPreferences.copyWith(dao: v),
                                ),
                              appRow(
                                l10n.settingsInAppNotificationsArtistHubTitle,
                                l10n.settingsInAppNotificationsArtistHubSubtitle,
                                notificationPreferences.artistHub,
                                (v) => notificationPreferences.copyWith(
                                    artistHub: v),
                              ),
                              appRow(
                                l10n.settingsInAppNotificationsInstitutionHubTitle,
                                l10n.settingsInAppNotificationsInstitutionHubSubtitle,
                                notificationPreferences.institutionHub,
                                (v) => notificationPreferences.copyWith(
                                  institutionHub: v,
                                ),
                              ),
                              appRow(
                                l10n.settingsInAppNotificationsAccountTitle,
                                l10n.settingsInAppNotificationsAccountSubtitle,
                                notificationPreferences.account,
                                (v) => notificationPreferences.copyWith(
                                    account: v),
                              ),
                              appRow(
                                l10n.settingsInAppNotificationsPromotionTitle,
                                l10n.settingsInAppNotificationsPromotionSubtitle,
                                notificationPreferences.promotion,
                                (v) => notificationPreferences.copyWith(
                                    promotion: v),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _buildActionTile(
                            l10n.settingsDeleteAccountTileTitle,
                            l10n.settingsDeleteAccountTileSubtitle,
                            Icons.delete_forever,
                            () => Navigator.pop(context, 'delete'),
                            isDestructive: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      key: const Key('settings_account_management_close'),
                      onPressed: rootNavigator.pop,
                      child: Text(
                        l10n.commonClose,
                        style: KubusTypography.inter(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      );
    } finally {
      profileProviderAtOpen.removeListener(closeIfSessionChanged);
      AccountIdentity.removeListener(closeIfSessionChanged);
    }
    if (!isCurrentSession()) return;
    switch (followUpAction) {
      case 'delete':
        _showDeleteAccountDialog();
        break;
    }
  }

  // Additional Dialog Methods
  void _openPasswordResetFlow() {
    final initialEmail =
        _secureAccountEmail ?? context.read<ProfileProvider>().accountEmail;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ForgotPasswordScreen(initialEmail: initialEmail),
      ),
    );
  }
}
