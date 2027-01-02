part of '../settings_screen.dart';

extension _SettingsScreenStatePart4 on _SettingsScreenState {
  void _openPasswordResetFlow() {
    final initialEmail =
        _secureAccountEmail ?? context.read<ProfileProvider>().accountEmail;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ForgotPasswordScreen(initialEmail: initialEmail),
      ),
    );
  }

  Future<void> _leave(bool reset) async {
    final wallet = context.read<WalletProvider>();
    final profile = context.read<ProfileProvider>();
    final notifications = context.read<NotificationProvider>();
    final saved = context.read<SavedItemsProvider?>();
    final messenger = ScaffoldMessenger.of(context);
    final api = BackendApiService();
    final key = api.authAccountKey;
    var busy = false;
    await showSettingsConfirmation<void>(
        context,
        (ctx) => StatefulBuilder(builder: (ctx, update) {
              final route = ModalRoute.of(ctx)!;
              void close() {
                if (route.isActive) route.navigator!.removeRoute(route);
              }

              return SettingsConfirmation(
                  title: reset
                      ? l.settingsResetAppDialogTitle
                      : l.settingsLogoutDialogTitle,
                  body: busy
                      ? l.settingsPreferenceSaving
                      : reset
                          ? l.settingsResetAppDialogBody
                          : wallet.hasWalletIdentity
                              ? l.settingsLogoutDialogBody
                              : l.settingsLogoutDialogBodyAccountOnly,
                  icon: reset ? KubusGlyph.refresh : KubusGlyph.signout,
                  confirm: reset
                      ? l.settingsResetAppTileTitle
                      : l.settingsLogoutTileTitle,
                  busy: busy,
                  onConfirm: () async {
                    bool accountHeld() =>
                        !api.hasPendingAccountSwitch &&
                        api.authAccountKey == key;
                    if (busy || !accountHeld()) return;
                    final canLeave =
                        await showRecoveryPhraseDeletionConfirmation(
                      context,
                      wallet,
                    );
                    if (!canLeave ||
                        !mounted ||
                        !ctx.mounted ||
                        busy ||
                        !accountHeld()) {
                      return;
                    }
                    update(() => busy = true);
                    try {
                      final revoked = reset
                          ? await SettingsService.resetApp(
                              walletProvider: wallet,
                              backendApi: api,
                              notificationProvider: notifications,
                              profileProvider: profile)
                          : await SettingsService.logout(
                              walletProvider: wallet,
                              backendApi: api,
                              notificationProvider: notifications,
                              profileProvider: profile,
                              savedItemsProvider: saved);
                      if (!mounted || !ctx.mounted) return;
                      close();
                      if (reset || !revoked) {
                        messenger.showKubusSnackBar(SnackBar(
                            content: Text(reset
                                ? revoked
                                    ? l.settingsAppResetSuccessToast
                                    : l.settingsAppResetSessionPendingToast
                                : l.settingsBrowserLogoutPending)));
                      }
                      _restartToOnboarding();
                    } catch (_) {
                      if (!mounted || !ctx.mounted) return;
                      close();
                      messenger.showKubusSnackBar(
                          SnackBar(content: Text(l.commonActionFailedToast)));
                    }
                  });
            }),
        dismissible: false);
  }

  Future<void> _clearCache() async {
    final agreed = await showSettingsConfirmation<bool>(
        context,
        (ctx) => SettingsConfirmation(
            account: false,
            title: l.settingsPageCacheQ,
            body: l.settingsPageCacheA,
            confirm: l.settingsPageClear,
            onConfirm: () => Navigator.pop(ctx, true)));
    if (agreed != true || !mounted) return;
    try {
      await clearTemporaryArtworkImages();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(content: Text(l.commonActionFailedToast)));
      }
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showKubusSnackBar(SnackBar(content: Text(l.commonDone)));
    }
  }
}
