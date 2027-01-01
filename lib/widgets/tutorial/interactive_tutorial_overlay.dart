import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_pointer_shield.dart';
import '../common/kubus_square_button.dart';
import '../home/home_parts.dart';
import '../navigation/kubus_island.dart';

class TutorialStepDefinition {
  final GlobalKey? targetKey;
  final String? targetLabel;
  final String title;
  final String body;

  /// If provided, tapping the highlighted region will invoke this.
  final VoidCallback? onTargetTap;

  /// If true, tapping the highlighted region also advances to next step.
  final bool advanceOnTargetTap;

  /// If true, tapping the highlighted region on the last step completes it.
  ///
  /// Last-step target taps are visual-only by default so accidental map/control
  /// taps cannot silently dismiss and persist the tutorial.
  final bool dismissOnTargetTapWhenLast;

  /// If true, the tooltip card aligns its RIGHT edge to the target's right edge
  /// (useful for UI controls anchored near the window's right edge).
  final bool tooltipAlignToTargetRightEdge;

  const TutorialStepDefinition({
    required this.title,
    required this.body,
    this.targetKey,
    this.targetLabel,
    this.onTargetTap,
    this.advanceOnTargetTap = false,
    this.dismissOnTargetTapWhenLast = false,
    this.tooltipAlignToTargetRightEdge = false,
  });
}

/// Full-screen coach-mark overlay that highlights a target widget (via [GlobalKey])
/// and renders a square family card with step controls.
class InteractiveTutorialOverlay extends StatefulWidget {
  final List<TutorialStepDefinition> steps;
  final int currentIndex;
  final String sessionKey;
  final FocusNode? mainActionFocusNode;

  final VoidCallback onNext;
  final VoidCallback onBack;
  final VoidCallback onSkip;

  final String skipLabel;
  final String backLabel;
  final String nextLabel;
  final String doneLabel;

  const InteractiveTutorialOverlay({
    super.key,
    this.sessionKey = 'default',
    this.mainActionFocusNode,
    required this.steps,
    required this.currentIndex,
    required this.onNext,
    required this.onBack,
    required this.onSkip,
    required this.skipLabel,
    required this.backLabel,
    required this.nextLabel,
    required this.doneLabel,
  });

  /// Root widget key for tests.
  static const Key overlayRootKey =
      ValueKey<String>('kubus_tutorial_overlay_root');

  /// Tooltip card key for tests.
  static const Key tooltipKey = ValueKey<String>('kubus_tutorial_tooltip');

  /// Highlight tap region key for tests.
  static const Key highlightTapRegionKey =
      ValueKey<String>('kubus_tutorial_highlight_tap_region');

  /// Full-screen modal pointer gate key for tests.
  static const Key modalPointerGateKey =
      ValueKey<String>('kubus_tutorial_modal_pointer_gate');

  @override
  State<InteractiveTutorialOverlay> createState() =>
      _InteractiveTutorialOverlayState();
}

