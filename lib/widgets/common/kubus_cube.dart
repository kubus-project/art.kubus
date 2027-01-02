import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_icon.dart';
import 'kubus_pressable.dart';
import 'kubus_title_ramp.dart';

/// One place in a cube stair.
@immutable
class KubusCubeItem {
  /// A place, with its icon on the front face.
  const KubusCubeItem.place({
    required this.label,
    required KubusGlyph this.glyph,
    required this.onPressed,
    this.id,
    this.isNew = false,
    this.semanticLabel,
    this.current,
    this.showLabel = true,
    this.drop = false,
    this.onDropped,
    this.labelReach,
  })  : photo = null,
        isOpen = false,
        keepsStartEdge = false;

  /// A person, with their photo on the front face. [photo] fills the face, so
  /// give it a cover fit; leave it out when there is none.
  const KubusCubeItem.person({
    required this.label,
    required this.onPressed,
    this.photo,
    this.id,
    this.keepsStartEdge = false,
  })  : glyph = null,
        isNew = false,
        semanticLabel = null,
        isOpen = false,
        current = null,
        showLabel = true,
        drop = false,
        onDropped = null,
        labelReach = null;

  /// Something to do rather than a place to go: an open cube of dashed edges.
  const KubusCubeItem.action({
    required this.label,
    required KubusGlyph this.glyph,
    required this.onPressed,
    this.id,
    this.semanticLabel,
  })  : photo = null,
        isOpen = true,
        isNew = false,
        current = null,
        showLabel = true,
        drop = false,
        onDropped = null,
        labelReach = null,
        keepsStartEdge = false;

  /// An empty place, drawn as the open cube with no icon on its face.
  const KubusCubeItem.empty({
    required this.label,
    required this.onPressed,
    this.id,
    this.semanticLabel,
  })  : glyph = null,
        photo = null,
        isOpen = true,
        isNew = false,
        current = null,
        showLabel = true,
        drop = false,
        onDropped = null,
        labelReach = null,
        keepsStartEdge = false;

  /// The flat words under the cube.
  final String label;
  final String? id;
  final KubusGlyph? glyph;
  final Widget? photo;
  final VoidCallback? onPressed;

  /// Puts the blue square on the top corner. Say it in [semanticLabel] too.
  final bool isNew;
  final bool isOpen;

  /// For a stair that switches the parts of one page: the current part is the
  /// ink cube, the others are light. Null on a stair of places.
  final bool? current;

  /// False where the labels stand below the stair as a list (large text on a
  /// narrow phone). The accessible name stays.
  final bool showLabel;

  /// Drops the cube 8 px into its place once, then calls [onDropped].
  final bool drop;
  final VoidCallback? onDropped;

  /// The accessible name when it must say more than [label].
  final String? semanticLabel;

  /// How far the label may reach past the cube on each side, where the usual
  /// [KubusCube.labelOverhang] would cross the page margin.
  final double? labelReach;

  /// The cube stands on the page's left edge: a name wider than the cube
  /// starts there and reaches to the right only.
  final bool keepsStartEdge;
}

/// An isometric cube, one grid column wide, with a flat label under it.
class KubusCube extends StatelessWidget {
  const KubusCube({
    super.key,
    required this.item,
    required this.width,
    this.slant = KubusSlant.falling,
    this.labelled = true,
  });

  final KubusCubeItem item;
  final double width;

  /// False where the words stand under the stair as [KubusCubeLinks]; the
  /// cube is then a drawing that can still be pressed, and the link carries
  /// the name.
  final bool labelled;

  /// The way the stair's title runs. The icon stands on the face that looks
  /// the same way: the left one under a falling word, the right one under a
  /// rising word.
  final KubusSlant slant;

  static const double labelGap = 8;

  /// How far a label may reach past the cube on each side.
  static const double labelOverhang = 8;
  static const double iconSize = 24;

  /// The icon keeps clear of the edges of its face, which is half as wide as
  /// the cube: on a narrow one it is smaller.
  static double iconSizeFor(double width) => math.min(iconSize, width * .4);
  static const double newMarkSize = 13;

  /// The edge of a cube that is [width] wide.
  static double edgeFor(double width) => width / math.sqrt(3);

  /// The words under every cube.
  static TextStyle labelStyle([Color? color]) => TextStyle(
        fontFamily: KubusTypography.contentFamily,
        fontSize: 15,
        height: 18 / 15,
        leadingDistribution: TextLeadingDistribution.even,
        fontWeight: FontWeight.w800,
        letterSpacing: 0,
        color: color,
      );

