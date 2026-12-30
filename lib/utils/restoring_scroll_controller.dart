import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Returns a page to its stored offset even when its lists arrive after the
/// first frame.
///
/// A plain controller clamps the stored offset to the short first frame and
/// forgets it. This one keeps the wanted offset, applies it once the content is
/// tall enough and drops it as soon as the person scrolls.
///
/// The offset is kept under [place], never under a key above the page: a key
/// would hand the same slot to every row, pager and disclosure inside it.
class RestoringScrollController extends ScrollController {
  RestoringScrollController(this.place, {super.debugLabel});

  /// What the page is called in the storage around it.
  final String place;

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
        slot: 'scroll:$place',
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

/// A list of its own frame that stands where it was on the way back to it.
class KeepsPlace extends StatefulWidget {
  const KeepsPlace({super.key, required this.place, required this.builder});

  final String place;

  /// The controller is null where a page is never built again.
  final Widget Function(ScrollController? controller) builder;

  @override
  State<KeepsPlace> createState() => _KeepsPlaceState();
}

class _KeepsPlaceState extends State<KeepsPlace> {
  RestoringScrollController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
        RestoringScrollController.isNeededAt(context)
            ? _controller ??= RestoringScrollController(widget.place)
            : null,
      );
}

/// One row of a list that keeps its place by a key: a pager or a sideways list
/// in the row must not read or write the list's own slot.
class OwnPlace extends StatefulWidget {
  const OwnPlace({super.key, required this.child});

  final Widget child;

  @override
  State<OwnPlace> createState() => _OwnPlaceState();
}

class _OwnPlaceState extends State<OwnPlace> {
  final _bucket = PageStorageBucket();

  @override
  Widget build(BuildContext context) =>
      PageStorage(bucket: _bucket, child: widget.child);
}

class _RestoringPosition extends ScrollPositionWithSingleContext {
  _RestoringPosition({
    required this.slot,
    required super.physics,
    required super.context,
    super.oldPosition,
    super.initialPixels,
    super.keepScrollOffset,
    super.debugLabel,
  });

  final String slot;
  double? _wanted;

  @override
  void restoreScrollOffset() {
    if (hasPixels) return;
    final storage = context.storageContext;
    final kept =
        PageStorage.maybeOf(storage)?.readState(storage, identifier: slot);
    if (kept is! double) return;
    correctPixels(kept);
    if (kept > 0) _wanted = kept;
  }

  @override
  void saveScrollOffset() {
    final storage = context.storageContext;
    PageStorage.maybeOf(storage)
        ?.writeState(storage, _wanted ?? pixels, identifier: slot);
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
