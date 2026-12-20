import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_route_observer.dart';
import '../../utils/kubus_family_tokens.dart';

/// A whole drawing that acts as one button or link.
///
/// Pointer, touch, Enter and Space all press it; a screen reader hears only
/// [label]. Keyboard focus draws the family frame: 2 px, 6 px outside.
class KubusPressable extends StatefulWidget {
  const KubusPressable({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.tooltip,
    this.sideTooltip = false,
    this.focusNode,
    this.selected,
    this.onHold,
    this.holdHint,
    this.hint,
    this.focusGap = defaultFocusGap,
    this.focusColor,
  });

  /// The accessible name, including a state the drawing shows ("Events, new").
  final String label;

  /// Null switches the control off.
  final VoidCallback? onPressed;

  /// For a control that shows no words.
  final String? tooltip;

  /// Stand the tooltip to the right of a stack of icon buttons and show it
  /// immediately when the keyboard focus frame appears.
  final bool sideTooltip;
  final FocusNode? focusNode;

  /// Whether this is the chosen one of a set. Null when it is not in a set.
  final bool? selected;

  /// What holding it, or a right click, does. Never the only way to do it.
  final VoidCallback? onHold;

  /// What [onHold] does, for a screen reader.
  final String? holdHint;
  final String? hint;

  /// How far outside the drawing the focus frame stands. Below zero the frame
  /// is inside, for controls that touch each other.
  final double focusGap;

  /// The frame's colour where [KubusFamilyColors.active] would not be seen.
  final Color? focusColor;
  final Widget child;

  static const double focusWidth = 2;
  static const double defaultFocusGap = 6;

  /// Positions the side tooltip; public for focused placement regression tests.
  @visibleForTesting
  static Offset sideTooltipOffset(TooltipPositionContext box) {
    final y = box.target.dy - box.tooltipSize.height / 2;
    final right = box.target.dx + box.targetSize.width / 2 + KubusSpace.s21;
    final left = box.target.dx -
        box.targetSize.width / 2 -
        KubusSpace.s21 -
        box.tooltipSize.width;
    final fitsRight =
        right >= 0 && right + box.tooltipSize.width <= box.overlaySize.width;
    final fitsLeft =
        left >= 0 && left + box.tooltipSize.width <= box.overlaySize.width;
    final x = fitsRight ? right : (fitsLeft ? left : right);
    final bottom = box.overlaySize.height - box.tooltipSize.height;
    return Offset(
      x,
      y.clamp(0.0, bottom > 0 ? bottom : 0.0).toDouble(),
    );
  }

  /// Hides the app's side tooltips, for keyboard and navigation actions.
  static void dismissSideTooltips() =>
      _SideTooltipVisibility.instance.dismissAll();

  @override
  State<KubusPressable> createState() => _KubusPressableState();
}

enum _SideTooltipTrigger { focus, hover }

/// Coordinates trigger ownership without retaining a widget State.
///
/// Each portal subscribes with a private identity token. The coordinator keeps
/// only those tokens, so route disposal and control disposal cannot leave a
/// State reachable from an app-wide tooltip registry.
class _SideTooltipVisibility extends ChangeNotifier {
  static final _SideTooltipVisibility instance = _SideTooltipVisibility._();

  _SideTooltipVisibility._();

  Object? _focusedOwner;
  Object? _hoveredOwner;
  Object? _pendingHoverOwner;
  Object? _visibleOwner;
  _SideTooltipTrigger? _visibleTrigger;
  int _generation = 0;
  int _portalCount = 0;
  bool _hideImmediately = false;

  Object? get visibleOwner => _visibleOwner;
  int get generation => _generation;
  bool get hideImmediately => _hideImmediately;

  void registerPortal() {
    if (_portalCount++ == 0) {
      HardwareKeyboard.instance.addHandler(_handleKeyboardDismissal);
    }
  }

