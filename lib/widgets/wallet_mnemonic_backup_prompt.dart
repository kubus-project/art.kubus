import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/secret_clipboard.dart';
import '../screens/desktop/desktop_shell.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/wallet_utils.dart';
import 'common/kubus_kind_square.dart';
import 'common/kubus_account_watch.dart';
import 'common/kubus_flat_link.dart';
import 'kubus_snackbar.dart';
import 'common/kubus_whole_words.dart';
import 'common/kubus_problem_line.dart';
import 'glass_components.dart';
import 'security/secure_screen.dart';
import 'wallet_mnemonic_export_stub.dart'
    if (dart.library.js_interop) 'wallet_mnemonic_export_web.dart';

Future<bool> showWalletMnemonicBackupPrompt({
  required BuildContext context,
  required String mnemonic,
  required String address,
  bool storageFailed = false,
  Future<bool> Function()? onStorageRetry,
}) async {
  final trimmedAddress = address.trim();
  final shortAddress = WalletUtils.shortAddress(trimmedAddress);

  Widget prompt({required bool sheet}) => _MnemonicBackupPrompt(
        mnemonic: mnemonic,
        shortAddress: shortAddress,
        sheet: sheet,
        storageFailed: storageFailed,
        onStorageRetry: onStorageRetry,
      );

  final didConfirm = DesktopBreakpoints.isDesktop(context)
      ? await showKubusDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => prompt(sheet: false),
        )
      : await showAccountModalBottomSheet<bool>(
          context: context,
          useRootNavigator: true,
          useSafeArea: true,
          isScrollControlled: true,
          isDismissible: false,
          enableDrag: false,
          backgroundColor: Colors.transparent,
          barrierColor: Theme.of(context).brightness == Brightness.dark
              ? Color.lerp(Colors.black, KubusFamilyColors.light.ink, .5)!
                  .withValues(alpha: .72)
              : KubusFamilyColors.light.ink.withValues(alpha: .45),
          shape: const RoundedRectangleBorder(),
          builder: (_) => prompt(sheet: true),
        );
  return didConfirm == true;
}

/// Owns the typed phrase: the field stays mounted while the sheet closes, so
/// its controller may only go with this widget.
/// Assistive technology calls Copy and Cut on the field itself, past the menu
/// and the keyboard: these controls refuse both. Paste and selection stay.
TextSelectionControls _pasteOnlyControls() => switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia =>
        _PasteOnlyTouchControls(),
      _ => _PasteOnlyDesktopControls(),
    };

class _PasteOnlyTouchControls extends MaterialTextSelectionControls {
  @override
  bool canCopy(TextSelectionDelegate delegate) => false;

  @override
  bool canCut(TextSelectionDelegate delegate) => false;
}

class _PasteOnlyDesktopControls extends DesktopTextSelectionControls {
  @override
  bool canCopy(TextSelectionDelegate delegate) => false;

  @override
  bool canCut(TextSelectionDelegate delegate) => false;
}

class _MnemonicBackupPrompt extends StatefulWidget {
  const _MnemonicBackupPrompt({
    required this.mnemonic,
    required this.shortAddress,
    required this.sheet,
    required this.storageFailed,
    required this.onStorageRetry,
  });

  final String mnemonic;
  final String shortAddress;
  final bool sheet;
  final bool storageFailed;
  final Future<bool> Function()? onStorageRetry;

  @override
  State<_MnemonicBackupPrompt> createState() => _MnemonicBackupPromptState();
}

class _MnemonicBackupPromptState extends State<_MnemonicBackupPrompt> {
  final TextEditingController _controller = TextEditingController();
  bool _confirmed = false;
  final _focus = FocusNode();
  final _controls = _pasteOnlyControls();
  late final VoidCallback _stopGuard;
  late bool _storageFailed;
  bool _storageRetrying = false;

  @override
  void initState() {
    super.initState();
    _storageFailed = widget.storageFailed;
    _stopGuard = guardMnemonicExport(() => _focus.hasFocus);
  }