class _InteractiveTutorialOverlayState extends State<InteractiveTutorialOverlay>
    with WidgetsBindingObserver {
  static const int _maxGeometryRetryCount = 30;

  Rect? _lastValidTargetRectGlobal;
  Rect? _lastValidTargetRectLocal;
  int _geometryRetryCount = 0;
  bool _geometryRetryScheduled = false;
  final FocusNode _targetFocusNode =
      FocusNode(debugLabel: 'tutorial highlighted target');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback(_followTarget);
  }

  /// The page under the tour may still be arriving when a step is measured:
  /// after every frame drawn anyway the ring goes where its target stands.
  void _followTarget(Duration _) {
    if (!mounted) return;
    final steps = widget.steps;
    final index = widget.currentIndex;
    final drawn = _lastValidTargetRectGlobal;
    if (drawn != null && index >= 0 && index < steps.length) {
      final now = _targetRectGlobal(steps[index], quiet: true);
      if (now != null && !_sameRect(now, drawn)) setState(() {});
    }
    WidgetsBinding.instance.addPostFrameCallback(_followTarget);
  }

  bool _sameRect(Rect a, Rect b) =>
      (a.left - b.left).abs() < .5 &&
      (a.top - b.top).abs() < .5 &&
      (a.right - b.right).abs() < .5 &&
      (a.bottom - b.bottom).abs() < .5;

  @override
  void didUpdateWidget(covariant InteractiveTutorialOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionKey != widget.sessionKey) {
      _debugLog(
        'sessionChanged old=${oldWidget.sessionKey} '
        'new=${widget.sessionKey}; clearing cached geometry',
      );
      _clearCachedGeometry();
      return;
    }
    if (widget.steps.isEmpty && oldWidget.steps.isNotEmpty) {
      _debugLog('stepsEmpty: clearing cached geometry');
      _clearCachedGeometry();
      return;
    }
    if (oldWidget.currentIndex != widget.currentIndex) {
      _debugLog(
        'stepChanged oldIndex=${oldWidget.currentIndex} '
        'newIndex=${widget.currentIndex}; clearing cached geometry',
      );
      _clearCachedGeometry();
    }
  }

  @override
  void didChangeMetrics() {
    _debugLog('didChangeMetrics: scheduling geometry refresh');
    _scheduleGeometryRetry(reason: 'metrics');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _debugLog('didChangeAppLifecycleState: state=$state');
    if (state == AppLifecycleState.resumed) {
      _scheduleGeometryRetry(reason: 'lifecycle-resumed');
    }
  }

  @override
  void dispose() {
    _clearCachedGeometry();
    _targetFocusNode.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _clearCachedGeometry() {
    _lastValidTargetRectGlobal = null;
    _lastValidTargetRectLocal = null;
    _geometryRetryCount = 0;
    _geometryRetryScheduled = false;
  }

  bool _isRectUsable(Rect rect) {
    if (!rect.left.isFinite ||
        !rect.top.isFinite ||
        !rect.right.isFinite ||
        !rect.bottom.isFinite) {
      return false;
    }
    if (rect.width <= 0 || rect.height <= 0) return false;
    // Reject pathological values that can appear during transient web layouts.
    const maxAbs = 1e7;
    if (rect.left.abs() > maxAbs ||
        rect.top.abs() > maxAbs ||
        rect.right.abs() > maxAbs ||
        rect.bottom.abs() > maxAbs) {
      return false;
    }
    return true;
  }

  Rect? _targetRectGlobal(TutorialStepDefinition step, {bool quiet = false}) {
    final key = step.targetKey;
    if (key == null) {
      _debugLog('targetRect: no targetKey step="${step.title}"');
      return null;
    }
    final ctx = key.currentContext;
    if (ctx == null || !ctx.mounted) {
      _debugLog(
        'targetRect: missing context mounted=${ctx?.mounted} '
        'step="${step.title}"',
      );
      return null;
    }

    RenderObject? rawRender;
    try {
      rawRender = ctx.findRenderObject();
    } catch (error) {
      _debugLog('targetRect: findRenderObject failed error=$error');
      return null;
    }
    final render = rawRender;
    if (render is! RenderBox) {
      _debugLog(
          'targetRect: render is not RenderBox type=${render.runtimeType}');
      return null;
    }
    if (!render.attached || !render.hasSize) {
      _debugLog(
        'targetRect: invalid render attached=${render.attached} '
        'hasSize=${render.hasSize} step="${step.title}"',
      );
      return null;
    }
    final size = render.size;
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      _debugLog('targetRect: invalid size=$size step="${step.title}"');
      return null;
    }

    try {
      final offset = render.localToGlobal(Offset.zero);
      if (!offset.dx.isFinite || !offset.dy.isFinite) {
        _debugLog('targetRect: invalid offset=$offset step="${step.title}"');
        return null;
      }
      final rect = offset & size;
      if (!_isRectUsable(rect)) {
        _debugLog('targetRect: unusable rect=$rect step="${step.title}"');
        return null;
      }
      if (!quiet) {
        _debugLog('targetRect: valid global=$rect step="${step.title}"');
      }
      return rect;
    } catch (error) {
      // Web can briefly surface detached/invalid transforms during layout.
      _debugLog('targetRect: localToGlobal failed error=$error');
      return null;
    }
  }

  Rect? _convertGlobalRectToLocal({
    required Rect globalRect,
    required RenderBox overlayBox,
  }) {
    if (!overlayBox.attached || !overlayBox.hasSize) {
      _debugLog(
        'overlayBox: invalid attached=${overlayBox.attached} '
        'hasSize=${overlayBox.hasSize}',
      );
      return null;
    }

    try {
      final topLeft = overlayBox.globalToLocal(globalRect.topLeft);
      final bottomRight = overlayBox.globalToLocal(globalRect.bottomRight);
      if (!topLeft.dx.isFinite ||
          !topLeft.dy.isFinite ||
          !bottomRight.dx.isFinite ||
          !bottomRight.dy.isFinite) {
        _debugLog(
          'rectLocal: invalid points topLeft=$topLeft '
          'bottomRight=$bottomRight',
        );
        return null;
      }
      final rect = Rect.fromPoints(topLeft, bottomRight);
      if (!_isRectUsable(rect)) {
        _debugLog('rectLocal: unusable rect=$rect');
        return null;
      }
      return rect;
    } catch (error) {
      _debugLog('rectLocal: conversion failed error=$error');
      return null;
    }
  }

  void _scheduleGeometryRetry({required String reason}) {
    if (!mounted) return;
    if (_geometryRetryScheduled) return;
    if (_geometryRetryCount >= _maxGeometryRetryCount) {
      _debugLog(
        'geometryRetry: max reached reason=$reason '
        'count=$_geometryRetryCount',
      );
      return;
    }
    _geometryRetryScheduled = true;
    _geometryRetryCount += 1;
    _debugLog(
      'geometryRetry: scheduled reason=$reason count=$_geometryRetryCount',
    );
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      await SchedulerBinding.instance.endOfFrame;
      if (!mounted) return;
      _geometryRetryScheduled = false;
      _debugLog(
        'geometryRetry: repaint reason=$reason count=$_geometryRetryCount',
      );
      setState(() {});
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) {
      _debugLog('build: returning shrink reason=empty-steps');
      return const SizedBox.shrink();
    }
    if (widget.currentIndex < 0 || widget.currentIndex >= widget.steps.length) {
      _debugLog(
        'build: returning shrink reason=invalid-index '
        'index=${widget.currentIndex} steps=${widget.steps.length}',
      );
      return const SizedBox.shrink();
    }
    final step = widget.steps[widget.currentIndex];
    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.of(context);
        final size = constraints.biggest;
        if (!size.width.isFinite ||
            !size.height.isFinite ||
            size.width <= 0 ||
            size.height <= 0) {
          _debugLog(
            'build: returning shrink reason=invalid-layout-size size=$size',
          );
          return const SizedBox.shrink();
        }

        final overlayRender = context.findRenderObject();
        final overlayBox = overlayRender is RenderBox &&
                overlayRender.attached &&
                overlayRender.hasSize
            ? overlayRender
            : null;

        final rectGlobal = _targetRectGlobal(step);
        final currentRectLocal = (rectGlobal != null && overlayBox != null)
            ? _convertGlobalRectToLocal(
                globalRect: rectGlobal,
                overlayBox: overlayBox,
              )
            : null;

        Rect? rectLocal = currentRectLocal;
        if (rectGlobal != null && currentRectLocal != null) {
          _lastValidTargetRectGlobal = rectGlobal;
          _lastValidTargetRectLocal = currentRectLocal;
          _geometryRetryCount = 0;
        } else if (_lastValidTargetRectGlobal != null && overlayBox != null) {
          rectLocal = _convertGlobalRectToLocal(
                globalRect: _lastValidTargetRectGlobal!,
                overlayBox: overlayBox,
              ) ??
              _lastValidTargetRectLocal;
          _debugLog(
            'geometry: using cached rect global=$_lastValidTargetRectGlobal '
            'local=$rectLocal',
          );
        } else if (_lastValidTargetRectLocal != null) {
          rectLocal = _lastValidTargetRectLocal;
          _debugLog('geometry: using cached local rect=$rectLocal');
        }

        final targetHasContext = step.targetKey?.currentContext != null;
        final currentGeometryValid = rectGlobal != null &&
            currentRectLocal != null &&
            _isRectUsable(currentRectLocal);
        if (!currentGeometryValid && targetHasContext) {
          _scheduleGeometryRetry(reason: 'invalid-target-geometry');
        }

        // Expand the highlight a bit so it feels forgiving.
        final inflated = rectLocal?.inflate(10);
        final highlightRect =
            inflated != null && _isRectUsable(inflated) ? inflated : null;
        _debugLog(
          'buildGeometry index=${widget.currentIndex} step="${step.title}" '
          'targetHasContext=$targetHasContext '
          'overlayBoxValid=${overlayBox != null} '
          'rectGlobalValid=${rectGlobal != null} '
          'rectLocalValid=${rectLocal != null} '
          'highlightValid=${highlightRect != null}',
        );

        final isLast = widget.currentIndex == widget.steps.length - 1;
        final stepLabel = '${widget.currentIndex + 1} / ${widget.steps.length}';

        void handleTargetTap() {
          final onTargetTap = step.onTargetTap;
          final shouldAdvance = step.advanceOnTargetTap && !isLast;
          final shouldDismiss = step.dismissOnTargetTapWhenLast && isLast;
          _debugLog(
            'targetTap index=${widget.currentIndex} step="${step.title}" '
            'isLast=$isLast advanceOnTargetTap=${step.advanceOnTargetTap} '
            'dismissOnTargetTapWhenLast=${step.dismissOnTargetTapWhenLast} '
            'hasOnTargetTap=${onTargetTap != null} '
            'willCallOnNext=${shouldAdvance || shouldDismiss}',
          );
          if (onTargetTap == null && !shouldAdvance && !shouldDismiss) return;

          // Web pointer dispatch can become unstable if tutorial callbacks
          // mutate layout synchronously during the active tap sequence.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _debugLog(
              'targetTapCallback index=${widget.currentIndex} step="${step.title}" '
              'callingOnTargetTap=${onTargetTap != null} '
              'callingOnNext=${shouldAdvance || shouldDismiss}',
            );
            onTargetTap?.call();
            if (shouldAdvance || shouldDismiss) {
              widget.onNext();
            }
          });
          WidgetsBinding.instance.scheduleFrame();
        }

        final shouldHandleTargetTap = highlightRect != null &&
            (step.onTargetTap != null ||
                step.advanceOnTargetTap ||
                step.dismissOnTargetTapWhenLast);

        void handleSkipTap() {
          _debugLog(
            'skipTap index=${widget.currentIndex} step="${step.title}" '
            'isLast=$isLast willDismiss=true',
          );
          widget.onSkip();
        }

        void handleBackTap() {
          _debugLog(
            'backTap index=${widget.currentIndex} step="${step.title}" '
            'isLast=$isLast',
          );
          widget.onBack();
        }

        void handleNextTap() {
          _debugLog(
            '${isLast ? 'doneTap' : 'nextTap'} index=${widget.currentIndex} '
            'step="${step.title}" isLast=$isLast willCallOnNext=true',
          );
          widget.onNext();
        }

        final double islandBottomClearance =
            size.width < KubusIslandMetrics.uprightFrom
                ? math
                    .max(
                      media.padding.bottom,
                      KubusIslandMetrics.contentClearance(context),
                    )
                    .toDouble()
                : media.padding.bottom;
        final islandLeftClearance =
            KubusIslandMetrics.uprightInsetOrZero(size.width);

        return SizedBox.expand(
          key: InteractiveTutorialOverlay.overlayRootKey,
          // The guide lies over the map, which would take its taps on the web.
          child: KubusPointerShield(
              intercepting: kIsWeb,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Listener(
                      key: InteractiveTutorialOverlay.modalPointerGateKey,
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (_) {},
                      onPointerMove: (_) {},
                      onPointerUp: (_) {},
                      onPointerCancel: (_) {},
                      onPointerSignal: (_) {},
                      child: CustomPaint(
                        painter: _CoachMarkPainter(
                          highlightRect: highlightRect,
                          color: Colors.black.withValues(alpha: 0.55),
                          accent: KubusFamilyColors.of(context).ink,
                        ),
                      ),
                    ),
                  ),
                  if (shouldHandleTargetTap)
                    Positioned.fromRect(
                      rect: highlightRect,
                      child: KubusPressable(
                        key: InteractiveTutorialOverlay.highlightTapRegionKey,
                        label: step.targetLabel ?? step.title,
                        onPressed: handleTargetTap,
                        focusNode: _targetFocusNode,
                        focusGap: 0,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  CustomSingleChildLayout(
                    delegate: _TutorialCardLayout(
                      targetRect: highlightRect,
                      topInset: media.padding.top + 14,
                      // The card ends on the line where the page content ends, so it
                      // covers the Nearby control whole instead of leaving a sliver.
                      bottomInset: math.max(islandBottomClearance, 14.0),
                      // On a tablet that control is wider than the card, so the
                      // card stands clear above it.
                      footLift: size.width >= 600 &&
                              size.width < KubusIslandMetrics.uprightFrom
                          ? KubusSpace.s55 + KubusSpace.s21
                          : 0,
                      leftInset: islandLeftClearance,
                      // The discovery path at the wide map's right edge.
                      rightInset: size.width < KubusIslandMetrics.uprightFrom
                          ? 0
                          : 40 + 324 + KubusSpace.s13,
                      offsetDepth: KubusOffsetBlock.depthOf(context),
                      alignRightEdge: step.tooltipAlignToTargetRightEdge,
                    ),
                    child: KeyedSubtree(
                      key: InteractiveTutorialOverlay.tooltipKey,
                      child: _TutorialTooltipCard(
                        title: step.title,
                        body: step.body,
                        stepLabel: stepLabel,
                        skipLabel: widget.skipLabel,
                        backLabel: widget.backLabel,
                        nextLabel: isLast ? widget.doneLabel : widget.nextLabel,
                        showBack: widget.currentIndex > 0,
                        mainActionFocusNode: widget.mainActionFocusNode,
                        onSkip: handleSkipTap,
                        onBack: handleBackTap,
                        onNext: handleNextTap,
                      ),
                    ),
                  ),
                ],
              )),
        );
      },
    );
  }

  void _debugLog(String message) {
    if (!kDebugMode) return;
    debugPrint('InteractiveTutorialOverlay: $message');
  }
}

