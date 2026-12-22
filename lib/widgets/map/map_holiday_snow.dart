import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../config/config.dart';
import '../../utils/kubus_family_tokens.dart';

/// A brief, decorative snow pass for the web product discovery map.
///
/// The screen keeps this widget mounted with its map stack. The decoration
/// owns its one-shot animation and pauses it while its route, app, or ticker is
/// hidden. Optional constructor overrides keep seasonal and motion behavior
/// deterministic in widget tests.
class MapHolidaySnow extends StatefulWidget {
  const MapHolidaySnow({
    super.key,
    this.enabled,
    this.isWeb,
    this.clock,
  });

  static final DateTime campaignStartUtc = DateTime.utc(2026, 12, 19, 23);
  static final DateTime campaignEndUtc = DateTime.utc(2027, 1, 6, 23);
  static const Duration animationDuration = Duration(milliseconds: 4800);

  /// Returns whether a new map entry can start the decoration at [now].
  static bool isEligibleAt({
    required DateTime now,
    required bool enabled,
    required bool isWeb,
    required bool disableAnimations,
  }) {
    final utc = now.toUtc();
    return enabled &&
        isWeb &&
        !disableAnimations &&
        !utc.isBefore(campaignStartUtc) &&
        utc.isBefore(campaignEndUtc);
  }

  /// Optional flag override for deterministic tests; production reads
  /// `AppConfig.isFeatureEnabled('mapHolidaySnow')`.
  final bool? enabled;

  /// Optional renderer override for deterministic tests; production uses the
  /// actual platform renderer.
  final bool? isWeb;

  /// Optional UTC-capable clock override for deterministic tests.
  final DateTime Function()? clock;

  @override
  State<MapHolidaySnow> createState() => _MapHolidaySnowState();
}

class _MapHolidaySnowState extends State<MapHolidaySnow>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  AnimationController? _controller;
  Timer? _deadline;
  bool _isForeground = true;
  bool _tickerEnabled = true;
  bool _reduceMotion = false;
  bool _started = false;
  bool _completed = false;
  bool _observingLifecycle = true;

  DateTime get _nowUtc => (widget.clock?.call() ?? DateTime.now()).toUtc();

  bool get _enabled =>
      widget.enabled ?? AppConfig.isFeatureEnabled('mapHolidaySnow');

  bool get _isWeb => widget.isWeb ?? kIsWeb;

  @override
  void initState() {
    super.initState();
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _isForeground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncRunState();
  }

  @override
  void didUpdateWidget(covariant MapHolidaySnow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRunState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    _syncRunState();
  }

  void _syncRunState() {
    if (_completed || !mounted) return;

    final now = _nowUtc;
    if (_isWeb &&
        _enabled &&
        !_reduceMotion &&
        now.isBefore(MapHolidaySnow.campaignStartUtc)) {
      _pause();
      if (_isForeground && _tickerEnabled) {
        final wait = MapHolidaySnow.campaignStartUtc.difference(now);
        const maxWait = Duration(milliseconds: 2147483647);
        _deadline = Timer(wait < maxWait ? wait : maxWait, _syncRunState);
      }
      return;
    }
    if (!MapHolidaySnow.isEligibleAt(
      now: now,
      enabled: _enabled,
      isWeb: _isWeb,
      disableAnimations: _reduceMotion,
    )) {
      _finish();
      return;
    }

    if (!_isForeground || !_tickerEnabled) {
      _pause();
      return;
    }

    if (_controller == null) {
      _start();
    } else if (!_controller!.isAnimating) {
      _play(_controller!);
    }
  }

  void _start() {
    if (_started || _completed) return;
    _started = true;
    final controller = AnimationController(
      vsync: this,
      duration: MapHolidaySnow.animationDuration,
    );
    // The first visible frame can be a tab resume or a season boundary.
    // Both occur independently of the widget's normal build cycle.
    setState(() => _controller = controller);
    controller.addStatusListener(_handleAnimationStatus);
    _play(controller);
  }

  void _play(AnimationController controller) {
    _deadline?.cancel();
    // A throttled tab may never deliver the final animation frame. Bound
    // the visible pass in wall time as well as respecting the campaign end.
    final season = MapHolidaySnow.campaignEndUtc.difference(_nowUtc);
    final pass = MapHolidaySnow.animationDuration * (1 - controller.value);
    final remaining = season < pass ? season : pass;
    if (remaining <= Duration.zero) {
      _finish();
      return;
    }
    _deadline = Timer(remaining, _finish);
    controller.forward();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _finish();
  }

  void _pause() {
    _deadline?.cancel();
    _deadline = null;
    final controller = _controller;
    if (controller != null && controller.isAnimating) {
      controller.stop(canceled: false);
    }
  }

  void _finish() {
    if (_completed) return;
    _deadline?.cancel();
    _deadline = null;
    final controller = _controller;
    _controller = null;
    controller?.removeStatusListener(_handleAnimationStatus);
    controller?.dispose();
    final shouldRebuild = _started && mounted;
    _completed = true;
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
      _observingLifecycle = false;
    }
    if (shouldRebuild) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_completed || controller == null) return const SizedBox.shrink();

    final colors = KubusFamilyColors.of(context);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          key: const ValueKey<String>('map-holiday-snow-repaint-boundary'),
          child: CustomPaint(
            painter: _MapHolidaySnowPainter(
              animation: controller,
              snowColor: colors.ink,
              giftColor: colors.active,
              bowColor: colors.ink,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
      _observingLifecycle = false;
    }
    _deadline?.cancel();
    _controller?.removeStatusListener(_handleAnimationStatus);
    _controller?.dispose();
    super.dispose();
  }
}