  @override
  void dispose() {
    _stopGuard();
    _focus.dispose();
    _controller
      ..clear()
      ..dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final l10n = AppLocalizations.of(context)!;
    var message = l10n.mnemonicRevealCopiedToast;
    try {
      await copySecret(widget.mnemonic, expireOnWeb: true);
    } on SecretNotCopied {
      message = l10n.twoStepClipboardUnavailable;
    } catch (_) {
      message = l10n.mnemonicRevealCopyUnavailableToast;
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showKubusSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _retryStorage() async {
    final retry = widget.onStorageRetry;
    if (_storageRetrying || retry == null) return;
    setState(() => _storageRetrying = true);
    var stored = false;
    try {
      stored = await retry();
    } catch (_) {
      // The failure state below keeps the retry available.
    }
    if (!mounted) return;
    setState(() {
      _storageFailed = !stored;
      _storageRetrying = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final roles = KubusColorRoles.of(context);

    OutlineInputBorder edge(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: color, width: width),
        );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(
                  top: KubusKindSquare.topBeside(context, type.body)),
              child: ColoredBox(
                key: const ValueKey('mnemonic_warning_square'),
                color: roles.warningAction,
                child: const SizedBox.square(dimension: KubusSpace.s13),
              ),
            ),
            const SizedBox(width: KubusSpace.s8),
            Expanded(
              child: Text(l10n.connectWalletMnemonicDialogWarning,
                  style: type.body),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s21),
        Container(
          key: const ValueKey('mnemonic_phrase_box'),
          padding: const EdgeInsets.all(KubusSpace.s13),
          decoration:
              BoxDecoration(border: Border.all(color: colors.ink, width: 2)),
          child: ExcludeFocus(
            child: IgnorePointer(
              child: SelectableText(
                widget.mnemonic,
                enableInteractiveSelection: false,
                style: type.machine.copyWith(fontSize: 17, height: 1.6),
              ),
            ),
          ),
        ),
        if (_storageFailed) ...[
          const SizedBox(height: KubusSpace.s8),
          KubusProblemLine(
            l10n.walletCreationRecoveryPhraseStorageFailed,
            retryLabel:
                _storageRetrying ? l10n.commonLoading : l10n.commonRetry,
            onRetry: _storageRetrying || widget.onStorageRetry == null
                ? null
                : () => unawaited(_retryStorage()),
          ),
        ],
        KubusFlatLink(label: l10n.commonCopy, onPressed: _copy),
        const SizedBox(height: KubusSpace.s21),
        Text(l10n.connectWalletMnemonicDialogConfirmPrompt,
            style: type.smallStrong),
        const SizedBox(height: KubusSpace.s8),
        // Flutter routes both keyboard Copy and Cut through this intent.
        // Leave the editable semantics, selection and paste actions intact.
        Actions(
          actions: <Type, Action<Intent>>{
            CopySelectionTextIntent: CallbackAction<CopySelectionTextIntent>(
              onInvoke: (_) => null,
            ),
          },
          child: TextField(
            contextMenuBuilder: (context, state) =>
                AdaptiveTextSelectionToolbar.buttonItems(
              anchors: state.contextMenuAnchors,
              buttonItems: state.contextMenuButtonItems
                  .where((item) =>
                      item.type == ContextMenuButtonType.paste ||
                      item.type == ContextMenuButtonType.selectAll)
                  .toList(),
            ),
            focusNode: _focus,
            controller: _controller,
            selectionControls: _controls,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            maxLines: 3,
            style: type.body,
            decoration: InputDecoration(
              hintText: l10n.connectWalletMnemonicDialogConfirmHint,
              hintStyle: type.body.copyWith(color: colors.secondary),
              hintMaxLines: 3,
              filled: false,
              border: edge(colors.ink, 2),
              enabledBorder: edge(colors.ink, 2),
              focusedBorder: edge(roles.focus, 2),
            ),
            onChanged: (value) =>
                setState(() => _confirmed = value.trim() == widget.mnemonic),
          ),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.connectWalletMnemonicDialogAddressLabel(widget.shortAddress),
          style: type.small,
        ),
      ],
    );

    void back() => Navigator.of(context).pop(false);
    final confirm = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: colors.ink,
        foregroundColor: colors.ground,
        disabledBackgroundColor: colors.offset,
        disabledForegroundColor: kubusDisabledOnFill(context),
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(
            horizontal: KubusSpace.s21, vertical: KubusSpace.s8),
        shape: const RoundedRectangleBorder(),
        textStyle: type.control,
      ),
      onPressed: _confirmed ? () => Navigator.of(context).pop(true) : null,
      child: Text(l10n.connectWalletMnemonicDialogConfirmButton,
          textAlign: TextAlign.center),
    );

    if (!widget.sheet) {
      // Recovery phrase words stay protected while the prompt is open.
      return SecureScreen(
        active: true,
        child: KubusAlertDialog(
          title: Text(l10n.connectWalletMnemonicDialogTitle),
          content: content,
          actions: [
            TextButton(onPressed: back, child: Text(l10n.commonBack)),
            confirm,
          ],
        ),
      );
    }
    return SecureScreen(
      active: true,
      child: BackdropGlassSheet(
        showHandle: false,
        padding: const EdgeInsets.all(KubusSpace.s21),
        child: Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: KubusWholeWords(
                          child: Text(l10n.connectWalletMnemonicDialogTitle,
                              style: type.subheading),
                        ),
                      ),
                      const SizedBox(height: KubusSpace.s21),
                      content,
                    ],
                  ),
                ),
              ),
              const SizedBox(height: KubusSpace.s21),
              confirm,
              KubusFlatLink(label: l10n.commonBack, onPressed: back),
            ],
          ),
        ),
      ),
    );
  }
}
