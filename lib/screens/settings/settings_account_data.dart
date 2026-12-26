part of '../settings_screen.dart';

/// The rows of the one Settings page that the account security answer brings:
/// new sign-in emails and activity history.
extension _AccountData on _SettingsScreenState {
  _Entry _signInEmailsEntry(
      AccountSecurityProvider provider, bool showReadFailure) {
    final notices = provider.model!.signInNotices!;
    // A failed read shows no switch with an earlier value (R69).
    final unread = provider.readFailed || provider.noticesReadFailed;
    final available = notices.available;
    final active = available && !_noticesBusy && !unread && !provider.isLoading;
    final generation = _generation;
    Future<void> change(bool enabled) async {
      if (generation != _generation || _noticesBusy) return;
      _applyState(() => _noticesBusy = true);
      try {
        await provider.setSignInNotices(enabled);
      } finally {
        if (mounted && generation == _generation) {
          _applyState(() => _noticesBusy = false);
        }
      }
    }

    return _Entry(
      'signInEmails',
      l.securityHubSignInEmailsTitle,
      KubusGlyph.mail,
      words: 'email e-pošta sign in prijava device naprava',
      body: () => _underRow([
        if (unread)
          Text(l.securityHubSignInEmailsTitle, style: _rowStyle)
        else
          SettingsCheck(
            key: const Key('settings_switch_signInEmails'),
            title: l.securityHubSignInEmailsTitle,
            help: [
              l.securityHubSignInEmailsDescription,
              if (!available)
                l.securityHubSignInEmailsUnavailable
              else if (notices.stopsAt != null)
                l.securityHubSignInEmailsStopsAt(_localDate(notices.stopsAt!)),
            ].join('\n'),
            value: available && notices.enabled,
            onChanged: active ? change : null,
          ),
        if (_noticesBusy)
          Semantics(
              liveRegion: true,
              child: Text(l.settingsPreferenceSaving, style: type.small)),
        if (provider.noticesChangeFailed && !unread)
          _failure(l.securityHubAccountSecurityChangeFailed),
        // The session row says a failed read where it stands; a change of
        // this row that could not be read back is said here.
        if (provider.noticesReadFailed ||
            showReadFailure && provider.readFailed) ...[
          _failure(l.commonDidNotLoad),
          _button(l.commonRetry, provider.isLoading ? null : provider.retryRow),
        ],
      ]),
    );
  }

  String _retentionLabel(int? days) => switch (days) {
        730 => l.settingsActivityHistory2Years,
        365 => l.settingsActivityHistory1Year,
        180 => l.settingsActivityHistory6Months,
        90 => l.settingsActivityHistory3Months,
        _ => l.settingsActivityHistoryKeep,
      };

  _Entry _activityHistoryEntry(AccountSecurityProvider provider) {
    final retention = provider.model!.activityRetention!;
    // A failed read shows no earlier value and changes nothing (R69).
    final unread = provider.readFailed || provider.retentionReadFailed;
    final action = !_retentionBusy && !unread && !provider.isLoading
        ? () => unawaited(_showActivityHistoryDialog(provider))
        : null;
    late final _Entry entry;
    entry = _Entry(
      'activityHistory',
      l.settingsActivityHistoryTitle,
      KubusGlyph.time,
      value: unread ? null : _retentionLabel(retention.days),
      help: l.settingsActivityHistorySubtitle,
      words: 'activity history dejavnost zgodovina ogledi',
      group: l.settingsActivityHistoryGroup,
      action: action,
      body: () => _column([
        _row(entry, action, notes: [
          if (!unread &&
              retention.days != null &&
              retention.effectiveFrom != null)
            l.settingsActivityHistoryStartsAt(
                _localDate(retention.effectiveFrom!)),
        ]),
        if (_retentionBusy)
          _underRow([
            Semantics(
                liveRegion: true,
                child: Text(l.settingsPreferenceSaving, style: type.small))
          ]),
        if (provider.retentionChangeFailed && !unread)
          _underRow([
            _failure(provider.retentionLimited
                ? l.settingsActivityHistoryTooMany
                : l.settingsPreferenceUpdateFailedToast)
          ]),
        if (unread)
          _underRow([
            _failure(l.commonDidNotLoad),
            // Never `retry`: it drops the last answer, and this row with it.
            _button(
                l.commonRetry, provider.isLoading ? null : provider.retryRow),
          ]),
      ]),
    );
    return entry;
  }

