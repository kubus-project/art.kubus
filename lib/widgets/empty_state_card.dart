import 'package:flutter/material.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/kubus_family_tokens.dart';
import 'common/kubus_flat_link.dart';
import 'states/kubus_product_states.dart';
import 'common/kubus_stock_icon.dart';

/// The shared empty state: heading, one sentence and, only when the viewer
/// can perform it, one action, on the ground (plan S4). With [flat], the phone
/// Feed's centred state with its icon.

class EmptyStateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final bool showAction;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? semanticsLabel;

  /// The phone Feed's flat state: the same icon, words and action on the
  /// ground, with no fill, border or radius, the title in Sofia Sans 17/600
  /// and the description at 15 px (contract 4.2), the action a square text
  /// link of at least 48 px (contract 4.3 and 12). It has no vertical padding
  /// of its own, since no box surrounds it: the caller sets the space above.
  final bool flat;

  const EmptyStateCard({
    super.key,
    this.icon = Icons.info_outline,
    required this.title,
    required this.description,
    this.showAction = false,
    this.actionLabel,
    this.onAction,
    this.semanticsLabel,
    this.flat = false,
  });

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    // A search with no match has one thing to say; the flat state says it once.
    final showDescription = !flat || description.trim() != title.trim();
    final resolvedSemanticsLabel =
        semanticsLabel ?? (showDescription ? '$title. $description' : title);

    if (!flat) return _family(context, resolvedSemanticsLabel);

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasBoundedWidth = constraints.maxWidth.isFinite;
        // Fill height only for a fixed-height slot (tight constraints). Under
        // a Center or other loose parent the card sizes to its content
        // instead of stretching into a screen-tall empty box.
        final hasBoundedHeight = constraints.hasTightHeight;

        Widget content = Align(
          // A plain Center would expand to any bounded height; in a loose
          // slot the card hugs its content vertically.
          heightFactor: hasBoundedHeight ? null : 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              // Center content both vertically and horizontally so the icon/text
              // do not hug the top or bottom when the card is placed in a fixed
              // height container (e.g. SizedBox).
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                KubusStockIcon(icon, size: 32, color: roles.foregroundSubtle),
                const SizedBox(height: KubusSpacing.sm),
                Text(
                  title,
                  // The flat state's own node already speaks both lines.
                  semanticsLabel: '',
                  textAlign: TextAlign.center,
                  style: KubusTextStyles.flatListHead.copyWith(
                    color: roles.foreground,
                  ),
                ),
                if (showDescription) ...[
                  const SizedBox(height: KubusSpacing.xs + KubusSpacing.xxs),
                  Text(
                    description,
                    semanticsLabel: '',
                    textAlign: TextAlign.center,
                    style: KubusTypography.content(
                      fontSize: 15,
                      height: 1.45,
                      color: roles.foregroundMuted,
                    ),
                  ),
                ],
                if (showAction && onAction != null && actionLabel != null) ...[
                  const SizedBox(height: KubusSpacing.sm),
                  KubusFlatLink(
                    onPressed: onAction,
                    label: actionLabel!,
                    padding: const EdgeInsets.symmetric(
                      horizontal: KubusSpacing.md,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );

        if (hasBoundedWidth || hasBoundedHeight) {
          const horizontalInset = KubusSpacing.md * 2;
          content = SizedBox(
            width: hasBoundedWidth
                ? (constraints.maxWidth - horizontalInset)
                    .clamp(0.0, double.infinity)
                : null,
            height: hasBoundedHeight ? constraints.maxHeight : null,
            child: content,
          );
        }

        return Semantics(
          container: true,
          explicitChildNodes: true,
          liveRegion: true,
          label: resolvedSemanticsLabel,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
            child: content,
          ),
        );
      },
    );
  }

  /// The look of [KubusStateView]: heading, sentence and one action on the
  /// ground, on the start edge. [icon] is not drawn.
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
          actions: [
            if (showAction && onAction != null && actionLabel != null)
              KubusStateAction(label: actionLabel!, onPressed: onAction!),
          ],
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
