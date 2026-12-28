import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_badge_palette.dart';
import 'badge_models.dart';

const double _pad = 3;

double _shadowOffset(double unit, bool earned) =>
    earned ? math.max(3, unit * 0.2) : 0;

/// The paths of one drawing at one size, built once.
final Map<(BadgeGeometry, double), List<Path>> _paths = {};

List<Path> _pathsFor(BadgeGeometry geometry, double unit) {
  // Sizes follow the window: keep the record bounded while it is resized.
  if (_paths.length > 320) _paths.clear();
  return _paths.putIfAbsent((geometry, unit), () {
    Path polygon(Path path, List<Offset> points) =>
        path..addPolygon([for (final p in points) p * unit], true);
    return [
      for (final face in geometry.faces)
        () {
          final path =
              polygon(Path()..fillType = PathFillType.evenOdd, face.points);
          return face.hole == null ? path : polygon(path, face.hole!);
        }(),
    ];
  });
}

/// One badge drawn: the object on its plinth, one step for common to five for
/// legendary; unpainted plaster until it is earned.
///
/// With [arriving] it is built once, when it is first in view: the steps rise
/// one after another, the unpainted object lands and colour runs through it from
/// the bottom. A higher [hop] lifts the object one step. With reduced motion it
/// simply stands.
/// The drawing is silent: its owner speaks for it.
class BadgeDrawing extends StatefulWidget {
  const BadgeDrawing({
    super.key,
    required this.code,
    required this.category,
    required this.steps,
    required this.unit,
    required this.earned,
    this.arriving = false,
    this.onArrived,
    this.hop = 0,
  });

  final String code;
  final String category;
  final int steps;

  /// Pixels for one unit of the model.
  final double unit;
  final bool earned;
  final bool arriving;

  /// Called once the arrival has started in view, so it is not played again.
  final VoidCallback? onArrived;
  final int hop;

  static Size sizeFor(String code, int steps, double unit, bool earned) {
    final bounds = badgeGeometry(code, steps).bounds;
    final extra = 2 * _pad + _shadowOffset(unit, earned);
    return Size(
      bounds.width * unit + extra,
      bounds.height * unit + extra,
    );
  }

  static const int stepStagger = 89;
  static const int _stepRise = 233;
  static const int _land = 300;
  static const int _squash = 144;
  static const int _colour = 400;

  static int arrivalFor(int steps) =>
      steps * stepStagger + _land + _squash + _colour;

  @override
  State<BadgeDrawing> createState() => _BadgeDrawingState();
}

class _BadgeDrawingState extends State<BadgeDrawing>
    with TickerProviderStateMixin {
  AnimationController? _arrival;
  AnimationController? _hop;
  bool _started = false;

  /// The arrival is due and the drawing has not been in view yet.
  bool _waiting = false;
  ScrollPosition? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _waiting = widget.arriving;
    }
    _watch();
  }

  @override
  void didUpdateWidget(BadgeDrawing old) {
    super.didUpdateWidget(old);
    if (widget.arriving != old.arriving) _waiting = widget.arriving;
    _watch();
    // Another badge being pressed sets this one's count back: no hop for that.
    if (widget.hop > old.hop && !MediaQuery.disableAnimationsOf(context)) {
      (_hop ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 377),
      )..addListener(() => setState(() {})))
          .forward(from: 0);
    }
  }

  /// While an arrival is due, looks again after every scroll and rebuild.
  void _watch() {
    final scroll = _waiting ? Scrollable.maybeOf(context)?.position : null;
    if (scroll != _scroll) {
      _scroll?.removeListener(_look);
      _scroll = scroll?..addListener(_look);
    }
    if (_waiting) _look();
  }

  // After the frame: only then does the drawing stand where the scroll put it.
  void _look() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _waiting && _inView()) _arrive();
      });

  /// The middle of the drawing is inside the window and the list, and not under
  /// the island.
  bool _inView() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final middle = box.localToGlobal(box.size.center(Offset.zero)).dy;
    var top = 0.0;
    var bottom = MediaQuery.sizeOf(context).height;
    final list = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (list is RenderBox && list.hasSize) {
      final at = list.localToGlobal(Offset.zero).dy;
      top = math.max(top, at);
      bottom = math.min(
        bottom,
        at + list.size.height - MediaQuery.paddingOf(context).bottom,
      );
    }
    return middle >= top && middle <= bottom;
  }

  void _arrive() {
    _waiting = false;
    _watch();
    widget.onArrived?.call();
    // With reduced motion it already stands: nothing to draw again.
    if (MediaQuery.disableAnimationsOf(context)) return;
    setState(() {});
    (_arrival ??=
        AnimationController(vsync: this)..addListener(() => setState(() {})))
      ..duration = Duration(milliseconds: BadgeDrawing.arrivalFor(widget.steps))
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _scroll?.removeListener(_look);
    _arrival?.dispose();
    _hop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final arrival = _arrival;
    final hop = _hop;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: BadgeDrawing.sizeFor(
              widget.code, widget.steps, widget.unit, widget.earned),
          painter: BadgePainter(
            geometry: badgeGeometry(widget.code, widget.steps),
            unit: widget.unit,
            earned: widget.earned,
            painted: KubusBadgePalette.of(widget.category,
                dark: dark, earned: widget.earned),
            plaster: KubusBadgePalette.of(widget.category,
                dark: dark, earned: false),
            millis: _waiting && !MediaQuery.disableAnimationsOf(context)
                ? 0
                : arrival != null && arrival.isAnimating
                    ? arrival.value * arrival.duration!.inMilliseconds
                    : null,
            hop: hop != null && hop.isAnimating
                ? math.sin(math.pi * hop.value)
                : 0,
          ),
        ),
      ),
    );
  }
}

