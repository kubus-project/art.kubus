import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/map/shared/marker_overlay_card_metrics.dart';
import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../utils/app_animations.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../../utils/keyboard_activation_tracker.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../artwork_creator_byline.dart';
import '../inline_loading.dart';
import '../map/overlays/kubus_marker_overlay_card_wrapper.dart';
import '../map/overlays/venue_programme_menu.dart';
import 'kubus_cached_image.dart';
import 'marker_attribution_section.dart';

part 'kubus_marker_overlay_card_focus.dart';
part 'kubus_marker_overlay_card_support.dart';
part 'kubus_marker_overlay_card_header.dart';
part 'kubus_marker_overlay_card_media.dart';
part 'kubus_marker_overlay_card_body.dart';
part 'kubus_marker_overlay_card_footer.dart';

class MarkerOverlayActionSpec {
  const MarkerOverlayActionSpec({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.activeColor,
    this.id,
    this.onTap,
    this.tooltip,
    this.semanticsLabel,
    this.flex = 1,
    this.iconOnly = false,
    this.showLabelWhenCompact = false,
    this.semanticsContainer = false,
  });

  /// Stable identifier for tests and analytics. Never read aloud: the spoken
  /// name is [semanticsLabel], falling back to [label].
  final String? id;
  final IconData icon;
  final String label;
  final bool isActive;
  final Color activeColor;
  final VoidCallback? onTap;
  final String? tooltip;
  final String? semanticsLabel;
  final int flex;
  final bool iconOnly;
  final bool showLabelWhenCompact;
  final bool semanticsContainer;
}

/// Shared map marker overlay card used by both mobile and desktop map screens.
///
/// Notes:
/// - Does not position itself; it is intended to be placed inside a `Positioned`.
/// - Uses design tokens (`KubusSpacing`, `KubusRadius`, `KubusSizes`) and theme
///   colors, avoiding hardcoded UI colors.
class KubusMarkerOverlayCard extends StatelessWidget {
  const KubusMarkerOverlayCard({
    super.key,
    required this.marker,
    required this.baseColor,
    required this.displayTitle,
    required this.canPresentExhibition,
    required this.onClose,
    required this.onPrimaryAction,
    required this.primaryActionIcon,
    required this.primaryActionLabel,
    this.onCardTap,
    this.onTitleTap,
    this.artwork,
    this.subjectImageUrl,
    this.subjectImageUpdatedAt,
    this.distanceText,
    this.description,
    this.linkedSubjectTypeLabel,
    this.linkedSubjectTitle,
    this.linkedSubjectSubtitle,
    this.placeText,
    this.maxPreviewChars = MarkerOverlayCardMetrics.maxPreviewChars,
    this.maxPreviewWords = MarkerOverlayCardMetrics.maxPreviewWords,
    this.actions = const <MarkerOverlayActionSpec>[],
    this.stackCount = 1,
    this.stackIndex = 0,
    this.onNextStacked,
    this.onPreviousStacked,
    this.onSelectStackIndex,
    this.onHorizontalDragEnd,
    this.maxWidth,
    this.maxHeight,
    this.offsetBlockExtent = 6,
    this.fallbackFocusNode,
    this.onEscape,
  });

  final ArtMarker marker;
  final Artwork? artwork;
  final String? subjectImageUrl;
  final DateTime? subjectImageUpdatedAt;

  final Color baseColor;
  final String displayTitle;
  final bool canPresentExhibition;
  final String? distanceText;

  /// Optional description override. If null, uses marker/linked artwork.
  final String? description;
  final String? linkedSubjectTypeLabel;
  final String? linkedSubjectTitle;
  final String? linkedSubjectSubtitle;

  /// One-line "where" shown under the byline, when the linked subject context
  /// does not already carry a place.
  final String? placeText;

  final int maxPreviewChars;
  final int maxPreviewWords;

  final VoidCallback onClose;

  final VoidCallback onPrimaryAction;
  final IconData primaryActionIcon;
  final String primaryActionLabel;
  final VoidCallback? onCardTap;
  final VoidCallback? onTitleTap;

  final List<MarkerOverlayActionSpec> actions;

  /// Stacked markers paging (optional).
  final int stackCount;
  final int stackIndex;
  final VoidCallback? onNextStacked;
  final VoidCallback? onPreviousStacked;
  final ValueChanged<int>? onSelectStackIndex;
  final ValueChanged<DragEndDetails>? onHorizontalDragEnd;

  /// Optional sizing hints.
  final double? maxWidth;
  final double? maxHeight;
  final double offsetBlockExtent;

