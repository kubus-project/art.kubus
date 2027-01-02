import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_check_square.dart';
import 'kubus_family_brand.dart';

/// A named choice with its square, in Settings and in forms.
/// One focus target for both the label and the square. No state is announced
/// while the server's answer is unknown.
class SettingsCheck extends StatelessWidget {
  const SettingsCheck(
      {super.key,
      required this.title,
      required this.value,
      required this.onChanged,
      this.help,
      this.showTitle = true,
      this.swatch});
  final bool? value;
  final String title;
  final String? help;
  final bool showTitle;
  final Color? swatch;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final tap =
        onChanged == null || value == null ? null : () => onChanged!(!value!);
    return Semantics(
        container: true,
        toggled: value,
        enabled: tap != null,
        onTap: tap,
        label: [title, if (help != null) help!].join(', '),
        excludeSemantics: true,
        child: InkWell(
            onTap: tap,
            child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  if (swatch != null) ...[
                    ColoredBox(
                        color: swatch!,
                        child: const SizedBox.square(dimension: 24)),
                    const SizedBox(width: 13)
                  ],
                  Expanded(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        if (showTitle)
                          KubusFamilyBrandText(title,
                              style: type.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: tap == null
                                      ? colors.secondary
                                      : colors.ink)),
                        if (help != null)
                          KubusFamilyBrandText(help!,
                              // Alone, it is the row's own name: a pale one
                              // belongs to a switch nobody can press.
                              style: showTitle
                                  ? type.small
                                  : type.body.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: tap == null
                                          ? colors.secondary
                                          : colors.ink))
                      ])),
                  const SizedBox(width: 13),
                  if (value != null)
                    // A locked-on row keeps the on colour; an off row nobody can
                    // press is pale.
                    KubusCheckSquare(
                        value: value!, enabled: tap != null || value!)
                ]))));
  }
}