class _MapHolidaySnowPainter extends CustomPainter {
  _MapHolidaySnowPainter({
    required this.animation,
    required this.snowColor,
    required this.giftColor,
    required this.bowColor,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Color snowColor;
  final Color giftColor;
  final Color bowColor;

  static const int _flakeCount = 52;
  static const List<_GiftPosition> _gifts = <_GiftPosition>[
    _GiftPosition(.18, .19, .94),
    _GiftPosition(.58, .51, 1.0),
    _GiftPosition(.82, .76, .86),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final progress = animation.value;
    final fade = progress <= .78
        ? 1.0
        : (1.0 - (progress - .78) / .22).clamp(0.0, 1.0).toDouble();

    for (var index = 0; index < _flakeCount; index += 1) {
      final xSeed = ((index * 47 + 13) % 101) / 101.0;
      final ySeed = ((index * 61 + 29) % 103) / 103.0;
      final fallDistance = .58 + (index % 6) * .105;
      final y = (ySeed + progress * fallDistance) % 1.0;
      final drift =
          math.sin(progress * math.pi * 1.6 + index * .83) * size.width * .004;
      final x = (xSeed * size.width + drift).clamp(0.0, size.width).toDouble();
      final side = 1.7 + (index % 3) * .55;
      final opacity = (.30 + (index % 4) * .045) * fade;
      final paint = Paint()
        ..color = snowColor.withValues(alpha: opacity)
        ..style = PaintingStyle.fill;

      canvas
        ..save()
        ..translate(x, y * size.height)
        ..rotate((index % 5 - 2) * .11 + progress * .45)
        ..drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: side,
            height: side,
          ),
          paint,
        )
        ..restore();
    }

    for (var index = 0; index < _gifts.length; index += 1) {
      final gift = _gifts[index];
      final driftX = math.sin(progress * math.pi + index * 1.4) * 5.0;
      final center = Offset(
        gift.x * size.width + driftX,
        (gift.y + progress * .38) % 1.0 * size.height,
      );
      final halfWidth = (math.min(size.width, size.height) * .026)
              .clamp(7.5, 12.0)
              .toDouble() *
          gift.scale;
      _paintGiftCube(canvas, center, halfWidth, fade);
    }
  }

