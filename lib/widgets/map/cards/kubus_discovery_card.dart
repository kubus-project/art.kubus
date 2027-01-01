import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_pressable.dart';
import '../discovery/kubus_discovery_path_card.dart';
import '../kubus_map_chrome.dart';
import '../../common/kubus_stock_icon.dart';

@immutable
class KubusDiscoveryToggleConfig {
  const KubusDiscoveryToggleConfig({
    required this.label,
    required this.icon,
    required this.value,
    required this.onChanged,
    this.tooltip,
    this.accentColor,
  });

  final String label;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? tooltip;
  final Color? accentColor;
}

/// Shared map discovery card wrapper with optional toggle row/footer slots.
class KubusDiscoveryCard extends StatelessWidget {
  const KubusDiscoveryCard({
    super.key,
    required this.overallProgress,
    required this.expanded,
    required this.taskRows,
    required this.onToggleExpanded,
    required this.titleStyle,
    this.percentStyle,
    this.glassPadding = const EdgeInsets.all(KubusSpacing.md),
    this.constraints,
    this.enableMouseRegion = false,
    this.mouseCursor = SystemMouseCursors.basic,
    this.badgeGap = KubusSpacing.sm,
    this.tasksTopGap = KubusSpacing.sm,
    this.expandButtonSize = 48,
    this.surfaceRadius = 0,
    this.toggleConfigs = const <KubusDiscoveryToggleConfig>[],
    this.footer,
    this.expansionDirection = KubusDiscoveryExpansionDirection.downward,
    this.compactWhenCollapsed = false,
    this.compactProgressLabel,
  });

  final double overallProgress;
  final bool expanded;
  final List<Widget> taskRows;
  final VoidCallback onToggleExpanded;
  final TextStyle? titleStyle;
  final TextStyle? percentStyle;
  final KubusDiscoveryExpansionDirection expansionDirection;

  final EdgeInsets glassPadding;
  final BoxConstraints? constraints;
  final bool enableMouseRegion;
  final MouseCursor mouseCursor;
  final double badgeGap;
  final double tasksTopGap;
  final double expandButtonSize;

  /// The family map uses square corners by default.
  final double surfaceRadius;

  final List<KubusDiscoveryToggleConfig> toggleConfigs;
  final Widget? footer;
  final bool compactWhenCollapsed;
  final String? compactProgressLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final expandedRows = <Widget>[
      ...taskRows,
      if (toggleConfigs.isNotEmpty) ...[
        const SizedBox(height: KubusSpacing.sm),
        Wrap(
          spacing: KubusSpacing.sm,
          runSpacing: KubusSpacing.sm,
          children: [
            for (final toggle in toggleConfigs)
              _DiscoveryToggle(config: toggle),
          ],
        ),
      ],
      if (footer != null) ...[
        const SizedBox(height: KubusSpacing.sm),
        footer!,
      ],
    ];

    // Direction-aware chevron: it always points the way the card will move when
    // tapped. Downward-opening cards point down when collapsed; upward-opening
    // cards point up when collapsed (and flip once expanded).
    final isUpward =
        expansionDirection == KubusDiscoveryExpansionDirection.upward;
    final controlProgress = compactProgressLabel ??
        l10n.commonPercentComplete((overallProgress * 100).round());
    final IconData chevronIcon = isUpward
        ? (expanded ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up)
        : (expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down);

    return KubusDiscoveryPathCard(
      overallProgress: overallProgress,
      expanded: expanded,
      taskRows: expandedRows,
      expansionDirection: expansionDirection,
      compactWhenCollapsed: compactWhenCollapsed,
      compactProgressLabel: compactProgressLabel,
      onToggle: onToggleExpanded,
      toggleButton: KubusMapChromeIconButton(
        icon: chevronIcon,
        tooltip: '${l10n.mapDiscoveryPathTitle}, $controlProgress',
        size: expandButtonSize,
        borderRadius: 0,
        iconColor: KubusFamilyColors.of(context).ink,
        onPressed: onToggleExpanded,
      ),
      titleStyle: titleStyle,
      percentStyle: percentStyle,
      glassPadding: glassPadding,
      constraints: constraints,
      enableMouseRegion: enableMouseRegion,
      mouseCursor: mouseCursor,
      badgeGap: badgeGap,
      tasksTopGap: tasksTopGap,
      surfaceRadius: surfaceRadius,
    );
  }
}

/// A switch of the discovery module: flat, square and 48 px. On is drawn with
/// the active colour, its border and a check.
class _DiscoveryToggle extends StatelessWidget {
  const _DiscoveryToggle({required this.config});

  final KubusDiscoveryToggleConfig config;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final color = config.value ? colors.active : colors.ink;
    return KubusPressable(
      label: config.label,
      tooltip: config.tooltip ?? config.label,
      selected: config.value,
      onPressed: () => config.onChanged(!config.value),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
        decoration: BoxDecoration(
          border: KubusBorders.outline(
              config.value ? colors.active : colors.offset),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          KubusStockIcon(config.value ? Icons.check : config.icon,
              size: 20, color: color),
          const SizedBox(width: KubusSpace.s8),
          Text(config.label,
              style:
                  KubusFamilyType.of(context).control.copyWith(color: color)),
        ]),
      ),
    );
  }
}
