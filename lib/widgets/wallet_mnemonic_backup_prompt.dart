import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../screens/desktop/desktop_shell.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/kubus_family_tokens.dart';
import 'common/kubus_account_watch.dart';
import 'common/kubus_whole_words.dart';
import 'glass_components.dart';

Future<bool> showWalletMnemonicBackupPrompt({
  required BuildContext context,
  required String mnemonic,
  required String address,
}) async {
  final trimmedAddress = address.trim();
  final shortAddress = trimmedAddress.length <= 14
      ? trimmedAddress
      : '${trimmedAddress.substring(0, 8)}...'
          '${trimmedAddress.substring(trimmedAddress.length - 6)}';

  Widget prompt({required bool sheet}) => _MnemonicBackupPrompt(
        mnemonic: mnemonic,
        shortAddress: shortAddress,
        sheet: sheet,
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
class _MnemonicBackupPrompt extends StatefulWidget {
  const _MnemonicBackupPrompt({
    required this.mnemonic,
    required this.shortAddress,
    required this.sheet,
  });

  final String mnemonic;
  final String shortAddress;
  final bool sheet;

  @override
  State<_MnemonicBackupPrompt> createState() => _MnemonicBackupPromptState();
}

class _MnemonicBackupPromptState extends State<_MnemonicBackupPrompt> {
  final TextEditingController _controller = TextEditingController();
  bool _confirmed = false;

  @override
  void dispose() {
    _controller
      ..clear()
      ..dispose();
    super.dispose();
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
              padding: const EdgeInsets.only(top: 6),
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
          child: SelectableText(
            widget.mnemonic,
            style: type.machine.copyWith(fontSize: 17, height: 1.6),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        Text(l10n.connectWalletMnemonicDialogConfirmPrompt,
            style: type.smallStrong),
        const SizedBox(height: KubusSpace.s8),
        TextField(
          controller: _controller,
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
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.connectWalletMnemonicDialogAddressLabel(widget.shortAddress),
          style: type.small,
        ),
      ],
    );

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
      return KubusAlertDialog(
        title: Text(l10n.connectWalletMnemonicDialogTitle),
        content: content,
        actions: [confirm],
      );
    }
    return BackdropGlassSheet(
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
          ],
        ),
      ),
    );
  }
}
