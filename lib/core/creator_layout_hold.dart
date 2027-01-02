import 'package:flutter/material.dart';

import '../screens/desktop/desktop_shell.dart';
import '../widgets/creator/flat/unsaved_guard.dart';

/// Keeps the layout a creator began in while it has words that need a choice.
class CreatorLayoutHold extends StatefulWidget {
  const CreatorLayoutHold({
    super.key,
    required this.builder,
  });

  final Widget Function(BuildContext context, bool wide) builder;

  @override
  State<CreatorLayoutHold> createState() => _CreatorLayoutHoldState();
}

class _CreatorLayoutHoldState extends State<CreatorLayoutHold> {
  bool? _previousWide;

  @override
  void initState() {
    super.initState();
    CreatorUnsavedGuard.holding.addListener(_handleHoldingChanged);
  }

  void _handleHoldingChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    CreatorUnsavedGuard.holding.removeListener(_handleHoldingChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = CreatorUnsavedGuard.isHolding && _previousWide != null
        ? _previousWide!
        : DesktopBreakpoints.isDesktop(context);
    _previousWide = wide;
    return widget.builder(context, wide);
  }
}