  void unregisterPortal() {
    if (_portalCount == 0) return;
    if (--_portalCount == 0) {
      HardwareKeyboard.instance.removeHandler(_handleKeyboardDismissal);
    }
  }

  bool _handleKeyboardDismissal(KeyEvent event) {
    if (_visibleOwner != null && event is KeyDownEvent) {
      final isContextMenu =
          event.logicalKey == LogicalKeyboardKey.contextMenu ||
              (event.logicalKey == LogicalKeyboardKey.f10 &&
                  HardwareKeyboard.instance.isShiftPressed);
      if (event.logicalKey == LogicalKeyboardKey.escape || isContextMenu) {
        dismissAll();
      }
    }
    return false;
  }

  int beginHover(Object owner) {
    _generation++;
    _pendingHoverOwner = owner;
    return _generation;
  }

  bool isCurrentHover(Object owner, int generation) =>
      _pendingHoverOwner == owner && _generation == generation;

  void cancelHoverRequest(Object owner, int generation) {
    if (isCurrentHover(owner, generation)) {
      _generation++;
      _pendingHoverOwner = null;
    }
  }

  void focus(Object owner) {
    _generation++;
    _pendingHoverOwner = null;
    _focusedOwner = owner;
    _visibleTrigger = _SideTooltipTrigger.focus;
    _setVisible(owner, immediate: true);
  }

  void blur(Object owner) {
    _generation++;
    if (_focusedOwner != owner) return;
    _focusedOwner = null;
    if (_visibleOwner == owner &&
        _visibleTrigger == _SideTooltipTrigger.focus) {
      final fallback = _hoveredOwner;
      _visibleTrigger = fallback == null ? null : _SideTooltipTrigger.hover;
      _setVisible(fallback, immediate: fallback == null);
    }
  }

  void hover(Object owner, int generation) {
    if (!isCurrentHover(owner, generation)) return;
    _pendingHoverOwner = null;
    _hoveredOwner = owner;
    _visibleTrigger = _SideTooltipTrigger.hover;
    _setVisible(owner, immediate: true);
  }

  void leaveHover(Object owner) {
    if (_hoveredOwner != owner) return;
    _hoveredOwner = null;
    if (_visibleOwner == owner &&
        _visibleTrigger == _SideTooltipTrigger.hover) {
      final fallback = _focusedOwner;
      _visibleTrigger = fallback == null ? null : _SideTooltipTrigger.focus;
      _setVisible(fallback, immediate: fallback == null);
    }
  }

  void dismissAll() {
    _generation++;
    _focusedOwner = null;
    _hoveredOwner = null;
    _pendingHoverOwner = null;
    _visibleTrigger = null;
    _setVisible(null, immediate: true, notifyWhenUnchanged: true);
  }

  void remove(Object owner) {
    _generation++;
    if (_pendingHoverOwner == owner) _pendingHoverOwner = null;
    if (_focusedOwner == owner) _focusedOwner = null;
    if (_hoveredOwner == owner) _hoveredOwner = null;
    if (_visibleOwner != owner) return;
    _visibleTrigger = null;
    _setVisible(null, immediate: true);
  }

  void _setVisible(Object? owner,
      {required bool immediate, bool notifyWhenUnchanged = false}) {
    if (identical(_visibleOwner, owner) && !notifyWhenUnchanged) return;
    _visibleOwner = owner;
    _hideImmediately = immediate;
    notifyListeners();
  }
}

