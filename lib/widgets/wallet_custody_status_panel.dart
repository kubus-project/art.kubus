import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'common/kubus_icon.dart';

class WalletCustodyStatusPanel extends StatelessWidget {
  const WalletCustodyStatusPanel({
    super.key,
    required this.authority,
    this.onRestoreSigner,
    this.onConnectExternalWallet,
    this.compact = false,
  });

  final WalletAuthoritySnapshot authority;
  final VoidCallback? onRestoreSigner;
  final VoidCallback? onConnectExternalWallet;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    // The profile provider owns who is signed in; wallet authority owns the
    // wallet's signing and recovery facts.
    final account = context.watch<ProfileProvider>();
    final narrow = KubusGrid.of(context).isPhone;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _WalletStatusRow(
          label: l10n.walletSecurityStatusTitle,
          value: _stateLabel(l10n, isSignedIn: account.isSignedIn),
          narrow: narrow,
        ),
        _WalletStatusRow(
          label: l10n.walletSecuritySignInMethodLabel,
          value: _signInMethodLabel(l10n, account),
          narrow: narrow,
        ),
        _WalletStatusRow(
          label: l10n.walletSecurityWalletAddressLabel,
          value: _walletAddressLabel(l10n),
          narrow: narrow,
        ),
        _WalletStatusRow(
          label: l10n.walletSecuritySignerStatusLabel,
          value: _signerStatusLabel(l10n),
          valueColor: _signerValueColor(Theme.of(context).colorScheme),
          narrow: narrow,
        ),
        _WalletStatusRow(
          label: l10n.walletSecurityLocalSignerLabel,
          value: _localSignerLabel(l10n),
          narrow: narrow,
        ),
        _WalletStatusRow(
          label: l10n.walletSecurityExternalWalletLabel,
          value: _externalWalletLabel(l10n),
          narrow: narrow,
        ),
        _WalletStatusRow(
          label: l10n.walletSecurityEncryptedBackupLabel,
          value: _encryptedBackupLabel(l10n),
          narrow: narrow,
        ),
        _WalletStatusRow(
          label: l10n.walletSecurityPasskeyLabel,
          value: authority.hasPasskeyProtection
              ? l10n.walletSecurityConfigured
              : authority.encryptedBackupStatusKnown
                  ? l10n.walletSecurityNotConfigured
                  : l10n.walletSecurityUnknown,
          narrow: narrow,
        ),
        if (authority.recoveryNeeded)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const KubusIcon(KubusGlyph.warning),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: Text(
                    '${l10n.walletSessionStateRecoveryNeeded}.',
                    style: type.body,
                  ),
                ),
              ],
            ),
          )
        else
          _WalletStatusRow(
            label: l10n.walletSecurityRecoveryNeededLabel,
            value: l10n.walletSecurityRecoveryNotNeededValue,
            narrow: narrow,
            isLast: true,
          ),
        SizedBox(height: compact ? KubusSpace.s13 : KubusSpace.s21),
        Text(
          l10n.walletSecurityBackendBackupClarifier,
          style: type.body,
        ),
        if (_showActions) ...<Widget>[
          const SizedBox(height: KubusSpace.s21),
          Wrap(
            spacing: KubusSpace.s13,
            runSpacing: KubusSpace.s13,
            children: <Widget>[
              if (authority.canRestoreFromEncryptedBackup &&
                  onRestoreSigner != null)
                FilledButton(
                  onPressed: onRestoreSigner,
                  child: Text(l10n.walletSecurityRestoreSignerAction),
                ),
              if (!authority.canTransact && onConnectExternalWallet != null)
                OutlinedButton(
                  onPressed: onConnectExternalWallet,
                  child: Text(l10n.walletSecurityConnectExternalAction),
                ),
            ],
          ),
        ],
      ],
    );
  }

  bool get _showActions =>
      (authority.canRestoreFromEncryptedBackup && onRestoreSigner != null) ||
      (!authority.canTransact && onConnectExternalWallet != null);

  String _stateLabel(AppLocalizations l10n, {required bool isSignedIn}) {
    switch (authority.state) {
      case WalletAuthorityState.noWallet:
        return isSignedIn
            ? l10n.walletSessionStateAccountShellOnly
            : l10n.walletSessionAccountSignedOut;
      case WalletAuthorityState.walletReadOnly:
        return l10n.walletSessionStateWalletReadOnly;
      case WalletAuthorityState.localSignerReady:
        return l10n.walletSessionStateLocalSignerReady;
      case WalletAuthorityState.externalWalletReady:
        return l10n.walletSessionStateExternalWalletReady;
      case WalletAuthorityState.encryptedBackupAvailableSignerMissing:
        return l10n.walletSessionStateEncryptedBackupAvailable;
      case WalletAuthorityState.recoveryNeeded:
        return l10n.walletSessionStateRecoveryNeeded;
    }
  }

  String _signInMethodLabel(AppLocalizations l10n, ProfileProvider account) {
    if (!account.isSignedIn) {
      return l10n.walletSecuritySignedOutMethod;
    }
    final email = account.accountEmail?.trim() ?? '';
    switch (account.accountSignInMethod) {
      case AuthSignInMethod.email:
        return email.isNotEmpty
            ? l10n.walletSecuritySignInMethodEmailWithAddress(email)
            : l10n.walletSecuritySignInMethodEmail;
      case AuthSignInMethod.google:
        return email.isNotEmpty
            ? l10n.walletSecuritySignInMethodGoogleWithAddress(email)
            : l10n.walletSecuritySignInMethodGoogle;
      case AuthSignInMethod.wallet:
        return l10n.walletSecuritySignInMethodWallet;
      case AuthSignInMethod.passkey:
        return l10n.authContinueWithPasskey;
      case AuthSignInMethod.unknown:
        return l10n.walletSecuritySignInMethodUnknown;
    }
  }

  String _walletAddressLabel(AppLocalizations l10n) {
    final address = (authority.walletAddress ?? '').trim();
    if (address.isEmpty) {
      return l10n.walletSecurityNotAvailable;
    }
    if (address.length <= 16) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 6)}';
  }

  /// A walletless account has no wallet to sign for. That is a neutral state
  /// (#437), not an access failure: only a wallet identity without signing
  /// access is shown as an error.
  Color? _signerValueColor(ColorScheme scheme) {
    if (authority.canTransact) return scheme.tertiary;
    return authority.hasWalletIdentity ? scheme.error : null;
  }

  String _localSignerLabel(AppLocalizations l10n) {
    if (authority.hasLocalSigner) {
      return l10n.walletSecurityLocalSignerReadyValue;
    }
    if (!authority.hasWalletIdentity) return l10n.walletSecurityNotAvailable;
    return l10n.walletSecurityLocalSignerMissingValue;
  }

  String _signerStatusLabel(AppLocalizations l10n) {
    if (!authority.hasWalletIdentity) return l10n.settingsNoWalletConnected;
    switch (authority.signerSource) {
      case WalletSignerSource.local:
        return l10n.walletSecuritySignerLocalReadyValue;
      case WalletSignerSource.external:
        return l10n.walletSecuritySignerExternalReadyValue;
      case WalletSignerSource.none:
        if (authority.canRestoreFromEncryptedBackup) {
          return l10n.walletSecuritySignerRestoreAvailableValue;
        }
        return l10n.walletSecuritySignerMissingValue;
    }
  }

  String _externalWalletLabel(AppLocalizations l10n) {
    if (!authority.hasExternalSigner) {
      return l10n.walletSecurityDisconnected;
    }
    final name = (authority.externalWalletName ?? '').trim();
    if (name.isEmpty) {
      return l10n.walletSecurityConnected;
    }
    return l10n.walletSecurityExternalWalletConnectedValue(name);
  }

  String _encryptedBackupLabel(AppLocalizations l10n) {
    if (authority.hasEncryptedBackup) {
      return l10n.walletSecurityAvailable;
    }
    if (!authority.encryptedBackupStatusKnown) {
      return l10n.walletSecurityUnknown;
    }
    return l10n.walletSecurityUnavailable;
  }
}

class _WalletStatusRow extends StatelessWidget {
  const _WalletStatusRow({
    required this.label,
    required this.value,
    required this.narrow,
    this.valueColor,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool narrow;
  final Color? valueColor;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final valueStyle = type.body.copyWith(
      color: valueColor ?? KubusFamilyColors.of(context).ink,
      fontWeight: FontWeight.w700,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : KubusSpace.s13),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label, style: type.body),
                const SizedBox(height: KubusSpace.s8),
                Text(value, style: valueStyle),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(label, style: type.body)),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: valueStyle,
                  ),
                ),
              ],
            ),
    );
  }
}
