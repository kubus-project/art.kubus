import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../../utils/keyboard_inset_resolver.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_offset_block.dart';
import '../map_overlay_blocker.dart';
import '../navigation/kubus_island.dart';
import 'kubus_search_bar.dart';
import 'kubus_search_controller.dart';
import 'kubus_search_result.dart';
import 'kubus_search_result_fallback.dart';
import 'kubus_search_result_portrait.dart';
import 'kubus_search_result_list.dart';

class KubusGeneralSearch extends StatefulWidget {
  const KubusGeneralSearch({
    super.key,
    required this.controller,
    required this.hintText,
    required this.semanticsLabel,
    this.autofocus = false,
    this.onSubmitted,
    this.trailingBuilder,
    this.style,
  });

  final KubusSearchController controller;
  final String hintText;
  final String semanticsLabel;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final Widget Function(BuildContext context, String query)? trailingBuilder;
  final KubusSearchBarStyle? style;

  @override
  State<KubusGeneralSearch> createState() => _KubusGeneralSearchState();
}

class _KubusGeneralSearchState extends State<KubusGeneralSearch> {
  final FocusNode _focusNode = FocusNode();
  final LayerLink _fieldLink = LayerLink();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChanged);
  }

  void _handleFocusChanged() {
    widget.controller.updateFieldFocus(_fieldLink, _focusNode.hasFocus);
  }

  /// The lower edge on the screen of the field drawn by [field].
  static double? _bottomOf(BuildContext field) {
    final box = field.mounted ? field.findRenderObject() : null;
    return box is RenderBox && box.attached && box.hasSize
        ? box.localToGlobal(box.size.bottomLeft(Offset.zero)).dy
        : null;
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChanged);
    widget.controller.updateFieldFocus(_fieldLink, false);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The target is the field itself, also under a parent that stretches it:
    // the results hang from its lower edge.
    return Align(
      alignment: Alignment.topLeft,
      heightFactor: 1,
      child: CompositedTransformTarget(
        link: _fieldLink,
        child: LayoutBuilder(
          builder: (context, constraints) {
            widget.controller.reportFieldWidth(_fieldLink, constraints.maxWidth,
                bottom: () => _bottomOf(context));
            return _buildField(context);
          },
        ),
      ),
    );
  }

  Widget _buildField(BuildContext context) {
    return Builder(
      builder: (context) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final query = widget.controller.state.query;
          return SizedBox(
            height: KubusHeaderMetrics.searchBarHeight,
            child: KubusSearchBar(
              semanticsLabel: widget.semanticsLabel,
              hintText: widget.hintText,
              controller: widget.controller.textController,
              focusNode: _focusNode,
              autofocus: widget.autofocus,
              onChanged: (value) =>
                  widget.controller.onQueryChanged(context, value),
              onSubmitted: (value) {
                widget.controller.onSubmitted();
                widget.onSubmitted?.call(value);
              },
              trailingBuilder: widget.trailingBuilder == null
                  ? null
                  : (context, _) => widget.trailingBuilder!(context, query),
              style: widget.style,
            ),
          );
        },
      ),
    );
  }
}

class KubusSearchResultsOverlay extends StatelessWidget {
  const KubusSearchResultsOverlay({
    super.key,
    required this.controller,
    required this.minCharsHint,
    required this.onResultTap,
    this.maxWidth = 520,
  });

  final KubusSearchController controller;
  final String minCharsHint;
  final ValueChanged<KubusSearchResult> onResultTap;
  final double maxWidth;

