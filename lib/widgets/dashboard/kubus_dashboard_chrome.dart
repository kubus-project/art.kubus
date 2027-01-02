import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_stock_icon.dart';

/// PRODUCT v5 chrome for the advanced dashboards (Artist Studio, Institution
/// Hub, DAO). Flat surfaces, hairline rules, a structural notion line, and
/// semantic status tones instead of per-feature accent tints. No glass, no
/// tinted icon tiles, no gradients.

/// Status tone for role/application and proposal states.
enum KubusStatusTone { neutral, positive, warning, negative }

Color kubusStatusToneColor(KubusColorRoles roles, KubusStatusTone tone) {
  return switch (tone) {
    KubusStatusTone.neutral => roles.foregroundMuted,
    KubusStatusTone.positive => roles.success,
    KubusStatusTone.warning => roles.warning,
    KubusStatusTone.negative => roles.error,
  };
}

/// Status as a dot plus a structural label; the text carries the meaning.
class KubusStatusText extends StatelessWidget {
  const KubusStatusText({super.key, required this.label, required this.tone});

  final String label;
  final KubusStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final color = kubusStatusToneColor(roles, tone);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: KubusSpacing.xs + KubusSpacing.xxs),
        Flexible(
          child: Text(
            label.toUpperCase(),
            style: KubusTextStyles.structuralLabel.copyWith(
              color: roles.foreground,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }
}

/// One tab of [KubusDashboardTabs].
class KubusDashboardTab {
  const KubusDashboardTab({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// Flat dashboard tabs: equal-width items, 48 px targets, the selected item
/// marked by foreground weight and an active underline (not a colour fill).
/// Locked tabs stay focusable and explain why through [onLockedTap].
class KubusDashboardTabs extends StatelessWidget {
  const KubusDashboardTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    this.enabled = true,
    this.onLockedTap,
    this.margin = const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
  });

  final List<KubusDashboardTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool enabled;
  final VoidCallback? onLockedTap;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: roles.rule)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: _DashboardTabButton(
                tab: tabs[i],
                selected: i == selectedIndex,
                enabled: enabled,
                onTap: enabled ? () => onSelected(i) : onLockedTap,
              ),
            ),
        ],
      ),
    );
  }
}

class _DashboardTabButton extends StatelessWidget {
  const _DashboardTabButton({
    required this.tab,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final KubusDashboardTab tab;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final foreground = !enabled
        ? roles.foregroundSubtle
        : (selected ? roles.foreground : roles.foregroundMuted);
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: InkWell(
        onTap: onTap,
        focusColor: roles.focus.withValues(alpha: 0.12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(
            horizontal: KubusSpacing.xs,
            vertical: KubusSpacing.sm,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected && enabled ? roles.active : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ExcludeSemantics(
                child: KubusStockIcon(tab.icon, size: 20, color: foreground),
              ),
              const SizedBox(height: KubusSpacing.xxs),
              Text(
                tab.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: KubusTypography.textTheme.labelSmall?.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
