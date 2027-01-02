import 'package:flutter/material.dart';
import '../utils/kubus_family_tokens.dart';
import 'states/kubus_product_states.dart';

/// The shared empty state: heading and one sentence on the ground (plan S4).

class EmptyStateCard extends StatelessWidget {
  final String title;
  final String description;

  const EmptyStateCard({
    super.key,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return _family(context, '$title. $description');
  }

  /// The look of [KubusStateView]: heading and sentence on the ground, on the
  /// start edge.
  Widget _family(BuildContext context, String label) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Placed edge to edge the state brings the gutter itself; inside a
        // padded column it stands on that column's edge.
        final edgeToEdge =
            constraints.maxWidth >= MediaQuery.sizeOf(context).width;
        final padding = EdgeInsets.symmetric(
          vertical: KubusSpace.s13,
          horizontal: edgeToEdge ? KubusSpace.s21 : 0,
        );
        Widget content = KubusStateBody(
          compact: true,
          title: title,
          description: description,
        );
        // A fixed-height slot is filled, and scrolls when the words are
        // taller than it.
        final fill = constraints.hasTightHeight;
        if (fill) content = SingleChildScrollView(child: content);
        return Semantics(
          container: true,
          explicitChildNodes: true,
          liveRegion: true,
          label: label,
          child: Container(
            width: constraints.maxWidth.isFinite ? double.infinity : null,
            height: fill ? constraints.maxHeight : null,
            padding: padding,
            alignment: fill ? Alignment.centerLeft : null,
            child: content,
          ),
        );
      },
    );
  }
}
