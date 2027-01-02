import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../analytics_consent_prompt.dart';
import 'interactive_tutorial_overlay.dart';
import 'tutorial_overlay_controller.dart';

/// Presents the active tutorial as a modal reading and keyboard layer.
///
/// The application shell remains mounted beneath this sibling overlay. Only
/// its semantics and traversal are blocked while a step is visible. Where a
/// step lets the highlighted control be pressed, the overlay offers that press
/// inside the focus scope.
class TutorialOverlayPresenter extends StatefulWidget {
  const TutorialOverlayPresenter({
    super.key,
    required this.controller,
  });

  final TutorialOverlayController controller;

  static const Key rootKey =
      ValueKey<String>('kubus_tutorial_overlay_presenter');
  static const Key tooltipKey = ValueKey<String>('kubus_tutorial_tooltip');
  static const Key highlightTapRegionKey =
      ValueKey<String>('kubus_tutorial_highlight_tap_region');

  @override
  State<TutorialOverlayPresenter> createState() =>
      _TutorialOverlayPresenterState();
}

class _TutorialOverlayPresenterState extends State<TutorialOverlayPresenter> {
  // Tab from the last control returns to the first: the scope is a closed loop.
  final FocusScopeNode _focusScopeNode =
      FocusScopeNode(debugLabel: 'map tutorial');
  final FocusNode _mainActionFocusNode =
      FocusNode(debugLabel: 'map tutorial main action');

  FocusNode? _focusBeforeTutorial;
  bool _wasVisible = false;
  int? _lastStepIndex;

  @override
  void dispose() {
    _focusScopeNode.dispose();
    _mainActionFocusNode.dispose();
    super.dispose();
  }

  void _updateFocusState({
    required bool visible,
    required int? stepIndex,
  }) {
    final opened = visible && !_wasVisible;
    final advanced = visible && _wasVisible && stepIndex != _lastStepIndex;
    final closed = !visible && _wasVisible;

    if (opened) _focusBeforeTutorial = FocusManager.instance.primaryFocus;
    _wasVisible = visible;
    _lastStepIndex = visible ? stepIndex : null;

    if (opened || advanced) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_wasVisible) return;
        _mainActionFocusNode.requestFocus();
      });
    } else if (closed) {
      final previous = _focusBeforeTutorial;
      _focusBeforeTutorial = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _wasVisible) return;
        if (previous?.context != null && previous!.canRequestFocus) {
          previous.requestFocus();
        } else {
          _focusScopeNode.parent?.nearestScope?.requestFocus();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final driver = widget.controller.driver;
        final promptShowing = AnalyticsConsentQuestionShown.isShowing(context);
        final visible = !promptShowing &&
            driver != null &&
            driver.visible &&
            driver.steps.isNotEmpty;
        _updateFocusState(
          visible: visible,
          stepIndex: visible ? driver.currentIndex : null,
        );

        if (!visible) {
          _debugLog(
            'hidden tutorialId=${widget.controller.tutorialId} '
            'ownerRoute=${widget.controller.ownerRoute} '
            'hasDriver=${driver != null} visible=${driver?.visible} '
            'index=${driver?.currentIndex} steps=${driver?.steps.length}',
          );
          return const SizedBox.shrink();
        }

        final steps = driver.steps;
        final int clampedIndex;
        if (driver.currentIndex < 0) {
          clampedIndex = 0;
        } else if (driver.currentIndex >= steps.length) {
          clampedIndex = steps.length - 1;
        } else {
          clampedIndex = driver.currentIndex;
        }

        final l10n = AppLocalizations.of(context)!;
        _debugLog(
          'visible tutorialId=${widget.controller.tutorialId} '
          'ownerRoute=${widget.controller.ownerRoute} '
          'index=${driver.currentIndex} clampedIndex=$clampedIndex '
          'steps=${steps.length}',
        );

        return KeyedSubtree(
          key: TutorialOverlayPresenter.rootKey,
          child: BlockSemantics(
            child: FocusScope(
              node: _focusScopeNode,
              child: InteractiveTutorialOverlay(
                sessionKey:
                    '${widget.controller.tutorialId}:${widget.controller.ownerRoute}:${driver.hashCode}',
                steps: steps,
                currentIndex: clampedIndex,
                mainActionFocusNode: _mainActionFocusNode,
                onNext: driver.next,
                onBack: driver.back,
                onSkip: () => unawaited(driver.dismiss()),
                skipLabel: l10n.commonSkip,
                backLabel: l10n.commonBack,
                nextLabel: l10n.commonNext,
                doneLabel: l10n.commonDone,
              ),
            ),
          ),
        );
      },
    );
  }

  void _debugLog(String message) {
    if (!kDebugMode) return;
    debugPrint('TutorialOverlayPresenter: $message');
  }
}
