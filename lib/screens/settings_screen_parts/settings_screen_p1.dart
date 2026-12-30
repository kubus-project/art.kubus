part of '../settings_screen.dart';

extension _SettingsScreenStatePart1 on _SettingsScreenState {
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

  String _getCapabilityDisplayName(
    AppLocalizations l10n,
    PlatformCapability capability,
  ) {
    switch (capability) {
      case PlatformCapability.camera:
        return l10n.settingsCapabilityCamera;
      case PlatformCapability.ar:
        return l10n.settingsCapabilityAr;
      case PlatformCapability.nfc:
        return l10n.settingsCapabilityNfc;
      case PlatformCapability.gps:
        return l10n.settingsCapabilityGps;
      case PlatformCapability.biometrics:
        return l10n.settingsCapabilityBiometrics;
      case PlatformCapability.notifications:
        return l10n.settingsCapabilityNotifications;
      case PlatformCapability.fileSystem:
        return l10n.settingsCapabilityFileSystem;
      case PlatformCapability.bluetooth:
        return l10n.settingsCapabilityBluetooth;
      case PlatformCapability.vibration:
        return l10n.settingsCapabilityVibration;
      case PlatformCapability.orientation:
        return l10n.settingsCapabilityOrientation;
      case PlatformCapability.background:
        return l10n.settingsCapabilityBackground;
    }
  }

  Widget _diagnostics() {
    final platform = context.watch<PlatformProvider?>();
    return _column([
      if (platform != null) ...[
        Text(l.settingsRunningOnPlatform(
            platform.currentPlatform.toString().split('.').last)),
        _heading(l.settingsAvailableFeaturesLabel),
        for (final entry in platform.capabilities.entries)
          Text(
              '${_getCapabilityDisplayName(l, entry.key)} · ${entry.value ? l.commonOn : l.commonOff}'),
      ],
      const SettingsDeveloperSection(),
    ]);
  }

  void _showDisconnectConfirmation() {
    final l10n = AppLocalizations.of(context)!;
    final errorColor = KubusColorRoles.of(context).destructive;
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

    _accountDialog(
      context: context,
      builder: (dialogContext) {
        dialogRoute = ModalRoute.of(dialogContext);
        dialogNavigator = Navigator.of(dialogContext);
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => PopScope(
            canPop: !isDisconnecting,
            child: KubusAlertDialog(
// Part of signing out: it stays while the account leaves.
              closesWithAccount: false,
              size: KubusDialogSize.compact,
              backgroundColor: Theme.of(dialogContext).colorScheme.surface,
              shape: const RoundedRectangleBorder(),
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
                      // The line would say "Loading" beside this.
                      child: const ExcludeSemantics(
                        child: InlineLoading(
                          height: 2,
                          borderRadius: BorderRadius.all(Radius.circular(2)),
                        ),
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
                          final messenger = ScaffoldMessenger.of(context);
                          final walletProvider = Provider.of<WalletProvider>(
                            context,
                            listen: false,
                          );
                          final canDisconnect =
                              await showRecoveryPhraseDeletionConfirmation(
                            context,
                            walletProvider,
                          );
                          if (!canDisconnect ||
                              !mounted ||
                              !dialogContext.mounted) {
                            return;
                          }
                          setDialogState(() => isDisconnecting = true);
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
                  style: kubusDestructiveStyle(context),
                  child: Text(l10n.desktopSettingsDisconnectButton),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
