import 'package:flutter/material.dart';

import '../../../utils/kubus_family_tokens.dart';

/// A 77 px record row: square picture, title, meta, then its own controls.
/// The controls drop under the words when there is no room beside them.
class CreatorListRow extends StatelessWidget {
  const CreatorListRow({
    super.key,
    required this.title,
    this.thumb,
    this.meta,
    this.underTitle,
    this.titleStyle,
    this.wrapText = false,
    this.trailing = const <Widget>[],
    this.onTap,
  });

  final String title;
  final Widget? thumb;
  final String? meta;
  final Widget? underTitle;
  final TextStyle? titleStyle;
  final bool wrapText;
  final List<Widget> trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: wrapText ? null : 2,
          overflow: wrapText ? null : TextOverflow.ellipsis,
          style: titleStyle ?? type.rowTitle,
        ),
        if (underTitle != null) underTitle!,
        if (meta != null)
          Text(
            meta!,
            maxLines: wrapText ? null : 1,
            overflow: wrapText ? null : TextOverflow.ellipsis,
            style: type.small,
          ),
      ],
    );
    final picture = thumb == null
        ? null
        : SizedBox.square(
            dimension: 55,
            child: ColoredBox(
              color: KubusFamilyColors.of(context).photo,
              child: thumb,
            ),
          );
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 77),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stack = trailing.length > 1 &&
                constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(200) +
                        48 * trailing.length;
            final head = Row(
              children: [
                if (picture != null) ...[
                  picture,
                  const SizedBox(width: KubusSpace.s13),
                ],
                Expanded(child: words),
                if (!stack) ...trailing,
              ],
            );
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
              child: !stack
                  ? head
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        head,
                        Wrap(children: trailing),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}
