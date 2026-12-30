import 'package:flutter/widgets.dart';

/// A place that answers a tap and says so with the pointer.
///
/// For pictures, lines of text and other parts that open something without
/// being a button. It adds nothing for a keyboard or a screen reader: that
/// belongs to the control around it.
class KubusTapArea extends StatelessWidget {
  const KubusTapArea({
    super.key,
    required this.onTap,
    this.behavior,
    this.excludeFromSemantics = false,
    this.child,
  });

  final VoidCallback? onTap;
  final HitTestBehavior? behavior;
  final bool excludeFromSemantics;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        behavior: behavior,
        excludeFromSemantics: excludeFromSemantics,
        onTap: onTap,
        child: child,
      ),
    );
  }
}
