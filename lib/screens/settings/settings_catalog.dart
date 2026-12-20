part of '../settings_screen.dart';

extension _SettingsCatalog on _SettingsScreenState {
  List<_Entry> _catalog() {
    final profile = context.watch<ProfileProvider>();
    final wallet = context.watch<WalletProvider>();
    final signed = profile.isSignedIn;
    final wide = widget.desktop && MediaQuery.sizeOf(context).width >= 1024;
    final account = signed || wallet.hasWalletIdentity;
    final web3 = AppConfig.allowsDestination('wallet');
    final config = context.watch<ConfigProvider?>();
    final achievements = _achievements();
    return [
      if (signed)
        _Entry('you', l.commonYou, KubusGlyph.profile, items: [
          _Entry('profile', l.userProfileTitle, KubusGlyph.profile,
              body: _profile,
              items: [
                _Entry('edit', l.settingsEditProfileTileTitle, KubusGlyph.edit,
                    body: () => _button(l.settingsEditProfileTileTitle,
                        _changing ? null : _edit,
                        icon: KubusGlyph.edit)),
                if (!wide) achievements,
                if (wide)
                  _Entry('account', l.settingsGroupAccount, KubusGlyph.profile,
                      body: () => Padding(
                          padding: const EdgeInsets.only(top: 81),
                          child: _column([
                            _heading(l.settingsGroupAccount),
                            if (profile.currentUser?.displayName
                                case final name?)
                              Text(name, style: type.body),
                            if (_verified)
                              Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Row(
                                      key: const Key("settings_verify"),
                                      children: [
                                        const KubusIcon(KubusGlyph.verified,
                                            size: 20),
                                        const SizedBox(width: 8),
                                        Flexible(
                                            child: Text(l.settingsPageVerified,
                                                style: type.small.copyWith(
                                                    color: colors.ink)))
                                      ]))
                          ])))
              ]),
          _security(profile),
          _privacy(profile),
          _notifications(profile),
          if (wide) achievements,
        ]),
      _appearance(),
      _Entry('data', l.settingsPageData, KubusGlyph.folder, items: [
        if (!signed) _device,
        // The lock guards an account or a wallet kept on this device, also
        // while its session has ended. A plain visitor has nothing to lock.
        if (!signed && _keepsAccount(signed)) ..._deviceLock,
        if (config != null)
          _toggle(
              'analytics', l.settingsAnalyticsTileTitle, config.enableAnalytics,
              (v) async {
            await config.setEnableAnalytics(v);
            return config.enableAnalytics == v && config.analyticsChoiceStored;
          }, account: false, help: l.settingsAnalyticsTileSubtitle),
        _Entry('cache', l.settingsPageClear, KubusGlyph.trash,
            words: 'cache predpomnilnik',
            help: l.settingsPageCacheA,
            action: _clearCache),
        _Entry('export', l.settingsDataExportTileTitle, KubusGlyph.download,
            action: _showDataExportDialog,
            help: l.settingsDataExportTileSubtitle),
        _Entry('reports', l.moderationScreenTitle, KubusGlyph.document,
            action: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const MyReportsScreen())),
            help: l.moderationEntrySubtitle),
        if (account && web3) _wallet(wallet, profile),
        if (account && AppConfig.isFeatureEnabled('availabilityNodes'))
          _Entry('node', l.availabilityNodeNavTitle, KubusGlyph.node,
              help: l.availabilityNodeNavSubtitle,
              action: () => Navigator.of(context)
                  .pushNamed('/settings/availability-node')),
        // Without an account there is no exit page; the app itself can still be
        // put back to its first day.
        if (!signed)
          _Entry('reset', l.settingsResetAppTileTitle, KubusGlyph.refresh,
              help: l.settingsResetAppDialogBody,
              action: _changing ? null : () => _leave(true)),
        if (SettingsDevControls.visible) ...[
          _toggle('skip', l.settingsSkipOnboardingTileTitle,
              _loaded ? _skipOnboardingForReturningUsers : null, (v) async {
            final ok = await SettingsService.setSkipOnboarding(v);
            if (mounted && ok) {
              _applyState(() => _skipOnboardingForReturningUsers = v);
            }
            return ok;
          }, account: false, help: l.settingsSkipOnboardingTileSubtitle),
          _Entry('debug', l.settingsPlatformFeaturesSectionTitle,
              KubusGlyph.computer,
              body: _diagnostics)
        ]
      ]),
      _Entry('about', l.settingsPageAbout, KubusGlyph.help, items: [
        _Entry('support', l.settingsAboutSupportTileTitle, KubusGlyph.help,
            words: 'help support pomoč',
            help: l.settingsAboutSupportTileSubtitle,
            action: _showSupportDialog),
        _Entry('version', l.settingsAboutVersionTileTitle, KubusGlyph.info,
            value: AppInfo.version, action: _showVersionDialog),
        _Entry('terms', l.settingsAboutTermsTileTitle, KubusGlyph.document,
            help: l.settingsAboutTermsTileSubtitle, action: _showTermsDialog),
        _Entry('policy', l.settingsAboutPrivacyTileTitle, KubusGlyph.shield,
            help: l.settingsAboutPrivacyTileSubtitle,
            action: _showPrivacyPolicyDialog),
        _Entry('licenses', l.settingsAboutLicensesTileTitle, KubusGlyph.list,
            help: l.settingsAboutLicensesTileSubtitle,
            action: _showLicensesDialog),
        _Entry(
            'features', l.desktopSettingsFeaturesSectionTitle, KubusGlyph.info,
            body: () => _column([
                  KubusFamilyBrandText(l.desktopSettingsAboutSubtitle,
                      style: type.body),
                  for (final pair in [
                    (
                      l.desktopSettingsFeatureArDiscoveryTitle,
                      l.desktopSettingsFeatureArDiscoveryDescription
                    ),
                    if (AppConfig.allowsDestination('web3')) ...[
                      (
                        l.desktopSettingsFeatureWeb3IntegrationTitle,
                        l.desktopSettingsFeatureWeb3IntegrationDescription
                      ),
                      (
                        l.desktopSettingsFeatureNftMintingTitle,
                        l.desktopSettingsFeatureNftMintingDescription
                      )
                    ],
                    (
                      l.desktopSettingsFeatureCommunityTitle,
                      l.desktopSettingsFeatureCommunityDescription
                    ),
                    (
                      l.desktopSettingsFeatureInstitutionsTitle,
                      l.desktopSettingsFeatureInstitutionsDescription
                    )
                  ]) ...[
                    const SizedBox(height: 21),
                    _heading(pair.$1),
                    KubusFamilyBrandText(pair.$2, style: type.body)
                  ]
                ]))
      ]),
      if (signed)
        _Entry('exit', l.settingsPageExit, KubusGlyph.signout, items: [
          _Entry('logout', l.settingsLogoutTileTitle, KubusGlyph.signout,
              words: 'logout odjava',
              help: l.settingsLogoutTileSubtitle,
              action: _changing ? null : () => _leave(false)),
          _Entry('reset', l.settingsResetAppTileTitle, KubusGlyph.refresh,
              help: l.settingsResetAppDialogBody,
              action: _changing ? null : () => _leave(true)),
          _Entry('delete', l.settingsDeleteAccountTileTitle, KubusGlyph.trash,
              words: 'delete izbris',
              help: l.settingsPageReview,
              action: _changing ? null : () => confirmAndCloseAccount(context))
        ])
    ];
  }

  Future<void> _edit() async {
    final generation = _generation;
    final result = await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const ProfileEditScreen()));
    if (result != true || !mounted || generation != _generation) return;
    final wallet = context.read<WalletProvider>();
    final address = (wallet.currentWalletAddress ?? '').trim();
    if (wallet.hasWalletIdentity && address.isNotEmpty) {
      await context.read<ProfileProvider>().loadProfile(address);
    }
  }

  Widget _profile() {
    final user = context.watch<ProfileProvider>().currentUser;
    final stats = context.watch<StatsProvider?>();
    final wallet = (user?.walletAddress ?? '').trim();
    const metrics = ['artworks', 'followers', 'following'];
    if (wallet.isNotEmpty) {
      stats?.ensureSnapshot(
          entityType: 'user',
          entityId: wallet,
          metrics: metrics,
          scope: 'public');
    }
    final counts = wallet.isEmpty
        ? null
        : stats
            ?.getSnapshot(
                entityType: 'user',
                entityId: wallet,
                metrics: metrics,
                scope: 'public')
            ?.counters;
    // UserStats decodes missing fields as zero. Only a snapshot entry
    // distinguishes a measured zero from an absent counter.
    int? known(int? value) => (value ?? 0) > 0 ? value : null;
    final values = [
      (
        l.settingsPageWorks,
        counts?['artworks'] ?? known(user?.stats?.artworksCreated)
      ),
      (
        l.userProfileFollowersStatLabel,
        counts?['followers'] ?? known(user?.stats?.followersCount)
      ),
      (
        l.userProfileFollowingStatLabel,
        counts?['following'] ?? known(user?.stats?.followingCount)
      )
    ].where((p) => p.$2 != null).toList();
    return _column([
      if ((user?.bio ?? '').trim().isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(user!.bio, style: type.body)),
      if (widget.desktop && values.isNotEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 34),
            child: LayoutBuilder(builder: (_, box) {
              final cell = (box.maxWidth - 42) / 3;
              return Wrap(
                  key: const Key('settings_numbers'),
                  spacing: 21,
                  runSpacing: 13,
                  children: [
                    for (final v in values)
                      SizedBox(
                          width: cell <
                                  MediaQuery.textScalerOf(context).scale(44) *
                                      math.max(2, v.$2.toString().length)
                              ? box.maxWidth
                              : cell,
                          child: _column([
                            Text(v.$2.toString(), style: type.numeralLarge),
                            const SizedBox(height: 8),
                            Text(v.$1, style: type.small)
                          ]))
                  ]);
            })),
      if (!widget.desktop && _verified)
        Text(l.settingsPageVerified, style: type.small)
    ]);
  }

  _Entry _appearance() {
    final locale = context.watch<LocaleProvider?>();
    final theme = context.watch<ThemeProvider?>();
    final effects = context.watch<GlassCapabilitiesProvider?>();
    final langs = {'sl': l.settingsPageSl, 'en': l.settingsPageEn};
    final modes = {
      ThemeMode.system: l.settingsThemeModeSystem,
      ThemeMode.light: l.settingsThemeModeLight,
      ThemeMode.dark: l.settingsThemeModeDark
    };
    final names = [
      l.settingsPageBlue,
      l.settingsPageDeepBlue,
      l.settingsPageSteel,
      l.settingsPageForest,
      l.settingsPageOxblood,
      l.settingsPageAmber,
      l.settingsPageTerra,
      l.settingsPageSlate,
      l.settingsPageIndigo
    ];
    final accents = {
      for (final (i, color) in ThemeProvider.availableAccentColors.indexed)
        color: names[i]
    };
    final language = langs[l.localeName];
    _Entry choice<T extends Object>(String id, String title, KubusGlyph icon,
        Map<T, String> values, T? current, Future<void> Function(T)? change,
        {String? note}) {
      void set(T v) => unawaited(_write(id, v, () async {
            await change!(v);
            return true;
          }, account: false));
      return _Entry(id, title, icon,
          value: values[current],
          words: values.values.join(' '),
          body: () => _feedback(
              id,
              () => set(_failed[id]! as T),
              _column([
                if (note != null) ...[
                  Text(note, style: type.small),
                  const SizedBox(height: 34)
                ],
                for (final e in values.entries) ...[
                  if (e.key != values.keys.first) const SizedBox(height: 8),
                  SettingsCheck(
                      title: e.value,
                      swatch: e.key is Color ? e.key as Color : null,
                      value: current == null ? null : current == e.key,
                      onChanged: change == null || _pending.contains(id)
                          ? null
                          : (_) => set(e.key))
                ]
              ])));
    }

    return _Entry('looks', l.settingsPageLooks, KubusGlyph.globe,
        value: language,
        items: [
          choice(
              'language',
              l.settingsLanguageTitle,
              KubusGlyph.globe,
              langs,
              l.localeName,
              locale == null
                  ? null
                  : (String v) => locale.setLanguageCode(v, mustStore: true),
              note: l.settingsPageChoose),
          choice(
              'theme',
              l.settingsPageTheme,
              KubusGlyph.dark,
              modes,
              theme?.isInitialized == true ? theme?.themeMode : null,
              theme == null
                  ? null
                  : (ThemeMode v) => theme.setThemeMode(v, mustStore: true)),
          choice(
              'accent',
              l.settingsPageAccent,
              KubusGlyph.edit,
              accents,
              theme?.isInitialized == true ? theme?.selectedAccentChoice : null,
              theme == null
                  ? null
                  : (Color v) => theme.setAccentColor(v, mustStore: true)),
          _toggle(
              'effects',
              l.settingsReduceEffectsTitle,
              effects?.isInitialized == true
                  ? effects?.reduceEffectsUserOverride
                  : null,
              effects == null
                  ? null
                  : (v) async {
                      await effects.setReduceEffects(v);
                      return effects.reduceEffectsUserOverride == v;
                    },
              account: false,
              resolved: effects?.isInitialized == true
                  ? (effects!.reduceEffectsUserOverride
                      ? l.commonOn
                      : l.commonOff)
                  : null,
              help: effects?.autoReduceEffectsApplied == true
                  ? l.settingsReduceEffectsAutoSubtitle
                  : l.settingsReduceEffectsSubtitle),
        ]);
  }

  _Entry _wallet(WalletProvider wallet, ProfileProvider profile) {
    final access = WalletSessionAccessSnapshot.fromProviders(
        profileProvider: profile, walletProvider: wallet);
    void connect() => unawaited(WalletActionGuard.ensureSignerAccess(
        context: context,
        profileProvider: profile,
        walletProvider: wallet,
        returnRoute: '/settings'));
    final summary = _walletBackupSummary(l);
    final address = context
        .watch<Web3Provider?>()
        ?.formatAddress(wallet.currentWalletAddress ?? '');
    return _Entry('wallet', l.settingsWalletSectionTitle, KubusGlyph.wallet,
        items: [
          _Entry('connection', l.settingsWalletConnectionTileTitle,
              KubusGlyph.link,
              body: () => _column([
                    _button(
                        wallet.isReadOnlySession
                            ? l.commonReconnect
                            : l.settingsWalletConnectionTileTitle,
                        _changing
                            ? null
                            : wallet.isReadOnlySession
                                ? () => _handleReadOnlyWalletReconnect(wallet)
                                : wallet.hasWalletIdentity
                                    ? _showDisconnectConfirmation
                                    : connect,
                        key: const Key('settings_tile_wallet_connection')),
                    if (wallet.hasWalletIdentity && address != null)
                      Text(address),
                    Text(access.settingsStatusSummary(l), style: type.small),
                    if (!wallet.hasWalletIdentity)
                      Text(l.settingsNoWalletConnected, style: type.small),
                    if (wallet.isReadOnlySession)
                      Text(l.walletReconnectManualRequiredToast,
                          style: type.small),
                    WalletCustodyStatusPanel(
                        authority: wallet.authority,
                        compact: true,
                        onRestoreSigner:
                            wallet.authority.canRestoreFromEncryptedBackup
                                ? () => _handleReadOnlyWalletReconnect(wallet)
                                : null,
                        onConnectExternalWallet:
                            wallet.authority.canTransact ? null : connect)
                  ])),
          _Entry('network', l.settingsNetworkDevnetTitle, KubusGlyph.globe,
              body: () => _column([
                    _heading(l.settingsNetworkDevnetTitle),
                    KubusFamilyBrandText(l.settingsNetworkDevnetSubtitle,
                        style: type.small)
                  ])),
          _Entry('transactions', l.settingsTransactionHistoryTileTitle,
              KubusGlyph.list,
              action: _showTransactionHistoryDialog),
          if (!widget.desktop || wallet.hasWalletIdentity)
            _Entry(
                'backup', l.settingsBackupSettingsTileTitle, KubusGlyph.shield,
                body: () => _column([
                      _button(
                          l.settingsBackupSettingsTileTitle, _showBackupDialog),
                      Text(summary, style: type.small)
                    ])),
          _Entry('recovery', l.settingsExportRecoveryPhraseTileTitle,
              KubusGlyph.key,
              action: _showRecoveryWarningDialog),
          _Entry('import', l.settingsImportWalletTileTitle, KubusGlyph.download,
              action: _showImportWarningDialog)
        ]);
  }

  _Entry _achievements() {
    final taskProvider = context.watch<TaskProvider?>();
    void open() {
      final shell = DesktopShellScope.of(context);
      if (shell != null) {
        shell.pushScreen(const AchievementsPage());
      } else {
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AchievementsPage()));
      }
    }

    if (taskProvider == null ||
        taskProvider.achievementHydrationStatus !=
            AchievementHydrationStatus.ready) {
      return _Entry(
          'achievements', l.userProfileAchievementsTitle, KubusGlyph.award,
          body: () => _column([
                if (!widget.desktop || MediaQuery.sizeOf(context).width < 1024)
                  _heading(l.userProfileAchievementsTitle),
                _button(l.commonViewAll, open)
              ]));
    }
    final available =
        taskProvider.achievementDefinitions.map((d) => d.code).toSet();
    final definitions = achievement_svc
        .AchievementService.achievementDefinitions.values
        .where((a) => available.contains(a.id))
        .toList(growable: false);
    if (definitions.isEmpty) {
      return _Entry(
          'achievements', l.userProfileAchievementsTitle, KubusGlyph.award,
          body: () => _button(l.userProfileAchievementsTitle, open));
    }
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

    final progress = l.settingsPageProgress(completedCount, definitions.length);
    final web3 = AppConfig.allowsDestination('web3');
    return _Entry(
        'achievements', l.userProfileAchievementsTitle, KubusGlyph.award,
        value: definitions.isEmpty ? null : progress,
        body: () => _column([
              if (!widget.desktop || MediaQuery.sizeOf(context).width < 1024)
                _heading(l.userProfileAchievementsTitle),
              for (final pair in [
                (
                  l.desktopSettingsAchievementsStatArtworksDiscovered,
                  discoveryCount
                ),
                (l.desktopSettingsAchievementsStatArViews, arViews),
                (l.desktopSettingsAchievementsStatEventsAttended, eventCount),
                if (web3) (l.achievementsStatKub8Earned, kub8Earned)
              ])
                Text('${pair.$1} · ${pair.$2}', style: type.body),
              for (final a in definitions.take(9))
                Builder(builder: (_) {
                  final reward =
                      taskProvider.backendDefinitionFor(a.id)?.kub8Reward ?? 0;
                  final label = isCompleted(a)
                      ? web3 && reward > 0
                          ? '+${reward.round()} KUB8'
                          : l.achievementUnlockedLabel
                      : '${currentProgressFor(a)}/${math.max(a.requiredCount, 1)}';
                  return _row(
                      _Entry('achievement_${a.id}', a.title, KubusGlyph.award,
                          value: label),
                      null);
                }),
              _button(l.commonViewAll, open)
            ]));
  }
}
