import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../security/recent_sign_in_sheet.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/account_passkey_provider.dart';
import '../../providers/security_gate_provider.dart';
import '../../services/passkey_protection_service.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_date_format.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_problem_line.dart';
import '../inline_loading.dart';
import '../kubus_snackbar.dart';
import '../settings_confirmation.dart';

class AccountPasskeysSettings extends StatefulWidget {
  const AccountPasskeysSettings({super.key, required this.provider});

  final AccountPasskeyProvider provider;

  @override
  State<AccountPasskeysSettings> createState() =>
      _AccountPasskeysSettingsState();
}

class _AccountPasskeysSettingsState extends State<AccountPasskeysSettings> {
  bool _expanded = false;

  AppLocalizations get _l10n => AppLocalizations.of(context)!;
  KubusFamilyType get _type => KubusFamilyType.of(context);

  Future<void> _add() async {
    final provider = widget.provider;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = _l10n;
    try {
      final ran = await provider.add(
        l10n.walletBackupProtectionDefaultPasskeyName,
        verifyLocal: _verifyLocalAction,
        confirmSignIn: () async =>
            mounted && await showRecentSignInSheet(context),
      );
      if (!mounted || !ran) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubAccountPasskeyAdded)),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (mounted) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(provider.friendlyError(error, l10n))),
          tone: KubusSnackBarTone.error,
        );
      }
    }
  }

  Future<void> _remove(AccountPasskey passkey) async {
    final provider = widget.provider;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = _l10n;
    try {
      final ran = await provider.remove(
        passkey.id,
        confirm: () async {
          final confirmed = await showSettingsConfirmation<bool>(
            context,
            (dialogContext) => SettingsConfirmation(
              title: l10n.securityHubRemoveAccountPasskeyTitle,
              // For every purpose: removal ends sign-in only. Wallet recovery
              // keeps its own record.
              body: l10n.securityHubRemoveAccountPasskeyBody,
              icon: KubusGlyph.warning,
              confirm: l10n.accountPasskeyRemoveAction,
              onConfirm: () => Navigator.of(dialogContext).pop(true),
            ),
          );
          return mounted && confirmed == true;
        },
        verifyLocal: _verifyLocalAction,
      );
      if (!mounted || !ran) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubAccountPasskeyRemoved)),
        tone: KubusSnackBarTone.success,
      );
    } catch (error) {
      if (mounted) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(provider.friendlyError(error, l10n))),
          tone: KubusSnackBarTone.error,
        );
      }
    }
  }

  Future<bool> _verifyLocalAction() async {
    final gate = context.read<SecurityGateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = _l10n;
    final verified = await widget.provider.verifyLocalAction(gate);
    if (!mounted) return false;
    if (!verified) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.securityHubAuthenticationFailed)),
        tone: KubusSnackBarTone.error,
      );
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AccountPasskeyProvider>();
    if (!provider.isOffered) return const SizedBox.shrink();
    final passkeys = provider.passkeys;
    // A failed read stands open whether or not the row was tapped.
    final open = _expanded || provider.readFailed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  const KubusIcon(KubusGlyph.key, size: 20),
                  const SizedBox(width: 13),
                  Expanded(
                    child: LayoutBuilder(builder: (context, box) {
                      final count = provider.isLoading
                          ? _l10n.commonLoading
                          : provider.readFailed
                              ? null
                              : _l10n.securityHubRegisteredCount(
                                  provider.passkeyCount);
                      final stacked = box.maxWidth < 230 ||
                          MediaQuery.textScalerOf(context).scale(17) > 21;
                      final title = KubusFamilyBrandText(
                        _l10n.settingsPagePasskeys,
                        style: _type.body.copyWith(fontWeight: FontWeight.w600),
                      );
                      if (stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            title,
                            if (count != null) Text(count, style: _type.small),
                          ],
                        );
                      }
                      return Row(children: [
                        Expanded(child: title),
                        if (count != null) Text(count, style: _type.small),
                      ]);
                    }),
                  ),
                  const SizedBox(width: 13),
                  KubusIcon(KubusGlyph.chevron,
                      size: 16,
                      quarterTurns: open ? 0 : 3,
                      color: KubusFamilyColors.of(context).secondary),
                ],
              ),
            ),
          ),
        ),
        if (open) ...[
          // What belongs to the row stands under its name, not its icon.
          Padding(
            padding: const EdgeInsets.only(left: 33),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (provider.isLoading)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: InlineLoading(width: 32, height: 32),
                  )
                else if (provider.readFailed) ...[
                  _failure(_l10n.commonDidNotLoad),
                  _action(_l10n.commonRetry, () => unawaited(provider.retry())),
                ] else if (passkeys.isEmpty)
                  Text(_l10n.accountPasskeyNotConfiguredStatus,
                      style: _type.small)
                else
                  for (final passkey in passkeys) _passkeyRow(passkey),
              ],
            ),
          ),
          if (provider.canManage)
            Align(
              alignment: Alignment.centerLeft,
              child: _action(
                _l10n.securityHubAddAccountPasskey,
                _add,
                icon: KubusGlyph.add,
              ),
            ),
        ],
      ],
    );
  }

  /// Ink, on the edge of the column it stands in.
  Widget _action(String label, VoidCallback onPressed, {KubusGlyph? icon}) {
    final colors = KubusFamilyColors.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: TextButton(
        onPressed: widget.provider.isBusy ? null : onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.zero,
          alignment: Alignment.centerLeft,
          shape: const RoundedRectangleBorder(),
          foregroundColor: colors.ink,
          disabledForegroundColor: colors.secondary,
          textStyle: _type.control,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            KubusIcon(icon, size: 20),
            const SizedBox(width: 13),
          ],
          Flexible(child: Text(label)),
        ]),
      ),
    );
  }

  Widget _failure(String message) => KubusProblemLine(message);

  Widget _passkeyRow(AccountPasskey passkey) {
    final label = (passkey.deviceLabel ?? '').trim();
    final createdAt = passkey.createdAt?.toLocal();
    final date = createdAt == null
        ? null
        : KubusDateFormat.range(createdAt, null, locale: _l10n.localeName);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label.isEmpty ? _l10n.securityHubAccountSignInPasskey : label,
          style: _type.body,
        ),
        if (date != null) Text(date, style: _type.small),
      ],
    );
    final remove =
        _action(_l10n.accountPasskeyRemoveAction, () => _remove(passkey));
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: LayoutBuilder(builder: (context, box) {
        final stacked = box.maxWidth < 380 ||
            MediaQuery.textScalerOf(context).scale(17) > 21;
        return stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  details,
                  remove,
                ],
              )
            : Row(children: [Expanded(child: details), remove]);
      }),
    );
  }
}
