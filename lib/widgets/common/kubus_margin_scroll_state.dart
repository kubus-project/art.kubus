part of 'kubus_margin_scroll.dart';

typedef _ScrollTarget = ({
  ScrollableState state,
  RenderPointerListener listener,
  int viewId,
});

class _KubusMarginScrollState extends State<KubusMarginScroll> {
  final GlobalKey _listenerKey = GlobalKey();
  Drag? _drag;
  _ScrollTarget? _dragTarget;

  Rect? get _excludedBounds {
    final rect = widget.excludedRect;
    final object = _listenerKey.currentContext?.findRenderObject();
    if (rect == null || object is! RenderBox || !object.attached) return null;
    return MatrixUtils.transformRect(object.getTransformTo(null), rect);
  }

  /// Only a drag beside a viewport is taken: over one the viewport itself
  /// scrolls, and with none to move the drag stays with the page around.
  bool _isBesideTarget(PointerEvent event) {
    final target = _nearestTarget(event.position, viewId: event.viewId);
    return target != null && !_viewport(target).contains(event.position);
  }

  Rect _viewport(_ScrollTarget target) => MatrixUtils.transformRect(
        target.listener.getTransformTo(null),
        Offset.zero & target.listener.size,
      );

  int? _viewId(RenderObject object) {
    RenderObject? current = object;
    while (current != null) {
      if (current is RenderView) return current.flutterView.viewId;
      current = current.parent;
    }
    return null;
  }

