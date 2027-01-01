import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';

Future<String?> showCommunityPlaceNameDialog(
  BuildContext context, {
  required String title,
  required String hintText,
  required String initialValue,
}) =>
    showKubusDialog<String>(
      context: context,
      builder: (context) => CommunityPlaceNameDialog(
        title: title,
        hintText: hintText,
        initialValue: initialValue,
      ),
    );

class CommunityPlaceNameDialog extends StatefulWidget {
  const CommunityPlaceNameDialog({
    super.key,
    required this.title,
    required this.hintText,
    required this.initialValue,
  });

  final String title;
  final String hintText;
  final String initialValue;

  @override
  State<CommunityPlaceNameDialog> createState() =>
      _CommunityPlaceNameDialogState();
}

class _CommunityPlaceNameDialogState extends State<CommunityPlaceNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final nameIsEmpty = _controller.text.trim().isEmpty;
    return KubusAlertDialog(
      title: Text(widget.title),
      // The title above is the field's name: said with it, not written twice.
      content: Semantics(
        label: widget.title,
        child: TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: widget.hintText,
            helperText: nameIsEmpty ? l10n.communityPlaceNameWriteHint : null,
            helperStyle: KubusFamilyType.of(context).small,
          ),
          style: KubusFamilyType.of(context).body,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: nameIsEmpty ? null : _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
