import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/services/contextual_auth_gate.dart';
import 'package:art_kubus/features/web3/web3_entry_gate.dart';
import 'package:art_kubus/utils/wallet_presentation_state.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/common/kubus_account_watch.dart';
import '../widgets/kubus_snackbar.dart';

/// The wallet this account acts with: the profile's, else the device's.
String actingWalletAddress(BuildContext context, {bool listen = false}) =>
    WalletUtils.coalesce(
      walletAddress: Provider.of<ProfileProvider>(context, listen: listen)
          .currentUser
          ?.walletAddress,
      wallet: Provider.of<WalletProvider?>(context, listen: listen)
              ?.currentWalletAddress ??
          '',
    );

enum WalletSignerActionBlock {
  signInRequired,
  walletRequired,
  signerRequired,
}

class WalletSessionAccessSnapshot {
  const WalletSessionAccessSnapshot({
    required this.isSignedIn,
    required this.hasWalletIdentity,
    required this.hasSigner,
    required this.authorityState,
    this.linkagePending = false,
  });

  factory WalletSessionAccessSnapshot.fromProviders({
    required ProfileProvider profileProvider,
    required WalletProvider walletProvider,
  }) {
    final authority = walletProvider.authority;
    return WalletSessionAccessSnapshot(
      // The session decides, not the profile that is still being read or could
      // not be read (N354): a ready signer must never be refused in silence.
      isSignedIn: !profileProvider.isGuest,
      hasWalletIdentity: authority.hasWalletIdentity,
      hasSigner: authority.canTransact,
      authorityState: authority.state,

      linkagePending:
          WalletPresentationStateResolver.linkagePendingFor(walletProvider),
    );
  }

  final bool isSignedIn;
  final bool hasWalletIdentity;
  final bool hasSigner;
  final WalletAuthorityState authorityState;

  /// True while the account's wallet linkage is still settling. Until it does,
  /// the absence of a wallet is unknown and must not be presented as final.
  final bool linkagePending;

  bool get canTransact => hasWalletIdentity && hasSigner;

  WalletSignerActionBlock? signerActionBlock() {
    if (!isSignedIn) {
      return WalletSignerActionBlock.signInRequired;
    }
    if (!hasWalletIdentity) {
      return WalletSignerActionBlock.walletRequired;
    }
    if (!hasSigner) {
      return WalletSignerActionBlock.signerRequired;
    }
    return null;
  }

  String accountStatusLabel(AppLocalizations l10n) {
    return isSignedIn
        ? l10n.walletSessionAccountSignedIn
        : l10n.walletSessionAccountSignedOut;
  }

  String walletStatusLabel(AppLocalizations l10n) {
    if (!hasWalletIdentity) return l10n.settingsWalletConnectionNotConnected;
    return canTransact
        ? l10n.settingsWalletConnectionConnected
        : l10n.settingsWalletConnectionViewOnly;
  }

  String signerStatusLabel(AppLocalizations l10n) {
    if (!hasWalletIdentity) {
      return l10n.commonNotAvailableShort;
    }
    return canTransact
        ? l10n.walletSessionSignerReady
        : l10n.walletSessionSignerMissing;
  }

  String settingsStatusSummary(AppLocalizations l10n) {
    return l10n.walletSessionStatusSummary(
      accountStatusLabel(l10n),
      walletStatusLabel(l10n),
      signerStatusLabel(l10n),
    );
  }

  String blockMessage(
    AppLocalizations l10n,
    WalletSignerActionBlock block,
  ) {
    switch (block) {
      case WalletSignerActionBlock.signInRequired:
        return l10n.walletActionSignInRequiredToast;
      case WalletSignerActionBlock.walletRequired:
        if (linkagePending) {
          return l10n.settingsBackupStatusChecking;
        }
        if (isSignedIn && authorityState == WalletAuthorityState.noWallet) {
          return l10n.walletActionAccountShellNeedsWalletToast;
        }
        return l10n.walletActionConnectWalletRequiredToast;
      case WalletSignerActionBlock.signerRequired:
        switch (authorityState) {
          case WalletAuthorityState.encryptedBackupAvailableSignerMissing:
            return l10n.walletActionEncryptedBackupRestoreToast;
          case WalletAuthorityState.recoveryNeeded:
            return l10n.walletActionRecoveryNeededToast;
          case WalletAuthorityState.walletReadOnly:
            return l10n.walletActionReadOnlyReconnectToast;
          case WalletAuthorityState.localSignerReady:
          case WalletAuthorityState.externalWalletReady:
          case WalletAuthorityState.noWallet:
            return l10n.walletReconnectManualRequiredToast;
        }
    }
  }
}