  /// The secondary line of a result row. An artwork names its recorded artist
  /// or says the author is unknown, never the uploader. A collection names its
  /// owner and how many artworks it holds.
  static String resultDetailText(
    AppLocalizations l10n,
    KubusSearchResult result,
  ) {
    final detail = (result.detail ?? '').trim();
    switch (result.kind) {
      case KubusSearchResultKind.artwork:
        return detail.isEmpty ? l10n.commonUnknownArtist : detail;
      case KubusSearchResultKind.collection:
        final count = result.collectionArtworkCount;
        return <String>[
          if (detail.isNotEmpty) detail,
          if (count != null) l10n.searchCollectionArtworkCount(count),
        ].join(' · ');
      case KubusSearchResultKind.event:
        return result.eventDetailText(l10n);
      case KubusSearchResultKind.profile:
      case KubusSearchResultKind.institution:
      case KubusSearchResultKind.exhibition:
      case KubusSearchResultKind.marker:
      case KubusSearchResultKind.post:
      case KubusSearchResultKind.screen:
        return detail;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        final link = controller.activeFieldLink;
        if (link == null || !state.isOverlayVisible) {
          return const SizedBox.shrink();
        }
        final media = MediaQuery.of(context);
        final fieldBottom = controller.activeFieldBottom;
        var room = media.size.height - media.viewInsets.bottom - KubusSpace.s89;
        // On a phone the panel ends above the island, which leaves while the
        // keyboard is up.
        if (fieldBottom != null &&
            media.size.width < KubusIslandMetrics.uprightFrom &&
            !KeyboardInsetResolver.isKeyboardVisible(context)) {
          room = math.min(
              room,
              media.size.height -
                  KubusIslandMetrics.contentClearance(context) -
                  fieldBottom -
                  KubusSpace.s13);
        }
        // As wide as its field; [maxWidth] only while the field is unmeasured.
        final wide = controller.activeFieldWidth ?? maxWidth;
        return Positioned.fill(
          child: Stack(
            children: [
              CompositedTransformFollower(
                link: link,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                // From the lower left corner of the field.
                offset: const Offset(0, KubusSpace.s13),
                child: MapOverlayBlocker(
                  cursor: SystemMouseCursors.basic,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: wide,
                      maxWidth: wide,
                      maxHeight: math.min(440, math.max(0, room)),
                    ),
                    child: KubusOffsetBlock(
                      key:
                          const ValueKey<String>('search_results_offset_block'),
                      child: Material(
                        key: const ValueKey<String>('search_results_panel'),
                        color: KubusFamilyColors.of(context).ground,
                        shape: const RoundedRectangleBorder(),
                        clipBehavior: Clip.hardEdge,
                        child: _content(context, state),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, KubusSearchState state) {
    final l10n = AppLocalizations.of(context)!;
    Widget padded(Widget child) =>
        Padding(padding: const EdgeInsets.all(KubusSpace.s21), child: child);

    final query = state.query.trim();
    if (query.length < controller.config.minChars) {
      return padded(KubusSearchSentence(minCharsHint));
    }
    if (state.isFetching) return padded(const KubusSearchLoading());
    if (state.results.isEmpty && !state.failed) {
      return padded(KubusSearchSentence(l10n.searchNothingFor(query)));
    }

    final groups = kubusSearchGroups(
      context,
      state.results,
      pictureSize: kubusSearchDropdownPicture,
      onTap: (result) {
        controller.dismissOverlay();
        FocusManager.instance.primaryFocus?.unfocus();
        onResultTap(result);
      },
    );
    return Semantics(
      container: true,
      label: l10n.searchResultsSemanticLabel,
      liveRegion: true,
      explicitChildNodes: true,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(KubusSpace.s21),
        children: [
          if (state.failed) ...[
            KubusSearchFailure(
              partly: groups.isNotEmpty,
              retry: () => controller.retry(context),
            ),
            if (groups.isNotEmpty) const SizedBox(height: KubusSpace.s21),
          ],
          ...groups,
        ],
      ),
    );
  }
}

/// One entity-type group in the search results panel.
@immutable
class KubusSearchResultGroup {
  const KubusSearchResultGroup(this.kind, this.results);
  final KubusSearchResultKind kind;
  final List<KubusSearchResult> results;
}

/// Cultural entities first, then people and places, then community posts
/// and app shortcuts. Order inside a group keeps the service relevance order.
const List<KubusSearchResultKind> kubusSearchGroupOrder =
    <KubusSearchResultKind>[
  KubusSearchResultKind.artwork,
  KubusSearchResultKind.collection,
  KubusSearchResultKind.profile,
  KubusSearchResultKind.institution,
  KubusSearchResultKind.marker,
  KubusSearchResultKind.event,
  KubusSearchResultKind.exhibition,
  KubusSearchResultKind.post,
  KubusSearchResultKind.screen,
];

/// Groups results by entity type in [kubusSearchGroupOrder], preserving the
/// relevance order returned by the search service within each group.
List<KubusSearchResultGroup> groupSearchResults(
  List<KubusSearchResult> results,
) {
  final byKind = <KubusSearchResultKind, List<KubusSearchResult>>{};
  for (final result in results) {
    byKind.putIfAbsent(result.kind, () => <KubusSearchResult>[]).add(result);
  }
  return <KubusSearchResultGroup>[
    for (final kind in kubusSearchGroupOrder)
      if (byKind[kind]?.isNotEmpty ?? false)
        KubusSearchResultGroup(kind, byKind[kind]!),
  ];
}

/// Localized plural heading for a result group.
String searchGroupLabel(AppLocalizations l10n, KubusSearchResultKind kind) {
  return switch (kind) {
    KubusSearchResultKind.artwork => l10n.communitySearchTypeArtworks,
    KubusSearchResultKind.collection => l10n.communitySearchTypeCollections,
    KubusSearchResultKind.profile => l10n.homeBoardPeople,
    KubusSearchResultKind.institution => l10n.communitySearchTypePlaces,
    KubusSearchResultKind.event => l10n.communitySearchTypeEvents,
    KubusSearchResultKind.exhibition => l10n.communitySearchTypeExhibitions,
    KubusSearchResultKind.marker => l10n.communitySearchTypePlaces,
    KubusSearchResultKind.post => l10n.communitySearchTypePosts,
    KubusSearchResultKind.screen => l10n.communitySearchTypeScreens,
  };
}

/// A profile (and a post with an avatar) shows the avatar, with initials from
/// the display name. Every other kind shows its image when one resolves, or
/// its kind glyph on the same surface. A loading or failed image shows that
/// same glyph, so the row keeps one 44 px slot and never shows a broken-image
/// icon. Image candidates (IPFS gateways) come from [KubusCachedImage].
///
/// The avatar and the tile are squares with no border (contract 3.5 and 12).
class KubusSearchResultLeading extends StatelessWidget {
  const KubusSearchResultLeading({
    super.key,
    required this.result,
    this.size = 44,
  });

  final KubusSearchResult result;
  final double size;

  /// The image reference for a non-profile row, resolved for display.
  static String? previewUrlFor(KubusSearchResult result) {
    switch (result.kind) {
      case KubusSearchResultKind.artwork:
        return ArtworkMediaResolver.resolveCover(
          metadata: result.data,
          fallbackUrl: result.previewImageUrl,
          additionalUrls: <String?>[result.previewImageUrl],
        );
      case KubusSearchResultKind.collection:
      case KubusSearchResultKind.post:
      case KubusSearchResultKind.institution:
      case KubusSearchResultKind.event:
      case KubusSearchResultKind.exhibition:
      case KubusSearchResultKind.marker:
        return MediaUrlResolver.resolveDisplayUrl(result.previewImageUrl);
      case KubusSearchResultKind.profile:
      case KubusSearchResultKind.screen:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (result.kind == KubusSearchResultKind.institution ||
        result.kind == KubusSearchResultKind.profile ||
        (result.kind == KubusSearchResultKind.post &&
            (result.avatarUrl?.trim().isNotEmpty ?? false))) {
      return SizedBox.square(
          dimension: size,
          child: KubusSearchResultPortrait(
            result: result,
            size: size,
          ));
    }

    final roles = KubusColorRoles.of(context);
    final previewUrl = previewUrlFor(result);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: roles.surface),
      clipBehavior: Clip.hardEdge,
      child: previewUrl == null || previewUrl.isEmpty
          ? KubusSearchResultFallback(result: result)
          : KubusCachedImage(
              imageUrl: previewUrl,
              fit: BoxFit.cover,
              decodeToDisplaySize: true,
              placeholderBuilder: (_) =>
                  KubusSearchResultFallback(result: result),
              errorBuilder: (_, __, ___) =>
                  KubusSearchResultFallback(result: result),
            ),
    );
  }
}
