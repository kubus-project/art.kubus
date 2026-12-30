import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../common/kubus_margin_scroll.dart';
import '../../utils/kubus_family_tokens.dart';

/// A family page on a very wide window: the 1440 grid, centred on the ground.
class FamilyPageMeasure extends StatelessWidget {
  const FamilyPageMeasure({super.key, required this.child});

  final Widget child;

  static const double maxWidth = 1440;

  @override
  Widget build(BuildContext context) {
    final page = ColoredBox(
      color: KubusFamilyColors.of(context).ground,
      // One tree at every width: a resize keeps the page's state.
      child: LayoutBuilder(
        builder: (context, constraints) => Padding(
          padding: EdgeInsets.symmetric(
            horizontal:
                math.max(0, (constraints.maxWidth - maxWidth) / 2).toDouble(),
          ),
          child: child,
        ),
      ),
    );
    return KubusMarginScroll.hasAncestor(context)
        ? page
        : KubusMarginScroll(child: page);
  }
}

/// Content arrives by rising 8 px in 180 ms, once. With reduced motion it is
/// simply there.
class ContentRise extends StatelessWidget {
  const ContentRise({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: still ? 0 : 8, end: 0),
      duration: still ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: child,
      builder: (context, offset, child) =>
          Transform.translate(offset: Offset(0, offset), child: child),
    );
  }
}
