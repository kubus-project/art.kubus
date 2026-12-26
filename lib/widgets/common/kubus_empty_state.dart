import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../home/home_parts.dart';
import 'kubus_family_brand.dart';

/// A successful empty read: one open cube, one sentence and one action.
class KubusEmptyState extends StatelessWidget {
  const KubusEmptyState({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.decoration,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  /// Optional illustration. It stays decorative and is excluded from semantics.
  final Widget? decoration;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final desktop = KubusGrid.of(context).isDesktop;
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final cubeSize = desktop ? 437.0 : 254.0;
          final beside = desktop && constraints.maxWidth >= 900 && scale < 1.5;
          final cube = SizedBox.square(
            key: const ValueKey<String>('kubus-empty-open-cube'),
            dimension: cubeSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ExcludeSemantics(
                  child: CustomPaint(
                    size: Size.square(cubeSize),
                    painter: _OpenCubePainter(
                      KubusFamilyColors.of(context).secondary,
                    ),
                  ),
                ),
                if (decoration != null)
                  Positioned.fill(
                    child: ExcludeSemantics(child: decoration!),
                  ),
              ],
            ),
          );
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              KubusFamilyBrandText(
                message,
                style: KubusFamilyType.of(context).subheading,
              ),
              const SizedBox(height: KubusSpace.s21),
              HomeLink(
                actionLabel,
                onAction,
                ink: true,
                fullWidth: !beside,
                minimumHeight: 55,
              ),
            ],
          );
          return Padding(
            padding: EdgeInsets.only(top: desktop ? 110 : KubusSpace.s34),
            child: beside
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      cube,
                      const SizedBox(width: 64),
                      Expanded(child: copy),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: cube),
                      const SizedBox(height: KubusSpace.s34),
                      copy,
                    ],
                  ),
          );
        },
      );
}

class _OpenCubePainter extends CustomPainter {
  const _OpenCubePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 2.12;
    final center = Offset(size.width / 2, size.height / 2);
    Offset point(double x, double y) => center + Offset(x * unit, y * unit);

    final vertices = <Offset>[
      point(0, -1),
      point(math.sqrt(3) / 2, -0.5),
      point(math.sqrt(3) / 2, 0.5),
      point(0, 1),
      point(-math.sqrt(3) / 2, 0.5),
      point(-math.sqrt(3) / 2, -0.5),
    ];
    final outline = Path()..moveTo(vertices.first.dx, vertices.first.dy);
    for (final vertex in vertices.skip(1)) {
      outline.lineTo(vertex.dx, vertex.dy);
    }
    outline.close();

    final paths = <Path>[
      outline,
      Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(vertices[1].dx, vertices[1].dy),
      Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(vertices[5].dx, vertices[5].dy),
      Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(vertices[3].dx, vertices[3].dy),
    ];
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit * 0.012
      ..strokeCap = StrokeCap.butt;
    final dash = unit * 0.07;
    final gap = unit * 0.05;
    for (final path in paths) {
      for (final metric in path.computeMetrics()) {
        for (var start = 0.0; start < metric.length; start += dash + gap) {
          final end = math.min(start + dash, metric.length);
          canvas.drawPath(metric.extractPath(start, end), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OpenCubePainter oldDelegate) =>
      oldDelegate.color != color;
}
