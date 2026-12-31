import 'package:flutter/material.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/common/kubus_stock_icon.dart';
import '../../widgets/forms/kubus_form.dart' show kubusPressedFieldPadding;

class ExhibitionFormField extends StatelessWidget {
  const ExhibitionFormField(
      {super.key,
      required this.label,
      this.controller,
      this.onTap,
      this.value,
      this.onClear,
      this.multiline = false,
      this.enabled = true,
      this.onChanged,
      this.clearLabel,
      this.semanticValue});
  final String label;
  final TextEditingController? controller;
  final VoidCallback? onTap, onClear;
  final String? value, clearLabel, semanticValue;
  final bool multiline, enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = KubusTypography.content(
        fontSize: 17, height: 21 / 17, color: scheme.onSurface);
    final border = OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: scheme.onSurface, width: 2));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label,
          style: KubusTypography.content(
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w800,
              color: scheme.onSurfaceVariant)),
      const SizedBox(height: 8),
      if (controller != null)
        Semantics(
            label: label,
            child: TextField(
                controller: controller,
                enabled: enabled,
                onChanged: onChanged,
                style: style,
                minLines: multiline ? 3 : 1,
                maxLines: multiline ? null : 1,
                keyboardType:
                    multiline ? TextInputType.multiline : TextInputType.text,
                decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    constraints: BoxConstraints(minHeight: multiline ? 96 : 48),
                    contentPadding: EdgeInsets.symmetric(
                        horizontal: 13, vertical: multiline ? 16.5 : 13.5),
                    enabledBorder: border,
                    disabledBorder: border,
                    border: border,
                    focusedBorder: border.copyWith(
                        borderSide:
                            BorderSide(width: 2, color: scheme.primary)))))
      else
        Semantics(
            button: true,
            label: label,
            value: semanticValue ?? value,
            child: InkWell(
                onTap: enabled ? onTap : null,
                child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                        border: Border.all(width: 2, color: scheme.onSurface)),
                    padding: const EdgeInsetsDirectional.only(
                        start: kubusPressedFieldPadding),
                    child: Row(children: [
                      Expanded(child: Text(value ?? '', style: style)),
                      if (onClear != null)
                        IconButton(
                            onPressed: enabled ? onClear : null,
                            tooltip: clearLabel,
                            style: IconButton.styleFrom(
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap),
                            icon: const KubusStockIcon(Icons.close, size: 18),
                            constraints: const BoxConstraints.tightFor(
                                width: 44, height: 44)),
                    ])))),
    ]);
  }
}