class _CoachMarkPainter extends CustomPainter {
  final Rect? highlightRect;
  final Color color;
  final Color accent;

  _CoachMarkPainter({
    required this.highlightRect,
    required this.color,
    required this.accent,
  });

  bool _isRectUsable(Rect rect) {
    return rect.left.isFinite &&
        rect.top.isFinite &&
        rect.right.isFinite &&
        rect.bottom.isFinite &&
        rect.width > 0 &&
        rect.height > 0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    final full = Rect.fromLTWH(0, 0, size.width, size.height);

    final overlayPath = Path()..addRect(full);
    final paint = Paint()..color = color;

    if (highlightRect == null || !_isRectUsable(highlightRect!)) {
      canvas.drawPath(overlayPath, paint);
      return;
    }

    try {
      final maskedPath = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(full)
        ..addRect(highlightRect!);

      canvas.drawPath(maskedPath, paint);

      final ringPaint = Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;
      canvas.drawRect(highlightRect!, ringPaint);
    } catch (_) {
      // On web, invalid transient geometry should fall back to a plain scrim.
      canvas.drawPath(overlayPath, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CoachMarkPainter oldDelegate) {
    return oldDelegate.highlightRect != highlightRect ||
        oldDelegate.color != color ||
        oldDelegate.accent != accent;
  }
}

class _TutorialTooltipCard extends StatelessWidget {
  final String title;
  final String body;
  final String stepLabel;
  final String skipLabel;

  final String backLabel;
  final String nextLabel;
  final bool showBack;
  final VoidCallback onBack;
  final VoidCallback onSkip;
  final VoidCallback onNext;
  final FocusNode? mainActionFocusNode;

  const _TutorialTooltipCard({
    required this.title,
    required this.body,
    required this.stepLabel,
    required this.skipLabel,
    required this.backLabel,
    required this.nextLabel,
    required this.showBack,
    required this.onSkip,
    required this.onBack,
    required this.onNext,
    required this.mainActionFocusNode,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: KubusFamilyBrandText(title, style: type.rowTitle)),
            const SizedBox(width: 13),
            Text(stepLabel, style: type.small),
          ],
        ),
        const SizedBox(height: 13),
        KubusFamilyBrandText(body, style: type.body),
      ],
    );
    final actions = Wrap(
      spacing: 13,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        HomeLink(skipLabel, onSkip, start: true),
        if (showBack) HomeLink(backLabel, onBack, start: true),
        KubusSquareButton(
          label: nextLabel,
          onPressed: onNext,
          focusNode: mainActionFocusNode,
        ),
      ],
    );
    return KubusOffsetBlock(
      child: Material(
        color: colors.ground,
        child: Padding(
          padding: const EdgeInsets.all(21),
          child: LayoutBuilder(builder: (context, room) {
            // On a low window the words scroll and the way on stands. Only
            // large text in such a window leaves no room for both: then all of
            // it scrolls.
            final stands =
                room.maxHeight >= MediaQuery.textScalerOf(context).scale(150);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: stands
                        ? words
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                                words,
                                const SizedBox(height: 21),
                                actions
                              ]),
                  ),
                ),
                if (stands) ...[const SizedBox(height: 21), actions],
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _TutorialCardLayout extends SingleChildLayoutDelegate {
  const _TutorialCardLayout({
    required this.targetRect,
    required this.topInset,
    required this.bottomInset,
    required this.footLift,
    required this.leftInset,
    required this.rightInset,
    required this.offsetDepth,
    required this.alignRightEdge,
  });

  static const double _edge = 12;
  static const double _gap = 14;
  final Rect? targetRect;
  final double topInset;
  final double bottomInset;

  /// How far a card at the foot of the page stands above its end.
  final double footLift;
  final double leftInset;

  /// What a card at the foot of the page leaves free at the right.
  final double rightInset;
  final double offsetDepth;
  final bool alignRightEdge;

  double _above() => targetRect == null ? 0 : targetRect!.top - topInset - _gap;

  double _below(double height) =>
      targetRect == null ? 0 : height - bottomInset - targetRect!.bottom - _gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final width = math
        .max(
          1.0,
          math.min(
            360.0,
            constraints.maxWidth - leftInset - 2 * _edge - offsetDepth,
          ),
        )
        .toDouble();
    final above = _above();
    final below = _below(constraints.maxHeight);
    final hasClearSide = math.max(above, below) > 0;
    final height = targetRect == null || !hasClearSide
        ? constraints.maxHeight -
            topInset -
            bottomInset -
            // A low window has no room to spare: its card may stand on the row
            // at the foot.
            (targetRect == null || constraints.maxHeight < 440 ? 0 : footLift)
        : math.max(above, below);
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: math.max(1.0, height).toDouble(),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final target = targetRect;
    final centeredX = target == null
        ? (size.width - childSize.width) / 2
        : target.center.dx - childSize.width / 2;
    final preferredX = target != null && alignRightEdge
        ? target.right - childSize.width
        : centeredX;
    final minX = math.max(_edge, leftInset);
    final maxX = math
        .max(minX, size.width - childSize.width - _edge - offsetDepth)
        .toDouble();
    final above = _above();
    final below = _below(size.height);
    final hasClearSide = math.max(above, below) > 0;
    final x = preferredX
        .clamp(
          minX,
          target == null || hasClearSide
              ? maxX
              : math.max(minX, maxX + _edge - math.max(_edge, rightInset)),
        )
        .toDouble();
    final placeBelow = target != null && below >= above;
    // A target that fills the page, as the map does, leaves no side free. Its
    // card stands at the foot, clear of the search at the head. On a low phone
    // it would lie on the middle of the map, where the markers it speaks of
    // stand, so it goes to the head there.
    final foot = size.height - bottomInset - footLift - childSize.height;
    final middle = size.height / 2;
    final low = size.height < 700 &&
        foot < middle + KubusSpace.s21 &&
        topInset + childSize.height + offsetDepth + KubusSpace.s21 <= middle;
    final preferredY = target == null
        ? topInset
        : !hasClearSide
            ? low
                ? topInset
                : foot
            : placeBelow
                ? target.bottom + _gap
                : target.top - _gap - childSize.height;
    final minY = math
        .min(topInset,
            math.max(0.0, size.height - bottomInset - childSize.height))
        .toDouble();
    final maxY =
        math.max(minY, size.height - bottomInset - childSize.height).toDouble();
    final y = preferredY.clamp(minY, maxY).toDouble();
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(covariant _TutorialCardLayout oldDelegate) =>
      oldDelegate.targetRect != targetRect ||
      oldDelegate.topInset != topInset ||
      oldDelegate.bottomInset != bottomInset ||
      oldDelegate.footLift != footLift ||
      oldDelegate.leftInset != leftInset ||
      oldDelegate.rightInset != rightInset ||
      oldDelegate.offsetDepth != offsetDepth ||
      oldDelegate.alignRightEdge != alignRightEdge;
}
