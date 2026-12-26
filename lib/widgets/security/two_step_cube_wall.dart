import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_cube.dart';

/// How long the waiting cube takes to slide into its place.
const Duration twoStepCubeSlide = Duration(milliseconds: 240);

/// Lets the cube arrive before an accepted code leaves the page. Phones have
/// no drawing, and with reduced motion the cube is simply there.
Future<void> showTwoStepCubeArriving(BuildContext context) async {
  if (MediaQuery.disableAnimationsOf(context) ||
      !KubusGrid.forWidth(MediaQuery.sizeOf(context).width).isDesktop) {
    return;
  }
  await Future<void>.delayed(twoStepCubeSlide);
}

/// The drawing beside the pages of two-step sign-in: a low wall of cubes with
/// one missing, and that cube waiting in front of the gap. An accepted code
/// slides it into its place.
class TwoStepCubeWall extends StatelessWidget {
  const TwoStepCubeWall({super.key, required this.solved});

  final bool solved;

  /// Four cubes long, two high; this one of the upper row is the missing one.
  static const int _length = 4;
  static const int _gap = 2;

  /// How far in front of the wall the missing cube stands, in cube depths.
  static const double _pulled = 2.2;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return ColoredBox(
      color: KubusColorRoles.of(context).surface,
      child: ExcludeSemantics(
        child: LayoutBuilder(builder: (context, box) {
          final width = math.min(box.maxWidth / 3.1, box.maxHeight / 3.6);
          final edge = KubusCube.edgeFor(width);
          // A place in the wall: [along] the row, [layer] up, and [out] in
          // front of it.
          Offset place(int along, int layer, [double out = 0]) => Offset(
                (along - out) * width / 2,
                (along + out) * edge / 2 - layer * edge,
              );
          final origin = Offset(
            (box.maxWidth - 2.6 * width) / 2 + 0.1 * width,
            (box.maxHeight - 5.1 * edge) / 2 + edge,
          );
          Widget cube(Color top, Color left, Color right, {Key? key}) =>
              CustomPaint(
                key: key,
                size: Size(width * .95, edge * 2 * .95),
                painter: KubusCubePainter(
                  top: top,
                  left: left,
                  right: right,
                  openEdge: colors.ink,
                ),
              );
          Widget at(Offset offset, Widget child) => Positioned(
                left: origin.dx + offset.dx,
                top: origin.dy + offset.dy,
                child: child,
              );
          final from = place(_gap, 0, _pulled);
          final to = place(_gap, 1);
          return Stack(
            children: [
              for (var along = 0; along < _length; along++)
                for (var layer = 0; layer < 2; layer++)
                  if (along != _gap || layer != 1)
                    at(place(along, layer),
                        cube(colors.offset, colors.ink, colors.secondary)),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(end: solved ? 1 : 0),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : twoStepCubeSlide,
                curve: Curves.easeOutCubic,
                builder: (context, t, child) =>
                    at(Offset.lerp(from, to, t)!, child!),
                child: cube(
                  Color.lerp(colors.active, colors.ground, .4)!,
                  colors.active,
                  Color.lerp(colors.active, Colors.black, .3)!,
                  key: const ValueKey('two_step_waiting_cube'),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
