import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/common/kubus_kind_square.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/security/secure_screen.dart';
import 'package:flutter/material.dart';

enum _PhraseDeletionChoice { save, cancel, continueWithoutSaving }

/// The wallets this question is open for: a second press does not ask twice.
final Expando<bool> _askingBeforeDeletion = Expando<bool>();

/// The one question before a chosen step deletes the recovery phrase stored on
/// this device, or replaces it with the phrase of [replacedBy]. True at once
/// when its wallet is known to be saved, or when there is none. [onSaveChosen]
/// says that the person went to save the phrase first.
Future<bool> showRecoveryPhraseDeletionConfirmation(
  BuildContext context,
  WalletProvider wallet, {
  String? replacedBy,
  VoidCallback? onSaveChosen,
}) async {
  // The store version holds no phrase and is built without these words.
  if (!AppConfig.web3Enabled) return true;
  if (_askingBeforeDeletion[wallet] == true) return false;
  _askingBeforeDeletion[wallet] = true;
  try {
    final risk =
        await wallet.getCachedMnemonicDeletionRisk(replacedBy: replacedBy);
    if (!context.mounted) return false;
    return !risk.mayBeLost ||
        await _confirmPhraseDeletion(context, risk, onSaveChosen);
  } finally {
    _askingBeforeDeletion[wallet] = null;
  }
}

Future<bool> _confirmPhraseDeletion(
  BuildContext context,
  CachedMnemonicDeletionRisk risk,
  VoidCallback? onSaveChosen,
) async {
  final address = WalletUtils.shortAddress(risk.walletAddress);
  final l10n = AppLocalizations.of(context)!;
  final choice = await showKubusDialog<_PhraseDeletionChoice>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => KubusAlertDialog(
      title: Text(l10n.walletPhraseLossWarningTitle),
      content: Text(address.isEmpty
          ? l10n.walletPhraseLossUnknownBody
          : l10n.walletPhraseLossWarningBody(address)),
      actions: <Widget>[
        TextButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(_PhraseDeletionChoice.save),
          child: Text(l10n.walletPhraseLossSaveAction),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(_PhraseDeletionChoice.cancel),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          style: kubusDestructiveStyle(dialogContext),
          onPressed: () => Navigator.of(dialogContext)
              .pop(_PhraseDeletionChoice.continueWithoutSaving),
          child: Text(l10n.walletPhraseLossContinueAction),
        ),
      ],
    ),
  );
  if (!context.mounted ||
      choice == null ||
      choice == _PhraseDeletionChoice.cancel) {
    return false;
  }
  if (choice == _PhraseDeletionChoice.save) {
    onSaveChosen?.call();
    final navigator = Navigator.of(context, rootNavigator: true);
    await navigator.push<void>(
      MaterialPageRoute<void>(builder: (_) => const MnemonicRevealScreen()),
    );
    return false;
  }

  final confirmed = await showKubusDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => KubusAlertDialog(
      title: Text(l10n.walletPhraseLossConfirmTitle),
      content: Text(l10n.walletPhraseLossConfirmBody),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          style: kubusDestructiveStyle(dialogContext),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.walletPhraseLossDeleteAction),
        ),
      ],
    ),
  );
  return context.mounted && confirmed == true;
}

enum WalletRecoveryFallbackChoice {
  passkey,
  recoveryPassword,
  recoveryPhrase,
  readOnly,
}

