import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Marks the picture or heading that an arrival should reach.
///
/// It has no layout or paint of its own. If a page has no target, the arrival
/// uses the upper third of the content area.
class ArrivalTarget extends StatefulWidget {
  const ArrivalTarget({super.key, required this.child});

  final Widget child;

  static _ArrivalTargetState? _current;

  static void clear() => _current = null;

  @override
  State<ArrivalTarget> createState() => _ArrivalTargetState();
}

class _ArrivalTargetState extends State<ArrivalTarget> {
  /// Where the target stands now, read again on every call: the page that
  /// holds it may still be moving into place.
  Rect? get bounds {
    final renderObject = mounted ? context.findRenderObject() : null;
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  @override
  Widget build(BuildContext context) {
    // Only the page in front is a destination. One that stays open behind it
    // may be redrawn at any time and must not take the arrival back.
    final inFront = ModalRoute.of(context)?.isCurrent ?? true;
    if (inFront) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ArrivalTarget._current = this;
      });
    }
    return widget.child;
  }

  @override
  void dispose() {
    if (identical(ArrivalTarget._current, this)) ArrivalTarget.clear();
    super.dispose();
  }
}

/// Paint-only arrival from a marker into the page it opened.
class KubusArrival {
  const KubusArrival._();

  static const Duration duration = Duration(milliseconds: 360);

  /// How long the drawing waits on its marker for a page that is still reading
  /// what it will show. After that it goes to the upper third of the page.
  static const Duration targetWait = Duration(milliseconds: 400);
  static const double maxEndSize = 112;
  static const Key overlayKey = ValueKey<String>('kubus-arrival');
  static const Curve curve = Cubic(.65, 0, .35, 1);

  /// Ends the arrival that is on screen. There is one at a time: a second
  /// destination takes the first drawing away with it.
  static VoidCallback? _endRunning;

  /// Opens the destination immediately, then adds a decorative overlay when
  /// both the pressed marker and a destination frame are available.
  ///
  /// A missing target uses the top third of the content area. A missing pin
  /// anchor or drawing, and reduced motion, skip the overlay completely, and so
  /// does a destination that answers `false`: it did not open or change.
  static Future<void> open({
    required BuildContext context,
    required Rect? origin,
    required Widget? drawing,
    required FutureOr<Object?> Function() openDestination,
    bool finishOnDestinationReturn = true,
  }) async {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations == true ||
            MediaQuery.maybeOf(context)?.accessibleNavigation == true;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);

    _endRunning?.call();
    ArrivalTarget.clear();
    final completion = openDestination();
    if (completion == false) return;
    if (reduceMotion || origin == null || origin.isEmpty || drawing == null) {
      if (completion is Future<void>) await completion;
      return;
    }
    if (overlay == null) {
      if (completion is Future<void>) await completion;
      return;
    }

    // Let the destination paint and register its target before the decoration
    // is inserted. Its first frame is therefore complete and pressable.
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) {
      if (completion is Future<void>) await completion;
      return;
    }

    final fallback = _fallbackTarget(context);
    var removed = false;
    late final OverlayEntry entry;
    void remove() {
      if (removed) return;
      removed = true;
      if (identical(_endRunning, remove)) _endRunning = null;
      entry.remove();
      entry.dispose();
    }

    // Another arrival may have started while this one waited for its frame.
    _endRunning?.call();

    entry = OverlayEntry(
      builder: (_) => _KubusArrivalOverlay(
        origin: origin,
        fallback: fallback,
        drawing: drawing,
        onFinished: remove,
      ),
    );
    overlay.insert(entry);
    _endRunning = remove;

    // It removes itself when it has arrived; leaving the page ends it sooner.
    if (finishOnDestinationReturn && completion is Future<void>) {
      try {
        await completion;
      } finally {
        remove();
      }
    }
  }

  static Rect _fallbackTarget(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final side = math.min(maxEndSize, math.min(size.width, size.height));
    return Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 3),
      width: side,
      height: side,
    );
  }
}

class _KubusArrivalOverlay extends StatefulWidget {
  const _KubusArrivalOverlay({
    required this.origin,
    required this.fallback,
    required this.drawing,
    required this.onFinished,
  });

  final Rect origin;
  final Rect fallback;
  final Widget drawing;
  final VoidCallback onFinished;

  @override
  State<_KubusArrivalOverlay> createState() => _KubusArrivalOverlayState();
}

class _KubusArrivalOverlayState extends State<_KubusArrivalOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: KubusArrival.duration,
  )..addStatusListener(_statusChanged);
  Timer? _wait;

  /// The last place the target was seen; null while the drawing waits or when
  /// it goes to the fallback.
  Rect? _target;

  /// The one target this drawing belongs to, chosen when it leaves its marker.
  _ArrivalTargetState? _owner;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointerChanged);
    _wait = Timer(KubusArrival.targetWait, _start);
    _startWhenTargetIsThere();
  }

  void _start() {
    _wait?.cancel();
    _wait = null;
    if (!mounted) return;
    _owner = ArrivalTarget._current;
    _target = _owner?.bounds;
    _controller.forward();
  }

  void _startWhenTargetIsThere() {
    if (_wait == null) return;
    if (ArrivalTarget._current?.bounds != null) return _start();
    WidgetsBinding.instance.scheduleFrameCallback((_) {
      if (mounted) _startWhenTargetIsThere();
    });
  }

  /// Follows a target that moves with its page. A target that is taken away
  /// ends the arrival; one that comes after the drawing left is not chased.
  Rect _destination() {
    if (_target == null) return widget.fallback;
    final now = _owner?.bounds;
    if (now != null) return _target = now;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFinished();
    });
    return _target!;
  }

  void _statusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed) widget.onFinished();
  }

  void _pointerChanged(PointerEvent event) {
    if (event is PointerDownEvent) widget.onFinished();
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointerChanged);
    _wait?.cancel();
    _controller
      ..removeStatusListener(_statusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.origin.left,
      top: widget.origin.top,
      width: widget.origin.width,
      height: widget.origin.height,
      child: IgnorePointer(
        key: KubusArrival.overlayKey,
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _controller,
            child: SizedBox(
              width: widget.origin.width,
              height: widget.origin.height,
              child: widget.drawing,
            ),
            builder: (context, child) {
              final target = _destination();
              final endSide = math.min(
                KubusArrival.maxEndSize,
                math.min(target.width, target.height),
              );
              final scaleX = endSide / widget.origin.width;
              final scaleY = endSide / widget.origin.height;
              final travel = target.center - widget.origin.center;
              final progress = _controller.value;
              final eased = KubusArrival.curve.transform(progress);
              final fadeStart = 2 / 3;
              final opacity = progress <= fadeStart
                  ? 1.0
                  : (1 - (progress - fadeStart) / (1 - fadeStart))
                      .clamp(0.0, 1.0)
                      .toDouble();
              return Transform.translate(
                offset: Offset(travel.dx * eased, travel.dy * eased),
                child: Transform.scale(
                  scaleX: 1 + (scaleX - 1) * eased,
                  scaleY: 1 + (scaleY - 1) * eased,
                  alignment: Alignment.center,
                  child: Opacity(opacity: opacity, child: child),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
