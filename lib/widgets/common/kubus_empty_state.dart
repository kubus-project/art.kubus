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
    this.messageWithoutCube,
  });

  final String message;

  /// Said instead where the page has no room for the drawing [message] names.
  final String? messageWithoutCube;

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

  /// From this window width the cube stands beside the words.
  static const double besideFrom = 1000;

  /// The smallest cube worth drawing.
  static const double smallestCube = 89;

  @override
  State<KubusEmptyState> createState() => _KubusEmptyStateState();
}

class _KubusEmptyStateState extends State<KubusEmptyState> {
  final _rootKey = GlobalKey();
  final _copyKey = GlobalKey();
  bool _measureScheduled = false;
  double? _cubeLimit;
  bool _tight = false;

  /// The height of the words with the full sentence, so that the shorter one
  /// does not make room for the cube again.
  double _copyHeight = 0;
  String? _copyOf;

  /// Takes what the window leaves over the words, so that the sentence and the
  /// button stand free on arrival.
  void _measureSpace(BuildContext context, {required bool beside}) {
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
      final window = MediaQuery.sizeOf(context);
      final phone = window.width < KubusGrid.tabletFrom;
      final rootTop = root.localToGlobal(Offset.zero).dy;
      final bottom = window.height -
          (window.width < KubusGrid.desktopFrom
              ? KubusIslandMetrics.contentClearance(context)
              : KubusSpace.s34);
      final copyKey = '${widget.message} ${window.width}';
      if (_copyOf != copyKey) {
        _copyOf = copyKey;
        _copyHeight = 0;
      }
      _copyHeight = math.max(_copyHeight, copy.size.height);
      final wide = window.width >= KubusGrid.desktopFrom;
      double room(double top, double gap) =>
          bottom - rootTop - top - (beside ? 0 : gap + _copyHeight);
      var tight = false;
      var available = room(
          wide ? KubusSpace.s89 + KubusSpace.s13 : KubusSpace.s34,
          KubusSpace.s34);
      if (phone && available < KubusEmptyState.smallestCube) {
        tight = true;
        available = room(KubusSpace.s13, KubusSpace.s13);
      }
      final next = available < KubusEmptyState.smallestCube ? 0.0 : available;
      if (_cubeLimit == null ||
          _tight != tight ||
          (_cubeLimit! - next).abs() >= 0.5) {
        setState(() {
          _cubeLimit = next;
          _tight = tight;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          // The window decides: beside the rail a page is handed less than it.
          final view = View.of(context);
          final window = view.physicalSize.width / view.devicePixelRatio;
          final desktop = window >= KubusGrid.desktopFrom;
          final large = window >= KubusEmptyState.besideFrom;
          final media = MediaQuery.of(context);
          final scale = media.textScaler.scale(1);
          final actionLabel = widget.actionLabel;
          final onAction = widget.onAction;
          final decoration = widget.decoration;
          final beside = large && constraints.maxWidth >= 560 && scale < 1.5;
          final drawn =
              large ? KubusEmptyState.desktopCube : KubusEmptyState.phoneCube;
          // Beside the words the drawing leaves them 260 px.
          final most = beside
              ? (constraints.maxWidth - 260 - KubusSpace.s55 - KubusSpace.s8) *
                  2.12 /
                  1.7320508
              : constraints.maxWidth;
          final cubeSize = math.min(drawn, math.min(most, _cubeLimit ?? drawn));
          _measureSpace(context, beside: beside);
          final message = cubeSize > 0
              ? widget.message
              : widget.messageWithoutCube ?? widget.message;
          // Full width only on a phone.
          final compact = window >= KubusGrid.tabletFrom;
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
                    left: large ? KubusSpace.s8 * 2 : 0,
                    right: 0,
                    bottom:
                        cubeSize / 2 + (large ? KubusSpace.s21 : KubusSpace.s8),
                    child: ExcludeSemantics(
                        child: Center(
                            child: ConstrainedBox(
                                // As the drawing has it: the cat two thirds
                                // of the cube, less on a smaller one.
                                constraints: BoxConstraints(
                                    maxWidth: cubeSize,
                                    maxHeight: cubeSize * 288 / 437),
                                child: decoration))),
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
                compact
                    ? SizedBox(
                        width: KubusEmptyState.actionWidth, child: action)
                    : action,
              ],
            ],
          );
          return Padding(
            key: _rootKey,
            padding: EdgeInsets.only(
                top: desktop
                    ? KubusSpace.s89 + KubusSpace.s13
                    : _tight
                        ? KubusSpace.s13
                        : KubusSpace.s34),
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
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The room is measured after the first frame: until then
                      // a large drawing gives way instead of overflowing.
                      if (cubeSize > 0)
                        Flexible(
                            child: Align(
                                // The words and the action start at the left
                                // from the tablet on, and the cube with them.
                                alignment: compact
                                    ? AlignmentDirectional.topStart
                                    : Alignment.topCenter,
                                heightFactor: 1,
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Transform.translate(
                                        offset: Offset(
                                            compact
                                                ? (inkWidth - cubeSize) / 2
                                                : 0,
                                            0),
                                        child: cube)))),
                      if (cubeSize > 0)
                        SizedBox(
                            height: _tight ? KubusSpace.s13 : KubusSpace.s34),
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
      // Drawn small it keeps an edge that is seen on dark too.
      ..strokeWidth = math.max(1.5, unit * 0.012)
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
