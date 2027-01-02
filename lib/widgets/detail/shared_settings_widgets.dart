import 'package:flutter/material.dart';

import '../common/kubus_family_brand.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_action_tile.dart';

/// A control row that sits beside destination tiles: its text aligns with
/// theirs.
class SharedSettingsRowTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  final Key? tileKey;
  final Color? backgroundColor;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;

  const SharedSettingsRowTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.tileKey,
    this.backgroundColor,
    this.titleStyle,
    this.subtitleStyle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final resolvedTitleStyle = titleStyle ??
        KubusTextStyles.sectionTitle.copyWith(
          color: scheme.onSurface,
        );
    final resolvedSubtitleStyle = subtitleStyle ??
        KubusTextStyles.sectionSubtitle.copyWith(
          color: scheme.onSurface.withValues(alpha: 0.5),
        );
    const borderRadius = BorderRadius.all(Radius.circular(KubusRadius.md));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: tileKey,
        onTap: onTap,
        borderRadius: borderRadius,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: KubusSpacing.md,
            vertical: KubusSpacing.xs + KubusSpacing.xxs,
          ),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: borderRadius,
            // Not seen; it holds the row's 1 px inset.
            border: Border.all(color: Colors.transparent),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: resolvedTitleStyle,
                    ),
                    if (KubusFamilyBrandText.containsBrandToken(subtitle))
                      KubusFamilyBrandText(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: resolvedSubtitleStyle,
                        semanticsLabel: subtitle,
                      )
                    else
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: resolvedSubtitleStyle,
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: KubusSpacing.sm + KubusSpacing.xxs),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A settings row that goes somewhere or does something (a dialog, a screen):
/// the dense PRODUCT v5 destination tile.
///
/// Settings is a utility surface, so the destination carries the structural
/// family colour ([KubusColorRoles.active]) rather than a contextual one.
/// Switches, dropdowns and read-only facts are not destinations: use
/// [SharedSettingsToggleRow] or [SharedSettingsRowTile] for those.
class SharedSettingsDestinationTile extends StatelessWidget {
  const SharedSettingsDestinationTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return Padding(
      // Space below the tile, so consecutive destinations keep one rhythm.
      padding: const EdgeInsets.only(bottom: KubusSpacing.sm),
      child: KubusActionTile(
        title: title,
        subtitle: subtitle.isEmpty ? null : subtitle,
        icon: icon,
        accent: roles.active,
        onTap: onTap,
      ),
    );
  }
}

/// A settings toggle: Sofia Sans title and subtitle beside a platform-native
/// switch ([Switch.adaptive]). ON is the structural family teal
/// ([KubusColorRoles.active]), never the personal accent.
///
/// [mandatory] rows (essential account/wallet/transactional mail) always show
/// ON and cannot be changed; their [subtitle] or group note says why.
class SharedSettingsToggleRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;
  final bool mandatory;
  final Key? switchKey;
  final EdgeInsetsGeometry padding;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final double spacing;

  const SharedSettingsToggleRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    this.onChanged,
    this.enabled = true,
    this.mandatory = false,
    this.switchKey,
    this.padding = EdgeInsets.zero,
    this.titleStyle,
    this.subtitleStyle,
    this.spacing = KubusSpacing.md,
  });

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    // A disabled optional toggle reads as off (for example a category under
    // a master switch that is off); a mandatory one is always on.
    final effectiveValue = mandatory ? true : (enabled ? value : false);
    final interactive = enabled && !mandatory;
    final resolvedTitleStyle = titleStyle ??
        KubusTextStyles.sectionTitle.copyWith(color: roles.foreground);
    final resolvedSubtitleStyle = subtitleStyle ??
        KubusTextStyles.sectionSubtitle.copyWith(color: roles.foregroundMuted);

    // One semantics node: the switch is announced with its title and subtitle
    // ("Analytics, Help improve the app, switch, off"). Without this every
    // settings switch was a nameless "switch" to screen readers.
    return MergeSemantics(
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: resolvedTitleStyle),
                  Text(subtitle, style: resolvedSubtitleStyle),
                ],
              ),
            ),
            SizedBox(width: spacing),
            // Adaptive: platform-native toggle on iOS/macOS, Material elsewhere.
            Switch.adaptive(
              key: switchKey,
              value: effectiveValue,
              onChanged: interactive ? onChanged : null,
              activeTrackColor: roles.active,
              activeThumbColor: roles.onActive,
              inactiveTrackColor: roles.surfaceRaised,
              inactiveThumbColor: roles.foregroundMuted,
              trackOutlineColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? roles.active
                    : roles.ruleStrong,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
