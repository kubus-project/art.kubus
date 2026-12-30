import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Knows whether the last touch was meant for the map.
///
/// On the web the map is a layer of the page beside what Flutter draws. After
/// a finger has left the screen the browser sends a mouse click of its own to
/// whatever lies under that point by then. Flutter has already answered the
/// touch: a sheet has opened, a card has closed, the layers were put in a new
/// order. The click can so arrive on the map although the finger was on a
/// control above it, and the map would close what has just opened or choose a
/// marker behind it.
///
/// A click on the map counts only when the touch before it reached the map.
abstract final class MapTouchWitness {
  /// Longer than any browser waits, also on a slow phone with a full page.
  static const Duration _echo = Duration(milliseconds: 1500);

  static bool _watching = false;
  static int? _mapPointer;
  static bool _above = false;
  static DateTime? _lastTouch;

  /// Starts to watch. Only the web has clicks that follow a touch.
  static void watch() {
    if (_watching) return;
    _watching = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @visibleForTesting
  static void stop() {
    if (_watching) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    }
    _watching = false;
    _mapPointer = null;
    _above = false;
    _lastTouch = null;
  }

  /// Whether a click that arrives at the map now is only the follow-up of a
  /// touch on something above it.
  static bool get clickIsAnEcho {
    final last = _lastTouch;
    return _above && last != null && DateTime.now().difference(last) < _echo;
  }

  static void _reachedMap(PointerDownEvent event) =>
      _mapPointer = event.pointer;

  // Runs after every widget under the finger has had the event.
  static void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) {
      _above = event.pointer != _mapPointer;
    } else if (event is! PointerUpEvent && event is! PointerCancelEvent) {
      return;
    }
    _lastTouch = DateTime.now();
  }
}

/// The map itself, for [MapTouchWitness]: a touch that arrives here was meant
/// for the map.
class MapTouchArea extends StatelessWidget {
  const MapTouchArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: MapTouchWitness._reachedMap,
        child: child,
      );
}
