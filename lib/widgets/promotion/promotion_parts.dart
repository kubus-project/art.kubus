import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';

/// Text of the promotion sheet, in the family's sizes.
TextStyle promotionText(
  BuildContext context,
  double size,
  FontWeight weight, {
  bool muted = false,
  Color? color,
}) {
  final colors = KubusFamilyColors.of(context);
  return TextStyle(
    fontFamily: KubusTypography.contentFamily,
    fontSize: size,
    height: 1.3,
    fontWeight: weight,
    letterSpacing: 0,
    color: color ?? (muted ? colors.secondary : colors.ink),
  );
}

/// A day of the schedule as people write it.
String promotionDate(BuildContext context, String dateStr) {
  try {
    final date = DateTime.parse(dateStr);
    return MaterialLocalizations.of(context).formatMediumDate(date);
  } catch (_) {
    // Unparseable schedule values stay visible as received.
    return dateStr;
  }
}

/// The 13 px square: filled or outlined.
class PromotionSquare extends StatelessWidget {
  const PromotionSquare({super.key, required this.filled, this.color});

  static const double side = 13;

  final bool filled;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? KubusFamilyColors.of(context).ink;
    return Container(
      width: side,
      height: side,
      decoration: BoxDecoration(
        color: filled ? tone : null,
        border: Border.fromBorderSide(BorderSide(color: tone, width: 2)),
      ),
    );
  }
}

/// Where the person is in the steps: one square each, the walked ones filled.
class PromotionSteps extends StatelessWidget {
  const PromotionSteps({
    super.key,
    required this.step,
    required this.total,
    required this.spoken,
  });

  /// Counted from 0.
  final int step;
  final int total;
  final String spoken;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        liveRegion: true,
        label: spoken,
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < total; i++)
                Padding(
                  padding: const EdgeInsets.only(right: KubusSpace.s8),
                  child: PromotionSquare(filled: i <= step),
                ),
            ],
          ),
        ),
      );
}

/// One of several: the chosen one is an ink tile, the others are words.
class PromotionChoice extends StatelessWidget {
  const PromotionChoice({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;

  /// Null switches the choice off.
  final VoidCallback? onTap;

  /// Takes its colour from the default text style.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final ink = selected
        ? colors.ground
        : onTap == null
            ? colors.secondary
            : colors.ink;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: Material(
        color: selected ? colors.ink : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KubusSpace.s13,
                vertical: KubusSpace.s8,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: DefaultTextStyle.merge(
                  style: promotionText(
                    context,
                    15,
                    selected ? FontWeight.w800 : FontWeight.w600,
                    color: ink,
                  ),
                  textAlign: TextAlign.center,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A sentence that must be read, led by a square in its tone. The sentence
/// itself says what is wrong, so the tone is never the only signal.
class PromotionNotice extends StatelessWidget {
  const PromotionNotice({super.key, required this.message, this.tone});

  final String message;
  final Color? tone;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        container: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: PromotionSquare(filled: true, color: tone),
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Text(
                message,
                style: promotionText(context, 15, FontWeight.w600),
              ),
            ),
          ],
        ),
      );
}