  void _paintGiftCube(
    Canvas canvas,
    Offset center,
    double halfWidth,
    double fade,
  ) {
    final top = Offset(center.dx, center.dy - halfWidth * .62);
    final right = Offset(center.dx + halfWidth, center.dy - halfWidth * .12);
    final middle = Offset(center.dx, center.dy + halfWidth * .38);
    final left = Offset(center.dx - halfWidth, center.dy - halfWidth * .12);
    final bottomLeft =
        Offset(center.dx - halfWidth, center.dy + halfWidth * 1.08);
    final bottom = Offset(center.dx, center.dy + halfWidth * 1.58);
    final bottomRight =
        Offset(center.dx + halfWidth, center.dy + halfWidth * 1.08);
    final outline = Paint()
      ..color = bowColor.withValues(alpha: .74 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeJoin = StrokeJoin.round;

    final leftFace = Path()
      ..moveTo(left.dx, left.dy)
      ..lineTo(middle.dx, middle.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..lineTo(bottomLeft.dx, bottomLeft.dy)
      ..close();
    final rightFace = Path()
      ..moveTo(middle.dx, middle.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(bottomRight.dx, bottomRight.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..close();
    final topFace = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(middle.dx, middle.dy)
      ..lineTo(left.dx, left.dy)
      ..close();

    canvas
      ..drawPath(
        leftFace,
        Paint()
          ..color = giftColor.withValues(alpha: .66 * fade)
          ..style = PaintingStyle.fill,
      )
      ..drawPath(
        rightFace,
        Paint()
          ..color = giftColor.withValues(alpha: .82 * fade)
          ..style = PaintingStyle.fill,
      )
      ..drawPath(
        topFace,
        Paint()
          ..color = giftColor.withValues(alpha: .94 * fade)
          ..style = PaintingStyle.fill,
      )
      ..drawPath(leftFace, outline)
      ..drawPath(rightFace, outline)
      ..drawPath(topFace, outline);

    // Two small loops and a knot sit entirely on the top plane.
    final bowCenter = Offset(center.dx, center.dy - halfWidth * .28);
    final leftLoop = Path()
      ..moveTo(bowCenter.dx, bowCenter.dy)
      ..cubicTo(
        bowCenter.dx - halfWidth * .14,
        bowCenter.dy - halfWidth * .56,
        bowCenter.dx - halfWidth * .80,
        bowCenter.dy - halfWidth * .58,
        bowCenter.dx - halfWidth * .78,
        bowCenter.dy - halfWidth * .12,
      )
      ..cubicTo(
        bowCenter.dx - halfWidth * .73,
        bowCenter.dy + halfWidth * .14,
        bowCenter.dx - halfWidth * .20,
        bowCenter.dy + halfWidth * .10,
        bowCenter.dx,
        bowCenter.dy,
      );
    final rightLoop = Path()
      ..moveTo(bowCenter.dx, bowCenter.dy)
      ..cubicTo(
        bowCenter.dx + halfWidth * .14,
        bowCenter.dy - halfWidth * .56,
        bowCenter.dx + halfWidth * .80,
        bowCenter.dy - halfWidth * .58,
        bowCenter.dx + halfWidth * .78,
        bowCenter.dy - halfWidth * .12,
      )
      ..cubicTo(
        bowCenter.dx + halfWidth * .73,
        bowCenter.dy + halfWidth * .14,
        bowCenter.dx + halfWidth * .20,
        bowCenter.dy + halfWidth * .10,
        bowCenter.dx,
        bowCenter.dy,
      );
    final bowPaint = Paint()
      ..color = bowColor.withValues(alpha: .96 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(leftLoop, bowPaint)
      ..drawPath(rightLoop, bowPaint)
      ..drawCircle(
        bowCenter,
        1.15,
        Paint()
          ..color = bowColor.withValues(alpha: .96 * fade)
          ..style = PaintingStyle.fill,
      );
  }

  @override
  bool shouldRepaint(covariant _MapHolidaySnowPainter oldDelegate) =>
      animation != oldDelegate.animation ||
      snowColor != oldDelegate.snowColor ||
      giftColor != oldDelegate.giftColor ||
      bowColor != oldDelegate.bowColor;
}

class _GiftPosition {
  const _GiftPosition(this.x, this.y, this.scale);

  final double x;
  final double y;
  final double scale;
}
