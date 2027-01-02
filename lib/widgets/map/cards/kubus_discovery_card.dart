import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../discovery/kubus_discovery_path_card.dart';
import '../kubus_map_chrome.dart';

/// Shared map discovery card wrapper around the path card.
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

  final bool compactWhenCollapsed;
  final String? compactProgressLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
      taskRows: taskRows,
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
