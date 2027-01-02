import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_kind_square.dart';

/// The one search result row: a square picture, the kind or detail over the
/// name (a person's name first), and an optional distance.
class KubusSearchResultRow extends StatelessWidget {
  const KubusSearchResultRow({
    super.key,
    required this.title,
    required this.detail,
    required this.onTap,
    required this.leading,
    this.byline,
    this.focus,
    this.color,
    this.distance,
    this.extra,
    this.person = false,
    this.size = 55,
  });

  final String title, detail;
  final String? distance;
  final Widget leading;
  final Widget? extra, byline;
  final VoidCallback onTap;
  final FocusNode? focus;
  final Color? color;
  final bool person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final words = byline ?? KubusFamilyBrandText(detail, style: type.small);
    final facts = color == null
        ? words
        : KubusSquareLine(
            color: color,
            style: type.small,
            shrink: true,
            child: words,
          );
    final name = KubusFamilyBrandText(title, style: type.rowTitle);
    final large = MediaQuery.textScalerOf(context).scale(15) > 19;
    return KubusPressable(
        label: [
          title,
          if (detail.isNotEmpty) detail,
          if (distance != null) distance!
        ].join(', '),
        onPressed: onTap,
        focusNode: focus,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(spacing: 13, children: [
              SizedBox.square(
                  dimension: size,
                  child: Stack(fit: StackFit.expand, children: [
                    leading,
                    if (extra != null)
                      Align(alignment: Alignment.bottomRight, child: extra),
                  ])),
              Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    if (person) name,
                    if (detail.isNotEmpty || byline != null) facts,
                    if (!person) name,
                    if (distance != null && large)
                      Text(distance!, style: type.small),
                  ])),
              if (distance != null && !large)
                Text(distance!, style: type.small),
            ])));
  }
}
