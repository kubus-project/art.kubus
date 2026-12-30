import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_flat_link.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../services/secret_clipboard.dart';

/// The recovery codes, shown once. Copy or share them, then say they are saved.
/// Leaving without that is possible, after a question.
class TwoStepCodesView extends StatefulWidget {
  const TwoStepCodesView({
    super.key,
    required this.codes,
    required this.onDone,
    this.share,
  });

  final List<String> codes;
  final VoidCallback onDone;

  /// Replaced in tests; the platform's share sheet otherwise.
  final Future<void> Function(String text)? share;

  @override
  State<TwoStepCodesView> createState() => TwoStepCodesViewState();
}

class TwoStepCodesViewState extends State<TwoStepCodesView> {
  bool _taken = false;
  bool _saved = false;

  String get _text => widget.codes.join('\n');

  Future<void> _copy() async {
    try {
      await copySecret(_text);
    } on SecretNotCopied {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
          content:
              Text(AppLocalizations.of(context)!.twoStepClipboardUnavailable)));
      return;
    }
    if (!mounted) return;
    setState(() => _taken = true);
    ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.twoStepKeyCopied)));
  }

  Future<void> _share() async {
    try {
      final share = widget.share;
      if (share != null) {
        await share(_text);
      } else {
        await SharePlus.instance.share(ShareParams(text: _text));
      }
      if (mounted) setState(() => _taken = true);
    } catch (_) {
      // No share sheet here: copying still works.
    }
  }

  /// Back or Done: the codes will not be shown again.
  Future<void> leave() async {
    if (_saved) return widget.onDone();
    final l = AppLocalizations.of(context)!;
    final leave = await showKubusDialog<bool>(
      context: context,
      builder: (context) => KubusAlertDialog(
        title: Text(l.twoStepRecoveryCodesLeaveTitle),
        content: Text(l.twoStepRecoveryCodesLeaveBody),
        actions: [
          KubusFlatLink(
            label: l.commonCancel,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          FilledButton(
            child: Text(l.twoStepRecoveryCodesLeaveAction),
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (leave == true && mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
            header: true,
            child: Text(l.twoStepRecoveryCodesTitle, style: type.subheading)),
        const SizedBox(height: KubusSpace.s13),
        Text(l.twoStepRecoveryCodesBody, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        // Large text makes the whole block smaller: a code never breaks.
        // Not selectable: the system's copy would skip the protected clipboard.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            _text,
            key: const ValueKey('two_step_recovery_codes'),
            softWrap: false,
            style: type.subheading
                .copyWith(fontFamily: type.numeral.fontFamily, height: 1.8),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          form: true,
          variant: KubusButtonVariant.secondary,
          label: l.twoStepRecoveryCodesCopyAll,
          isFullWidth: true,
          onPressed: _copy,
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(secretClipboardNote(l), style: KubusFamilyType.of(context).small),
        const SizedBox(height: KubusSpace.s8),
        KubusButton(
          form: true,
          variant: KubusButtonVariant.secondary,
          label: l.twoStepRecoveryCodesShare,
          isFullWidth: true,
          onPressed: _share,
        ),
        const SizedBox(height: KubusSpace.s13),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(l.twoStepRecoveryCodesSaved, style: type.body),
          value: _saved,
          onChanged: _taken
              ? (value) => setState(() => _saved = value ?? false)
              : null,
        ),
        const SizedBox(height: KubusSpace.s13),
        KubusButton(
          form: true,
          label: l.commonDone,
          isFullWidth: true,
          onPressed: leave,
        ),
      ],
    );
  }
}
