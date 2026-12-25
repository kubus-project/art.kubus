import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/art_marker.dart';
import '../map_marker_style_config.dart';
import 'marker_model.dart';

typedef RestingModel = ({String id, String model, double lat, double lng});

/// Only one ungrouped structure takes a turn. Sleeping between gestures
/// avoids a permanent frame loop, and panning discards the old projection.
class RestingMarkerDetail extends StatefulWidget {
  const RestingMarkerDetail(
      {super.key,
      required this.target,
      required this.project,
      required this.scale});
  final ValueListenable<RestingModel?> target;
  final Future<Offset?> Function(RestingModel) project;
  final double Function() scale;

  @override
  State<RestingMarkerDetail> createState() => _RestingMarkerDetailState();
}

class _RestingMarkerDetailState extends State<RestingMarkerDetail> {
  Timer? _timer;
  Offset? _anchor;
  int _revision = 0;
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    widget.target.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context);
    if (enabled == _enabled) return;
    _enabled = enabled;
    _reset();
  }

  @override
  void didUpdateWidget(RestingMarkerDetail old) {
    super.didUpdateWidget(old);
    if (old.target == widget.target) return;
    old.target.removeListener(_changed);
    widget.target.addListener(_changed);
    _reset();
  }

  void _changed() => setState(_reset);

  void _reset() {
    _timer?.cancel();
    _anchor = null;
    final revision = ++_revision;
    final target = widget.target.value;
    if (!_enabled || target == null) return;
    _timer = Timer(const Duration(milliseconds: 1450), () async {
      final anchor = await widget.project(target);
      if (!mounted ||
          revision != _revision ||
          anchor == null ||
          !anchor.isFinite) {
        return;
      }
      final size = context.size;
      if (size == null || !(Offset.zero & size).contains(anchor)) return;
      setState(() => _anchor = anchor);
      _timer = Timer(const Duration(seconds: 10), _changed);
    });
  }

  @override
  void dispose() {
    widget.target.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
          child: Stack(children: [
        if (_anchor case final point?)
          Positioned(
              left: point.dx - 48,
              top: point.dy - 66,
              width: 96,
              height: 96,
              child: RepaintBoundary(
                  child: _Detail(
                      key: ValueKey(_revision),
                      model: widget.target.value!.model,
                      scale: widget.scale))),
      ]));
}

/// The one active model shares the card's live projection. No frame changes
/// the MapLibre source, sprite sheet, placement, hit area or camera.
class MarkerSelectionDetail extends StatelessWidget {
  const MarkerSelectionDetail({
    super.key,
    required this.marker,
    required this.anchor,
    required this.color,
    required this.zoom,
    this.pitched,
  });

  final ArtMarker marker;
  final ValueListenable<Offset?> anchor;
  final Color color;
  final double Function() zoom;
  final bool Function()? pitched;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    final model = MarkerModel.forMarker(marker).key;
    return IgnorePointer(
      child: ValueListenableBuilder<Offset?>(
        valueListenable: anchor,
        builder: (_, point, __) {
          if (point == null || !point.isFinite) return const SizedBox.shrink();
          return Stack(children: [
            Positioned(
              left: point.dx - 48,
              top: point.dy - 66,
              width: 96,
              height: 96,
              child: RepaintBoundary(
                child: _Detail(
                  key: ValueKey(marker.id),
                  model: model,
                  color: color,
                  scale: () => MapMarkerStyleConfig.symbolScale(zoom(),
                      institution: marker.type == ArtMarkerType.institution,
                      pitched: pitched?.call() ?? false),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _Detail extends StatefulWidget {
  const _Detail(
      {super.key, required this.model, this.color, required this.scale});
  final String model;
  final Color? color;
  final double Function() scale;
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3200))
    ..forward();

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        key: ValueKey(widget.color == null
            ? 'marker-structure-ink'
            : 'marker-selection-ink'),
        painter: _Ink(_clock, widget.model, widget.color, widget.scale),
      );
}

class _Ink extends CustomPainter {
  _Ink(this.clock, this.model, this.color, this.scale) : super(repaint: clock);
  final Animation<double> clock;
  final String model;
  final Color? color;
  final double Function() scale;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    if (t >= 1) return;
    canvas.translate(size.width / 2, size.height - 30);
    canvas.scale(scale());
    // Two open corners briefly press in towards the footprint.
    if (t < .21 && color != null) {
      final progress = Curves.easeOutCubic.transform(t / .21);
      final x = 36 - 12 * progress;
      final paint = Paint()
        ..color = color!
            .withValues(alpha: .94 * (1 - math.pow(t / .21, 2).toDouble()))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4;
      for (final side in [-1, 1]) {
        canvas.drawPath(
            Path()
              ..moveTo((x - 10) * side, -13)
              ..lineTo(x * side, -7)
              ..lineTo((x - 10) * side, -1),
            paint);
      }
    }
    // Local details use the mid model's 56 x 56 atlas coordinates. Their
    // supports and the building silhouette stay fixed throughout the gesture.
    final phase = ((t - .08) / .92).clamp(0.0, 1.0);
    if (phase <= 0) return;
    canvas.translate(-28, -56);
    final light = Paint()
      ..color = Colors.white.withValues(alpha: .84 * math.sin(math.pi * phase));
    if (model == 'event-1') {
      // A fold travels down the sloping red cloth, inside the stitched edge.
      final u = 19 + 10 * math.sin(phase * math.pi * 2);
      canvas.clipPath(Path()
        ..moveTo(18, 13)
        ..lineTo(32, 21)
        ..lineTo(32, 32)
        ..lineTo(18, 24)
        ..close());
      canvas.drawPath(
          Path()
            ..moveTo(u, 10)
            ..quadraticBezierTo(u + 5, 20, u, 34)
            ..lineTo(u + 3, 34)
            ..quadraticBezierTo(u + 8, 20, u + 3, 10)
            ..close(),
          light);
    } else if (model.contains('-installation-')) {
      for (final (i, center)
          in const [Offset(19, 15), Offset(27, 26), Offset(36, 18)].indexed) {
        final pulse =
            math.sin(math.pi * ((phase * 3 - i * .55).clamp(0.0, 1.0)));
        light.color = Colors.white.withValues(alpha: .88 * pulse);
        canvas.drawPath(
            Path()
              ..moveTo(center.dx - 6, center.dy)
              ..relativeLineTo(6, -3.5)
              ..relativeLineTo(6, 3.5)
              ..relativeLineTo(-6, 3.5)
              ..close(),
            light);
      }
    } else {
      // A glint follows the upper edge, leaving the photograph unobscured.
      final u = 6 + 37 * Curves.easeInOut.transform(phase);
      final y = 9 + (u - 6) * .55;
      if (model.contains('-sculpture-')) {
        final angle = math.pi * (1.1 + .85 * phase);
        canvas.drawCircle(
            Offset(27 + 12 * math.cos(angle), 25 + 14 * math.sin(angle)),
            2.3,
            light);
      } else {
        canvas.drawLine(Offset(u - 3, y - 1.6), Offset(u + 3, y + 1.6),
            light..strokeWidth = 2.2);
      }
    }
  }

  @override
  bool shouldRepaint(_Ink old) =>
      model != old.model ||
      color != old.color ||
      scale != old.scale ||
      clock != old.clock;
}
