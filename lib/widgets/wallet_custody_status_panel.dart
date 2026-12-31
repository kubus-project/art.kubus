import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'common/kubus_whole_words.dart';
import 'kubus_button.dart';

class WalletCustodyStatusPanel extends StatelessWidget {
  const WalletCustodyStatusPanel({
    super.key,
    required this.authority,
    this.onRestoreSigner,
    this.onConnectExternalWallet,
    this.compact = false,
    this.hasOtherInkAction = false,
    this.summary = false,
    this.notice,
  });

  final WalletAuthoritySnapshot authority;
  final VoidCallback? onRestoreSigner;
  final VoidCallback? onConnectExternalWallet;
  final bool compact;
  final bool hasOtherInkAction;

  /// On the wallet's own page signing, the backup copy, the passkey and the
  /// address are already said; only what is said nowhere else stays.
  final bool summary;

  /// What this session cannot do, between the rows and the explanation.
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final roles = KubusColorRoles.of(context);
    // The profile provider owns who is signed in; wallet authority owns the
    // wallet's signing and recovery facts.
    final account = context.watch<ProfileProvider>();
    final narrow = KubusGrid.of(context).isPhone;
    final signerMissing = authority.hasWalletIdentity &&
        authority.signerSource == WalletSignerSource.none &&
        !authority.canRestoreFromEncryptedBackup;
    final showRestoreAction =
        authority.canRestoreFromEncryptedBackup && onRestoreSigner != null;
    final showConnectAction =
        !authority.canTransact && onConnectExternalWallet != null;
    final useRestoreAsPrimary = showRestoreAction && !hasOtherInkAction;
    final useConnectAsPrimary =
        showConnectAction && !showRestoreAction && !hasOtherInkAction;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (summary) ...<Widget>[
          WalletStatusRow(
            label: l10n.walletSecuritySignInMethodLabel,
            value: _signInMethodLabel(l10n, account),
            ruled: true,
          ),
          WalletStatusRow(
            label: l10n.walletSecurityExternalWalletLabel,
            value: _externalWalletLabel(l10n),
            ruled: true,
          ),
        ] else ...<Widget>[
          WalletStatusRow(
            label: l10n.walletSecurityStatusTitle,
            value: _stateLabel(l10n, isSignedIn: !account.isGuest),
            valueColor: authority.recoveryNeeded ? roles.negativeAction : null,
            narrow: narrow,
          ),
          WalletStatusRow(
            label: l10n.walletSecuritySignInMethodLabel,
            value: _signInMethodLabel(l10n, account),
            narrow: narrow,
          ),
          WalletStatusRow(
            label: l10n.walletSecurityWalletAddressLabel,
            value: _walletAddressLabel(l10n),
            narrow: narrow,
          ),
          WalletStatusRow(
            label: l10n.walletSecuritySignerStatusLabel,
            value: _signerStatusLabel(l10n),
            valueColor: _signerValueColor(roles),
            narrow: narrow,
          ),
          // The row above already says that nothing here can sign.
          if (!signerMissing)
            WalletStatusRow(
              label: l10n.walletSecurityLocalSignerLabel,
              value: _localSignerLabel(l10n),
              narrow: narrow,
            ),
          WalletStatusRow(
            label: l10n.walletSecurityExternalWalletLabel,
            value: _externalWalletLabel(l10n),
            narrow: narrow,
          ),
          WalletStatusRow(
            label: l10n.walletSecurityEncryptedBackupLabel,
            value: _encryptedBackupLabel(l10n),
            narrow: narrow,
          ),
          WalletStatusRow(
            label: l10n.walletSecurityPasskeyLabel,
            value: authority.hasPasskeyProtection
                ? l10n.walletSecurityConfigured
                : authority.encryptedBackupStatusKnown
                    ? l10n.walletSecurityNotConfigured
                    : l10n.walletSecurityUnknown,
            narrow: narrow,
          ),
          // The first row already says that recovery is needed.
          if (!authority.recoveryNeeded)
            WalletStatusRow(
              label: l10n.walletSecurityRecoveryNeededLabel,
              value: l10n.walletSecurityRecoveryNotNeededValue,
              narrow: narrow,
              isLast: true,
            ),
        ],
        SizedBox(height: compact && !summary ? KubusSpace.s13 : KubusSpace.s21),
        if (notice != null) ...<Widget>[
          notice!,
          const SizedBox(height: KubusSpace.s21),
        ],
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
              if (showRestoreAction)
                if (useRestoreAsPrimary)
                  KubusButton(
                    form: true,
                    onPressed: onRestoreSigner,
                    label: l10n.walletSecurityRestoreSignerAction,
                  )
                else
                  KubusFlatLink(
                    onPressed: onRestoreSigner,
                    label: l10n.walletSecurityRestoreSignerAction,
                    padding: EdgeInsets.zero,
                  ),
              if (showConnectAction)
                if (useConnectAsPrimary)
                  KubusButton(
                    form: true,
                    onPressed: onConnectExternalWallet,
                    label: l10n.walletSecurityConnectExternalAction,
                  )
                else
                  KubusFlatLink(
                    onPressed: onConnectExternalWallet,
                    label: l10n.walletSecurityConnectExternalAction,
                    padding: EdgeInsets.zero,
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
    if (account.isAccountArriving) return l10n.commonLoading;
    if (account.isAccountUnread) return l10n.commonDidNotLoad;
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
  Color? _signerValueColor(KubusColorRoles roles) {
    if (authority.canTransact) return roles.positiveAction;
    return authority.hasWalletIdentity ? roles.negativeAction : null;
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

/// One fact about the wallet: its name and its value.
class WalletStatusRow extends StatelessWidget {
  const WalletStatusRow({
    super.key,
    required this.label,
    required this.value,
    this.narrow = false,
    this.valueColor,
    this.isLast = false,
    this.ruled = false,
    this.spoken,
    this.trailing,
  });

  final String label;
  final String value;
  final bool narrow;
  final Color? valueColor;
  final bool isLast;

  /// A row of the page's own list, closed by its rule.
  final bool ruled;

  /// Said for the row when its value is shortened.
  final String? spoken;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final valueStyle = type.body.copyWith(
      color: valueColor ?? KubusFamilyColors.of(context).ink,
      fontWeight: FontWeight.w700,
    );
    if (ruled) {
      // The name keeps its words whole, up to a little over half the row; a
      // long value takes the rest, on as many lines as it needs.
      // With large text the value stands under its name.
      final ruledValue =
          valueStyle.copyWith(fontSize: type.smallStrong.fontSize);
      final facts = kubusLargeText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(label, style: type.body),
                _StatusValue(value, style: ruledValue),
              ],
            )
          : LayoutBuilder(
              builder: (context, box) => Row(
                children: <Widget>[
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * 0.56),
                    child: Text(label, style: type.body),
                  ),
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(
                    child: _StatusValue(
                      value,
                      textAlign: TextAlign.end,
                      style: ruledValue,
                    ),
                  ),
                ],
              ),
            );
      return Container(
        constraints: const BoxConstraints(minHeight: KubusSpace.s55),
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: KubusColorRoles.of(context).rule),
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: spoken == null
                  ? facts
                  : Semantics(
                      label: spoken,
                      excludeSemantics: true,
                      child: facts,
                    ),
            ),
            if (trailing != null) ...<Widget>[
              trailing!,
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : KubusSpace.s13),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label, style: type.body),
                const SizedBox(height: KubusSpace.s8),
                _StatusValue(value, style: valueStyle),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(label, style: type.body)),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: _StatusValue(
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

/// A value that keeps an address whole. Only an address longer than the line
/// breaks, and then after its @.
class _StatusValue extends StatelessWidget {
  const _StatusValue(this.value, {required this.style, this.textAlign});

  final String value;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    Text line(String words) => Text(words, textAlign: textAlign, style: style);
    if (!value.contains('@')) return line(value);
    return LayoutBuilder(builder: (context, box) {
      final address = value.split(' ').firstWhere((word) => word.contains('@'));
      final painter = TextPainter(
        text: TextSpan(
          text: address,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final fits = painter.width <= box.maxWidth;
      painter.dispose();
      return line(fits ? value : value.replaceFirst('@', '@\u200B'));
    });
  }
}
