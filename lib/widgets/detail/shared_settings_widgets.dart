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
            horizontal: KubusSpacing.md + 1,
            vertical: KubusSpacing.xs + KubusSpacing.xxs + 1,
          ),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: borderRadius,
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
/// `SettingsCheck` or [SharedSettingsRowTile] for those.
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
