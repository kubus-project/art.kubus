import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_family_brand.dart';
import 'kubus_kind_square.dart';

/// What went wrong, said directly above the main button (R68): ink words with
/// the 13 px destructive square in front. Read out when it appears.
class KubusProblemLine extends StatelessWidget {
  const KubusProblemLine(
    this.text, {
    super.key,
    this.retryLabel,
    this.onRetry,
  });

  final String text;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final style = KubusFamilyType.of(context).body;
    // On a narrow screen with large text Retry would squeeze the sentence into
    // single letters, so it stands under it. Read from the screen, not the
    // constraints: a dialog asks this line for its intrinsic width.
    final stacked = MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(300);
    final retry = onRetry == null || retryLabel == null
        ? null
        : TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              visualDensity: VisualDensity.standard,
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              retryLabel!,
              style: KubusFamilyType.of(context)
                  .link
                  .copyWith(decoration: TextDecoration.underline),
            ),
          );
    final words = KubusSquareLine(
      color: KubusColorRoles.of(context).destructive,
      style: style,
      child: KubusFamilyBrandText(text, style: style),
    );
    final Widget content;
    if (retry == null) {
      content = words;
    } else if (stacked) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [words, retry],
      );
    } else {
      // The first line stands on the middle of Retry's 44 px target.
      final line = MediaQuery.textScalerOf(context).scale(style.fontSize!) *
          (style.height ?? 1);
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: math.max(0, (44 - line) / 2)),
              child: words,
            ),
          ),
          const SizedBox(width: KubusSpace.s8),
          retry,
        ],
      );
    }
    return Semantics(container: true, liveRegion: true, child: content);
  }
}
