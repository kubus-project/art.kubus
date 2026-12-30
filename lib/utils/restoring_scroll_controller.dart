import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Returns a page to its stored offset even when its lists arrive after the
/// first frame.
///
/// A plain controller clamps the stored offset to the short first frame and
/// forgets it. This one keeps the wanted offset, applies it once the content is
/// tall enough and drops it as soon as the person scrolls.
class RestoringScrollController extends ScrollController {
  RestoringScrollController({super.debugLabel});

  /// Whether the page at [context] is built again when the visitor comes back
  /// to it, so that it has to remember where it stood.
  static bool isNeededAt(BuildContext context) =>
      PageStorage.maybeOf(context) is PageVisitBucket;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) =>
      _RestoringPosition(
        physics: physics,
        context: context,
        oldPosition: oldPosition,
        initialPixels: initialScrollOffset,
        keepScrollOffset: keepScrollOffset,
        debugLabel: debugLabel,
      );
}

/// What one visit to a page of the wide shell remembers. The shell builds a page
/// again on Back; the same page opened anew is another visit and starts at the
/// top.
class PageVisitBucket extends PageStorageBucket {}

class _RestoringPosition extends ScrollPositionWithSingleContext {
  _RestoringPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    super.initialPixels,
    super.keepScrollOffset,
    super.debugLabel,
  });

  double? _wanted;

  @override
  void restoreScrollOffset() {
    if (hasPixels) return;
    super.restoreScrollOffset();
    if (hasPixels && pixels > 0) _wanted = pixels;
  }

  @override
  void saveScrollOffset() {
    final wanted = _wanted;
    if (wanted == null) return super.saveScrollOffset();
    PageStorage.maybeOf(context.storageContext)
        ?.writeState(context.storageContext, wanted);
  }

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final wanted = _wanted;
    if (wanted != null) {
      final target = wanted.clamp(minScrollExtent, maxScrollExtent).toDouble();
      if (target == wanted) _wanted = null;
      if (target != pixels) {
        correctPixels(target);
        super.applyContentDimensions(minScrollExtent, maxScrollExtent);
        return false;
      }
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }

  // Every way a person (or the app on their behalf) moves the page.
  @override
  void applyUserOffset(double delta) {
    _wanted = null;
    super.applyUserOffset(delta);
  }

  @override
  void pointerScroll(double delta) {
    _wanted = null;
    super.pointerScroll(delta);
  }

  @override
  void jumpTo(double value) {
    _wanted = null;
    super.jumpTo(value);
  }

  @override
  Future<void> animateTo(
    double to, {
    required Duration duration,
    required Curve curve,
  }) {
    _wanted = null;
    return super.animateTo(to, duration: duration, curve: curve);
  }

  @override
  void updateUserScrollDirection(ScrollDirection value) {
    if (value != ScrollDirection.idle) _wanted = null;
    super.updateUserScrollDirection(value);
  }
}
