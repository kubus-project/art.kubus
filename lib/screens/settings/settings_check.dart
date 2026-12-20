import 'package:flutter/material.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_family_brand.dart';

/// One focus target for both the label and the square. No state is announced
/// while the server's answer is unknown.
class SettingsCheck extends StatelessWidget {
  const SettingsCheck(
      {super.key,
      required this.title,
      required this.value,
      required this.onChanged,
      this.help,
      this.swatch});
  final bool? value;
  final String title;
  final String? help;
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
                        KubusFamilyBrandText(title,
                            style: type.body.copyWith(
                                fontWeight: FontWeight.w600,
                                color: tap == null
                                    ? colors.secondary
                                    : colors.ink)),
                        if (help != null)
                          KubusFamilyBrandText(help!, style: type.small)
                      ])),
                  const SizedBox(width: 13),
                  if (value != null)
                    SizedBox.square(
                        key: const Key("settings_square"),
                        dimension: 24,
                        child: ColoredBox(
                            color: value! ? colors.active : colors.secondary,
                            child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: value!
                                    ? KubusIcon(KubusGlyph.check,
                                        size: 20, color: colors.ground)
                                    : ColoredBox(color: colors.ground))))
                ]))));
  }
}