  List<_ScrollTarget> _scrollTargets() {
    final targets = <_ScrollTarget>[];
    void visit(Element element) {
      if (element is StatefulElement && element.state is ScrollableState) {
        final state = element.state as ScrollableState;
        RenderPointerListener? listener;
        void findListener(Element child) {
          if (child is RenderObjectElement &&
              child.renderObject is RenderPointerListener) {
            listener = child.renderObject as RenderPointerListener;
            return;
          }
          if (listener == null) child.visitChildElements(findListener);
        }

        element.visitChildElements(findListener);
        final render = listener;
        if (render != null) {
          final viewId = _viewId(render);
          if (viewId != null) {
            targets.add((
              state: state,
              listener: render,
              viewId: viewId,
            ));
          }
        }
      }
      element.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    return targets;
  }

  double? _nearestVisibleX(Rect viewport, Offset source, Rect? excluded) {
    if (source.dy < viewport.top || source.dy >= viewport.bottom) return null;
    // Just inside: on the edge itself, rounding can miss the viewport.
    final leftInside = viewport.left + .001;
    final rightInside = viewport.right - .001;
    if (rightInside <= leftInside) return null;
    var x = source.dx.clamp(leftInside, rightInside).toDouble();
    if (excluded == null || !excluded.contains(Offset(x, source.dy))) return x;
    final choices = <double>[
      if (excluded.left > leftInside)
        math.min(excluded.left - .001, rightInside),
      if (excluded.right < rightInside)
        math.max(excluded.right + .001, leftInside),
    ].where((value) =>
        value >= viewport.left &&
        value < viewport.right &&
        !excluded.contains(Offset(value, source.dy)));
    if (choices.isEmpty) return null;
    x = choices.reduce(
        (a, b) => (a - source.dx).abs() <= (b - source.dx).abs() ? a : b);
    return x;
  }

  /// A map, a film or a 3D view under the pointer takes its own wheel and drag:
  /// the ground beside a page is unused, this is not.
  bool _ownsPointer(Offset source, int? viewId) {
    final view = viewId ?? _viewId(context.findRenderObject()!);
    if (view == null) return false;
    final hit = HitTestResult();
    RendererBinding.instance.hitTestInView(hit, source, view);
    return hit.path.any((entry) => entry.target is PlatformViewRenderBox);
  }

  double _wheelDelta(ScrollableState state, PointerScrollEvent event) {
    final modifiers =
        ScrollConfiguration.of(state.context).pointerAxisModifiers;
    final flipAxes = event.kind == PointerDeviceKind.mouse &&
        HardwareKeyboard.instance.logicalKeysPressed.any(modifiers.contains);
    final delta = flipAxes ? event.scrollDelta.dx : event.scrollDelta.dy;
    return axisDirectionIsReversed(state.widget.axisDirection) ? -delta : delta;
  }

  bool _canMove(ScrollPosition position, double delta) {
    if (delta == 0 ||
        !position.hasContentDimensions ||
        !position.physics.shouldAcceptUserOffset(position)) {
      return false;
    }
    final target = (position.pixels + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    return target != position.pixels;
  }

  _ScrollTarget? _nearestTarget(
    Offset source, {
    int? viewId,
    PointerScrollEvent? event,
  }) {
    final excluded = _excludedBounds;
    if (excluded?.contains(source) ?? false) return null;
    if (_ownsPointer(source, viewId)) return null;
    _ScrollTarget? nearest;
    var nearestDistance = double.infinity;
    var nearestHitOrder = 1 << 30;
    for (final target in _scrollTargets()) {
      final state = target.state;
      final position = state.position;
      if (!state.mounted ||
          !target.listener.attached ||
          !target.listener.hasSize ||
          target.viewId != (viewId ?? target.viewId) ||
          axisDirectionToAxis(state.widget.axisDirection) != Axis.vertical ||
          !position.hasContentDimensions ||
          !position.physics.shouldAcceptUserOffset(position)) {
        continue;
      }
      final canMove = event == null
          ? _canMove(position, -1) || _canMove(position, 1)
          : _canMove(position, _wheelDelta(state, event));
      if (!canMove) continue;
      final viewport = _viewport(target);
      final x = _nearestVisibleX(viewport, source, excluded);
      if (x == null) continue;
      final hit = HitTestResult();
      RendererBinding.instance.hitTestInView(
        hit,
        Offset(x, source.dy),
        target.viewId,
      );
      final hitOrder = hit.path.toList().indexWhere(
            (entry) => identical(entry.target, target.listener),
          );
      if (hitOrder < 0) continue;
      final distance = (x - source.dx).abs();
      if (distance < nearestDistance ||
          distance == nearestDistance && hitOrder < nearestHitOrder) {
        nearest = target;
        nearestDistance = distance;
        nearestHitOrder = hitOrder;
      }
    }
    return nearest;
  }

  void _onPointerSignal(PointerSignalEvent signal) {
    if (signal is! PointerScrollEvent) return;
    final target = _nearestTarget(
      signal.position,
      viewId: signal.viewId,
      event: signal,
    );
    // With no taker the resolver itself lets the browser have the wheel.
    if (target == null) return;
    final delta = _wheelDelta(target.state, signal);
    GestureBinding.instance.pointerSignalResolver.register(
      signal,
      (_) => target.state.position.pointerScroll(delta),
    );
  }

  void _startDrag(DragStartDetails details) {
    final target = _nearestTarget(details.globalPosition);
    if (target == null) return;
    final local = target.listener.globalToLocal(details.globalPosition);
    _dragTarget = target;
    _drag = target.state.position.drag(
      DragStartDetails(
        globalPosition: details.globalPosition,
        localPosition: local,
        sourceTimeStamp: details.sourceTimeStamp,
        kind: details.kind,
      ),
      _clearDrag,
    );
  }

  void _updateDrag(DragUpdateDetails details) {
    final target = _dragTarget;
    final primaryDelta = details.primaryDelta;
    if (target == null || primaryDelta == null) return;
    final local = target.listener.globalToLocal(details.globalPosition);
    _drag?.update(DragUpdateDetails(
      globalPosition: details.globalPosition,
      localPosition: local,
      sourceTimeStamp: details.sourceTimeStamp,
      delta: Offset(0, primaryDelta),
      primaryDelta: primaryDelta,
      kind: details.kind,
    ));
  }

  void _endDrag(DragEndDetails details) {
    final drag = _drag;
    _clearDrag();
    drag?.end(details);
  }

  void _cancelDrag() {
    final drag = _drag;
    _clearDrag();
    drag?.cancel();
  }

  void _clearDrag() {
    _drag = null;
    _dragTarget = null;
  }

  @override
  void dispose() {
    _cancelDrag();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final configuration = ScrollConfiguration.of(context);
    return Listener(
      key: _listenerKey,
      behavior: HitTestBehavior.translucent,
      onPointerSignal: _onPointerSignal,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        gestures: <Type, GestureRecognizerFactory>{
          _MarginVerticalDragGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                  _MarginVerticalDragGestureRecognizer>(
            () => _MarginVerticalDragGestureRecognizer(
              _isBesideTarget,
              supportedDevices: configuration.dragDevices,
            ),
            (recognizer) => recognizer
              ..onStart = _startDrag
              ..onUpdate = _updateDrag
              ..onEnd = _endDrag
              ..onCancel = _cancelDrag
              ..velocityTrackerBuilder =
                  configuration.velocityTrackerBuilder(context)
              ..multitouchDragStrategy =
                  configuration.getMultitouchDragStrategy(context),
          ),
        },
        child: widget.child,
      ),
    );
  }
}

class _MarginVerticalDragGestureRecognizer
    extends VerticalDragGestureRecognizer {
  _MarginVerticalDragGestureRecognizer(
    this._isBesideTarget, {
    required super.supportedDevices,
  });

  final bool Function(PointerEvent) _isBesideTarget;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      _isBesideTarget(event) && super.isPointerAllowed(event);

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) =>
      _isBesideTarget(event) && super.isPointerPanZoomAllowed(event);
}
