part of 'kubus_marker_overlay_card.dart';

class _CardTapArea extends StatelessWidget {
  const _CardTapArea({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    );
  }
}

class _OverlayIconButton extends StatelessWidget {
  const _OverlayIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(KubusRadius.sm);

    // Visual chrome stays compact (34px) while the actual tap target is
    // expanded to the minimum interactive hit area.
    final visual = buildKubusMapGlassSurface(
      context: context,
      kind: KubusMapGlassSurfaceKind.button,
      borderRadius: radius,
      tintBase: scheme.surface,
      padding: EdgeInsets.zero,
      border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.35)),
      boxShadow: [
        BoxShadow(
          color: scheme.shadow.withValues(alpha: 0.12),
          blurRadius: 14,
          offset: const Offset(0, 8),
        ),
      ],
      child: SizedBox(
        width: 34,
        height: 34,
        child: Center(child: Icon(icon, size: 16, color: scheme.onSurface)),
      ),
    );

    return Semantics(
      label: tooltip,
      button: true,
      child: Tooltip(
        message: tooltip,
        child: MouseRegion(
          cursor: onTap == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          // InkWell, not GestureDetector: a bare gesture detector is not a
          // focus target, so the close control was unreachable by keyboard.
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: SizedBox(
                width: MarkerOverlayCardMetrics.touchTargetHeight,
                height: MarkerOverlayCardMetrics.touchTargetHeight,
                child: Center(child: visual),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverlayMetaBadge extends StatelessWidget {
  const _OverlayMetaBadge({
    required this.label,
    required this.icon,
    required this.accent,
  });

  final String label;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final fg = accent;

    return buildKubusMapGlassSurface(
      context: context,
      kind: KubusMapGlassSurfaceKind.button,
      borderRadius: BorderRadius.circular(999),
      tintBase: accent.withValues(alpha: 0.09),
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.sm - KubusSpacing.xxs,
        vertical: KubusSpacing.xxs + 1,
      ),
      border: Border.all(color: accent.withValues(alpha: 0.24)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: fg.withValues(alpha: 0.9)),
          const SizedBox(width: KubusSpacing.xxs),
          Text(
            label,
            style: KubusTypography.textTheme.labelSmall?.copyWith(
              fontSize: KubusHeaderMetrics.sectionSubtitle - 3,
              fontWeight: FontWeight.w600,
              color: fg.withValues(alpha: 0.95),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverlayActionButton extends StatelessWidget {
  const _OverlayActionButton({
    required this.spec,
    required this.showLabel,
  });

  final MarkerOverlayActionSpec spec;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final border = spec.isActive
        ? spec.activeColor.withValues(alpha: 0.30)
        : scheme.outlineVariant.withValues(alpha: 0.26);
    final fg = spec.isActive ? spec.activeColor : scheme.onSurfaceVariant;

    final content = MouseRegion(
      cursor: spec.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      child: buildKubusMapGlassSurface(
        context: context,
        kind: KubusMapGlassSurfaceKind.button,
        borderRadius: BorderRadius.circular(KubusRadius.sm),
        tintBase: spec.isActive
            ? spec.activeColor.withValues(alpha: 0.14)
            : scheme.surface.withValues(alpha: 0.15),
        padding: const EdgeInsets.symmetric(
          horizontal: KubusSpacing.sm - KubusSpacing.xs,
          vertical: 0,
        ),
        border: Border.all(color: border),
        onTap: spec.onTap,
        child: SizedBox(
          key: const ValueKey<String>('marker_overlay_secondary_action'),
          height: MarkerOverlayCardMetrics.touchTargetHeight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: showLabel ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(spec.icon, size: 14, color: fg),
              if (showLabel) ...[
                const SizedBox(width: KubusSpacing.xs),
                Flexible(
                  child: Text(
                    spec.label,
                    textAlign: TextAlign.center,
                    style: KubusTypography.textTheme.bodyMedium?.copyWith(
                      fontSize: KubusHeaderMetrics.sectionSubtitle - 3,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if ((spec.tooltip ?? '').isEmpty && (spec.semanticsLabel ?? '').isEmpty) {
      return content;
    }

    if (spec.semanticsContainer) {
      final label = (spec.semanticsLabel ?? '').isNotEmpty
          ? spec.semanticsLabel!
          : spec.label;
      return Semantics(
        container: true,
        label: label,
        button: true,
        enabled: spec.onTap != null,
        onTap: spec.onTap,
        child: Tooltip(
          message: spec.tooltip ?? '',
          excludeFromSemantics: true,
          child: ExcludeSemantics(child: content),
        ),
      );
    }

    Widget wrapped = content;
    if ((spec.semanticsLabel ?? '').isNotEmpty) {
      wrapped = Semantics(
        container: spec.semanticsContainer,
        label: spec.semanticsLabel,
        button: true,
        child: wrapped,
      );
    }
    if ((spec.tooltip ?? '').isNotEmpty) {
      wrapped = Tooltip(
        message: spec.tooltip!,
        excludeFromSemantics: spec.semanticsContainer,
        child: wrapped,
      );
    }
    return wrapped;
  }
}

class _OverlayPager extends StatelessWidget {
  const _OverlayPager({
    required this.count,
    required this.index,
    required this.accent,
    required this.inactiveColor,
    required this.arrowColor,
    required this.onPrevious,
    required this.onNext,
    required this.onSelectIndex,
  });

  final int count;
  final int index;
  final Color accent;
  final Color inactiveColor;
  final Color arrowColor;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final ValueChanged<int>? onSelectIndex;

  Widget _buildArrow(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
    required Color color,
  }) {
    return Semantics(
      label: tooltip,
      button: true,
      child: Tooltip(
        message: tooltip,
        child: MouseRegion(
          cursor: onTap == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          // InkWell, not GestureDetector: pages are keyboard targets too.
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(KubusRadius.sm),
            child: SizedBox(
              width: MarkerOverlayCardMetrics.touchTargetHeight,
              height: MarkerOverlayCardMetrics.touchTargetHeight,
              child: Center(
                child: Icon(
                  icon,
                  size: 17,
                  color: onTap == null ? color.withValues(alpha: 0.35) : color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final animationTheme = context.animationTheme;
    final materialL10n = MaterialLocalizations.of(context);
    final effectiveArrowColor = arrowColor.withValues(alpha: 0.74);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildArrow(
          context,
          icon: Icons.chevron_left,
          tooltip: materialL10n.previousPageTooltip,
          onTap: onPrevious,
          color: effectiveArrowColor,
        ),
        ...List.generate(count, (dotIndex) {
          final isActive = index == dotIndex;
          final dot = AnimatedContainer(
            duration: animationTheme.short,
            curve: animationTheme.defaultCurve,
            width: isActive ? 11 : 5,
            height: 5,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: isActive
                  ? accent.withValues(alpha: 0.92)
                  : inactiveColor.withValues(alpha: 0.8),
            ),
          );

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xxs),
            child: onSelectIndex == null
                ? dot
                : Semantics(
                    label: '${dotIndex + 1}/$count',
                    button: true,
                    selected: isActive,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: InkWell(
                        onTap: () => onSelectIndex!(dotIndex),
                        borderRadius: BorderRadius.circular(KubusRadius.sm),
                        child: SizedBox(
                          width: 18,
                          height: MarkerOverlayCardMetrics.touchTargetHeight,
                          child: Center(child: dot),
                        ),
                      ),
                    ),
                  ),
          );
        }),
        _buildArrow(
          context,
          icon: Icons.chevron_right,
          tooltip: materialL10n.nextPageTooltip,
          onTap: onNext,
          color: effectiveArrowColor,
        ),
      ],
    );
  }
}

class _OverlayPrimaryButton extends StatelessWidget {
  const _OverlayPrimaryButton({
    required this.accent,
    required this.foregroundColor,
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  final Color accent;
  final Color foregroundColor;
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final cursor =
        onPressed == null ? SystemMouseCursors.basic : SystemMouseCursors.click;

    return MouseRegion(
      cursor: cursor,
      child: buildKubusMapGlassSurface(
        context: context,
        kind: KubusMapGlassSurfaceKind.button,
        borderRadius: BorderRadius.circular(KubusRadius.sm),
        tintBase: accent,
        padding: const EdgeInsets.symmetric(
          horizontal: KubusSpacing.sm + KubusSpacing.xxs,
          vertical: 0,
        ),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
        onTap: onPressed,
        child: ConstrainedBox(
          key: const ValueKey<String>('marker_overlay_primary_action'),
          constraints: const BoxConstraints(
            minHeight: MarkerOverlayCardMetrics.touchTargetHeight,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: foregroundColor),
              const SizedBox(width: KubusSpacing.sm - KubusSpacing.xxs),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                  style: KubusTypography.textTheme.labelLarge?.copyWith(
                    fontSize: KubusHeaderMetrics.sectionSubtitle - 1,
                    fontWeight: FontWeight.w700,
                    color: foregroundColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
