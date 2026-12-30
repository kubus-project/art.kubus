import 'package:flutter/widgets.dart';

/// Keeps form inputs from changing while their save is in flight.
///
/// Wrap only the inputs. Progress, errors, and ways to leave stay interactive
/// according to the containing form's existing behavior.
class KubusInputsWhileBusy extends StatelessWidget {
  const KubusInputsWhileBusy({
    super.key,
    required this.busy,
    required this.child,
  });

  final bool busy;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: busy,
        child: ExcludeFocus(excluding: busy, child: child),
      );
}
