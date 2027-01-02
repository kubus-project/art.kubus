import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/map/shared/marker_overlay_card_metrics.dart';
import '../../features/map/detail/work_category_label.dart';
import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../utils/app_animations.dart';

import '../../utils/artwork_media_resolver.dart';
import '../../utils/avatar_media.dart';
import '../../utils/design_tokens.dart';
import '../../utils/keyboard_activation_tracker.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../artwork_creator_byline.dart';
import '../glass_components.dart';
import '../inline_loading.dart';
import '../map/map_record_drawing.dart';
import '../map/overlays/kubus_marker_overlay_card_wrapper.dart';
import '../map/overlays/venue_programme_menu.dart';
import 'kubus_cached_image.dart';
import '../avatar_widget.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_icon.dart';
import 'kubus_kind_square.dart';
import 'kubus_pressable.dart';
import 'marker_attribution_section.dart';
import 'kubus_stock_icon.dart';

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
    required this.primaryActionLabel,
    this.onNearby,
    this.nearbyCount,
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
  final String primaryActionLabel;
  final VoidCallback? onNearby;
  final int? nearbyCount;
  final VoidCallback? onCardTap;
  final VoidCallback? onTitleTap;

  final List<MarkerOverlayActionSpec> actions;

  bool get _isInstitutionCard =>
      marker.type == ArtMarkerType.institution ||
      actions.any((s) => s.id == 'marker_institution_save');

  // On 003/040 the row centre is 64 px above the primary action.
  double get _boardActionGap => MarkerOverlayCardMetrics.boardActionGap(
      isInstitution: _isInstitutionCard, hasActions: actions.isNotEmpty);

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
      spec: contentSpec(
          isCompactWidth: isCompactWidth,
          cardWidth: cardWidth ?? maxWidth,
          textScale: textScale),
      availableHeight: availableHeight,
      isCompactWidth: isCompactWidth,
      textScale: textScale,
      cardWidth: cardWidth ?? maxWidth,
    );
  }

  /// The height-relevant content this card renders.
  MarkerOverlayCardContentSpec contentSpec(
      {bool isCompactWidth = false, double? cardWidth, double textScale = 1}) {
    final rawDescription = (description ??
            (marker.description.isNotEmpty
                ? marker.description
                : (artwork?.description ?? '')))
        .trim();
    final linkedTitle = (linkedSubjectTitle ?? '').trim();
    final attributionValues =
        MarkerAttributionSection.rowValuesForMarkerAndArtwork(marker, artwork);
    int partLines(String? text, {bool strong = false}) =>
        MarkerOverlayCardMetrics.partLinesFor(text,
            isCompactWidth: isCompactWidth,
            strong: strong,
            cardWidth: cardWidth,
            textScale: textScale);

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
        cardWidth: cardWidth,
        textScale: textScale,
      ),
      hasKicker: (linkedSubjectTypeLabel ?? '').trim().isNotEmpty ||
          canPresentExhibition,
      hasLinkedTitle:
          linkedTitle.isNotEmpty && linkedTitle != displayTitle.trim(),
      hasLinkedSubtitle: (linkedSubjectSubtitle ?? '').trim().isNotEmpty,
      hasByline: artwork != null || _makerName != null,
      hasPlace: (placeText ?? '').trim().isNotEmpty,
      linkedTitleLines: partLines(linkedTitle, strong: true),
      linkedSubtitleLines: partLines(linkedSubjectSubtitle),
      bylineLines: partLines(
          artwork == null ? _makerName : artworkCreatorNames(artwork!)),
      placeLines: partLines(placeText),
      kindLines: (distanceText?.trim().isNotEmpty ?? false) ? 2 : 1,
      secondaryActionRows: actions.isEmpty ? 0 : 1,
      isInstitution: _isInstitutionCard,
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
    final colors = KubusFamilyColors.of(context);
    final scheme = Theme.of(context).colorScheme.copyWith(
        surface: colors.ground,
        onSurface: colors.ink,
        onSurfaceVariant: colors.secondary,
        surfaceContainerHighest: colors.photo);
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

    Widget buildCardSurface(
      MarkerOverlayCardComposition composition, {
      required MarkerOverlayCardContentSpec spec,
    }) {
      final visibleDescription = spec.description;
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
              placeholder: KubusFamilyColors.of(context).photo,
              imageUrl: imageUrl,
              imageVersion: imageVersion,
              cacheWidth: cacheWidth,
              cacheHeight: cacheHeight,
              imageHeight: imageHeight,
            )
          : null;
      final badges = badgeCount > 0
          ? _buildMetadataTier(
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
            )
          : null;
      final previewChildren = <Widget>[
        if (cover != null && !overhang) cover,
        if (badges != null) ...[
          if (cover != null && !overhang)
            const SizedBox(height: MarkerOverlayCardMetrics.innerGap),
          badges,
        ],
        if (showDescription) ...[
          if (!overhang && (cover != null || badgeCount > 0))
            const SizedBox(height: MarkerOverlayCardMetrics.innerGap),
          _buildBody(
            context: context,
            scheme: scheme,
            visibleDescription: visibleDescription,
            maxLines: composition.descriptionMaxLines,
          ),
        ],
        if (composition.showAttribution && !overhang)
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
        // Beside the cover every line has the room it was measured at.
        spec: spec,
        coverOverhang: overhang,
      );
      Widget footerPart(_FooterPart part) => _buildFooter(
            part: part,
            scheme: scheme,
            stackCount: stackCount,
            stackIndex: stackIndex,
            actions: actions,
            onPrimaryAction: onPrimaryAction,
            onNextStacked: onNextStacked,
            onPreviousStacked: onPreviousStacked,
            onSelectStackIndex: onSelectStackIndex,
            primaryActionLabel: primaryActionLabel,
            coverOverhang: overhang,
          );
      final footer = footerPart(_FooterPart.all);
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
        // The card is as tall as what it holds: description, 13, actions.
        // The reserved height is only its ceiling.
        return ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: composition.contentHeight + inset),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: EdgeInsets.only(top: inset),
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
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                              minHeight: MarkerOverlayCardMetrics.coverHeight -
                                  MarkerOverlayCardMetrics.coverLift +
                                  MarkerOverlayCardMetrics.boardInset),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                                MarkerOverlayCardMetrics.titleStart,
                                MarkerOverlayCardMetrics.boardInset,
                                MarkerOverlayCardMetrics.touchTargetHeight,
                                MarkerOverlayCardMetrics.boardInset),
                            child: header,
                          ),
                        ),
                        if (previewChildren.isNotEmpty)
                          Flexible(
                            child: SingleChildScrollView(
                                key: const ValueKey<String>(
                                    'marker_overlay_preview'),
                                primary: false,
                                padding: const EdgeInsets.fromLTRB(
                                    MarkerOverlayCardMetrics.boardInset,
                                    0,
                                    MarkerOverlayCardMetrics.boardInset,
                                    MarkerOverlayCardMetrics.boardInset),
                                child: previewContent),
                          ),
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                              MarkerOverlayCardMetrics.pagerStart,
                              0,
                              MarkerOverlayCardMetrics.boardInset,
                              MarkerOverlayCardMetrics.boardInset),
                          child: footer,
                        ),
                      ],
                    ),
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      child: _buildClose(l10n),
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
                      child: LayoutBuilder(builder: (context, box) {
                        final content = Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              header,
                              if (previewChildren.isNotEmpty) ...[
                                const SizedBox(
                                    height:
                                        MarkerOverlayCardMetrics.sectionGap),
                                previewContent
                              ],
                            ]);
                        // 13 between the text and the actions (R59/2).
                        const gap = SizedBox(
                            height: MarkerOverlayCardMetrics.boardInset);
                        if (box.hasBoundedHeight &&
                            box.maxHeight >= 320 &&
                            (textScale <= 1.05 || actions.isEmpty) &&
                            actions.length <= 6) {
                          return Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Flexible(
                                    child: SingleChildScrollView(
                                        primary: false, child: content)),
                                gap,
                                footer
                              ]);
                        }
                        if (box.hasBoundedHeight && box.maxHeight >= 200) {
                          return Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Flexible(
                                    child: SingleChildScrollView(
                                        primary: false,
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              content,
                                              gap,
                                              footerPart(_FooterPart.upper)
                                            ]))),
                                const SizedBox(height: KubusSpacing.sm),
                                footerPart(_FooterPart.primary)
                              ]);
                        }
                        return SingleChildScrollView(
                            primary: false,
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [content, gap, footer]));
                      }))),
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
        final spec = contentSpec(
            isCompactWidth: isCompactWidth,
            cardWidth: resolvedMaxWidth,
            textScale: textScale);
        final composition = MarkerOverlayCardMetrics.resolveComposition(
          spec: spec,
          availableHeight: resolvedMaxHeight ?? double.infinity,
          isCompactWidth: isCompactWidth,
          textScale: textScale,
          cardWidth: resolvedMaxWidth,
        );

        final cardSurface = buildCardSurface(
          composition,
          spec: spec,
        );

        return ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: resolvedMaxWidth ?? double.infinity,
            maxHeight: resolvedMaxHeight == null
                ? double.infinity
                : resolvedMaxHeight +
                    (hitRegions?.coverInset ??
                        (composition.coverOverhang
                            ? MarkerOverlayCardMetrics.coverLift
                            : 0)),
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
