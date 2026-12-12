import 'package:flutter/material.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_color_roles.dart';
import 'common/kubus_flat_link.dart';
import 'kubus_button.dart';

/// Flat PRODUCT v5 empty/error state: a surface with a hairline rule, a
/// subtle icon, a title, one sentence of guidance and — only when the viewer
/// can actually perform it — one secondary next-step action. Never glass.
/// Or, with [flat], the same content on the ground with no fill, border or
/// radius, and the action as a square text link.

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
  /// Other screens keep the surface with its hairline.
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
    final radius = BorderRadius.circular(KubusRadius.surface);
    // A search with no match has one thing to say; the flat state says it once.
    final showDescription = !flat || description.trim() != title.trim();
    final resolvedSemanticsLabel =
        semanticsLabel ?? (showDescription ? '$title. $description' : title);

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
                Icon(icon, size: 32, color: roles.foregroundSubtle),
                const SizedBox(height: KubusSpacing.sm),
                Text(
                  title,
                  // The flat state's own node already speaks both lines.
                  semanticsLabel: flat ? '' : null,
                  textAlign: TextAlign.center,
                  style: flat
                      ? KubusTextStyles.flatListHead.copyWith(
                          color: roles.foreground,
                        )
                      : KubusTextStyles.sectionTitle.copyWith(
                          color: roles.foreground,
                          fontWeight: FontWeight.w700,
                        ),
                ),
                if (showDescription) ...[
                  const SizedBox(height: KubusSpacing.xs + KubusSpacing.xxs),
                  Text(
                    description,
                    semanticsLabel: flat ? '' : null,
                    textAlign: TextAlign.center,
                    style: flat
                        ? KubusTypography.content(
                            fontSize: 15,
                            height: 1.45,
                            color: roles.foregroundMuted,
                          )
                        : KubusTypography.textTheme.bodyMedium?.copyWith(
                            color: roles.foregroundMuted,
                            height: 1.4,
                          ),
                  ),
                ],
                if (showAction && onAction != null && actionLabel != null) ...[
                  SizedBox(height: flat ? KubusSpacing.sm : KubusSpacing.md),
                  if (flat)
                    KubusFlatLink(
                      onPressed: onAction,
                      label: actionLabel!,
                      padding: const EdgeInsets.symmetric(
                        horizontal: KubusSpacing.md,
                      ),
                    )
                  else
                    KubusButton(
                      onPressed: onAction,
                      label: actionLabel!,
                      variant: KubusButtonVariant.secondary,
                    ),
                ],
              ],
            ),
          ),
        );

        if (hasBoundedWidth || hasBoundedHeight) {
          // The surface below adds padding and a hairline (the flat state only
          // its side padding); size the content to what remains so a
          // fixed-height slot never overflows.
          final horizontalInset =
              KubusSpacing.md * 2 + (flat ? 0.0 : KubusSizes.hairline * 2);
          final verticalInset =
              flat ? 0.0 : KubusSpacing.lg * 2 + KubusSizes.hairline * 2;
          content = SizedBox(
            width: hasBoundedWidth
                ? (constraints.maxWidth - horizontalInset)
                    .clamp(0.0, double.infinity)
                : null,
            height: hasBoundedHeight
                ? (constraints.maxHeight - verticalInset)
                    .clamp(0.0, double.infinity)
                : null,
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
            padding: EdgeInsets.symmetric(
              vertical: flat ? 0 : KubusSpacing.lg,
              horizontal: KubusSpacing.md,
            ),
            decoration: flat
                ? null
                : BoxDecoration(
                    color: roles.surface,
                    borderRadius: radius,
                    border: Border.all(
                      color: roles.rule,
                      width: KubusSizes.hairline,
                    ),
                  ),
            child: content,
          ),
        );
      },
    );
  }
}