/// The one painter of every badge: the drawing's projection, depth order,
/// colours, outline and offset block.
class BadgePainter extends CustomPainter {
  const BadgePainter({
    required this.geometry,
    required this.unit,
    required this.earned,
    required this.painted,
    required this.plaster,
    this.millis,
    this.hop = 0,
  });

  final BadgeGeometry geometry;
  final double unit;
  final bool earned;
  final KubusBadgePalette painted;
  final KubusBadgePalette plaster;

  /// Milliseconds into the arrival; null when the badge stands.
  final double? millis;

  /// 0 to 1: how far the object is up its one step.
  final double hop;

  @override
  void paint(Canvas canvas, Size size) {
    final paths = _pathsFor(geometry, unit);
    canvas
      ..save()
      ..translate(
        _pad - geometry.bounds.left * unit,
        _pad - geometry.bounds.top * unit,
      );
    final all = List<int>.generate(geometry.faces.length, (i) => i);
    final t = millis;
    if (t == null && hop == 0) {
      _group(canvas, paths, all, painted, earned);
    } else {
      final plinth = <int, List<int>>{};
      final object = <int>[];
      for (final i in all) {
        final item = geometry.faces[i].item;
        if (item < geometry.steps) {
          (plinth[item] ??= []).add(i);
        } else {
          object.add(i);
        }
      }
      for (var k = 0; k < geometry.steps; k++) {
        final p = t == null
            ? 1.0
            : Curves.easeOutCubic.transform(
                ((t - k * BadgeDrawing.stepStagger) / BadgeDrawing._stepRise)
                    .clamp(0.0, 1.0));
        if (p == 0) continue;
        canvas
          ..save()
          ..translate(0, (1 - p) * 3 * badgeStep * unit);
        _group(canvas, paths, plinth[k] ?? const [], painted, earned);
        canvas.restore();
      }
      _object(canvas, paths, object, t);
    }
    canvas.restore();
  }

  void _object(Canvas canvas, List<Path> paths, List<int> faces, double? t) {
    var lift = hop * badgeStep * unit;
    var sx = 1.0, sy = 1.0;
    var colour = 1.0;
    if (t != null) {
      final from = geometry.steps * BadgeDrawing.stepStagger;
      final at = t - from;
      if (at <= 0) return;
      if (at < BadgeDrawing._land) {
        lift = (1 - Curves.easeIn.transform(at / BadgeDrawing._land)) *
            6 *
            badgeStep *
            unit;
      } else {
        final s =
            ((at - BadgeDrawing._land) / BadgeDrawing._squash).clamp(0.0, 1.0);
        sy = 1 - 0.1 * math.sin(math.pi * s);
        sx = 1 / sy;
      }
      colour = ((at - BadgeDrawing._land - BadgeDrawing._squash) /
              BadgeDrawing._colour)
          .clamp(0.0, 1.0);
    }
    var bounds = paths[faces.first].getBounds();
    for (final i in faces) {
      bounds = bounds.expandToInclude(paths[i].getBounds());
    }
    final foot = Offset(bounds.center.dx, bounds.bottom);
    canvas
      ..save()
      ..translate(foot.dx, foot.dy - lift)
      ..scale(sx, sy)
      ..translate(-foot.dx, -foot.dy);
    if (colour < 1) _group(canvas, paths, faces, plaster, false);
    if (colour > 0) {
      if (colour < 1) {
        canvas
          ..save()
          ..clipRect(Rect.fromLTRB(
            bounds.left - 8,
            bounds.bottom - (bounds.height + 8) * colour,
            bounds.right + 8,
            bounds.bottom + 8,
          ));
      }
      _group(canvas, paths, faces, painted, earned);
      if (colour < 1) canvas.restore();
    }
    canvas.restore();
  }

  /// The offset block, the outline and then the faces, back to front.
  void _group(
    Canvas canvas,
    List<Path> paths,
    List<int> faces,
    KubusBadgePalette palette,
    bool solid,
  ) {
    final fill = Paint()..isAntiAlias = true;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final off = _shadowOffset(unit, solid);
    if (off > 0) {
      canvas
        ..save()
        ..translate(off, off);
      for (final i in faces) {
        canvas.drawPath(paths[i], fill..color = palette.shadow);
      }
      canvas.restore();
    }
    stroke
      ..strokeWidth = 2
      ..color = palette.line;
    for (final i in faces) {
      canvas.drawPath(paths[i], stroke);
    }
    for (final i in faces) {
      final face = geometry.faces[i];
      final color = palette.fill(face.ink);
      canvas.drawPath(paths[i], fill..color = color);
      final flat = solid || face.soft;
      canvas.drawPath(
        paths[i],
        stroke
          ..strokeWidth = flat ? 0.5 : 0.7
          ..color = flat ? color : palette.line,
      );
    }
  }

  @override
  bool shouldRepaint(BadgePainter old) =>
      old.geometry != geometry ||
      old.unit != unit ||
      old.earned != earned ||
      old.painted != painted ||
      old.millis != millis ||
      old.hop != hop;
}