  /// The widest single word of [labels] as a cube's label sets it, at the
  /// reader's text size where that is smaller than standard.
  static double longestWordWidth(
    BuildContext context,
    Iterable<String> labels,
  ) {
    final wanted = MediaQuery.textScalerOf(context).scale(15) / 15;
    var longest = 0.0;
    for (final word in labels.expand((label) => label.split(RegExp(r'\s+')))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: labelStyle()),
        textDirection: Directionality.of(context),
        textScaler: TextScaler.linear(math.min(1, wanted)),
      )..layout();
      longest = math.max(longest, painter.width);
      painter.dispose();
    }
    return longest;
  }

  /// Whether no word of [labels] has to break under a cube [width] wide.
  static bool wordsFit(
    BuildContext context,
    Iterable<String> labels,
    double width,
  ) {
    final wanted = MediaQuery.textScalerOf(context).scale(15) / 15;
    for (final word in labels.expand((label) => label.split(RegExp(r'\s+')))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: labelStyle()),
        textDirection: Directionality.of(context),
        textScaler: TextScaler.linear(math.min(1, wanted)),
      )..layout();
      final wide = painter.width;
      painter.dispose();
      if (wide > width + 2 * labelOverhang - 0.5) return false;
    }
    return true;
  }

  /// The label follows the reader's text size as far as its longest word still
  /// fits under the cube; the accessible name carries the whole text.
  static TextScaler _labelScaler(
    BuildContext context,
    String label,
    double room,
  ) {
    final wanted = MediaQuery.textScalerOf(context).scale(15) / 15;
    if (wanted <= 1) return TextScaler.linear(wanted);
    var longest = 0.0;
    for (final word in label.split(RegExp(r'\s+'))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: labelStyle()),
        textDirection: Directionality.of(context),
      )..layout();
      longest = math.max(longest, painter.width);
      painter.dispose();
    }
    if (longest == 0) return TextScaler.linear(wanted);
    // Half a pixel less, so rounding never breaks the word.
    return TextScaler.linear(
      math.min(wanted, math.max(1, (room - 0.5) / longest)),
    );
  }

  /// Whether every label can stand under its cube at the reader's text size,
  /// without being held smaller or cut. A label the page writes itself
  /// ([KubusCubeItem.showLabel]) is not asked for.
  static bool labelsFit(
    BuildContext context,
    Iterable<KubusCubeItem> items,
    double width,
  ) {
    final wanted = MediaQuery.textScalerOf(context).scale(15) / 15;
    // At the standard size the labels are as the boards set them.
    if (wanted <= 1) return true;
    return items.where((item) => item.showLabel).every((item) {
      final room = width + 2 * (item.labelReach ?? labelOverhang);
      return _labelScaler(context, item.label, room).scale(1) >= wanted;
    });
  }

  /// Up to three lines, so that large text cuts no name off, and one more for
  /// each line the label asks for itself.
  static int _linesFor(String label) => 3 + '\n'.allMatches(label).length;

  /// The height of the cube with its label.
  static double heightFor(
    BuildContext context,
    String label,
    double width, {
    double? reach,
  }) {
    final room = width + 2 * (reach ?? labelOverhang);
    final painter = TextPainter(
      text: TextSpan(text: label, style: labelStyle()),
      textDirection: Directionality.of(context),
      textScaler: _labelScaler(context, label, room),
      maxLines: _linesFor(label),
      ellipsis: '…',
    )..layout(maxWidth: room);
    final height = 2 * edgeFor(width) + labelGap + painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final roles = KubusColorRoles.of(context);
    final edge = edgeFor(width);
    final rising = slant == KubusSlant.rising;
    final glyph = item.glyph;
    final reach = item.labelReach ?? labelOverhang;
    final shown = labelled && item.showLabel;
    final startsAtEdge = item.keepsStartEdge;
    var wider = false;
    if (shown && startsAtEdge) {
      final painter = TextPainter(
        text: TextSpan(text: item.label, style: labelStyle()),
        textDirection: Directionality.of(context),
        textScaler: _labelScaler(context, item.label, width + 2 * reach),
        maxLines: _linesFor(item.label),
      )..layout(maxWidth: width + 2 * reach);
      wider =
          painter.computeLineMetrics().any((line) => line.width > width + .5);
      painter.dispose();
    }

    final Color? front;
    final Color? side;
    if (item.isOpen) {
      front = side = null;
    } else if (glyph == null) {
      front = colors.photoAlt;
      side = colors.photo;
    } else if (item.current == false) {
      front = colors.offset;
      side = colors.photo;
    } else {
      front = colors.ink;
      side = colors.secondary;
    }

    final face = glyph == null
        ? item.photo
        : Center(
            child: CustomPaint(
              size: Size.square(iconSizeFor(width)),
              painter: KubusGlyphPainter(
                glyph: glyph,
                color: item.isOpen || item.current == false
                    ? colors.ink
                    : colors.ground,
              ),
            ),
          );

    final cube = KubusPressable(
      key: ValueKey<String>('cube:${item.id ?? item.label}'),
      label: item.semanticLabel ?? item.label,
      onPressed: item.onPressed,
      selected: item.current,
      child: SizedBox(
        width: width,
        height: shown
            ? heightFor(context, item.label, width, reach: reach)
            : 2 * edge,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              left: 0,
              top: 0,
              width: width,
              height: 2 * edge,
              child: CustomPaint(
                painter: KubusCubePainter(
                  top: item.isOpen
                      ? null
                      : glyph == null
                          ? roles.chosenAccentSurface ?? colors.offset
                          : item.current == false
                              ? colors.photo
                              : colors.offset,
                  left: rising ? side : front,
                  right: rising ? front : side,
                  openEdge: colors.secondary,
                ),
              ),
            ),
            if (face != null)
              Positioned(
                left: rising ? width / 2 : 0,
                top: rising ? edge : edge / 2,
                width: width / 2,
                height: edge,
                child: Transform(
                  alignment: Alignment.topLeft,
                  transform: Matrix4.skewY(rising ? -math.pi / 6 : math.pi / 6),
                  child: ClipRect(child: face),
                ),
              ),
            if (item.isNew)
              Positioned(
                left: (width - newMarkSize) / 2,
                top: -newMarkSize / 2,
                width: newMarkSize,
                height: newMarkSize,
                child: ColoredBox(color: colors.active),
              ),
            if (shown)
              Positioned(
                left: startsAtEdge ? 0 : -reach,
                right: startsAtEdge ? (wider ? -2 * reach : 0) : -reach,
                top: 2 * edge + labelGap,
                child: Text(
                  item.label,
                  style: labelStyle(colors.ink),
                  textAlign: wider ? TextAlign.start : TextAlign.center,
                  textScaler: _labelScaler(
                    context,
                    item.label,
                    width + 2 * reach,
                  ),
                  maxLines: _linesFor(item.label),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
    // Without its label the cube is a drawing; the link in the list names it.
    final named =
        labelled ? cube : ExcludeFocus(child: ExcludeSemantics(child: cube));
    if (!item.drop || MediaQuery.disableAnimationsOf(context)) return named;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutBack,
      onEnd: item.onDropped,
      child: named,
      builder: (context, t, child) => Transform.translate(
        offset: Offset(0, -KubusSpace.s8 * (1 - t)),
        child: child,
      ),
    );
  }
}

/// The words of a stair whose labels do not fit under their cubes: one list of
/// links, in the order of the cubes, each row at least 44 px high.
class KubusCubeLinks extends StatelessWidget {
  const KubusCubeLinks({super.key, required this.items});

  final List<KubusCubeItem> items;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final item in items)
          Semantics(
            link: true,
            label: item.semanticLabel ?? item.label,
            excludeSemantics: true,
            onTap: item.onPressed,
            child: InkWell(
              key: ValueKey<String>('cube-link:${item.id ?? item.label}'),
              onTap: item.onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (item.isNew) ...<Widget>[
                      ColoredBox(
                        color: colors.active,
                        child: const SizedBox.square(
                          dimension: KubusCube.newMarkSize,
                        ),
                      ),
                      const SizedBox(width: KubusCube.labelGap),
                    ],
                    Flexible(
                      child: Text(
                        item.label,
                        style: KubusCube.labelStyle(colors.ink)
                            .copyWith(decoration: TextDecoration.underline),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Paints the three visible faces; a null face is drawn by its dashed edges.
class KubusCubePainter extends CustomPainter {
  const KubusCubePainter({
    required this.top,
    required this.left,
    required this.right,
    required this.openEdge,
  });

  final Color? top;
  final Color? left;
  final Color? right;
  final Color openEdge;

  static const double openWidth = 2;
  static const double openDash = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final edge = size.height / 2;
    final centre = Offset(w / 2, edge);
    final leftCorner = Offset(0, edge / 2);
    final rightCorner = Offset(w, edge / 2);
    final foot = Offset(w / 2, 2 * edge);
    _face(canvas, top, [Offset(w / 2, 0), rightCorner, centre, leftCorner]);
    _face(canvas, left, [leftCorner, centre, foot, Offset(0, edge * 1.5)]);
    _face(canvas, right, [centre, rightCorner, Offset(w, edge * 1.5), foot]);
  }

  void _face(Canvas canvas, Color? fill, List<Offset> corners) {
    final path = Path()..addPolygon(corners, true);
    if (fill != null) {
      canvas.drawPath(path, Paint()..color = fill);
      return;
    }
    final paint = Paint()
      ..color = openEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = openWidth;
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 2 * openDash) {
        canvas.drawPath(metric.extractPath(at, at + openDash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(KubusCubePainter old) =>
      old.top != top ||
      old.left != left ||
      old.right != right ||
      old.openEdge != openEdge;
}

/// The ink edge of a cube's right face, over a picture that fills it. The cube
/// stands in the top left corner with edges of [edge].
class KubusCubeRightOutlinePainter extends CustomPainter {
  const KubusCubeRightOutlinePainter({required this.edge, required this.ink});

  final double edge;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = math.sqrt(3) * edge;
    canvas.drawPath(
      Path()
        ..addPolygon([
          Offset(w / 2, edge),
          Offset(w, edge / 2),
          Offset(w, 1.5 * edge),
          Offset(w / 2, 2 * edge),
        ], true),
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(KubusCubeRightOutlinePainter old) =>
      old.edge != edge || old.ink != ink;
}

/// The columns a stair stands on.
@immutable
class KubusStairSteps {
  const KubusStairSteps._(this.column, this.gap);

  /// Fits [count] cubes on the page's [grid] inside [width].
  factory KubusStairSteps.fit({
    required KubusGrid grid,
    required double width,
    required int count,
    double? columnWidth,
    double? step,
  }) {
    final places = math.max(count, grid.isPhone ? grid.columns : 1);
    final requestedGap = step == null || columnWidth == null
        ? grid.gap
        : math.max(0.0, step - columnWidth);
    final most = (width - (places - 1) * requestedGap) / places;
    final column = columnWidth == null
        ? (grid.isPhone ? most : math.min(grid.column, most))
        : math.min(columnWidth, most);
    final gap = step == null || columnWidth == null
        ? requestedGap
        : places <= 1
            ? requestedGap
            : math.min(
                requestedGap,
                (width - places * column) / (places - 1),
              );
    return KubusStairSteps._(
      column,
      math.max(0.0, gap),
    );
  }

  final double column;
  final double gap;

  /// The left edge of cube [index].
  double x(int index) => index * (column + gap);

  /// How far each cube stands above or below its neighbour.
  double get rise => KubusTitleRamp.slope * (column + gap);
}

/// A menu of cubes that falls in equal steps.
///
/// Use this on its own, under the title area. To rest a stair against the word
/// itself, give the items to `KubusSquareTitle.stair`.
class KubusCubeStair extends StatelessWidget {
  const KubusCubeStair({
    super.key,
    required this.items,
    this.columnWidth,
    this.step,
  });

  /// At most four on a phone and three in the title columns on desktop.
  final List<KubusCubeItem> items;
  final double? columnWidth;
  final double? step;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final steps = KubusStairSteps.fit(
            grid: KubusGrid.of(context),
            width: constraints.maxWidth,
            count: items.length,
            columnWidth: columnWidth,
            step: step,
          );
          final labelled = KubusCube.labelsFit(context, items, steps.column);
          double top(int index) => steps.rise * index;
          var height = 0.0;
          for (final (index, item) in items.indexed) {
            height = math.max(
              height,
              top(index) +
                  (labelled && item.showLabel
                      ? KubusCube.heightFor(context, item.label, steps.column,
                          reach: item.labelReach)
                      : 2 * KubusCube.edgeFor(steps.column)),
            );
          }
          final stair = SizedBox(
            width: constraints.maxWidth,
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                for (final (index, item) in items.indexed)
                  Positioned(
                    left: steps.x(index),
                    top: top(index),
                    child: KubusCube(
                      item: item,
                      width: steps.column,
                      labelled: labelled,
                    ),
                  ),
              ],
            ),
          );
          if (labelled) return stair;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              stair,
              const SizedBox(height: KubusSpace.s21),
              KubusCubeLinks(items: items),
            ],
          );
        },
      );
}
