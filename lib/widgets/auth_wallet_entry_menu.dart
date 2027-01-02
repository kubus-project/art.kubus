import 'package:art_kubus/l10n/app_localizations.dart';

enum AuthWalletEntryOption {
  walletConnect,
  createNewWallet,
  linkExistingWallet,
}

extension AuthWalletEntryOptionX on AuthWalletEntryOption {
  String label(AppLocalizations l10n) {
    switch (this) {
      case AuthWalletEntryOption.walletConnect:
        return l10n.connectWalletOptionWalletConnectTitle;
      case AuthWalletEntryOption.createNewWallet:
        return l10n.connectWalletCreateTitle;
      case AuthWalletEntryOption.linkExistingWallet:
        return l10n.connectWalletLinkExistingTitle;
    }
  }

  String description(AppLocalizations l10n) {
    switch (this) {
      case AuthWalletEntryOption.walletConnect:
        return l10n.connectWalletOptionWalletConnectDescription;
      case AuthWalletEntryOption.createNewWallet:
        return l10n.connectWalletCreateDescription;
      case AuthWalletEntryOption.linkExistingWallet:
        return l10n.connectWalletImportDescription;
    }
  }
}