/// Asks for the wallet backup password.
///
/// The controllers deliberately belong to a [StatefulWidget] rather than to
/// this function. Disposing them in a `finally` after `await showKubusDialog`
/// looks equivalent but is not: the future completes when the route is
/// *popped*, while the dialog is still running its exit animation with the
/// fields — and their controllers — still mounted. That produced a real
/// "A TextEditingController was used after being disposed" on device. A
/// `State.dispose()` runs only once the widget is genuinely gone from the
/// tree, which is exactly the lifetime these controllers need.
Future<String?> showWalletBackupPasswordPrompt({
  required BuildContext context,
  required String title,
  required String description,
  bool confirm = false,
  String? actionLabel,
  Future<bool> Function(String password)? verifyPassword,
  String? incorrectPasswordMessage,
}) {
  return showKubusDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _WalletBackupPasswordDialog(
      title: title,
      description: description,
      confirm: confirm,
      actionLabel: actionLabel,
      verifyPassword: verifyPassword,
      incorrectPasswordMessage: incorrectPasswordMessage,
    ),
  );
}

class _WalletBackupPasswordDialog extends StatefulWidget {
  const _WalletBackupPasswordDialog({
    required this.title,
    required this.description,
    required this.confirm,
    this.verifyPassword,
    this.incorrectPasswordMessage,
    this.actionLabel,
  });

  final String title;
  final String description;
  final bool confirm;
  final Future<bool> Function(String password)? verifyPassword;
  final String? incorrectPasswordMessage;
  final String? actionLabel;

  @override
  State<_WalletBackupPasswordDialog> createState() =>
      _WalletBackupPasswordDialogState();
}

class _WalletBackupPasswordDialogState
    extends State<_WalletBackupPasswordDialog> {
  final TextEditingController _firstController = TextEditingController();
  final TextEditingController _secondController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;
  bool _submitFailed = false;

  @override
  void dispose() {
    _firstController.clear();
    _secondController.clear();
    _firstController.dispose();
    _secondController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return KubusAlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.description,
              style: KubusFamilyType.of(context).body,
            ),
            const SizedBox(height: KubusSpacing.md),
            TextFormField(
              controller: _firstController,
              enabled: !_isSubmitting,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: widget.confirm
                    ? l10n.walletBackupRecoveryPasswordLabel
                    : l10n.commonPassword,
              ),
              validator: (value) {
                final password = (value ?? '').trim();
                if (password.length < 8) {
                  return l10n.walletBackupPasswordTooShortError;
                }
                return null;
              },
            ),
            if (widget.confirm) ...<Widget>[
              const SizedBox(height: KubusSpacing.sm + KubusSpacing.xs),
              TextFormField(
                controller: _secondController,
                enabled: !_isSubmitting,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.commonConfirmPassword,
                ),
                validator: (value) {
                  if ((value ?? '') != _firstController.text) {
                    return l10n.walletBackupPasswordsMismatchError;
                  }
                  return null;
                },
              ),
            ],
            if (_submitFailed && widget.incorrectPasswordMessage != null) ...[
              const SizedBox(height: KubusSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.only(
                        top: KubusKindSquare.topBeside(
                          context,
                          KubusFamilyType.of(context).body,
                        ),
                      ),
                      child: ColoredBox(
                        color: KubusColorRoles.of(context).destructive,
                        child: const SizedBox.square(dimension: 13),
                      ),
                    ),
                    const SizedBox(width: KubusSpacing.sm),
                    Expanded(
                      child: Text(
                        widget.incorrectPasswordMessage!,
                        style: KubusFamilyType.of(context).body,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSubmitting
              ? null
              : () {
                  setState(() => _submitFailed = false);
                  _formKey.currentState?.reset();
                  _firstController.clear();
                  _secondController.clear();
                  Navigator.of(context).pop();
                },
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _isSubmitting
              ? null
              : () async {
                  if (!(_formKey.currentState?.validate() ?? false)) {
                    return;
                  }
                  final password = _firstController.text.trim();
                  final verifyPassword = widget.verifyPassword;
                  if (verifyPassword != null) {
                    setState(() {
                      _isSubmitting = true;
                      _submitFailed = false;
                    });
                    var accepted = false;
                    try {
                      accepted = await verifyPassword(password);
                    } catch (_) {
                      accepted = false;
                    }
                    if (!mounted || !context.mounted) return;
                    if (!accepted) {
                      setState(() {
                        _isSubmitting = false;
                        _submitFailed = true;
                      });
                      return;
                    }
                  }
                  _formKey.currentState?.reset();
                  _firstController.clear();
                  _secondController.clear();
                  Navigator.of(context).pop(password);
                },
          child: Text(widget.actionLabel ?? l10n.commonContinue),
        ),
      ],
    );
  }
}

