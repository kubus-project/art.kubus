part of '../settings_screen.dart';

extension _Preferences on _SettingsScreenState {
  bool _current(ProfileProvider profile, String key) =>
      mounted &&
      !_changing &&
      SettingsService.isCurrentAccountProfileSession(profile, accountKey: key);

  Future<void> _write(String id, Object choice, Future<bool> Function() save,
      {bool account = true, bool toast = true}) async {
    if (_pending.contains(id) || account && _changing) return;
    final generation = _generation;
    _applyState(() {
      _pending.add(id);
      _failed.remove(id);
    });
    var ok = false;
    try {
      ok = await save();
    } catch (_) {
      ok = false;
    }
    if (!mounted || account && !_stillCurrent(generation)) return;
    _applyState(() {
      _pending.remove(id);
      if (!ok) _failed[id] = choice;
    });
    if (ok && toast) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l.settingsPreferenceUpdatedToast)));
    }
  }

  Widget _feedback(String id, VoidCallback? retry, Widget child) => _column([
        child,
        if (_pending.contains(id))
          Semantics(
              liveRegion: true,
              child: Text(l.settingsPreferenceSaving, style: type.small)),
        if (_failed.containsKey(id)) ...[
          Semantics(
              liveRegion: true,
              child: Text(l.settingsPreferenceUpdateFailedToast,
                  style: type.small
                      .copyWith(color: Theme.of(context).colorScheme.error))),
          _button(l.commonRetry, retry)
        ]
      ]);

  _Entry _toggle(
      String name, String title, bool? value, Future<bool> Function(bool)? save,
      {String? help,
      String? group,
      bool enabled = true,
      bool account = true,
      bool showTitle = true,
      Key? key,
      String words = '',
      bool toast = true,
      bool underRow = false,
      KubusGlyph icon = KubusGlyph.settings}) {
    final id = account ? 'account:$name' : name;
    final generation = _generation;
    void change(bool v) {
      if (save == null || account && generation != _generation) return;
      unawaited(_write(id, v, () => save(v), account: account, toast: toast));
    }

    final active = enabled &&
        save != null &&
        value != null &&
        !_pending.contains(id) &&
        (!account || !_changing);
    return _Entry(name, title, icon,
        tick: name != 'effects',
        value: value == null ? null : (value ? l.commonOn : l.commonOff),
        words: words,
        help: help,
        group: group, body: () {
      final check = _feedback(
          id,
          active ? () => change(_failed[id]! as bool) : null,
          SettingsCheck(
              key: key ?? ValueKey('settings_switch_$name'),
              title: title,
              help: help,
              showTitle: showTitle,
              value: value,
              onChanged: active ? change : null));
      return underRow ? _underRow([check]) : check;
    });
  }

  _Entry _privacy(ProfileProvider profile) {
    final key = BackendApiService().authAccountKey;
    final security = context.watch<AccountSecurityProvider?>();
    final prefs = profile.preferences;
    final confirmed = profile.confirmedPrivateProfile;
    final current = _current(profile, key);
    final busy = profile.isLoading ||
        profile.isSavingPreferences ||
        _pending.any((k) => k.startsWith('account:privacy'));
    final enabled = current && !busy;
    final legacy = current && _legacyPrivateProfileChoice;
    Future<bool> resolve(bool expected) async {
      final saved =
          await SettingsService.resolveLegacyPrivateProfileChoiceForSession(
              profile,
              accountKey: key,
              expectedPrivate: expected);
      if (!_current(profile, key)) return false;
      if (saved) _markLegacyPrivateChoiceResolved(key);
      return saved;
    }

    Future<bool> privacy(bool v) async {
      if (!_current(profile, key)) return false;
      final saved = await profile.updatePreferences(
          privateProfile: v, rollbackOnFailure: true);
      if (!saved || !_current(profile, key)) return false;
      if (legacy && profile.confirmedPrivateProfile == v) return resolve(v);
      return true;
    }

    if (_selected == 'privacy' &&
        legacy &&
        confirmed == true &&
        _resolvingFor != key &&
        !busy) {
      _resolvingFor = key;
      unawaited(resolve(true).catchError((_) => false));
    }
    _Entry check(String name, String title, bool? value,
            Future<bool> Function(bool) save,
            {String? help,
            String? group,
            bool available = true,
            String words = ''}) =>
        _toggle('privacy_$name', title, value,
            (v) async => _current(profile, key) && await save(v),
            words: words,
            help: help,
            group: group,
            icon: KubusGlyph.lock,
            enabled: enabled && available,
            key: ValueKey(
                '${widget.desktop ? 'desktop_' : ''}settings_privacy_$name'));
    return _Entry('privacy', l.settingsPagePrivacy, KubusGlyph.locate,
        words: 'privacy zasebnost lokacija location',
        help: legacy && confirmed == false
            ? l.settingsLegacyPrivateProfileRowSubtitle
            : null,
        key: ValueKey(widget.desktop
            ? 'desktop_settings_sidebar_item_4'
            : 'settings_tile_privacy_settings'),
        value: confirmed == null
            ? null
            : confirmed
                ? l.settingsPagePrivate
                : l.settingsPagePublic,
        body: () => _column([
              if (profile.isLoading) const InlineLoading(height: 2),
              if (confirmed != null &&
                  enabled &&
                  !_failed.keys.any((id) => id.startsWith('account:privacy')))
                Text(l.settingsPageSave, style: type.small),
              // Once the server has said private, only an answer this device
              // could not store is still open.
              if (legacy &&
                  confirmed == true &&
                  _failed['account:privacyLegacy'] == true)
                _feedback(
                    'account:privacyLegacy',
                    enabled
                        ? () => _answerLegacy(true, privacy, resolve)
                        : null,
                    const SizedBox(height: 21)),
              if (legacy && confirmed == false) ...[
                const SizedBox(height: 21),
                Text(l.settingsLegacyPrivateProfileNotice, style: type.body),
                _feedback(
                    'account:privacyLegacy',
                    enabled
                        ? () => _answerLegacy(
                            _failed['account:privacyLegacy'] == true,
                            privacy,
                            resolve)
                        : null,
                    Wrap(spacing: 21, children: [
                      _button(
                          l.settingsLegacyPrivateProfileMakePrivateButton,
                          enabled
                              ? () => _answerLegacy(true, privacy, resolve)
                              : null),
                      _button(
                          l.settingsLegacyPrivateProfileKeepPublicButton,
                          enabled
                              ? () => _answerLegacy(false, privacy, resolve)
                              : null)
                    ]))
              ]
            ]),
        items: [
          check('private_profile', l.settingsPrivateProfileTitle, confirmed,
              privacy,
              help: confirmed == true
                  ? l.settingsPagePrivateHelp
                  : l.settingsPrivateProfileSubtitle,
              group: l.settingsPageOnProfile,
              words: 'private profile zasebni profil'),
          check(
              'show_activity_status',
              l.settingsShowActivityStatusTitle,
              prefs.showActivityStatus,
              (v) => profile.updatePreferences(
                  showActivityStatus: v,
                  shareLastVisitedLocation:
                      v ? prefs.shareLastVisitedLocation : false,
                  rollbackOnFailure: true),
              words: 'online splet'),
          check(
              'share_last_visited_location',
              l.settingsShareLastVisitedLocationTitle,
              prefs.shareLastVisitedLocation,
              (v) => profile.updatePreferences(
                  shareLastVisitedLocation: v, rollbackOnFailure: true),
              available: prefs.showActivityStatus,
              help: l.settingsPageLastHelp,
              words: 'location lokacija kraj'),
          if (AppConfig.allowsDestination('web3'))
            check(
                'show_collection',
                l.settingsShowCollectionTitle,
                prefs.showCollection,
                (v) => profile.updatePreferences(
                    showCollection: v, rollbackOnFailure: true),
                help: l.settingsShowCollectionSubtitle),
          check(
              'show_achievements',
              l.desktopSettingsShowAchievementsTitle,
              prefs.showAchievements,
              (v) => profile.updatePreferences(
                  showAchievements: v, rollbackOnFailure: true)),
          check(
              'allow_messages',
              l.settingsAllowMessagesTitle,
              prefs.allowMessages,
              (v) => profile.updatePreferences(
                  allowMessages: v, rollbackOnFailure: true),
              help: l.settingsPageAllowHelp,
              group: l.messagesTitle,
              words: 'messages sporočila'),
          if (profile.isSignedIn)
            _Entry('blocked', l.settingsBlockedPeopleTitle, KubusGlyph.lock,
                words: 'block blocked unblock blokiraj blokirane odblokiraj',
                body: () => BlockedPeopleSettings(
                    key: ValueKey('settings_blocked_$key'))),
          if (security?.model?.activityRetention != null)
            _activityHistoryEntry(security!),
        ]);
  }

  void _answerLegacy(bool v, Future<bool> Function(bool) privacy,
      Future<bool> Function(bool) resolve) {
    unawaited(_write(
        'account:privacyLegacy', v, () => v ? privacy(true) : resolve(false),
        toast: v));
  }

  _Entry get _device => _toggle('device', l.settingsPushNotificationsTitle,
      _pushNotifications, _togglePushNotifications,
      key: const Key('settings_device_notifications'),
      help: l.settingsPushNotificationsSubtitle,
      icon: KubusGlyph.phone,
      enabled: !_pushNotificationsUpdating,
      account: false,
      toast: false);

  _Entry _notifications(ProfileProvider profile) {
    final provider = context.watch<EmailPreferencesProvider?>();
    final key = BackendApiService().authAccountKey;
    final email = provider?.preferences;
    final app = profile.preferences.notificationPreferences;
    final wallet = AppConfig.allowsDestination(AppDestination.wallet);
    final governance = AppConfig.allowsDestination(AppDestination.governance);
    final promotionsOpen = AppConfig.web3Enabled &&
        (context.watch<PromotionProvider?>()?.isOpen ?? false);
    _Entry mail(String id, String title, String help, bool value,
            EmailPreferences Function(bool) next, {String? group}) =>
        _toggle(
            'mail_$id',
            title,
            provider!.initialized ? value : null,
            (v) async =>
                _current(profile, key) &&
                await provider.updatePreferences(next(v)),
            help: help,
            group: group,
            icon: KubusGlyph.mail,
            enabled: provider.canEdit);
    _Entry category(String id, String title, String help, bool value,
            NotificationPreferenceSettings Function(bool) next) =>
        _toggle(
            'app_$id',
            title,
            value,
            (v) async =>
                _current(profile, key) &&
                await profile.updateNotificationPreferences(next(v),
                    rollbackOnFailure: true),
            help: help,
            icon: KubusGlyph.bell,
            enabled: _current(profile, key) &&
                !profile.isSavingPreferences &&
                (id == 'enabled' || app.enabled));
    return _Entry('notifications', l.commonNotifications, KubusGlyph.bell,
        words: 'notifications obvestila email',
        key: ValueKey(widget.desktop
            ? 'desktop_settings_sidebar_item_2'
            : 'settings_tile_account_management'),
        items: [
          if (provider != null && email != null && provider.featureEnabled) ...[
            _Entry('email', l.settingsEmailPreferencesSectionTitle,
                KubusGlyph.mail,
                group: l.settingsEmailPreferencesSectionTitle,
                body: () => _column([
                      Text(l.settingsEmailPreferencesTransactionalNote,
                          style: type.small),
                      if (provider.isLoading)
                        const InlineLoading(height: 2)
                      else if (!provider.initialized &&
                          provider.lastErrorMessage != null) ...[
                        Text(l.settingsEmailPreferencesLoadFailed,
                            style: type.small),
                        _button(l.commonRetry,
                            _changing ? null : () => provider.initialize(),
                            key: const Key('settings_email_preferences_retry'))
                      ]
                    ])),
            mail(
                'marketingProductUpdates',
                l.settingsEmailPreferencesProductUpdatesTitle,
                l.settingsEmailPreferencesProductUpdatesSubtitle,
                email.marketingProductUpdates,
                (v) => email.copyWith(marketingProductUpdates: v),
                group: l.settingsEmailGroupMarketing),
            mail(
                'marketingNewsletter',
                l.settingsEmailPreferencesNewsletterTitle,
                l.settingsEmailPreferencesNewsletterSubtitle,
                email.marketingNewsletter,
                (v) => email.copyWith(marketingNewsletter: v)),
            mail(
                'marketingCommunityDigest',
                l.settingsEmailPreferencesCommunityDigestTitle,
                l.settingsEmailPreferencesCommunityDigestSubtitle,
                email.marketingCommunityDigest,
                (v) => email.copyWith(marketingCommunityDigest: v)),
            mail(
                'activityArt',
                l.settingsEmailPreferencesActivityArtTitle,
                l.settingsEmailPreferencesActivityArtSubtitle,
                email.activityArt,
                (v) => email.copyWith(activityArt: v),
                group: l.settingsEmailGroupActivity),
            mail(
                'activityCommunity',
                l.settingsEmailPreferencesActivityCommunityTitle,
                l.settingsEmailPreferencesActivityCommunitySubtitle,
                email.activityCommunity,
                (v) => email.copyWith(activityCommunity: v)),
            if (governance)
              mail(
                  'activityDao',
                  l.settingsEmailPreferencesActivityDaoTitle,
                  l.settingsEmailPreferencesActivityDaoSubtitle,
                  email.activityDao,
                  (v) => email.copyWith(activityDao: v)),
            mail(
                'activityArtistHub',
                l.settingsEmailPreferencesActivityArtistHubTitle,
                l.settingsEmailPreferencesActivityArtistHubSubtitle,
                email.activityArtistHub,
                (v) => email.copyWith(activityArtistHub: v)),
            mail(
                'activityInstitutionHub',
                l.settingsEmailPreferencesActivityInstitutionHubTitle,
                l.settingsEmailPreferencesActivityInstitutionHubSubtitle,
                email.activityInstitutionHub,
                (v) => email.copyWith(activityInstitutionHub: v)),
            if (promotionsOpen)
              mail(
                  'activityPromotion',
                  l.settingsEmailPreferencesActivityPromotionTitle,
                  l.settingsEmailPreferencesActivityPromotionSubtitle,
                  email.activityPromotion,
                  (v) => email.copyWith(activityPromotion: v)),
            _Entry('mandatory', l.settingsEmailGroupEssential, KubusGlyph.mail,
                group: l.settingsEmailGroupEssential,
                body: () => Text(
                    wallet
                        ? l.settingsEmailGroupEssentialNote
                        : l.settingsStoreEssentialNote,
                    style: type.small)),
            _toggle(
                'CriticalAccountSecurity',
                l.settingsEmailPreferencesCriticalAccountSecurityTitle,
                true,
                null,
                icon: KubusGlyph.shield,
                help:
                    l.settingsEmailPreferencesCriticalAccountSecuritySubtitle),
            if (wallet)
              _toggle(
                  'CriticalWalletSecurity',
                  l.settingsEmailPreferencesCriticalWalletSecurityTitle,
                  true,
                  null,
                  icon: KubusGlyph.wallet,
                  help:
                      l.settingsEmailPreferencesCriticalWalletSecuritySubtitle),
            _toggle('Transactional',
                l.settingsEmailPreferencesTransactionalTitle, true, null,
                icon: KubusGlyph.mail,
                help: l.settingsEmailPreferencesTransactionalSubtitle),
          ],
          _Entry('app', l.settingsAppNotificationsSectionTitle, KubusGlyph.bell,
              group: l.settingsAppNotificationsSectionTitle,
              body: () => Text(l.settingsAppNotificationsSectionSubtitle,
                  style: type.small)),
          _device,
          category(
              'enabled',
              l.settingsInAppNotificationsMasterTitle,
              l.settingsInAppNotificationsMasterSubtitle,
              app.enabled,
              (v) => app.copyWith(enabled: v)),
          category(
              'art',
              l.settingsInAppNotificationsArtTitle,
              l.settingsInAppNotificationsArtSubtitle,
              app.art,
              (v) => app.copyWith(art: v)),
          category(
              'community',
              l.settingsInAppNotificationsCommunityTitle,
              l.settingsInAppNotificationsCommunitySubtitle,
              app.community,
              (v) => app.copyWith(community: v)),
          if (governance)
            category(
                'dao',
                l.settingsInAppNotificationsDaoTitle,
                l.settingsInAppNotificationsDaoSubtitle,
                app.dao,
                (v) => app.copyWith(dao: v)),
          category(
              'artistHub',
              l.settingsInAppNotificationsArtistHubTitle,
              l.settingsInAppNotificationsArtistHubSubtitle,
              app.artistHub,
              (v) => app.copyWith(artistHub: v)),
          category(
              'institutionHub',
              l.settingsInAppNotificationsInstitutionHubTitle,
              l.settingsInAppNotificationsInstitutionHubSubtitle,
              app.institutionHub,
              (v) => app.copyWith(institutionHub: v)),
          category(
              'account',
              l.settingsInAppNotificationsAccountTitle,
              l.settingsInAppNotificationsAccountSubtitle,
              app.account,
              (v) => app.copyWith(account: v)),
          if (promotionsOpen)
            category(
                'promotion',
                l.settingsInAppNotificationsPromotionTitle,
                l.settingsInAppNotificationsPromotionSubtitle,
                app.promotion,
                (v) => app.copyWith(promotion: v)),
        ]);
  }

  /// Whether this device keeps an account or a wallet that a lock can guard.
  bool _keepsAccount(bool signed) =>
      signed ||
      context.read<WalletProvider>().hasWalletIdentity ||
      (context.read<SecurityGateProvider?>()?.hasLocalAccount ?? false);

  List<_Entry> get _deviceLock {
    return _deviceLockEntries();
  }

  List<_Entry> _deviceLockEntries({String? group}) {
    final gate = context.read<SecurityGateProvider?>();
    final generation = _generation;
    return [
      _Entry('setPin', l.settingsSetPinTileTitle, KubusGlyph.key,
          group: group, action: _changing ? null : _showSetPinDialog),
      _toggle('requirePin', l.settingsRequirePinTileTitle,
          _loaded ? _requirePin : null, (v) async {
        await _toggleRequirePin(v);
        return _requirePin == v;
      },
          help: l.settingsRequirePinTileSubtitle,
          icon: KubusGlyph.key,
          toast: false,
          underRow: true),
      if (_hasPin)
        _toggle('biometric', l.settingsBiometricTileTitle, _biometricAuth,
            (v) async {
          await _toggleBiometric(v);
          return _biometricAuth == v;
        },
            help: _biometricsSupported
                ? l.settingsBiometricTileSubtitle
                : l.settingsBiometricUnavailableToast,
            enabled: _biometricsSupported,
            icon: KubusGlyph.fingerprint,
            underRow: true,
            toast: false),
      if (_hasPin && _biometricsSupported && _biometricAuth)
        _toggle('prefer', l.settingsUseBiometricsOnUnlockTitle,
            _useBiometricsOnUnlock, (v) async {
          final saved = await SettingsService.updateStoredSettings(
              (s) => s.copyWith(useBiometricsOnUnlock: v));
          await gate?.reloadSettings();
          if (_stillCurrent(generation)) {
            _applyState(
                () => _useBiometricsOnUnlock = saved.useBiometricsOnUnlock);
          }
          return saved.useBiometricsOnUnlock == v;
        },
            help: l.settingsUseBiometricsOnUnlockSubtitle,
            icon: KubusGlyph.fingerprint,
            underRow: true),
      _Entry('autoLock', l.settingsAutoLockTileTitle, KubusGlyph.time,
          value: _loaded ? _autoLockTimes(l)[_autoLockTime] : null,
          help: !_loaded || _requirePin || _biometricAuth
              ? l.settingsAutoLockNotSignOutHint
              : l.settingsAutoLockNeedsPinHint,
          action: _changing || !_loaded ? null : _showAutoLockDialog),
    ];
  }

  Future<void> _finishSignOutEverywhere({NavigatorState? navigator}) async {
    final target = navigator ?? (mounted ? Navigator.of(context) : null);
    if (target == null || !target.mounted) return;
    final destination = AppConfig.isFeatureEnabled('web3')
        ? const OnboardingFlowScreen()
        : const SignInScreen();
    target.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => destination),
      (route) => false,
    );
  }

  _Entry _security(ProfileProvider profile) {
    final security = context.watch<AccountSecurityProvider?>();
    final passkeys = context.watch<AccountPasskeyProvider?>();
    final sessionReady = security?.hasSessionControls == true;
    // Nothing is shown until the server has said that it has these controls.
    // A first read that failed has said nothing yet: the row offers Retry.
    final sessionRows = sessionReady ||
        security?.readFailed == true &&
            (security!.model == null || security.model!.hasSessionControls);
    final twoFactor = security?.model?.twoFactor;
    return _Entry(
      'security',
      l.settingsPageSecurity,
      KubusGlyph.lock,
      words: 'security sign in varnost prijava',
      key: widget.desktop
          ? const ValueKey('desktop_settings_sidebar_item_3')
          : null,
      items: [
        if (twoFactor != null)
          _twoStepEntry(security!, twoFactor,
              !sessionRows && security.model?.signInNotices == null),
        _Entry('secure', l.authSecureAccountTitle, KubusGlyph.shield,
            group: twoFactor == null ? l.securityHubAccountSignInGroup : null,
            words: 'account račun varnost security',
            help: [
              if (_statusKnown && !_secureAccountHasPassword)
                _secureAccountSubtitle(l),
              if (_emailUnverified) l.authEmailNotVerifiedBadge,
            ].join('\n'),
            action: _changing
                ? null
                : () async {
                    final generation = _generation;
                    await Navigator.of(context).pushNamed('/secure-account');
                    if (mounted && generation == _generation) {
                      await _loadSecureAccountStatus(generation);
                    }
                  }),
        if (AppConfig.enableEmailAuth &&
            profile.accountSignInMethod == AuthSignInMethod.email)
          _Entry('password', l.settingsPasswordResetTileTitle, KubusGlyph.mail,
              key: ValueKey(widget.desktop
                  ? 'desktop_settings_password_reset'
                  : 'settings_password_reset'),
              words: 'password geslo',
              help: l.settingsPasswordResetTileSubtitle,
              action: _changing ? null : _openPasswordResetFlow),
        if (passkeys != null && passkeys.isOffered)
          _Entry('accountPasskeys', l.settingsPagePasskeys, KubusGlyph.key,
              value: null,
              words: 'passkey passkeys ključ ključi sign in prijava',
              body: () => AccountPasskeysSettings(
                  key: ValueKey(
                      'settings_account_passkeys_${passkeys.accountId}'),
                  provider: passkeys)),
        if (sessionRows) _sessionLifetimeEntry(security!),
        // Not beside an answer that was not read; a run under way stays said.
        if (sessionReady && (!security!.readFailed || security.isSigningOut))
          _signOutEverywhereEntry(security, passkeys),
        if (security?.model?.signInNotices != null)
          _signInEmailsEntry(security!, !sessionRows),
        ..._deviceLockEntries(group: l.settingsPageDevice),
      ],
    );
  }

  _Entry _sessionLifetimeEntry(AccountSecurityProvider provider) {
    final sessions = provider.model?.sessions;
    // A failed read shows no earlier length and changes nothing (R69).
    final current = provider.readFailed ? null : sessions?.lifetime;
    final action = provider.hasSessionControls &&
            !provider.readFailed &&
            !_sessionControlsBusy
        ? () => _showSessionLifetimeDialog(provider)
        : null;
    late final _Entry entry;
    entry = _Entry(
      'accountSessionLifetime',
      l.securityHubSignInLengthTitle,
      KubusGlyph.refresh,
      value: switch (current) {
        AccountSessionLifetime.standard => l.securityHubSignInLengthStandard,
        AccountSessionLifetime.oneDay => l.securityHubSignInLength1Day,
        null when provider.isLoading => l.commonLoading,
        null => null,
      },
      help: l.securityHubSignInLengthDescription,
      words: 'sign in sign-in login prijava lifetime duration trajanje',
      action: action,
      body: () => _column([
        if (sessions != null || provider.isLoading || provider.readFailed)
          _row(entry, action, notes: [
            if (!provider.readFailed && (sessions?.standardIsPending ?? false))
              l.securityHubSignInLengthPending(
                  _localDate(sessions!.pendingFrom!)),
          ]),
        // Without an earlier answer the row's own value says Loading.
        if (provider.isLoading) ...[
          if (current != null)
            _underRow([Text(l.commonLoading, style: type.small)])
        ] else if (provider.readFailed || provider.isUnavailable)
          _underRow([
            _failure(l.commonDidNotLoad),
            _button(
                l.commonRetry, provider.isLoading ? null : provider.retryRow),
          ]),
        if (provider.changeFailed && !provider.readFailed)
          _underRow([_failure(l.securityHubAccountSecurityChangeFailed)]),
      ]),
    );
    return entry;
  }

  /// What belongs to a row stands under its name, not under its icon.
  Widget _underRow(List<Widget> children) => Padding(
      padding: const EdgeInsets.only(left: 33), child: _column(children));

  Widget _failure(String text) => KubusProblemLine(text);

  String _localDate(DateTime date) =>
      KubusDateFormat.range(date.toLocal(), null, locale: l.localeName)!;

  _Entry _signOutEverywhereEntry(
      AccountSecurityProvider provider, AccountPasskeyProvider? passkeys) {
    // The provider knows of a run that an earlier screen started.
    final busy = _signOutEverywhereBusy || provider.isSigningOut;
    final action = busy ? null : () => _signOutEverywhere(provider, passkeys);
    late final _Entry entry;
    entry = _Entry(
      'signOutEverywhere',
      l.securityHubSignOutEverywhereAction,
      KubusGlyph.signout,
      words: 'sign out sign-out odjava everywhere povsod',
      action: action,
      body: () => _column([
        _row(entry, action),
        if (busy)
          _underRow([
            Semantics(
                liveRegion: true,
                child: Text(l.securityHubSigningOut, style: type.small))
          ]),
        if (!busy && provider.signOutFailed)
          _underRow([_failure(l.securityHubSignOutEverywhereFailed)]),
      ]),
    );
    return entry;
  }

  Future<void> _signOutEverywhere(AccountSecurityProvider provider,
      AccountPasskeyProvider? passkeys) async {
    if (_signOutEverywhereBusy ||
        provider.isSigningOut ||
        !provider.hasSessionControls) {
      return;
    }
    final l10n = l;
    final generation = _generation;
    // Without the passkey row here, say where passkeys are managed.
    final elsewhere = !(passkeys?.isOffered ?? false);
    final passkeysNote = switch (passkeys?.hasPasskeys) {
      true => elsewhere
          ? l10n.securityHubSignOutEverywherePasskeysNoteElsewhere
          : l10n.securityHubSignOutEverywherePasskeysNote,
      false => null,
      null => elsewhere
          ? l10n.securityHubSignOutEverywherePasskeysUnknownNoteElsewhere
          : l10n.securityHubSignOutEverywherePasskeysUnknownNote,
    };
    final agreed = await showSettingsConfirmation<bool>(
      context,
      (dialogContext) => SettingsConfirmation(
        title: l10n.securityHubSignOutEverywhereConfirmTitle,
        body: [
          l10n.securityHubSignOutEverywhereConfirmBody,
          if (passkeysNote != null) passkeysNote,
        ].join('\n\n'),
        icon: KubusGlyph.signout,
        confirm: l10n.securityHubSignOutEverywhereAction,
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
    );
    if (!mounted || generation != _generation || agreed != true) return;
    final navigator = Navigator.of(context);
    final api = BackendApiService();
    final wallet = context.read<WalletProvider>();
    final profile = context.read<ProfileProvider>();
    final notifications = context.read<NotificationProvider?>();
    final savedItems = context.read<SavedItemsProvider?>();
    // The app's own messenger: it outlives this screen and the way to sign-in.
    final messenger = ScaffoldMessenger.of(context);
    final canLeave = await showRecoveryPhraseDeletionConfirmation(
      context,
      wallet,
    );
    if (!mounted || generation != _generation || !canLeave) return;
    _applyState(() => _signOutEverywhereBusy = true);
    final result = await provider.signOutEverywhere();
    if (result == AccountSecuritySignOutResult.failed ||
        result == AccountSecuritySignOutResult.superseded) {
      // Another account has its own view: an old answer says nothing in it.
      if (mounted && generation == _generation) {
        _applyState(() => _signOutEverywhereBusy = false);
      }
      return;
    }
    try {
      await SettingsService.logout(
        walletProvider: wallet,
        backendApi: api,
        notificationProvider: notifications,
        profileProvider: profile,
        savedItemsProvider: savedItems,
        endBrowserSession: !api.browserCookieBelongsElsewhere,
      );
    } catch (_) {
      try {
        await api.clearAuth();
      } catch (_) {}
      profile.signOut();
      notifications?.reset();
      try {
        await savedItems?.resetForLogout();
      } catch (_) {}
      try {
        await wallet.disconnectWallet(preserveAuthenticatedWallet: false);
      } catch (_) {}
    }
    await _finishSignOutEverywhere(navigator: navigator);
    // Not for a person who has signed in since. The session answers: on a slow
    // network the profile may still be on its way out.
    if (result == AccountSecuritySignOutResult.uncertain &&
        messenger.mounted &&
        !api.hasAuthSession) {
      messenger.showKubusSnackBar(SnackBar(
          content: Text(l10n.securityHubSignedOutHereUnconfirmed),
          duration: const Duration(seconds: 8)));
    }
  }
}
