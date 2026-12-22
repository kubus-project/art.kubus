import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';

/// A solid plate standing on the offset block: 6 px right and down, 8 on
/// desktop.
///
/// Only for things that float over the page: the island, a floating sheet, the
/// map tools, a selected card. The block is painted outside the layout box, so
/// leave [depth] free on the right and below.
class KubusOffsetBlock extends StatelessWidget {
  const KubusOffsetBlock({
    super.key,
    required this.child,
    this.color,
    this.offsetColor,
    this.depth,
  });

  final Widget child;

  /// The plate under [child]. Defaults to the ground colour.
  final Color? color;

  /// The offset block colour. Defaults to the shared neutral offset.
  final Color? offsetColor;

  /// Defaults to [depthOf].
  final double? depth;

  static const double phoneDepth = 6;
  static const double desktopDepth = 8;

  static double depthOf(BuildContext context) =>
      KubusGrid.of(context).isDesktop ? desktopDepth : phoneDepth;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return CustomPaint(
      painter: KubusOffsetBlockPainter(
        plate: color ?? colors.ground,
        block: offsetColor ?? colors.offset,
        depth: depth ?? depthOf(context),
      ),
      child: child,
    );
  }
}

class KubusOffsetBlockPainter extends CustomPainter {
  const KubusOffsetBlockPainter({
    required this.plate,
    required this.block,
    required this.depth,
  });

  final Color plate;
  final Color block;
  final double depth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas
      ..drawRect(rect.translate(depth, depth), Paint()..color = block)
      ..drawRect(rect, Paint()..color = plate);
  }

  @override
  bool shouldRepaint(KubusOffsetBlockPainter old) =>
      old.plate != plate || old.block != block || old.depth != depth;
}
