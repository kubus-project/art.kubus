import 'dart:async';

import 'package:flutter/widgets.dart';

/// Draws [child] only once the wait has lasted [delay], so a quick read never
/// flashes loading words or a loading mark.
class MapAfterDelay extends StatefulWidget {
  const MapAfterDelay(
      {super.key,
      required this.child,
      this.delay = const Duration(milliseconds: 300)});

  final Widget child;
  final Duration delay;

  @override
  State<MapAfterDelay> createState() => _MapAfterDelayState();
}

class _MapAfterDelayState extends State<MapAfterDelay> {
  Timer? _timer;
  bool _due = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () => setState(() => _due = true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _due ? widget.child : const SizedBox.shrink();
}
