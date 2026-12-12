import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// A layout whose parts are read, and reached with Tab, in the order they are
/// numbered. Flutter orders both by position on the screen, not by child
/// order, so two columns side by side are otherwise read row by row, across
/// the columns.
///
/// Each part inside is a [KubusReadingOrderPart].
class KubusReadingOrder extends StatelessWidget {
  const KubusReadingOrder({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        // A node of its own: the parts are sorted against each other only.
        container: true,
        explicitChildNodes: true,
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: child,
        ),
      );
}

/// One part of a [KubusReadingOrder]. Inside it the order is by position, as
/// everywhere else.
class KubusReadingOrderPart extends StatelessWidget {
  const KubusReadingOrderPart({
    super.key,
    required this.order,
    required this.child,
  });

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusTraversalOrder(
        order: NumericFocusOrder(order.toDouble()),
        child: FocusTraversalGroup(
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            sortKey: OrdinalSortKey(order.toDouble()),
            child: child,
          ),
        ),
      );
}
