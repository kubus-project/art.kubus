import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/app_animations.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/kubus_map_tokens.dart';
import '../../common/kubus_offset_block.dart';
import '../../common/kubus_whole_words.dart';
import '../../inline_progress.dart';
import '../kubus_map_chrome.dart';

/// Direction the discovery card's expandable contribution/task area grows in.
///
/// - [downward]: header on top, tasks reveal below it (mobile / default).
/// - [upward]: header anchored at the bottom, tasks reveal above it so the card
///   can sit directly above the desktop map controls without pushing them down.
enum KubusDiscoveryExpansionDirection { downward, upward }

/// Shared UI for the "Discovery path" module shown on both mobile and desktop
/// map screens.
///
/// Notes:
/// - No provider reads.
/// - Caller owns state (expanded/collapsed) and supplies task rows.
class KubusDiscoveryPathCard extends StatelessWidget {
  /// The closed card's row with the phone's padding.
  static const double closedHeight = 56;

  final double overallProgress;
  final bool expanded;
  final List<Widget> taskRows;

  /// Caller-provided toggle button so mobile/desktop can keep their own glass
  /// button implementation.
  final Widget toggleButton;

  /// Opens and closes the card from its whole heading, not only the arrow.
  final VoidCallback? onToggle;

  final TextStyle? titleStyle;
  final TextStyle? percentStyle;

  final EdgeInsets glassPadding;
  final BoxConstraints? constraints;
  final bool enableMouseRegion;
  final MouseCursor mouseCursor;

  final double badgeGap;
  final double tasksTopGap;

  /// Tokenized radius selected by the responsive map composition.
  final double surfaceRadius;

  /// Direction the expandable task area grows in. Defaults to [downward] so the
  /// mobile/existing behaviour stays unchanged unless a caller opts in.
  final KubusDiscoveryExpansionDirection expansionDirection;

  /// Uses one compact, map-first row while the discovery context is collapsed.
  final bool compactWhenCollapsed;
  final String? compactProgressLabel;

  const KubusDiscoveryPathCard({
    super.key,
    required this.overallProgress,
    required this.expanded,
    required this.taskRows,
    required this.toggleButton,
    this.onToggle,
    required this.titleStyle,
    this.percentStyle,
    this.glassPadding = const EdgeInsets.all(KubusSpacing.md),
    this.constraints,
    this.enableMouseRegion = false,
    this.mouseCursor = SystemMouseCursors.basic,
    this.badgeGap = KubusSpacing.sm,
    this.tasksTopGap = KubusSpacing.sm,
    this.surfaceRadius = 0,
    this.expansionDirection = KubusDiscoveryExpansionDirection.downward,
    this.compactWhenCollapsed = false,
    this.compactProgressLabel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);

    final radius = BorderRadius.circular(surfaceRadius);
    final animation = context.animationTheme;
    final mapMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: animation,
      mediaQuery: MediaQuery.of(context),
    ).panelEnter;
    final isUpward =
        expansionDirection == KubusDiscoveryExpansionDirection.upward;
    final semanticToggle = MergeSemantics(
      child: Semantics(expanded: expanded, child: toggleButton),
    );

    final fullHeader = Row(
      children: [
        ExcludeSemantics(
          child: InlineProgress(
            progress: overallProgress,
            rows: 3,
            cols: 5,
            color: colors.ink,
            backgroundColor: colors.ground,
            tileRadius: 0,
            borderRadius: BorderRadius.zero,
          ),
        ),
        SizedBox(width: badgeGap),
        Expanded(
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.mapDiscoveryPathTitle,
                  style: titleStyle,
                ),
              ],
            ),
          ),
        ),
        semanticToggle,
      ],
    );

    final compactProgress = compactProgressLabel;
    final compactWords = TextSpan(
      text: l10n.mapDiscoveryPathTitle,
      style: titleStyle,
    );
    final compactLine = TextSpan(
      text: l10n.mapDiscoveryPathTitle,
      style: titleStyle,
      children: [
        if (compactProgress != null)
          TextSpan(text: ' · $compactProgress', style: percentStyle),
      ],
    );
    const compactSquares = 26.0;
    final compactHeader = Row(
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: LayoutBuilder(builder: (context, box) {
              double width(TextSpan span) => TextPainter.computeWidth(
                    text: TextSpan(
                        style: DefaultTextStyle.of(context).style,
                        children: [span]),
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                    locale: Localizations.maybeLocaleOf(context),
                  ).ceilToDouble();
              // The number is never cut: a narrow card says it in words without
              // the squares, a narrower one shows it in the squares alone.
              final line = width(compactLine);
              final beside = box.maxWidth - compactSquares - badgeGap;
              final squares = line <= beside || line > box.maxWidth;
              return Row(children: [
                if (squares) ...[
                  InlineProgress(
                    progress: overallProgress,
                    rows: 2,
                    cols: 4,
                    tileSize: 5,
                    gap: 2,
                    color: colors.ink,
                    backgroundColor: colors.ground,
                    tileRadius: 0,
                    borderRadius: BorderRadius.zero,
                  ),
                  SizedBox(width: badgeGap),
                ],
                Expanded(
                  child: Text.rich(
                    line > box.maxWidth ? compactWords : compactLine,
                    maxLines: kubusLargeText(context) ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ]);
            }),
          ),
        ),
        semanticToggle,
      ],
    );
    // The card already speaks as one control, so these taps add no second one.
    Widget toggles(bool active, Widget child) => MouseRegion(
          cursor: active && onToggle != null
              ? SystemMouseCursors.click
              : MouseCursor.defer,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: active ? onToggle : null,
            child: child,
          ),
        );
    // Open, the rows below the heading are not part of the control.
    final header = toggles(expanded,
        compactWhenCollapsed && !expanded ? compactHeader : fullHeader);

    // Stable, keyed expanded content. The rows are always built; collapsing is
    // handled by smoothly sizing the clipped area to zero instead of swapping
    // the subtree, which avoids layout popping / reordering jitter.
    final expandedContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isUpward) SizedBox(height: tasksTopGap),
        ...taskRows,
        if (isUpward) SizedBox(height: tasksTopGap),
      ],
    );

    final Widget area = expanded
        ? SizedBox(width: double.infinity, child: expandedContent)
        : const SizedBox(width: double.infinity, height: 0);
    // A size animation with no time in it asserts: nothing to animate then.
    final expandedArea = ClipRect(
      child: mapMotion.duration == Duration.zero
          ? area
          : AnimatedSize(
              duration: mapMotion.duration,
              curve: mapMotion.curve,
              alignment:
                  isUpward ? Alignment.bottomCenter : Alignment.topCenter,
              child: area,
            ),
    );

    Widget card = AnimatedContainer(
        duration: mapMotion.duration,
        curve: mapMotion.curve,
        constraints: constraints,
        child: KubusOffsetBlock(
            child: toggles(
                !expanded,
                buildKubusMapChromeSurface(
                  fill: colors.ground,
                  showRule: false,
                  context: context,
                  borderRadius: radius,
                  padding: glassPadding,
                  child: RepaintBoundary(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: isUpward
                          ? [expandedArea, header]
                          : [header, expandedArea],
                    ),
                  ),
                ))));

    if (enableMouseRegion) {
      card = MouseRegion(cursor: mouseCursor, child: card);
    }

    return card;
  }
}
