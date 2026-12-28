import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_flat_link.dart';

class SecurityMethodAction {
  const SecurityMethodAction({
    required this.label,
    required this.onPressed,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool destructive;
}

/// One ruled row of the security page: its name, its state as a plain sentence
/// and its actions as quiet links at the end.
class SecurityMethodRow extends StatelessWidget {
  const SecurityMethodRow({
    super.key,
    required this.title,
    required this.description,
    this.descriptionSemanticsLabel,
    this.helper,
    this.trailing,
    this.actions = const <SecurityMethodAction>[],
  });

  final String title;
  final String description;

  /// The spoken state, where the written one is shortened.
  final String? descriptionSemanticsLabel;
  final String? helper;

  /// A control beside the words, such as Copy.
  final Widget? trailing;
  final List<SecurityMethodAction> actions;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final roles = KubusColorRoles.of(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: type.rowTitle),
        const SizedBox(height: KubusSpace.s8),
        KubusFamilyBrandText(
          description,
          style: type.body,
          semanticsLabel: descriptionSemanticsLabel,
        ),
        if (helper != null && helper!.trim().isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          KubusFamilyBrandText(helper!, style: type.small),
        ],
      ],
    );
    final links = actions.isEmpty
        ? null
        : Wrap(
            spacing: KubusSpace.s8,
            children: [
              for (final action in actions)
                KubusFlatLink(
                  onPressed: action.onPressed,
                  label: action.label,
                  // The words end on the row's right rail.
                  padding: const EdgeInsets.only(left: KubusSpace.s13),
                  alignment: AlignmentDirectional.centerEnd,
                  color: action.destructive && action.onPressed != null
                      ? roles.destructive
                      : null,
                ),
            ],
          );

    return Container(
      key: ValueKey<String>('security-method-${title.toLowerCase()}'),
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: roles.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: words),
              if (trailing != null) trailing!,
            ],
          ),
          if (links != null)
            Align(alignment: AlignmentDirectional.centerEnd, child: links),
        ],
      ),
    );
  }
}
