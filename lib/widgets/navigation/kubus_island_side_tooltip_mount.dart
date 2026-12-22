import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_side_tooltip_scope.dart';

/// Owns the one side tooltip shared by the cells in a desktop island rail.
class KubusIslandSideTooltipHost extends StatefulWidget {
  const KubusIslandSideTooltipHost({super.key, required this.child});

  final Widget child;

  @override
  KubusIslandSideTooltipHostState createState() =>
      KubusIslandSideTooltipHostState();
}

class KubusIslandSideTooltipHostState extends State<KubusIslandSideTooltipHost>
    with SingleTickerProviderStateMixin
    implements KubusSideTooltipHost {
  final OverlayPortalController _portalController = OverlayPortalController();
  final Map<Object, _SideTooltipCell> _cells = {};
  late final AnimationController _animation;
  late final CurvedAnimation _opacity;
  Timer? _hoverTimer;
  Timer? _exitTimer;
  Duration _exitDuration = const Duration(milliseconds: 100);
  Object? _pendingHoverOwner;
  Object? _focusedOwner;
  Object? _hoveredOwner;
  Object? _visibleOwner;
  _SideTooltipTrigger? _visibleTrigger;
  _SideTooltipCell? _visibleCell;
  int _hoverGeneration = 0;
  int _positionRevision = 0;
  Rect? _targetRectInOverlay;
  bool _portalShowing = false;
  bool _ignorePointerUntilMove = false;
  bool? _routeIsCurrent;

  @visibleForTesting
  bool get debugHasPendingHover => _hoverTimer?.isActive ?? false;

  @visibleForTesting
  bool get debugHasExitTimer => _exitTimer?.isActive ?? false;

  @visibleForTesting
  bool get debugHasOverlayChild => _portalShowing;

  @visibleForTesting
  double get debugAnimationValue => _animation.value;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      reverseDuration: const Duration(milliseconds: 75),
    )..addStatusListener(_onAnimationStatus);
    _opacity = CurvedAnimation(
      parent: _animation,
      curve: Curves.fastOutSlowIn,
      reverseCurve: Curves.fastOutSlowIn,
    );
    HardwareKeyboard.instance.addHandler(_handleKeyboardDismissal);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _positionRevision++;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 150);
    _animation
      ..duration = duration
      ..reverseDuration = duration == Duration.zero
          ? Duration.zero
          : const Duration(milliseconds: 75);
    _followRoute();
    _scheduleGeometryRefresh();
  }

  @override
  void didUpdateWidget(covariant KubusIslandSideTooltipHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _positionRevision++;
    _scheduleGeometryRefresh();
  }

  /// A page, dialog or sheet opening over the rail, or closing again, clears
  /// the name. The rail asks its own route, because the shared route observer
  /// reports pages only: the maps pause on what it reports.
  void _followRoute() {
    final isCurrent = ModalRoute.isCurrentOf(context);
    final before = _routeIsCurrent;
    _routeIsCurrent = isCurrent;
    if (before == null || before == isCurrent) return;
    _ignorePointerUntilMove = true;
    dismiss();
  }

  void _setCell({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String text,
  }) {
    _cells[identity] = _SideTooltipCell(
      identity: identity,
      targetKey: targetKey,
      viewport: viewport,
      text: text,
    );
  }

  @override
  void pointerEntered({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String text,
    required Duration waitDuration,
  }) {
    if (_ignorePointerUntilMove) return;
    _setCell(
      identity: identity,
      targetKey: targetKey,
      viewport: viewport,
      text: text,
    );
    _exitTimer?.cancel();
    _exitTimer = null;
    _cancelHoverTimer();
    final generation = ++_hoverGeneration;
    _pendingHoverOwner = identity;

    void show() {
      _hoverTimer = null;
      if (!mounted ||
          _pendingHoverOwner != identity ||
          _hoverGeneration != generation ||
          !_cells.containsKey(identity)) {
        return;
      }
      _pendingHoverOwner = null;
      _hoveredOwner = identity;
      _show(identity, _SideTooltipTrigger.hover);
    }

    if (waitDuration == Duration.zero) {
      show();
    } else {
      _hoverTimer = Timer(waitDuration, show);
    }
  }

  @override
  void pointerMoved({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String text,
    required Duration waitDuration,
  }) {
    if (!_ignorePointerUntilMove) return;
    _ignorePointerUntilMove = false;
    pointerEntered(
      identity: identity,
      targetKey: targetKey,
      viewport: viewport,
      text: text,
      waitDuration: waitDuration,
    );
  }

  @override
  void pointerLeft({
    required Object identity,
    required Duration exitDuration,
  }) {
    _ignorePointerUntilMove = false;
    _exitDuration = exitDuration;
    if (_pendingHoverOwner == identity) _cancelHoverTimer();
    // The pointer is gone at once; only the name on screen outlasts it. A
    // cancelled timer can then never leave a cell recorded as hovered.
    if (_hoveredOwner == identity) _hoveredOwner = null;
    _releaseHoveredName();
  }

  /// Takes down, after the exit delay, a name that hover showed and that no
  /// cell under the pointer, or about to show its own, holds any more.
  void _releaseHoveredName() {
    if (_exitTimer != null || !_hoveredNameIsUnheld) return;
    _exitTimer = Timer(_exitDuration, () {
      _exitTimer = null;
      if (!mounted || !_hoveredNameIsUnheld) return;
      final fallback = _focusedOwner;
      if (fallback != null && _cells.containsKey(fallback)) {
        _show(fallback, _SideTooltipTrigger.focus);
      } else {
        _hide(immediate: false);
      }
    });
  }

  bool get _hoveredNameIsUnheld =>
      _visibleTrigger == _SideTooltipTrigger.hover &&
      _hoveredOwner == null &&
      _pendingHoverOwner == null;

  @override
  void focusShown({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String text,
  }) {
    _ignorePointerUntilMove = false;
    _setCell(
      identity: identity,
      targetKey: targetKey,
      viewport: viewport,
      text: text,
    );
    _cancelHoverTimer();
    _exitTimer?.cancel();
    _exitTimer = null;
    _focusedOwner = identity;
    _show(identity, _SideTooltipTrigger.focus);
  }

  @override
  void focusGone(Object identity) {
    if (_focusedOwner != identity) return;
    _focusedOwner = null;
    if (_visibleOwner != identity ||
        _visibleTrigger != _SideTooltipTrigger.focus) {
      return;
    }
    final fallback = _hoveredOwner;
    if (fallback != null && _cells.containsKey(fallback)) {
      _show(fallback, _SideTooltipTrigger.hover);
    } else {
      _hide(immediate: false);
    }
  }

  @override
  void pressed(Object identity) => dismiss();

  @override
  void held(Object identity) => dismiss();

  @override
  void updateCell({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String? text,
    required bool enabled,
  }) {
    if (!enabled || text == null) {
      _removeCell(identity, deferPortalMutation: true);
      return;
    }
    _setCell(
      identity: identity,
      targetKey: targetKey,
      viewport: viewport,
      text: text,
    );
    if (_visibleOwner == identity) {
      _visibleCell = _cells[identity];
      _positionRevision++;
      _scheduleHostRebuild();
      _scheduleGeometryRefresh();
    }
  }

  @override
  void cellDisposed(Object identity) =>
      _removeCell(identity, deferPortalMutation: true);

  void _removeCell(Object identity, {required bool deferPortalMutation}) {
    _cells.remove(identity);
    if (_pendingHoverOwner == identity) _cancelHoverTimer();
    if (_focusedOwner == identity) _focusedOwner = null;
    if (_hoveredOwner == identity) _hoveredOwner = null;
    if (_visibleOwner != identity) {
      _releaseHoveredName();
      return;
    }

    final fallback = _focusedOwner ?? _hoveredOwner;
    if (fallback != null && _cells.containsKey(fallback)) {
      _show(
          fallback,
          _focusedOwner == fallback
              ? _SideTooltipTrigger.focus
              : _SideTooltipTrigger.hover);
      return;
    }
    _visibleOwner = null;
    _visibleTrigger = null;
    _visibleCell = null;
    _targetRectInOverlay = null;
    _animation.stop();
    _animation.value = 0;
    _scheduleHostRebuild();
    if (deferPortalMutation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _visibleCell == null && _portalShowing) {
          _portalController.hide();
          _portalShowing = false;
        }
      });
    } else {
      _portalController.hide();
      _portalShowing = false;
    }
  }

  void _cancelHoverTimer() {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    _pendingHoverOwner = null;
    _hoverGeneration++;
  }

  bool get _canMutatePortal {
    final phase = SchedulerBinding.instance.schedulerPhase;
    return phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks;
  }

  void _showPortal() {
    if (_portalShowing) return;
    void show() {
      if (!mounted || _portalShowing || _visibleCell == null) return;
      _portalController.show();
      _portalShowing = true;
    }

    if (_canMutatePortal) {
      show();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => show());
    }
  }

  void _hidePortal() {
    if (!_portalShowing) return;
    void hide() {
      if (!mounted || !_portalShowing || _visibleCell != null) return;
      _portalController.hide();
      _portalShowing = false;
    }

    if (_canMutatePortal) {
      hide();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => hide());
    }
  }

  void _show(Object identity, _SideTooltipTrigger trigger) {
    final next = _cells[identity];
    if (next == null) return;
    _exitTimer?.cancel();
    _exitTimer = null;
    final changedOwner = _visibleOwner != identity;
    _visibleOwner = identity;
    _visibleTrigger = trigger;
    _visibleCell = next;
    if (_canMutatePortal) {
      _targetRectInOverlay = _measureTargetRect(next);
    } else {
      _scheduleGeometryRefresh();
    }
    _showPortal();
    if (changedOwner) {
      _animation
        ..stop()
        ..forward(from: 0);
    } else if (_animation.status != AnimationStatus.completed) {
      _animation.forward();
    }
    _positionRevision++;
    _rebuild();
  }

  void dismiss() {
    _cancelHoverTimer();
    _exitTimer?.cancel();
    _exitTimer = null;
    _focusedOwner = null;
    _hoveredOwner = null;
    _visibleOwner = null;
    _visibleTrigger = null;
    _visibleCell = null;
    _targetRectInOverlay = null;
    _animation
      ..stop()
      ..value = 0;
    _hidePortal();
    _rebuild();
  }

  void _hide({required bool immediate}) {
    _visibleOwner = null;
    _visibleTrigger = null;
    if (immediate) {
      _visibleCell = null;
      _targetRectInOverlay = null;
      _animation
        ..stop()
        ..value = 0;
      _hidePortal();
    } else {
      _animation.reverse();
    }
    _rebuild();
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed ||
        _visibleTrigger != null ||
        !_portalShowing) {
      return;
    }
    _visibleCell = null;
    _targetRectInOverlay = null;
    _hidePortal();
  }

  bool _handleKeyboardDismissal(KeyEvent event) {
    if (_visibleOwner == null || event is! KeyDownEvent) return false;
    final contextMenu = event.logicalKey == LogicalKeyboardKey.contextMenu ||
        (event.logicalKey == LogicalKeyboardKey.f10 &&
            HardwareKeyboard.instance.isShiftPressed);
    if (event.logicalKey == LogicalKeyboardKey.escape || contextMenu) {
      dismiss();
    }
    return false;
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification ||
        notification is ScrollStartNotification ||
        notification is ScrollEndNotification) {
      _positionRevision++;
      if (mounted) setState(() {});
      _scheduleGeometryRefresh();
    }
    return false;
  }

  Rect? _measureTargetRect(_SideTooltipCell cell) {
    final target = cell.targetKey.currentContext?.findRenderObject();
    final overlayObject = Overlay.of(context).context.findRenderObject();
    if (target is! RenderBox ||
        !target.attached ||
        overlayObject is! RenderBox ||
        !overlayObject.attached) {
      return null;
    }
    final overlayOrigin = overlayObject.localToGlobal(Offset.zero);
    final targetRect = Rect.fromPoints(
      target.localToGlobal(Offset.zero) - overlayOrigin,
      target.localToGlobal(Offset(target.size.width, target.size.height)) -
          overlayOrigin,
    );
    final viewport = cell.viewport;
    if (viewport != null && viewport.attached) {
      final viewportOrigin =
          viewport.localToGlobal(Offset.zero) - overlayOrigin;
      final viewportRect = viewportOrigin & viewport.size;
      if (!targetRect.overlaps(viewportRect)) {
        return null;
      }
    }
    return targetRect;
  }

  void _scheduleGeometryRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cell = _visibleCell;
      if (cell == null) return;
      final nextRect = _measureTargetRect(cell);
      if (nextRect == _targetRectInOverlay) return;
      setState(() {
        _targetRectInOverlay = nextRect;
        _positionRevision++;
      });
    });
  }

  /// A cell can report from its own rebuild, when this host above it must not
  /// be marked dirty; the host then follows right after the frame.
  void _rebuild() {
    if (!mounted) return;
    if (_canMutatePortal) {
      setState(() {});
    } else {
      _scheduleHostRebuild();
    }
  }

  void _scheduleHostRebuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  Widget _buildTooltipOverlay(BuildContext context) {
    final cell = _visibleCell;
    final targetRect = _targetRectInOverlay;
    if (cell == null || targetRect == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final tooltipTheme = TooltipTheme.of(context);
    final isDesktop = switch (theme.platform) {
      TargetPlatform.macOS ||
      TargetPlatform.linux ||
      TargetPlatform.windows =>
        true,
      TargetPlatform.android ||
      TargetPlatform.fuchsia ||
      TargetPlatform.iOS =>
        false,
    };
    final defaultTextStyle = theme.textTheme.bodyMedium!.copyWith(
      color: theme.brightness == Brightness.dark ? Colors.black : Colors.white,
      fontSize: isDesktop ? 12 : 14,
    );
    final defaultDecoration = BoxDecoration(
      color: theme.brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.9)
          : Colors.grey[700]!.withValues(alpha: 0.9),
      borderRadius: const BorderRadius.all(Radius.circular(4)),
    );
    final textStyle = tooltipTheme.textStyle ?? defaultTextStyle;
    final padding = tooltipTheme.padding ??
        EdgeInsets.symmetric(horizontal: isDesktop ? 8 : 16, vertical: 4);
    final constraints = tooltipTheme.constraints ??
        BoxConstraints(minHeight: isDesktop ? 24 : 32);
    final decoration = tooltipTheme.decoration ?? defaultDecoration;
    final margin = tooltipTheme.margin ?? EdgeInsets.zero;
    final textAlign = tooltipTheme.textAlign ?? TextAlign.start;

    return CustomSingleChildLayout(
      delegate: _SideTooltipLayoutDelegate(
        targetRect: targetRect,
        positionRevision: _positionRevision,
      ),
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: FadeTransition(
            key: const ValueKey('kubus-island-side-tooltip-fade'),
            opacity: _opacity,
            child: ConstrainedBox(
              constraints: constraints,
              child: DefaultTextStyle(
                style: textStyle,
                textAlign: textAlign,
                child: Container(
                  decoration: decoration,
                  padding: padding,
                  margin: margin,
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text.rich(
                      WidgetSpan(
                        child: ExcludeSemantics(
                          child: Text(cell.text),
                        ),
                      ),
                      style: textStyle,
                      textAlign: textAlign,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyboardDismissal);
    _hoverTimer?.cancel();
    _exitTimer?.cancel();
    _hoverTimer = null;
    _exitTimer = null;
    _cells.clear();
    _pendingHoverOwner = null;
    _visibleCell = null;
    _targetRectInOverlay = null;
    _visibleOwner = null;
    _visibleTrigger = null;
    _portalShowing = false;
    _animation
      ..removeStatusListener(_onAnimationStatus)
      ..dispose();
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
        key: const ValueKey('kubus-island-side-tooltip-portal'),
        controller: _portalController,
        overlayChildBuilder: _buildTooltipOverlay,
        child: KubusSideTooltipScope(
          host: this,
          child: NotificationListener<ScrollNotification>(
            onNotification: _handleScroll,
            child: widget.child,
          ),
        ),
      );
}

enum _SideTooltipTrigger { focus, hover }

class _SideTooltipCell {
  const _SideTooltipCell({
    required this.identity,
    required this.targetKey,
    required this.viewport,
    required this.text,
  });

  final Object identity;
  final GlobalKey targetKey;
  final RenderBox? viewport;
  final String text;
}

class _SideTooltipLayoutDelegate extends SingleChildLayoutDelegate {
  const _SideTooltipLayoutDelegate({
    required this.targetRect,
    required this.positionRevision,
  });

  final Rect targetRect;
  final int positionRevision;

  @override
  Size getSize(BoxConstraints constraints) => constraints.biggest;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final right = constraints.maxWidth - targetRect.right - KubusSpace.s21;
    final left = targetRect.left - KubusSpace.s21;
    final width = math.max(0.0, math.max(right, left));
    return BoxConstraints(
      maxWidth: math.min(constraints.maxWidth, width),
      maxHeight: constraints.maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final position = KubusPressable.sideTooltipOffset(
      TooltipPositionContext(
        target: targetRect.center,
        targetSize: targetRect.size,
        tooltipSize: childSize,
        overlaySize: size,
        verticalOffset: 0,
      ),
    );
    return Offset(
      position.dx
          .clamp(0, math.max(0, size.width - childSize.width))
          .toDouble(),
      position.dy
          .clamp(0, math.max(0, size.height - childSize.height))
          .toDouble(),
    );
  }

  @override
  bool shouldRelayout(covariant _SideTooltipLayoutDelegate oldDelegate) =>
      targetRect != oldDelegate.targetRect ||
      positionRevision != oldDelegate.positionRevision;
}
