import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import 'kubus_atmosphere.dart';
import 'kubus_family_brand.dart';
import 'kubus_stock_icon.dart';

/// PRODUCT v5 destination tile (settings destinations and similar management
/// shortcuts): a full-width row with the title, an optional one-line subtitle,
/// an optional [status] and the arrow.
///
/// One semantic idea per layer: the title names the destination, the
/// destination's contextual colour (map teal, studio coral, institution
/// blue, governance green, …) sets the field and the edge light, and the
/// destination's glyph sits lightly cropped in the trailing corner as
/// decorative identity, for scanability in long lists. There is no foreground
/// icon box: it would only repeat what the title, colour and glyph already say.
///
/// The ghost glyph uses [KubusGhostGlyphPlacement.row] (row-height glyph
/// cropped at the top edge only, left of the arrow lane). It is never pushed
/// off the frame.
///
/// Hover contract (pointer only; touch never hovers):
///
/// - the tile floats ([KubusHoverResponse]): it rises
///   [KubusHoverResponse.liftDistance] over 180 ms ease-out and then keeps
///   drifting gently while the pointer stays, with a soft contextual accent
///   shadow ([KubusHoverResponse.accentShadow]), a stronger accent field and
///   edge, the ghost glyph's inward drift, scale and counter-float, and a
///   stronger leading indicator. Nothing reflows: the surface moves as one
///   painted unit.
/// - reduced motion: no animation. The tile takes its lifted position, field,
///   edge, indicator and shadow at once and stays still: no float, no glyph
///   drift or scale.
///
/// The title owns the button semantics (the optional [subtitle] is its hint);
/// the glyph and arrow are excluded from the tree. Minimum 44 px target,
/// titles wrap to two lines and the tile grows with the text. The tile fills
/// its slot.
class KubusActionTile extends StatelessWidget {
  const KubusActionTile({
    super.key,
    required this.title,
    required this.icon,
    required this.accent,
    required this.onTap,
    this.subtitle,
    this.status,
  });

  final String title;

  /// Destination glyph, drawn as the tile's cropped ghost glyph.
  final IconData icon;

  /// Destination colour from [KubusColorRoles] / `AppColorUtils`.
  final Color accent;
  final VoidCallback onTap;

  /// One-line explanation under the title.
  final String? subtitle;

  /// A state that coexists with the destination (verification, connection,
  /// locked, labs), shown before the arrow. It says something the title does
  /// not, so it is not a second identity.
  final Widget? status;

  /// Trailing space a compact row keeps free of its ghost glyph: the end
  /// padding, the 16 px arrow and a small gap.
  static const double compactArrowLane = KubusSpacing.md + 16 + KubusSpacing.sm;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final brightness = Theme.of(context).brightness;
    // An empty subtitle is none.
    final shownSubtitle = (subtitle ?? '').isEmpty ? null : subtitle;
    final hasSubtitle = shownSubtitle != null;
    final radius = BorderRadius.circular(KubusRadius.md);

    // The label and hint above speak the copy once; a [status] keeps its own
    // semantics so a verified / locked / advanced state is still announced.
    final titleText = ExcludeSemantics(
      child: KubusFamilyBrandText(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.start,
        style: KubusTextStyles.detailCardTitle.copyWith(
          color: roles.foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    final subtitleText = hasSubtitle
        ? ExcludeSemantics(
            child: Text(
              shownSubtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: KubusTextStyles.detailCaption.copyWith(
                color: roles.foregroundMuted,
              ),
            ),
          )
        : null;

    // At large text a trailing status would squeeze the copy to nothing, so it
    // moves above the title instead.
    Widget body() {
      final statusAbove = status != null &&
          MediaQuery.textScalerOf(context).scale(14) >= 14 * 1.4;
      return Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (statusAbove) ...[
                  status!,
                  const SizedBox(height: KubusSpacing.xs),
                ],
                titleText,
                if (subtitleText != null) ...[
                  const SizedBox(height: KubusSpacing.xxs),
                  subtitleText,
                ],
              ],
            ),
          ),
          if (status != null && !statusAbove) ...[
            const SizedBox(width: KubusSpacing.sm),
            status!,
          ],
          const SizedBox(width: KubusSpacing.md),
          ExcludeSemantics(
            child: KubusStockIcon(Icons.arrow_forward, size: 16, color: accent),
          ),
        ],
      );
    }

    final double resolvedMinHeight = hasSubtitle ? 64 : 52;

    return Semantics(
      button: true,
      enabled: true,
      label: title,
      hint: shownSubtitle,
      onTap: onTap,
      child: KubusHoverResponse(
        builder: (context, hovered) {
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: resolvedMinHeight),
            child: AnimatedContainer(
              duration: KubusHoverResponse.durationOf(context),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: KubusHoverResponse.accentShadow(
                  accent,
                  brightness,
                  hovered: hovered,
                ),
              ),
              child: Material(
                color: roles.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(
                    color: hovered ? accent.withValues(alpha: 0.5) : roles.rule,
                    width: KubusSizes.hairline,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  // The ink area fills the whole tile, including min height.
                  fit: StackFit.passthrough,
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedContainer(
                          duration: KubusHoverResponse.durationOf(context),
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment.topRight,
                              radius: 1.6,
                              colors: [
                                accent.withValues(
                                  alpha: (brightness == Brightness.dark
                                          ? 0.14
                                          : 0.09) +
                                      (hovered ? 0.06 : 0),
                                ),
                                accent.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: KubusGhostGlyph(
                        key: const ValueKey<String>(
                            'kubus_action_tile_ghost_glyph'),
                        icon: icon,
                        color: accent,
                        placement: KubusGhostGlyphPlacement.row,
                        alignment: Alignment.topRight,
                        // The trailing arrow lane stays clear.
                        inset: const EdgeInsets.only(right: compactArrowLane),
                        hovered: hovered,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: KubusEdgeLight(
                        color: accent,
                        strength: hovered ? 0.85 : 0.5,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: KubusSpacing.sm,
                      bottom: KubusSpacing.sm,
                      child: IgnorePointer(
                        child: AnimatedContainer(
                          key: const ValueKey<String>(
                              'kubus_action_tile_indicator'),
                          duration: KubusHoverResponse.durationOf(context),
                          width: 3,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: hovered ? 0.9 : 0),
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.zero,
                            ),
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onTap,
                      focusColor: roles.focus.withValues(alpha: 0.14),
                      hoverColor: accent.withValues(alpha: 0),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KubusSpacing.md,
                          vertical: KubusSpacing.sm,
                        ),
                        child: body(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
