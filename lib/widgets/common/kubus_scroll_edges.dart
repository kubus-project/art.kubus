import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';

/// A thin line where the words of [child] go under a pinned head or foot:
/// nothing is cut along a line nobody can see, and it says there is more.
class KubusScrollEdges extends StatefulWidget {
  const KubusScrollEdges({super.key, required this.child});

  /// The part that scrolls.
  final Widget child;

  @override
  State<KubusScrollEdges> createState() => _KubusScrollEdgesState();
}

class _KubusScrollEdgesState extends State<KubusScrollEdges> {
  bool _above = false;
  bool _below = false;

  void _read(ScrollMetrics metrics, int depth) {
    if (depth != 0 || metrics.axis != Axis.vertical || !mounted) return;
    final above = metrics.extentBefore > .5;
    final below = metrics.extentAfter > .5;
    if (above == _above && below == _below) return;
    setState(() {
      _above = above;
      _below = below;
    });
  }

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: KubusFamilyColors.of(context).offset);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        _read(notification.metrics, notification.depth);
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (notification) {
          _read(notification.metrics, notification.depth);
          return false;
        },
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border(
              top: _above ? line : BorderSide.none,
              bottom: _below ? line : BorderSide.none,
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