Future<WalletRecoveryFallbackChoice?> showWalletRecoveryFallbackChoicePrompt({
  required BuildContext context,
  required String title,
  required String description,
  bool showRecoveryPassword = true,
  bool showRecoveryPhrase = true,
  bool showReadOnly = true,
  bool showPasskey = false,
}) {
  return showKubusDialog<WalletRecoveryFallbackChoice>(
    context: context,
    builder: (dialogContext) {
      final l10n = AppLocalizations.of(dialogContext)!;

      Widget choiceButton({
        required Widget child,
        required VoidCallback onPressed,
        required bool primary,
      }) {
        final button = primary
            ? FilledButton(onPressed: onPressed, child: child)
            : OutlinedButton(onPressed: onPressed, child: child);
        return SizedBox(width: double.infinity, child: button);
      }

      final choices = <Widget>[
        if (showPasskey)
          choiceButton(
            primary: true,
            onPressed: () => Navigator.of(dialogContext)
                .pop(WalletRecoveryFallbackChoice.passkey),
            child: Text(l10n.walletRecoveryUsePasskeyAction,
                textAlign: TextAlign.center),
          ),
        if (showRecoveryPassword)
          choiceButton(
            primary: !showPasskey,
            onPressed: () => Navigator.of(dialogContext)
                .pop(WalletRecoveryFallbackChoice.recoveryPassword),
            child: Text(l10n.walletRecoveryUsePasswordAction,
                textAlign: TextAlign.center),
          ),
        if (showRecoveryPhrase)
          choiceButton(
            primary: !showRecoveryPassword,
            onPressed: () => Navigator.of(dialogContext)
                .pop(WalletRecoveryFallbackChoice.recoveryPhrase),
            child: Text(l10n.walletRecoveryImportPhraseAction,
                textAlign: TextAlign.center),
          ),
        if (showReadOnly)
          SizedBox(
            width: double.infinity,
            child: TextButton(
              // A text action on its own: blue and underlined (R64).
              style: TextButton.styleFrom(
                foregroundColor: KubusFamilyColors.of(dialogContext).active,
                minimumSize: const Size(44, 44),
                shape: const RoundedRectangleBorder(),
                textStyle: KubusFamilyType.of(dialogContext).control.copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor:
                        KubusFamilyColors.of(dialogContext).active),
              ),
              onPressed: () => Navigator.of(dialogContext)
                  .pop(WalletRecoveryFallbackChoice.readOnly),
              child: Text(l10n.walletRecoveryContinueReadOnlyAction,
                  textAlign: TextAlign.center),
            ),
          ),
      ];

      return KubusAlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              description,
              style: KubusFamilyType.of(dialogContext).body,
            ),
            const SizedBox(height: KubusSpacing.sm),
            Text(
              l10n.walletRecoveryReadOnlyDescription,
              style: KubusFamilyType.of(dialogContext).body,
            ),
            if (showRecoveryPhrase) ...<Widget>[
              const SizedBox(height: KubusSpacing.sm),
              Text(
                l10n.walletRecoveryPhraseMustMatchDescription,
                style: KubusFamilyType.of(dialogContext).body,
              ),
            ],
            const SizedBox(height: KubusSpacing.md),
            ...choices.expand(
              (choice) => <Widget>[
                choice,
                const SizedBox(height: KubusSpacing.sm),
              ],
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonCancel),
          ),
        ],
      );
    },
  );
}

/// Asks for a recovery phrase. Controller lifetime is owned by the dialog
/// widget for the reason documented on [showWalletBackupPasswordPrompt].
Future<String?> showWalletRecoveryPhraseImportPrompt({
  required BuildContext context,
}) {
  return showKubusDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => const _WalletRecoveryPhraseDialog(),
  );
}