class WalletActionGuard {
  static Future<bool> ensureGovernanceAccess({
    required BuildContext context,
    required ProfileProvider profileProvider,
    required WalletProvider walletProvider,
  }) async {
    final canProceed = await ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
      returnRoute: '/governance',
    );
    if (!context.mounted || !canProceed) return false;
    if (!await ensureAccountWallet(
      context: context,
      walletProvider: walletProvider,
      returnRoute: '/governance',
    )) {
      return false;
    }
    return context.mounted;
  }

  /// "Connect external wallet" opens the external wallets. Without a wallet
  /// the account needs one first.
  static void connectExternal({
    required BuildContext context,
    required WalletProvider walletProvider,
  }) {
    if (walletProvider.hasWalletIdentity) {
      return openConnectWallet(context, external: true);
    }
    unawaited(ensureSignerAccess(
      context: context,
      profileProvider: context.read<ProfileProvider>(),
      walletProvider: walletProvider,
    ));
  }

  /// For an action signed in the account's name: the wallet on this device must
  /// be the account's own. Without a linked wallet the link step opens; with
  /// another one a sentence says so. An answer that cannot be had passes, since
  /// the signature itself asks again.
  static Future<bool> ensureAccountWallet({
    required BuildContext context,
    required WalletProvider walletProvider,
    required String returnRoute,
  }) async {
    final sameAccount = kubusSameAccount(context);
    final own = await walletProvider.readAccountWallet();
    if (!context.mounted || !sameAccount()) return false;
    if (own == null ||
        WalletUtils.equals(own, walletProvider.currentWalletAddress)) {
      return true;
    }
    final l10n = AppLocalizations.of(context)!;
    if (own.isEmpty) {
      return const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.commonContinue,
        returnRoute: returnRoute,
        requirements: ProtectedActionRequirements.wallet,
      );
    }
    ScaffoldMessenger.maybeOf(context)?.showKubusSnackBar(
      SnackBar(content: Text(l10n.walletActionOtherWalletToast)),
      tone: KubusSnackBarTone.warning,
    );
    return false;
  }

  /// [returnRoute] should name the screen the caller actually wants restored
  /// after wallet capability acquisition — e.g. a marketplace listing, a DAO
  /// proposal, or a settings section — not a generic wallet landing page.
  /// Callers in nested/unnamed routes (desktop shell tabs, modal sheets)
  /// cannot rely on `ModalRoute.of(context)?.settings.name`, so this is
  /// preferred over that fallback whenever the caller knows its destination.
  static Future<bool> ensureSignerAccess({
    required BuildContext context,
    required ProfileProvider profileProvider,
    required WalletProvider walletProvider,
    String? returnRoute,
  }) async {
    if (!Web3EntryGate.enabled) {
      if (!profileProvider.isGuest) return true;
      final route = (returnRoute ?? '').trim().isNotEmpty
          ? returnRoute!.trim()
          : (ModalRoute.of(context)?.settings.name ?? '/main');
      final safeRoute =
          PendingActionIntent.isSafeInternalRoute(route) ? route : '/main';
      await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: AppLocalizations.of(context)!.commonContinue,
        returnRoute: safeRoute,
        requirements: ProtectedActionRequirements.accountOnly,
      );
      return false;
    }

    final access = WalletSessionAccessSnapshot.fromProviders(
      profileProvider: profileProvider,
      walletProvider: walletProvider,
    );
    final block = access.signerActionBlock();
    if (block == null) {
      return true;
    }

    if (block == WalletSignerActionBlock.walletRequired &&
        access.linkagePending) {
      // The account's wallet is still being linked. Starting a connect flow
      // now would set up a second wallet for an account that may already have
      // one, so report the unsettled state and stop here.
      final l10n = AppLocalizations.of(context);
      if (l10n != null) {
        ScaffoldMessenger.maybeOf(context)?.showKubusSnackBar(
          SnackBar(content: Text(access.blockMessage(l10n, block))),
        );
      }
      return false;
    }

    if (block == WalletSignerActionBlock.signerRequired) {
      await WalletReconnectAction.reconnect(context, walletProvider);
      return walletProvider.canTransact;
    }

    // Missing account/wallet capability is acquisition, not signer recovery.
    // It enters the same contextual account flow as the rest of the app. The
    // attempted financial operation is intentionally not captured, so it must
    // be explicitly started again after setup.
    final explicitRoute = (returnRoute ?? '').trim();
    final modalRoute = ModalRoute.of(context)?.settings.name ?? '';
    final resolvedRoute = explicitRoute.isNotEmpty
        ? explicitRoute
        : (modalRoute.isNotEmpty
            ? modalRoute
            : (Web3EntryGate.enabled ? '/wallet' : '/main'));
    final safeRoute = PendingActionIntent.isSafeInternalRoute(resolvedRoute)
        ? resolvedRoute
        : (Web3EntryGate.enabled ? '/wallet' : '/main');
    await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: AppLocalizations.of(context)!.commonContinue,
      returnRoute: safeRoute,
      requirements: ProtectedActionRequirements.wallet,
    );
    return false;
  }
}