class _KubusPressableState extends State<KubusPressable>
    with TickerProviderStateMixin, RouteAware {
  final Object _tooltipToken = Object();
  final OverlayPortalController _overlayController = OverlayPortalController();

  _SideTooltipVisibility get _sideTooltipVisibility =>
      _SideTooltipVisibility.instance;

  bool _focused = false;
  bool _hasFocus = false;
  bool _overlayShowing = false;
  Timer? _hoverTimer;
  Timer? _exitTimer;
  int _hoverGeneration = 0;
  AnimationController? _tooltipAnimation;
  CurvedAnimation? _tooltipOpacity;
  PageRoute<dynamic>? _observedRoute;
  Rect? _targetRectInOverlay;

  bool get _hasSideTooltip => widget.sideTooltip && widget.tooltip != null;

  @override
  void initState() {
    super.initState();
    if (_hasSideTooltip) _enableSideTooltip();
  }

  void _enableSideTooltip() {
    _tooltipAnimation ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      reverseDuration: const Duration(milliseconds: 75),
    )..addStatusListener(_onTooltipAnimationStatus);
    _tooltipOpacity ??= CurvedAnimation(
      parent: _tooltipAnimation!,
      curve: Curves.fastOutSlowIn,
      reverseCurve: Curves.fastOutSlowIn,
    );
    _sideTooltipVisibility.registerPortal();
    _sideTooltipVisibility.addListener(_syncSideTooltip);
  }

  void _disableSideTooltip() {
    _sideTooltipVisibility.removeListener(_syncSideTooltip);
    _sideTooltipVisibility.unregisterPortal();
    _cancelTimers();
    _sideTooltipVisibility.remove(_tooltipToken);
    _stopObservingRoute();
    if (_overlayShowing) _overlayController.hide();
    _overlayShowing = false;
    _tooltipOpacity?.dispose();
    _tooltipOpacity = null;
    _tooltipAnimation
      ?..removeStatusListener(_onTooltipAnimationStatus)
      ..dispose();
    _tooltipAnimation = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observeCurrentRoute();
  }

  void _observeCurrentRoute() {
    if (!_hasSideTooltip) return;
    final route = ModalRoute.of(context);
    final pageRoute = route is PageRoute<dynamic> ? route : null;
    if (identical(pageRoute, _observedRoute)) return;
    _stopObservingRoute();
    _observedRoute = pageRoute;
    if (pageRoute != null) appRouteObserver.subscribe(this, pageRoute);
  }

  @override
  void didUpdateWidget(covariant KubusPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previouslyHadTooltip =
        oldWidget.sideTooltip && oldWidget.tooltip != null;
    if (previouslyHadTooltip == _hasSideTooltip) return;
    if (previouslyHadTooltip) {
      _disableSideTooltip();
    } else {
      _enableSideTooltip();
      _observeCurrentRoute();
    }
  }

  void _stopObservingRoute() {
    if (_observedRoute == null) return;
    appRouteObserver.unsubscribe(this);
    _observedRoute = null;
  }

  void _cancelTimers() {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    _exitTimer?.cancel();
    _exitTimer = null;
  }

  void _onPointerEnter(PointerEnterEvent event) {
    _exitTimer?.cancel();
    _exitTimer = null;
    _hoverTimer?.cancel();
    _hoverGeneration = _sideTooltipVisibility.beginHover(_tooltipToken);
    final wait = TooltipTheme.of(context).waitDuration ?? Duration.zero;
    void show() {
      _hoverTimer = null;
      if (!mounted || !_hasSideTooltip) return;
      _sideTooltipVisibility.hover(_tooltipToken, _hoverGeneration);
    }

    if (wait == Duration.zero) {
      show();
    } else {
      _hoverTimer = Timer(wait, show);
    }
  }

  void _onPointerExit(PointerExitEvent event) {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    _sideTooltipVisibility.cancelHoverRequest(_tooltipToken, _hoverGeneration);
    _exitTimer?.cancel();
    final exit = TooltipTheme.of(context).exitDuration ??
        const Duration(milliseconds: 100);
    _exitTimer = Timer(exit, () {
      _exitTimer = null;
      if (mounted) _sideTooltipVisibility.leaveHover(_tooltipToken);
    });
  }

  void _syncSideTooltip() {
    if (!_hasSideTooltip) return;
    final owner = _sideTooltipVisibility.visibleOwner;
    if (identical(owner, _tooltipToken)) {
      _measureTargetInOverlay();
      if (!_overlayShowing) {
        _overlayController.show();
        _overlayShowing = true;
      }
      _tooltipAnimation?.forward();
      return;
    }

    if (owner == null && _sideTooltipVisibility.hideImmediately) {
      _cancelTimers();
    }
    if (!_overlayShowing) return;
    if (owner != null || _sideTooltipVisibility.hideImmediately) {
      _hideSideTooltipImmediately();
    } else {
      _tooltipAnimation?.reverse();
    }
  }

  void _hideSideTooltipImmediately() {
    _tooltipAnimation?.stop();
    if (_tooltipAnimation != null) _tooltipAnimation!.value = 0;
    _overlayController.hide();
    _overlayShowing = false;
  }

  void _measureTargetInOverlay() {
    final target = context.findRenderObject();
    final overlay = Overlay.of(context).context.findRenderObject();
    if (target is! RenderBox || overlay is! RenderBox || !target.attached) {
      _targetRectInOverlay = null;
      return;
    }
    final topLeft = target.localToGlobal(Offset.zero);
    final bottomRight = target.localToGlobal(
      Offset(target.size.width, target.size.height),
    );
    final overlayOrigin = overlay.localToGlobal(Offset.zero);
    _targetRectInOverlay = Rect.fromPoints(
      topLeft - overlayOrigin,
      bottomRight - overlayOrigin,
    );
  }

  void _onTooltipAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed ||
        !_overlayShowing ||
        identical(_sideTooltipVisibility.visibleOwner, _tooltipToken)) {
      return;
    }
    _overlayController.hide();
    _overlayShowing = false;
  }

  void _highlightFocus(bool focused) {
    setState(() => _focused = focused);
    if (!_hasSideTooltip) return;
    if (focused) {
      _sideTooltipVisibility.focus(_tooltipToken);
    } else {
      _sideTooltipVisibility.blur(_tooltipToken);
    }
  }

  void _onControlFocusChange(bool focused) {
    if (!mounted) return;
    setState(() => _hasFocus = focused);
  }

  void _handlePressed() {
    if (_hasSideTooltip) KubusPressable.dismissSideTooltips();
    widget.onPressed?.call();
  }

  void _handleHold() {
    if (_hasSideTooltip) KubusPressable.dismissSideTooltips();
    widget.onHold?.call();
  }

  Widget _buildSideTooltipOverlay(BuildContext context) {
    final targetRect = _targetRectInOverlay;
    if (targetRect == null) return const SizedBox.shrink();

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

    final tooltip = ConstrainedBox(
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
                  child: Text(
                    widget.tooltip!,
                    textScaler: TextScaler.noScaling,
                  ),
                ),
              ),
              style: textStyle,
              textAlign: textAlign,
            ),
          ),
        ),
      ),
    );

    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _SideTooltipLayoutDelegate(targetRect: targetRect),
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: FadeTransition(
              opacity: _tooltipOpacity!,
              child: tooltip,
            ),
          ),
        ),
      ),
    );
  }

  // Directional traversal may wrap or the viewport may shrink around a
  // stationary focus. Reveal either edge after the final layout.
  void _reveal() {
    if (!_hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasFocus) return;
      final scroll = Scrollable.maybeOf(context)?.position;
      if (scroll == null) return;
      final box = context.findRenderObject()!;
      scroll.ensureVisible(box,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      scroll.ensureVisible(box,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  @override
  void didPushNext() => KubusPressable.dismissSideTooltips();

  @override
  void didPopNext() => KubusPressable.dismissSideTooltips();

  @override
  void didPop() => KubusPressable.dismissSideTooltips();

  @override
  void didPush() {}

  @override
  void dispose() {
    if (_hasSideTooltip) {
      _sideTooltipVisibility.removeListener(_syncSideTooltip);
      _sideTooltipVisibility.unregisterPortal();
      _sideTooltipVisibility.remove(_tooltipToken);
      _stopObservingRoute();
      _cancelTimers();
      _tooltipOpacity?.dispose();
      _tooltipAnimation
        ?..removeStatusListener(_onTooltipAnimationStatus)
        ..dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasFocus) {
      MediaQuery.maybeOf(context);
      _reveal();
    }
    final enabled = widget.onPressed != null;
    final hasSideTooltip = _hasSideTooltip;
    Widget control = FocusableActionDetector(
      enabled: enabled,
      focusNode: widget.focusNode,
      onFocusChange: _onControlFocusChange,
      mouseCursor:
          enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onShowFocusHighlight: _highlightFocus,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (hasSideTooltip) {
              _handlePressed();
            } else {
              widget.onPressed?.call();
            }
            return null;
          },
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) {
            if (hasSideTooltip) {
              _handlePressed();
            } else {
              widget.onPressed?.call();
            }
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown:
            hasSideTooltip ? (_) => KubusPressable.dismissSideTooltips() : null,
        onTap: hasSideTooltip ? _handlePressed : widget.onPressed,
        onLongPress: widget.onHold == null
            ? null
            : (hasSideTooltip ? _handleHold : widget.onHold),
        onSecondaryTapDown:
            hasSideTooltip ? (_) => KubusPressable.dismissSideTooltips() : null,
        onSecondaryTap: widget.onHold == null
            ? null
            : (hasSideTooltip ? _handleHold : widget.onHold),
        child: CustomPaint(
          foregroundPainter: _focused && enabled
              ? _FocusFramePainter(
                  widget.focusColor ?? KubusFamilyColors.of(context).active,
                  widget.focusGap,
                )
              : null,
          child: ExcludeSemantics(child: widget.child),
        ),
      ),
    );

    if (hasSideTooltip) {
      control = MouseRegion(
        onEnter: _onPointerEnter,
        onExit: _onPointerExit,
        child: OverlayPortal(
          controller: _overlayController,
          overlayChildBuilder: _buildSideTooltipOverlay,
          child: control,
        ),
      );
    } else if (widget.tooltip != null) {
      control = Tooltip(
        positionDelegate: null,
        // Flutter also exposes the overlay's painted text as a separate
        // semantics node. Only the button should speak the place name.
        message: widget.tooltip,
        ignorePointer: true,
        excludeFromSemantics: true,
        // A long press belongs to onHold; the mouse still shows the words.
        triggerMode: widget.onHold == null ? null : TooltipTriggerMode.manual,
        child: control,
      );
    }
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.selected,
        label: widget.label,
        hint: widget.hint,
        onTap: widget.onPressed,
        onLongPress: widget.onHold,
        onLongPressHint: widget.holdHint,
        child: control,
      ),
    );
  }
}

class _SideTooltipLayoutDelegate extends SingleChildLayoutDelegate {
  const _SideTooltipLayoutDelegate({required this.targetRect});

  final Rect targetRect;

  @override
  Size getSize(BoxConstraints constraints) => constraints.biggest;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(constraints.biggest);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    return KubusPressable.sideTooltipOffset(
      TooltipPositionContext(
        target: targetRect.center,
        targetSize: targetRect.size,
        tooltipSize: childSize,
        overlaySize: size,
        verticalOffset: 0,
      ),
    );
  }

  @override
  bool shouldRelayout(covariant _SideTooltipLayoutDelegate oldDelegate) =>
      targetRect != oldDelegate.targetRect;
}

class _FocusFramePainter extends CustomPainter {
  const _FocusFramePainter(this.color, this.gap);

  final Color color;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final out = gap + KubusPressable.focusWidth / 2;
    canvas.drawRect(
      (Offset.zero & size).inflate(out),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = KubusPressable.focusWidth,
    );
  }

  @override
  bool shouldRepaint(_FocusFramePainter old) =>
      old.color != color || old.gap != gap;
}