class _WalletRecoveryPhraseDialog extends StatefulWidget {
  const _WalletRecoveryPhraseDialog();

  @override
  State<_WalletRecoveryPhraseDialog> createState() =>
      _WalletRecoveryPhraseDialogState();
}

class _WalletRecoveryPhraseDialogState
    extends State<_WalletRecoveryPhraseDialog> {
  final TextEditingController _controller = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.clear();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // Recovery phrase fields stay protected while the import dialog is open.
    return SecureScreen(
      active: true,
      child: KubusAlertDialog(
        title: Text(l10n.walletRecoveryImportPhraseAction),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.walletRecoveryPhraseMustMatchDescription,
                style: KubusFamilyType.of(context).body,
              ),
              const SizedBox(height: KubusSpacing.md),
              TextFormField(
                controller: _controller,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: l10n.walletRecoveryPhraseLabel,
                  hintText: l10n.connectWalletImportHint,
                ),
                validator: (value) {
                  final normalized = WalletUtils.normalizeRecoveryPhrase(
                    value ?? '',
                  );
                  if (normalized.isEmpty) {
                    return l10n.connectWalletImportEmptyMnemonicError;
                  }
                  final words = WalletUtils.recoveryPhraseWordCount(normalized);
                  if (!WalletUtils.recoveryPhraseWordCounts.contains(words)) {
                    return l10n
                        .connectWalletImportInvalidMnemonicWordCountError(
                      words,
                    );
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              _formKey.currentState?.reset();
              _controller.clear();
              Navigator.of(context).pop();
            },
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () {
              if (!(_formKey.currentState?.validate() ?? false)) {
                return;
              }
              final mnemonic =
                  WalletUtils.normalizeRecoveryPhrase(_controller.text);
              _formKey.currentState?.reset();
              _controller.clear();
              Navigator.of(context).pop(mnemonic);
            },
            child: Text(l10n.walletRecoveryImportPhraseAction),
          ),
        ],
      ),
    );
  }
}

/// Asks for a single line of backup metadata. Controller lifetime is owned by
/// the dialog widget for the reason documented on
/// [showWalletBackupPasswordPrompt].
Future<String?> showWalletBackupTextPrompt({
  required BuildContext context,
  required String title,
  required String label,
  required String description,
  String? initialValue,
  String? actionLabel,
}) {
  return showKubusDialog<String>(
    context: context,
    builder: (dialogContext) => _WalletBackupTextDialog(
      title: title,
      label: label,
      description: description,
      initialValue: initialValue,
      actionLabel: actionLabel,
    ),
  );
}

class _WalletBackupTextDialog extends StatefulWidget {
  const _WalletBackupTextDialog({
    required this.title,
    required this.label,
    required this.description,
    this.initialValue,
    this.actionLabel,
  });

  final String title;
  final String label;
  final String description;
  final String? initialValue;
  final String? actionLabel;

  @override
  State<_WalletBackupTextDialog> createState() =>
      _WalletBackupTextDialogState();
}

class _WalletBackupTextDialogState extends State<_WalletBackupTextDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue ?? '');
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return KubusAlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.description,
              style: KubusFamilyType.of(context).body,
            ),
            const SizedBox(height: KubusSpacing.md),
            TextFormField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: widget.label,
              ),
              validator: (value) {
                final trimmed = (value ?? '').trim();
                if (trimmed.isEmpty) {
                  return l10n.walletBackupPromptRequiredError(widget.label);
                }
                if (trimmed.length > 120) {
                  return l10n.walletBackupPromptTooLongError(widget.label);
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) {
              return;
            }
            Navigator.of(context).pop(_controller.text.trim());
          },
          child: Text(widget.actionLabel ?? l10n.commonSave),
        ),
      ],
    );
  }
}
