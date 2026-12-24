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
      Key? key,
      String words = '',
      bool toast = true,
      String? resolved}) {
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
    return _Entry(
        name, title, name == 'effects' ? KubusGlyph.eye : KubusGlyph.check,
        value: resolved,
        words: words,
        help: help,
        group: group,
        body: () => _feedback(
            id,
            active ? () => change(_failed[id]! as bool) : null,
            SettingsCheck(
                key: key ?? ValueKey('settings_switch_$name'),
                title: title,
                help: help,
                value: value,
                onChanged: active ? change : null)));
  }

  _Entry _privacy(ProfileProvider profile) {
    final key = BackendApiService().authAccountKey;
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
                body: () => _column([
                      const SizedBox(height: 21),
                      _heading(l.settingsEmailPreferencesSectionTitle),
                      Text(
                          wallet
                              ? l.settingsEmailPreferencesTransactionalNote
                              : l.settingsStoreSecurityNote,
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
                body: () => _column([
                      _heading(l.settingsEmailGroupEssential),
                      Text(
                          wallet
                              ? l.settingsEmailGroupEssentialNote
                              : l.settingsStoreEssentialNote,
                          style: type.small)
                    ])),
            _toggle(
                'CriticalAccountSecurity',
                l.settingsEmailPreferencesCriticalAccountSecurityTitle,
                true,
                null,
                help:
                    l.settingsEmailPreferencesCriticalAccountSecuritySubtitle),
            if (wallet)
              _toggle(
                  'CriticalWalletSecurity',
                  l.settingsEmailPreferencesCriticalWalletSecurityTitle,
                  true,
                  null,
                  help:
                      l.settingsEmailPreferencesCriticalWalletSecuritySubtitle),
            _toggle('Transactional',
                l.settingsEmailPreferencesTransactionalTitle, true, null,
                help: l.settingsEmailPreferencesTransactionalSubtitle),
          ],
          _Entry('app', l.settingsAppNotificationsSectionTitle, KubusGlyph.bell,
              body: () => _column([
                    _heading(l.settingsAppNotificationsSectionTitle),
                    Text(l.settingsAppNotificationsSectionSubtitle,
                        style: type.small)
                  ])),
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
    final gate = context.read<SecurityGateProvider?>();
    final generation = _generation;
    return [
      _Entry('setPin', l.settingsSetPinTileTitle, KubusGlyph.key,
          action: _changing ? null : _showSetPinDialog),
      _toggle('requirePin', l.settingsRequirePinTileTitle,
          _loaded ? _requirePin : null, (v) async {
        await _toggleRequirePin(v);
        return _requirePin == v;
      }, help: l.settingsRequirePinTileSubtitle, toast: false),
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
        }, help: l.settingsUseBiometricsOnUnlockSubtitle),
      _Entry('autoLock', l.settingsAutoLockTileTitle, KubusGlyph.time,
          action: _changing || !_loaded ? null : _showAutoLockDialog),
    ];
  }

  _Entry _security(ProfileProvider profile) {
    return _Entry('security', l.settingsPageSecurity, KubusGlyph.lock,
        words: 'security sign in varnost prijava',
        key: widget.desktop
            ? const ValueKey('desktop_settings_sidebar_item_3')
            : null,
        items: [
          _Entry('secure', l.authSecureAccountTitle, KubusGlyph.shield,
              body: () => _column([
                    _button(
                        l.authSecureAccountTitle,
                        _changing
                            ? null
                            : () async {
                                final generation = _generation;
                                await Navigator.of(context)
                                    .pushNamed('/secure-account');
                                if (mounted && generation == _generation) {
                                  await _loadSecureAccountStatus(generation);
                                }
                              },
                        icon: KubusGlyph.shield),
                    if (_statusKnown && !_secureAccountHasPassword)
                      Text(_secureAccountSubtitle(l), style: type.small),
                    if (_emailUnverified)
                      Text(l.authEmailNotVerifiedBadge, style: type.small),
                  ])),
          if (AppConfig.enableEmailAuth &&
              profile.accountSignInMethod == AuthSignInMethod.email)
            _Entry(
                'password', l.settingsPasswordResetTileTitle, KubusGlyph.mail,
                words: 'password geslo',
                body: () => _column([
                      _button(l.settingsPasswordResetTileTitle,
                          _changing ? null : _openPasswordResetFlow,
                          key: ValueKey(widget.desktop
                              ? 'desktop_settings_password_reset'
                              : 'settings_password_reset')),
                      Text(l.settingsPasswordResetTileSubtitle,
                          style: type.small)
                    ])),
          ..._deviceLock,
        ]);
  }
}
