import 'package:flutter/material.dart';

/// Back, the step and the head's controls on a page that places them by hand.
///
/// They stand over the page but belong to its first screen: they leave with it
/// when the page is scrolled and never cross the words that come up from
/// below.
class KubusPageCorners extends StatefulWidget {
  const KubusPageCorners({
    super.key,
    required this.page,
    required this.corners,
    this.still = const <Widget>[],
  });

  /// The scrolling page. Its outermost vertical scroll view moves the corners.
  final Widget page;

  /// [Positioned] widgets measured from the page's own edges.
  final List<Widget> corners;

  /// [Positioned] widgets that keep their place while the page moves.
  final List<Widget> still;

  @override
  State<KubusPageCorners> createState() => _KubusPageCornersState();
}

class _KubusPageCornersState extends State<KubusPageCorners> {
  final _offset = ValueNotifier<double>(0);

  bool _follow(Notification notification) {
    final (metrics, depth) = switch (notification) {
      ScrollNotification() => (notification.metrics, notification.depth),
      ScrollMetricsNotification() => (notification.metrics, notification.depth),
      _ => (null, 0),
    };
    if (metrics != null && depth == 0 && metrics.axis == Axis.vertical) {
      _offset.value = metrics.pixels;
    }
    return false;
  }

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: NotificationListener<Notification>(
              onNotification: _follow,
              child: widget.page,
            ),
          ),
          ...widget.still,
          // Cut where the page's words are cut, below a tablet's status bar.
          Positioned.fill(
            child: ClipRect(
              child: ValueListenableBuilder<double>(
                valueListenable: _offset,
                builder: (_, offset, child) => Transform.translate(
                  offset: Offset(0, -offset),
                  child: child,
                ),
                child: Stack(clipBehavior: Clip.none, children: widget.corners),
              ),
            ),
          ),
        ],
      );
}