  /// Where keyboard focus goes when a card opened from the keyboard closes and
  /// the control that opened it is gone (the map search field, for example).
  final FocusNode? fallbackFocusNode;

  /// Closes the card on Escape while focus is inside it. Null leaves Escape to
  /// the screen (the desktop map handles it at its root).
  final VoidCallback? onEscape;

  /// Resolves the vertical composition for this card inside [availableHeight].
  ///
  /// Delegates to [MarkerOverlayCardMetrics] so the rendered layout and the map
  /// overlay's reserved height are always derived from the same model.
  MarkerOverlayCardComposition resolveComposition({
    required double availableHeight,
    required bool isCompactWidth,
    required double textScale,
    double? cardWidth,
  }) {
    return MarkerOverlayCardMetrics.resolveComposition(
      spec: contentSpec(isCompactWidth: isCompactWidth),
      availableHeight: availableHeight,
      isCompactWidth: isCompactWidth,
      textScale: textScale,
      cardWidth: cardWidth ?? maxWidth,
    );
  }

  /// The height-relevant content this card renders.
  MarkerOverlayCardContentSpec contentSpec({bool isCompactWidth = false}) {
    final rawDescriptionCandidate = (description ??
            (marker.description.isNotEmpty
                ? marker.description
                : (artwork?.description ?? '')))
        .trim();
    final rawDescription = rawDescriptionCandidate.isNotEmpty
        ? rawDescriptionCandidate
        : (linkedSubjectSubtitle ?? '').trim();
    final linkedTitle = (linkedSubjectTitle ?? '').trim();
    final attributionValues =
        MarkerAttributionSection.rowValuesForMarkerAndArtwork(marker, artwork);

    return MarkerOverlayCardContentSpec(
      description: truncateMarkerOverlayDescription(
        normalizeMarkerOverlayDescription(rawDescription),
        maxWords: maxPreviewWords,
        maxChars: maxPreviewChars,
      ),
      badgeCount: _badgeCount(),
      attributionRows: attributionValues.length,
      attributionLines: attributionValues.fold<int>(
        0,
        (total, value) =>
            total +
            MarkerOverlayCardMetrics.attributionLinesForValue(
              value,
              isCompactWidth: isCompactWidth,
            ),
      ),
      titleLines: MarkerOverlayCardMetrics.titleLinesFor(
        displayTitle,
        isCompactWidth: isCompactWidth,
      ),
      hasKicker: (linkedSubjectTypeLabel ?? '').trim().isNotEmpty ||
          canPresentExhibition,
      hasLinkedTitle:
          linkedTitle.isNotEmpty && linkedTitle != displayTitle.trim(),
      hasLinkedSubtitle: (linkedSubjectSubtitle ?? '').trim().isNotEmpty,
      hasByline: artwork != null,
      hasPlace: (placeText ?? '').trim().isNotEmpty,
      secondaryActionRows: actions.isEmpty ? 0 : 1,
      hasPager: stackCount > 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    return _MarkerOverlayFocusHost(
      fallbackFocusNode: fallbackFocusNode,
      builder: _buildCard,
    );
  }

  Widget _buildCard(BuildContext context, FocusNode entryFocusNode) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    const cardPadding = MarkerOverlayCardMetrics.cardPadding;

    final badgeCount = _badgeCount();

    final linkedSubjectImageUrl = (subjectImageUrl ?? '').trim();
    final rawImageUrl = linkedSubjectImageUrl.isNotEmpty
        ? linkedSubjectImageUrl
        : ArtworkMediaResolver.resolveCover(
            artwork: artwork,
            metadata: marker.metadata,
          );
    final imageUrl = MediaUrlResolver.resolveDisplayUrl(
      rawImageUrl,
      maxWidth: 960,
    );
    final imageVersion = KubusCachedImage.versionTokenFromDate(
      subjectImageUpdatedAt ?? artwork?.updatedAt ?? marker.updatedAt,
    );
    final media = MediaQuery.maybeOf(context);
    final dpr = (media?.devicePixelRatio ?? 1.0).clamp(1.0, 2.0);
    final textScale = media?.textScaler.scale(100) != null
        ? media!.textScaler.scale(100) / 100
        : 1.0;

    final isPromoted =
        marker.isPromoted || (artwork?.promotion.isPromoted ?? false);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hitRegions = KubusMarkerOverlayHitRegions.maybeOf(context);

    final resolvedCardTap = onCardTap ?? onPrimaryAction;
    final resolvedTitleTap = onTitleTap ?? onPrimaryAction;

    // `Flexible` may only be used when the incoming height is bounded; an
    // unbounded column with a flex child throws. Callers that place the card in
    // an unbounded slot get the natural (non-absorbing) composition instead.
    Widget buildCardSurface(
      MarkerOverlayCardComposition composition, {
      required bool hasBoundedHeight,
      required String visibleDescription,
    }) {
      final imageHeight = composition.mediaHeight;
      final overhang = composition.coverOverhang;
      final cacheWidth =
          ((overhang ? MarkerOverlayCardMetrics.coverWidth : 304) * dpr)
              .clamp(128.0, 960.0)
              .round();
      final cacheHeight =
          (math.max(imageHeight, 1.0) * dpr).clamp(96.0, 720.0).round();
      final showDescription =
          composition.showDescription && visibleDescription.isNotEmpty;
      final cover = composition.showMedia
          ? _buildImage(
              baseColor: baseColor,
              scheme: scheme,
              marker: marker,
              imageUrl: imageUrl,
              imageVersion: imageVersion,
              cacheWidth: cacheWidth,
              cacheHeight: cacheHeight,
              imageHeight: imageHeight,
            )
          : null;
      final previewChildren = <Widget>[
        if (cover != null && !overhang) cover,
        if (badgeCount > 0) ...[
          if (cover != null && !overhang)
            const SizedBox(height: MarkerOverlayCardMetrics.innerGap),
          _buildMetadataTier(
            context: context,
            scheme: scheme,
            baseColor: baseColor,
            artwork: artwork,
            marker: marker,
            canPresentExhibition: canPresentExhibition,
            isPromoted: isPromoted,
            distanceText: overhang ? null : distanceText,
            coverOverhang: overhang,
            compact: composition.compact,
          ),
        ],
        if (showDescription) ...[
          if (!overhang && (cover != null || badgeCount > 0))
            const SizedBox(height: MarkerOverlayCardMetrics.innerGap),
          // Flexible, not scrollable: the description block absorbs whatever
          // slack the reserved height leaves and clips with an ellipsis when the
          // viewport is tighter than the estimate. Full text stays reachable
          // through the card's primary action.
          if (hasBoundedHeight && !overhang)
            Flexible(
              fit: FlexFit.loose,
              child: _buildBody(
                context: context,
                scheme: scheme,
                visibleDescription: visibleDescription,
                maxLines: composition.descriptionMaxLines,
              ),
            )
          else
            _buildBody(
              context: context,
              scheme: scheme,
              visibleDescription: visibleDescription,
              maxLines: composition.descriptionMaxLines,
            ),
        ],
        if (composition.showAttribution)
          MarkerAttributionSection.fromMarkerAndArtwork(marker, artwork),
      ];

      final previewContent = _CardTapArea(
        onTap: resolvedCardTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: previewChildren,
        ),
      );

      final header = _buildHeader(
        context: context,
        l10n: l10n,
        scheme: scheme,
        baseColor: baseColor,
        displayTitle: displayTitle,
        artwork: artwork,
        canPresentExhibition: canPresentExhibition,
        onTitleTap: resolvedTitleTap,
        titleFocusNode: entryFocusNode,
        linkedSubjectTypeLabel: linkedSubjectTypeLabel,
        linkedSubjectTitle: linkedSubjectTitle,
        linkedSubjectSubtitle: linkedSubjectSubtitle,
        placeText: placeText,
        coverOverhang: overhang,
      );
      final footer = _buildFooter(
        scheme: scheme,
        stackCount: stackCount,
        stackIndex: stackIndex,
        actions: actions,
        onPrimaryAction: onPrimaryAction,
        onNextStacked: onNextStacked,
        onPreviousStacked: onPreviousStacked,
        onSelectStackIndex: onSelectStackIndex,
        primaryActionIcon: primaryActionIcon,
        primaryActionLabel: primaryActionLabel,
        coverOverhang: overhang,
      );
      final offsetColor = isDark
          ? KubusProductPalette.offsetBlockDark
          : KubusProductPalette.offsetBlockLight;
      final offsetBlock = IgnorePointer(
        child: ColoredBox(
          key: const ValueKey<String>('marker_overlay_offset_block'),
          color: offsetColor,
        ),
      );

      Widget panel(Widget child) {
        final surface = Semantics(
          key: const ValueKey<String>('marker_overlay_card_surface'),
          label: displayTitle,
          container: true,
          child: child,
        );
        return hitRegions?.protect(surface) ?? surface;
      }

      final reservedCoverInset = hitRegions?.coverInset ?? 0;
      if (overhang) {
        final inset =
            math.max(reservedCoverInset, MarkerOverlayCardMetrics.coverLift);
        final coverAction = _CardTapArea(onTap: resolvedCardTap, child: cover!);
        return SizedBox(
          height: composition.contentHeight + inset,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: inset,
                child: panel(Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PositionedDirectional(
                      start: offsetBlockExtent,
                      end: -offsetBlockExtent,
                      top: offsetBlockExtent,
                      bottom: -offsetBlockExtent,
                      child: offsetBlock,
                    ),
                    Positioned.fill(child: Material(color: scheme.surface)),
                    PositionedDirectional(
                      start: MarkerOverlayCardMetrics.titleStart,
                      end: MarkerOverlayCardMetrics.touchTargetHeight,
                      top: MarkerOverlayCardMetrics.boardInset,
                      child: header,
                    ),
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      child: _buildClose(l10n),
                    ),
                    PositionedDirectional(
                      start: MarkerOverlayCardMetrics.boardInset,
                      end: MarkerOverlayCardMetrics.boardInset,
                      top: composition.previewTop,
                      child: previewContent,
                    ),
                    PositionedDirectional(
                      start: MarkerOverlayCardMetrics.pagerStart,
                      end: MarkerOverlayCardMetrics.boardInset,
                      bottom: MarkerOverlayCardMetrics.boardInset,
                      child: footer,
                    ),
                  ],
                )),
              ),
              PositionedDirectional(
                start: MarkerOverlayCardMetrics.boardInset,
                top: inset - MarkerOverlayCardMetrics.coverLift,
                width: MarkerOverlayCardMetrics.coverWidth,
                child: hitRegions?.protect(coverAction) ?? coverAction,
              ),
            ],
          ),
        );
      }

      return Padding(
        padding: EdgeInsets.only(top: reservedCoverInset),
        child: panel(
          Stack(
            clipBehavior: Clip.none,
            children: [
              PositionedDirectional(
                start: offsetBlockExtent,
                end: -offsetBlockExtent,
                top: offsetBlockExtent,
                bottom: -offsetBlockExtent,
                child: offsetBlock,
              ),
              Material(
                color: scheme.surface,
                child: Padding(
                  padding: const EdgeInsets.all(cardPadding),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      header,
                      const SizedBox(
                          height: MarkerOverlayCardMetrics.sectionGap),
                      if (previewChildren.isNotEmpty)
                        if (hasBoundedHeight)
                          Flexible(fit: FlexFit.loose, child: previewContent)
                        else
                          previewContent,
                      const SizedBox(
                          height: MarkerOverlayCardMetrics.sectionGap),
                      footer,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget wrapped = LayoutBuilder(
      builder: (context, constraints) {
        final double? resolvedMaxWidth = maxWidth ??
            (constraints.maxWidth.isFinite ? constraints.maxWidth : null);
        final double? resolvedMaxHeight = maxHeight ??
            (constraints.maxHeight.isFinite ? constraints.maxHeight : null);
        final isCompactWidth = MarkerOverlayCardMetrics.isCompactCard(
          resolvedMaxWidth,
        );
        // One spec, one composition: the rendered content and the reserved
        // height are derived from the same model at the same width.
        final spec = contentSpec(isCompactWidth: isCompactWidth);
        final composition = MarkerOverlayCardMetrics.resolveComposition(
          spec: spec,
          availableHeight: resolvedMaxHeight ?? double.infinity,
          isCompactWidth: isCompactWidth,
          textScale: textScale,
          cardWidth: resolvedMaxWidth,
        );
        final coverInset = hitRegions?.coverInset ??
            (composition.coverOverhang
                ? MarkerOverlayCardMetrics.coverLift
                : 0);

        final cardSurface = buildCardSurface(
          composition,
          hasBoundedHeight:
              !composition.needsViewportScale && resolvedMaxHeight != null,
          visibleDescription: spec.description,
        );

        if (composition.needsViewportScale && resolvedMaxWidth != null) {
          return FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: resolvedMaxWidth,
              height: composition.contentHeight + coverInset,
              child: cardSurface,
            ),
          );
        }

        return ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: resolvedMaxWidth ?? double.infinity,
            maxHeight: resolvedMaxHeight == null
                ? double.infinity
                : resolvedMaxHeight + coverInset,
          ),
          child: cardSurface,
        );
      },
    );

    if (onHorizontalDragEnd != null) {
      wrapped = GestureDetector(
        behavior: hitRegions == null
            ? HitTestBehavior.opaque
            : HitTestBehavior.deferToChild,
        onHorizontalDragEnd: onHorizontalDragEnd,
        child: wrapped,
      );
    }

    if (onEscape != null) {
      // Scoped to the card: Escape is only taken while focus is inside it.
      wrapped = CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): onEscape!,
        },
        child: wrapped,
      );
    }

    return wrapped;
  }
}