  /// [saysFailure]: no other row of the page says that the read failed.
  _Entry _twoStepEntry(AccountSecurityProvider provider,
      AccountTwoFactor twoStep, bool saysFailure) {
    // A failed read shows the name alone: nothing earlier, nothing to press.
    final unread = provider.readFailed;
    final current = !provider.readFailed && !provider.isLoading;
    final enabled = twoStep.enabled;
    final recovery = twoStep.recovery;
    final generation = _generation;
    Future<void> open(Widget page) async {
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => page));
      if (mounted && generation == _generation) await provider.reread();
    }

    final codesWork = twoStep.authenticatorAvailable;
    final setUp = current && !enabled && twoStep.eligible == true && codesWork
        ? () => unawaited(open(const TwoStepSetupScreen()))
        : null;
    final reason = switch (twoStep.ineligible) {
      TwoFactorIneligible.noVerifiedEmail => l.securityHubTwoStepNeedsEmail,
      TwoFactorIneligible.noPassword => l.securityHubTwoStepNeedsPassword,
      TwoFactorIneligible.passwordTooNew when twoStep.eligibleAt != null =>
        l.securityHubTwoStepPasswordTooNew(_localDate(twoStep.eligibleAt!)),
      _ => null,
    };
    final cooldownAt =
        enabled && twoStep.ineligible == TwoFactorIneligible.passwordTooNew
            ? twoStep.eligibleAt
            : null;
    final cooldown = cooldownAt == null
        ? null
        : l.securityHubTwoStepPasswordCooldown(
            KubusDateFormat.dateTime(cooldownAt, locale: l.localeName));
    final resetDelay =
        enabled && recovery == null && twoStep.resetDelayHours != null
            ? l.securityHubTwoStepRecoveryResetDelay(twoStep.resetDelayHours!)
            : null;
    final addSignIn = !enabled &&
        (twoStep.ineligible == TwoFactorIneligible.noVerifiedEmail ||
            twoStep.ineligible == TwoFactorIneligible.noPassword);
    final confirmedAt = twoStep.confirmedAt;
    final remaining = twoStep.recoveryCodesRemaining;
    // What the server did not say is left out.
    final description = !enabled
        ? l.securityHubTwoStepDescriptionOff
        : confirmedAt != null && remaining != null
            ? l.securityHubTwoStepDescriptionOn(
                remaining, _localDate(confirmedAt))
            : [
                confirmedAt == null
                    ? l.securityHubTwoStepOn
                    : l.securityHubTwoStepOnSince(_localDate(confirmedAt)),
                if (remaining != null) l.securityHubTwoStepCodesLeft(remaining),
              ].join(' ');
    late final _Entry entry;
    entry = _Entry(
      'twoStep',
      l.securityHubTwoStepTitle,
      KubusGlyph.phone,
      value: unread
          ? null
          : enabled
              ? l.commonOn
              : l.commonOff,
      group: l.securityHubAccountSignInGroup,
      help: unread
          ? null
          : [
              description,
              if (!enabled && reason != null) reason,
              if (cooldown != null) cooldown,
              if (resetDelay != null) resetDelay,
              if (!codesWork) l.twoStepUnavailable,
            ].join('\n'),
      words: 'two factor 2fa authenticator code koda koraka varnost',
      action: setUp,
      body: () => _column([
        _row(entry, setUp),
        if (unread && saysFailure)
          _underRow([
            _failure(l.commonDidNotLoad),
            _button(
                l.commonRetry, provider.isLoading ? null : provider.retryRow),
          ]),
        if (!unread)
          _underRow([
            if (enabled && recovery != null) ...[
              _failure(
                  l.twoStepRecoveryBanner(_localDate(recovery.availableAt))),
              const SizedBox(height: 13),
              _button(
                  l.twoStepRecoveryCancelAction,
                  current && !_resetCancelBusy
                      ? () => unawaited(_cancelTwoStepReset(provider))
                      : null,
                  key: const Key('two_step_cancel_reset'),
                  solid: true),
              if (_resetCancelFailed)
                _failure(l.securityHubAccountSecurityChangeFailed),
            ],
            if (addSignIn)
              _button(l.twoStepAddPasswordAction, () async {
                await Navigator.of(context).pushNamed('/secure-account');
                if (mounted && generation == _generation) {
                  await provider.reread();
                }
              }),
            if (enabled) ...[
              // New codes take a code from the authenticator.
              if (codesWork)
                _linkRow(
                    l.securityHubTwoStepRecoveryCodesAction,
                    current
                        ? () => unawaited(open(const TwoStepManageScreen(
                            task: TwoStepTask.newCodes)))
                        : null,
                    key: const Key('two_step_new_codes')),
              _linkRow(
                  l.securityHubTwoStepTurnOffAction,
                  current
                      ? () => unawaited(open(TwoStepManageScreen(
                          task: TwoStepTask.turnOff,
                          recoveryOnly: !codesWork,
                          eligibleAt: cooldownAt)))
                      : null,
                  key: const Key('two_step_turn_off')),
            ],
          ]),
      ]),
    );
    return entry;
  }

  Future<void> _cancelTwoStepReset(AccountSecurityProvider provider) async {
    if (_resetCancelBusy) return;
    final generation = _generation;
    _applyState(() {
      _resetCancelBusy = true;
      _resetCancelFailed = false;
    });
    var failed = false;
    try {
      await BackendApiService().cancelTwoFactorRecovery();
    } on BackendApiRequestException catch (error) {
      // Nothing waiting any more is what was wanted.
      failed = error.apiCode != 'TWO_FACTOR_RECOVERY_NONE';
    } catch (_) {
      failed = true;
    }
    if (!mounted || generation != _generation) return;
    await provider.reread();
    if (mounted && generation == _generation) {
      _applyState(() {
        _resetCancelBusy = false;
        _resetCancelFailed = failed;
      });
    }
  }

  Future<void> _showActivityHistoryDialog(
      AccountSecurityProvider provider) async {
    final retention = provider.model?.activityRetention;
    if (_retentionBusy || retention == null) return;
    final generation = _generation;
    final l10n = l;
    // 0 stands for keeping everything: no answer at all closes the card.
    final selected = retention.days ?? 0;
    final chosen = await _accountDialog<int>(
      context: context,
      builder: (dialogContext) => SettingsChoice<int>(
        title: l10n.settingsActivityHistoryTitle,
        selected: selected,
        onSelect: (value) => Navigator.of(dialogContext).pop(value),
        options: [
          for (final days in [0, ...AccountActivityRetention.options])
            SettingsChoiceOption(days, _retentionLabel(days)),
        ],
        notes: [
          l10n.settingsActivityHistoryCovers,
          l10n.settingsActivityHistoryNotCovers,
          l10n.settingsActivityHistoryCountsNote,
          l10n.settingsActivityHistoryBackups,
          // Only a confirmed email gets the mail.
          [
            l10n.settingsActivityHistoryDelayNote,
            if (_verified) l10n.settingsActivityHistoryMailNote,
          ].join(' '),
          if (retention.lastAppliedAt != null)
            l10n.settingsActivityHistoryLastCleaned(
                _localDate(retention.lastAppliedAt!)),
        ],
      ),
    );
    if (!mounted || generation != _generation || chosen == null) return;
    // Compared with what holds now: another device may have changed it while
    // the card was open.
    final now = provider.model?.activityRetention;
    if (now == null) return;
    final current = now.days ?? 0;
    if (chosen == current) return;
    if (chosen != 0 && (current == 0 || chosen < current)) {
      final agreed = await showSettingsConfirmation<bool>(
        context,
        (dialogContext) => SettingsConfirmation(
          title: l10n.settingsActivityHistoryConfirmTitle(switch (chosen) {
            90 => 'm3',
            180 => 'm6',
            365 => 'y1',
            _ => 'y2',
          }),
          // Every shorter choice waits 24 hours on the server.
          body: l10n.settingsActivityHistoryConfirmDelayBody,
          confirm: l10n.settingsActivityHistoryConfirmAction,
          onConfirm: () => Navigator.of(dialogContext).pop(true),
        ),
      );
      if (!mounted || generation != _generation || agreed != true) return;
    }
    _applyState(() => _retentionBusy = true);
    try {
      await provider.setActivityRetention(chosen == 0 ? null : chosen);
    } finally {
      if (mounted && generation == _generation) {
        _applyState(() => _retentionBusy = false);
      }
    }
  }
}
