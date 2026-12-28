import 'package:art_kubus/l10n/app_localizations.dart';

enum AuthWalletEntryOption {
  walletConnect,
  createNewWallet,
  linkExistingWallet,
}

extension AuthWalletEntryOptionX on AuthWalletEntryOption {
  int get initialStep {
    switch (this) {
      case AuthWalletEntryOption.walletConnect:
        return 3;
      case AuthWalletEntryOption.createNewWallet:
        return 2;
      case AuthWalletEntryOption.linkExistingWallet:
        return 1;
    }
  }

  String get routeName {
    switch (this) {
      case AuthWalletEntryOption.walletConnect:
        return '/connect-wallet/walletconnect';
      case AuthWalletEntryOption.createNewWallet:
        return '/connect-wallet/create';
      case AuthWalletEntryOption.linkExistingWallet:
        return '/connect-wallet/link';
    }
  }

  bool get isAdvanced => this != AuthWalletEntryOption.walletConnect;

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
