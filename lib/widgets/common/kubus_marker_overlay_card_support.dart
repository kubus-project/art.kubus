part of 'kubus_marker_overlay_card.dart';

String? _workCategory(
    ArtMarker marker, Artwork? artwork, AppLocalizations l10n) {
  final published = artwork?.category.trim();
  if (published != null &&
      published.isNotEmpty &&
      published != 'General' &&
      !ArtMarker.isGenericPublicArt(published)) {
    return published;
  }
  return switch (marker.publicWorkMedium) {
    'sculpture' => l10n.eventCreatorCategorySculpture,
    'painting' => l10n.markerWorkPainting,
    'mural' => l10n.markerWorkMural,
    'public_art' => l10n.commonArtwork,
    _ =>
      ArtMarker.isGenericPublicArt(published) ? l10n.commonArtwork : published,
  };
}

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
              child: SizedBox(
                width: MarkerOverlayCardMetrics.touchTargetHeight,
                height: MarkerOverlayCardMetrics.touchTargetHeight,
                child: Center(
                    child: KubusIcon(KubusGlyph.close,
                        size: 18, color: KubusFamilyColors.of(context).ink)),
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
    required this.accent,
  });

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ColoredBox(color: accent, child: const SizedBox.square(dimension: 8)),
        const SizedBox(width: KubusSpacing.xxs),
        Flexible(
          child: Tooltip(
            message: label,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KubusFamilyType.of(context)
                  .smallStrong
                  .copyWith(color: KubusFamilyColors.of(context).secondary),
            ),
          ),
        ),
      ],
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
    final colors = KubusFamilyColors.of(context);
    final fg = spec.id == 'marker_directions' || spec.isActive
        ? colors.active
        : colors.ink;
    final glyph = switch (spec.id?.split('_').last) {
      'like' => KubusGlyph.like,
      'comments' => KubusGlyph.comment,
      'save' => KubusGlyph.save,
      'share' => KubusGlyph.share,
      'directions' => KubusGlyph.directions,
      'claim' => KubusGlyph.institution,
      'info' => KubusGlyph.info,
      _ => null
    };

    final content = MouseRegion(
      cursor: spec.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: spec.onTap,
          child: SizedBox(
            key: const ValueKey<String>('marker_overlay_secondary_action'),
            height: MarkerOverlayCardMetrics.touchTargetHeight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: showLabel ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (glyph != null)
                  KubusIcon(glyph, size: 24, color: fg)
                else
                  Icon(spec.icon, size: 22, color: fg),
                if (showLabel) ...[
                  const SizedBox(width: KubusSpacing.xs),
                  Flexible(
                    child: Text(
                      spec.label,
                      textAlign: TextAlign.center,
                      style: (spec.id == 'marker_claim' && spec.label.length > 6
                              ? KubusFamilyType.of(context).smallStrong
                              : KubusFamilyType.of(context).control)
                          .copyWith(color: fg),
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

    if (spec.onTap == null && spec.semanticsLabel != null) {
      return Semantics(
          label: spec.semanticsLabel, excludeSemantics: true, child: content);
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
    required this.numbered,
  });

  final int count;
  final int index;
  final Color accent;
  final Color inactiveColor;
  final Color arrowColor;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final ValueChanged<int>? onSelectIndex;
  final bool numbered;

  Widget _buildArrow(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
    required Color color,
    double width = MarkerOverlayCardMetrics.touchTargetHeight,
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
            child: SizedBox(
              width: width,
              height: MarkerOverlayCardMetrics.touchTargetHeight,
              child: Center(
                child: KubusIcon(
                  KubusGlyph.chevron,
                  quarterTurns: icon == Icons.chevron_left ? 1 : 3,
                  size: 16,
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
    if (numbered) {
      final label = MaterialLocalizations.of(context).tabLabel(
        tabIndex: index + 1,
        tabCount: count,
      );
      final position = Text(
        AppLocalizations.of(context)!.commonStepOfTotal(index + 1, count),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: KubusFamilyType.of(context).smallStrong,
      );
      return Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            _buildArrow(
              context,
              icon: Icons.chevron_left,
              tooltip: materialL10n.previousPageTooltip,
              onTap: onPrevious,
              color: effectiveArrowColor,
              width: 40,
            ),
            SizedBox(
              width: 43,
              child: onSelectIndex == null
                  ? Semantics(label: label, child: Center(child: position))
                  : PopupMenuButton<int>(
                      tooltip: label,
                      shape: const RoundedRectangleBorder(),
                      padding: EdgeInsets.zero,
                      onSelected: onSelectIndex,
                      itemBuilder: (context) => [
                        for (var i = 0; i < count; i++)
                          PopupMenuItem(
                            value: i,
                            child: Text(materialL10n.tabLabel(
                              tabIndex: i + 1,
                              tabCount: count,
                            )),
                          ),
                      ],
                      child: SizedBox(
                        width: 43,
                        height: MarkerOverlayCardMetrics.touchTargetHeight,
                        child: Center(child: position),
                      ),
                    ),
            ),
            _buildArrow(
              context,
              icon: Icons.chevron_right,
              tooltip: materialL10n.nextPageTooltip,
              onTap: onNext,
              color: effectiveArrowColor,
              width: 40,
            ),
          ],
        ),
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: Row(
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
                      label: AppLocalizations.of(context)!
                          .commonStepOfTotal(dotIndex + 1, count),
                      button: true,
                      selected: isActive,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: InkWell(
                          onTap: () => onSelectIndex!(dotIndex),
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
      ),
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
      child: Material(
        color: accent,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            key: const ValueKey<String>('marker_overlay_primary_action'),
            constraints: const BoxConstraints(
              minHeight: MarkerOverlayCardMetrics.touchTargetHeight,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                KubusIcon(
                    icon == Icons.view_in_ar
                        ? KubusGlyph.ar
                        : icon == Icons.check
                            ? KubusGlyph.check
                            : KubusGlyph.info,
                    size: 20,
                    color: foregroundColor),
                const SizedBox(width: KubusSpacing.sm - KubusSpacing.xxs),
                Flexible(
                  child: Text(
                    label,
                    style: KubusFamilyType.of(context)
                        .control
                        .copyWith(color: foregroundColor),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
