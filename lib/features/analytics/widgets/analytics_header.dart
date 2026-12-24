import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/design_tokens.dart';
import '../analytics_metric_colors.dart';
import '../analytics_presets.dart';
import '../../../widgets/navigation/kubus_island.dart';

class AnalyticsHeader extends StatelessWidget {
  const AnalyticsHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.scopeLabel,
    required this.icon,
    required this.scopeBadge,
    required this.availablePresets,
    required this.activePreset,
    required this.onPresetSelected,
    required this.canExport,
    required this.onExport,
    required this.onShare,
    this.onBack,
  });

  final String title;
  final String subtitle;
  final String scopeLabel;
  final IconData icon;
  final String scopeBadge;
  final List<AnalyticsPreset> availablePresets;
  final AnalyticsPreset activePreset;
  final ValueChanged<AnalyticsPresetKind> onPresetSelected;
  final bool canExport;
  final VoidCallback onExport;
  final VoidCallback onShare;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 720;
    final accent = AnalyticsMetricColors.resolvePreset(
      context,
      activePreset.kind,
    );

    final titleBlock = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: compact ? 44 : 52,
          height: compact ? 44 : 52,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(KubusRadius.sm),
            border: Border.all(color: accent.withValues(alpha: 0.32)),
          ),
          child: Icon(icon, color: accent),
        ),
        const SizedBox(width: KubusSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: KubusSpacing.sm,
                runSpacing: KubusSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: (compact
                            ? KubusTextStyles.mobileAppBarTitle
                            : KubusTextStyles.screenTitle)
                        .copyWith(color: scheme.onSurface),
                  ),
                  _HeaderBadge(label: scopeBadge),
                ],
              ),
              const SizedBox(height: KubusSpacing.xs),
              Text(
                subtitle,
                style: KubusTypography.inter(
                  fontSize: compact ? 12 : 14,
                  height: 1.35,
                  color: scheme.onSurface.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: KubusSpacing.xs),
              Text(
                scopeLabel,
                style: KubusTypography.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final l10n = AppLocalizations.of(context)!;
    final actions = Wrap(
      spacing: KubusSpacing.sm,
      runSpacing: KubusSpacing.sm,
      children: [
        OutlinedButton.icon(
          onPressed: onShare,
          icon: Icon(Icons.ios_share_outlined, size: 18, color: accent),
          label: Text(l10n.commonShare),
        ),
        FilledButton.tonalIcon(
          onPressed: canExport ? onExport : null,
          icon: Icon(
            Icons.download_outlined,
            size: 18,
            color: canExport ? accent : null,
          ),
          label: Text(l10n.analyticsExportAction),
        ),
      ],
    );

    final onBack = KubusIslandScope.railHasBackOf(context) ? null : this.onBack;
    final titleWithBack = onBack == null
        ? titleBlock
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                key: const ValueKey<String>('analytics_standalone_back'),
                onPressed: onBack,
                tooltip: l10n.commonBack,
                icon: const Icon(Icons.arrow_back),
              ),
              Expanded(child: titleBlock),
            ],
          );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? KubusSpacing.md : KubusSpacing.xl,
        compact ? KubusSpacing.md : KubusSpacing.lg,
        compact ? KubusSpacing.md : KubusSpacing.xl,
        KubusSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact) ...[
            titleWithBack,
            const SizedBox(height: KubusSpacing.md),
            actions,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (onBack != null)
                  IconButton(
                    key: const ValueKey<String>('analytics_standalone_back'),
                    onPressed: onBack,
                    tooltip: l10n.commonBack,
                    icon: const Icon(Icons.arrow_back),
                  ),
                Expanded(child: titleBlock),
                const SizedBox(width: KubusSpacing.lg),
                actions,
              ],
            ),
          if (availablePresets.length > 1) ...[
            const SizedBox(height: KubusSpacing.md),
            Wrap(
              spacing: KubusSpacing.sm,
              runSpacing: KubusSpacing.sm,
              children: availablePresets.map((preset) {
                final selected = preset.kind == activePreset.kind;
                final chipAccent = AnalyticsMetricColors.resolvePreset(
                  context,
                  preset.kind,
                );
                return ChoiceChip(
                  selected: selected,
                  avatar: Icon(
                    preset.icon,
                    size: 16,
                    color: selected
                        ? chipAccent
                        : chipAccent.withValues(alpha: 0.72),
                  ),
                  label: Text(preset.localizedScopeLabel(l10n)),
                  onSelected: (_) {
                    if (!selected) onPresetSelected(preset.kind);
                  },
                );
              }).toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeaderBadge extends StatelessWidget {
  const _HeaderBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.sm,
        vertical: KubusSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(KubusRadius.sm),
      ),
      child: Text(
        label,
        style: KubusTypography.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: scheme.onSecondaryContainer,
        ),
      ),
    );
  }
}
