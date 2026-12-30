import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../home/home_parts.dart';
import '../navigation/kubus_island.dart';
import 'kubus_family_brand.dart';

/// A successful empty read: one open cube, one sentence and one action.
class KubusEmptyState extends StatefulWidget {
  const KubusEmptyState({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.decoration,
  });

  final String message;

  /// Both null where nothing can be done from here.
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Optional illustration. It stays decorative and is excluded from semantics.
  final Widget? decoration;

  /// The box the cube is drawn in (screens-1: empty-d and empty-p).
  static const double desktopCube = 437;
  static const double phoneCube = 254;

  /// The action beside the cube on a wide page.
  static const double actionWidth = 234;

  @override
  State<KubusEmptyState> createState() => _KubusEmptyStateState();
}

class _KubusEmptyStateState extends State<KubusEmptyState> {
  final _rootKey = GlobalKey();
  final _copyKey = GlobalKey();
  bool _measureScheduled = false;
  double? _phoneCubeSize;

  void _measurePhoneSpace(BuildContext context) {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final root = _rootKey.currentContext?.findRenderObject();
      final copy = _copyKey.currentContext?.findRenderObject();
      if (root is! RenderBox ||
          copy is! RenderBox ||
          !root.hasSize ||
          !copy.hasSize) {
        return;
      }
      final rootTop = root.localToGlobal(Offset.zero).dy;
      final bottom = MediaQuery.sizeOf(context).height -
          KubusIslandMetrics.contentClearance(context);
      final topPadding = KubusSpace.s34;
      final drawingGap = KubusSpace.s34;
      final available =
          bottom - rootTop - topPadding - drawingGap - copy.size.height;
      final next = available < 89
          ? 0.0
          : available.clamp(89.0, KubusEmptyState.phoneCube).toDouble();
      if (_phoneCubeSize == null || (_phoneCubeSize! - next).abs() >= 0.5) {
        setState(() => _phoneCubeSize = next);
      }
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          // The window decides: beside the rail a page is handed less than it.
          final view = View.of(context);
          final desktop = view.physicalSize.width / view.devicePixelRatio >=
              KubusGrid.desktopFrom;
          final media = MediaQuery.of(context);
          final scale = media.textScaler.scale(1);
          final message = widget.message;
          final actionLabel = widget.actionLabel;
          final onAction = widget.onAction;
          final decoration = widget.decoration;
          final cubeSize = desktop
              ? KubusEmptyState.desktopCube
              : (_phoneCubeSize ?? KubusEmptyState.phoneCube);
          if (!desktop) _measurePhoneSpace(context);
          final beside = desktop && constraints.maxWidth >= 800 && scale < 1.5;
          final colors = KubusFamilyColors.of(context);
          final inkWidth = cubeSize * math.sqrt(3) / 2.12;
          final cube = SizedBox.square(
            key: const ValueKey<String>('kubus-empty-open-cube'),
            dimension: cubeSize,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ExcludeSemantics(
                  child: CustomPaint(
                    size: Size.square(cubeSize),
                    painter: _OpenCubePainter(colors.secondary),
                  ),
                ),
                if (decoration != null)
                  // Its feet stand on the cube's top face.
                  Positioned(
                    left: desktop ? KubusSpace.s8 * 2 : 0,
                    right: 0,
                    bottom: cubeSize / 2 +
                        (desktop ? KubusSpace.s21 : KubusSpace.s8),
                    child: ExcludeSemantics(child: Center(child: decoration)),
                  ),
              ],
            ),
          );
          final action = actionLabel == null || onAction == null
              ? null
              : HomeLink(
                  actionLabel,
                  onAction,
                  ink: true,
                  fullWidth: true,
                  minimumHeight: 55,
                );
          final copy = Column(
            key: _copyKey,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              KubusFamilyBrandText(
                message,
                style: KubusFamilyType.of(context)
                    .body
                    .copyWith(fontSize: 19, color: colors.ink),
              ),
              if (action != null) ...[
                const SizedBox(height: KubusSpace.s21),
                beside
                    ? SizedBox(
                        width: KubusEmptyState.actionWidth, child: action)
                    : action,
              ],
            ],
          );
          return Padding(
            key: _rootKey,
            padding: EdgeInsets.only(
                top:
                    desktop ? KubusSpace.s89 + KubusSpace.s13 : KubusSpace.s34),
            child: beside
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // The drawing sets the cube 42 left of the content
                      // line (ink 459 to 816 at 1440).
                      Transform.translate(
                        offset:
                            const Offset(-(KubusSpace.s34 + KubusSpace.s8), 0),
                        child: SizedBox(
                          width: inkWidth,
                          height: cubeSize,
                          child: OverflowBox(
                            minWidth: cubeSize,
                            maxWidth: cubeSize,
                            child: cube,
                          ),
                        ),
                      ),
                      // The sentence stands on the side column: 920 at 1440.
                      const SizedBox(width: KubusSpace.s55 + KubusSpace.s8),
                      Expanded(child: copy),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (cubeSize > 0) Center(child: cube),
                      if (cubeSize > 0) const SizedBox(height: KubusSpace.s34),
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
