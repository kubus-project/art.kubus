import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_offset_block.dart';
import '../common/artwork_cover_fallback.dart';
import '../common/programme_cover_fallback.dart';
import '../map_overlay_blocker.dart';
import 'kubus_search_bar.dart';
import 'kubus_search_controller.dart';
import 'kubus_search_result.dart';
import 'kubus_search_result_portrait.dart';
import 'kubus_search_result_list.dart';

class KubusGeneralSearch extends StatefulWidget {
  const KubusGeneralSearch({
    super.key,
    required this.controller,
    required this.hintText,
    required this.semanticsLabel,
    this.focusNode,
    this.autofocus = false,
    this.enabled = true,
    this.mouseCursor,
    this.onSubmitted,
    this.onChanged,
    this.trailingBuilder,
    this.style,
    this.height,
  });

  final KubusSearchController controller;
  final String hintText;
  final String semanticsLabel;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;

  /// Overrides the field height. Defaults to [KubusHeaderMetrics.searchBarHeight]
  /// when null. The map uses a slightly taller field on small screens so the
  /// search bar is more usable / easier to tap.
  final double? height;

  final MouseCursor? mouseCursor;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final Widget Function(BuildContext context, String query)? trailingBuilder;
  final KubusSearchBarStyle? style;

  @override
  State<KubusGeneralSearch> createState() => _KubusGeneralSearchState();
}

class _KubusGeneralSearchState extends State<KubusGeneralSearch> {
  late FocusNode _focusNode;
  late bool _ownsFocusNode;
  final LayerLink _fieldLink = LayerLink();

  @override
  void initState() {
    super.initState();
    _bindFocusNode(widget.focusNode);
  }

  @override
  void didUpdateWidget(covariant KubusGeneralSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _unbindFocusNode();
      _bindFocusNode(widget.focusNode);
    }
  }

  void _bindFocusNode(FocusNode? focusNode) {
    _focusNode = focusNode ?? FocusNode();
    _ownsFocusNode = focusNode == null;
    _focusNode.addListener(_handleFocusChanged);
  }

  void _unbindFocusNode() {
    _focusNode.removeListener(_handleFocusChanged);
    widget.controller.updateFieldFocus(_fieldLink, false);
    if (_ownsFocusNode) {
      _focusNode.dispose();
    }
  }

  void _handleFocusChanged() {
    widget.controller.updateFieldFocus(_fieldLink, _focusNode.hasFocus);
  }

  @override
  void dispose() {
    _unbindFocusNode();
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
            widget.controller
                .reportFieldWidth(_fieldLink, constraints.maxWidth);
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
            height: widget.height ?? KubusHeaderMetrics.searchBarHeight,
            child: KubusSearchBar(
              semanticsLabel: widget.semanticsLabel,
              hintText: widget.hintText,
              controller: widget.controller.textController,
              focusNode: _focusNode,
              autofocus: widget.autofocus,
              enabled: widget.enabled,
              mouseCursor: widget.mouseCursor,
              onChanged: (value) {
                widget.controller.onQueryChanged(context, value);
                widget.onChanged?.call(value);
              },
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
    this.onDismiss,
    this.offset = const Offset(0, KubusSpace.s13),
    this.maxWidth = 520,
    this.maxHeight = 440,
    this.width,
    this.enabled = true,
  });

  final KubusSearchController controller;
  final String minCharsHint;
  final ValueChanged<KubusSearchResult> onResultTap;
  final VoidCallback? onDismiss;

  /// From the lower left corner of the field.
  final Offset offset;
  final double maxWidth;
  final double maxHeight;

  /// When set, the panel is exactly this wide instead of as wide as the field.
  final double? width;
  final bool enabled;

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
        if (!enabled || link == null || !state.isOverlayVisible) {
          return const SizedBox.shrink();
        }
        final media = MediaQuery.of(context);
        // As wide as its field; [maxWidth] only while the field is unmeasured.
        final wide = width ?? controller.activeFieldWidth ?? maxWidth;
        return Positioned.fill(
          child: Stack(
            children: [
              CompositedTransformFollower(
                link: link,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                offset: offset,
                child: MapOverlayBlocker(
                  cursor: SystemMouseCursors.basic,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: wide,
                      maxWidth: wide,
                      maxHeight: math.min(
                          maxHeight,
                          math.max(
                              0,
                              media.size.height -
                                  media.viewInsets.bottom -
                                  KubusSpace.s89)),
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
        (onDismiss ?? controller.dismissOverlay)();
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
            KubusSearchFailure(retry: () => controller.retry(context)),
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
/// With [flat] (the phone Feed's panel) the avatar and the tile are squares
/// with no border (contract 3.5 and 12).
class KubusSearchResultLeading extends StatelessWidget {
  const KubusSearchResultLeading({
    super.key,
    required this.result,
    this.flat = false,
    this.size = 44,
  });

  final KubusSearchResult result;
  final bool flat;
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

  Widget _glyph(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return Center(
      child: Icon(result.icon, color: roles.foregroundMuted, size: 20),
    );
  }

  /// What stands in for a record without a picture: the drawing its own page
  /// shows, or the kind glyph where no drawing exists.
  Widget _blank(BuildContext context) {
    switch (result.kind) {
      case KubusSearchResultKind.artwork:
        return ArtworkCoverFallback(recordId: result.id, small: true);
      case KubusSearchResultKind.event:
      case KubusSearchResultKind.exhibition:
        // The full drawing, scaled: the small cut is a bare black shape.
        return FittedBox(
          child: SizedBox.square(
            dimension: 96,
            child: ProgrammeCoverFallback(
              kind: result.kind == KubusSearchResultKind.event
                  ? ProgrammeCoverKind.event
                  : ProgrammeCoverKind.exhibition,
              recordId: result.id,
            ),
          ),
        );
      case KubusSearchResultKind.collection:
      case KubusSearchResultKind.profile:
      case KubusSearchResultKind.institution:
      case KubusSearchResultKind.marker:
      case KubusSearchResultKind.post:
      case KubusSearchResultKind.screen:
        return _glyph(context);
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
            flat: flat,
          ));
    }

    final roles = KubusColorRoles.of(context);
    final previewUrl = previewUrlFor(result);
    return Container(
      width: size,
      height: size,
      decoration: flat
          ? BoxDecoration(color: roles.surface)
          : BoxDecoration(
              color: roles.surface,
              borderRadius: BorderRadius.circular(KubusRadius.surface),
              border: Border.all(color: roles.rule, width: KubusSizes.hairline),
            ),
      clipBehavior: flat ? Clip.hardEdge : Clip.antiAlias,
      child: previewUrl == null || previewUrl.isEmpty
          ? _blank(context)
          : KubusCachedImage(
              imageUrl: previewUrl,
              fit: BoxFit.cover,
              decodeToDisplaySize: true,
              placeholderBuilder: _blank,
              errorBuilder: (context, error, stackTrace) => _blank(context),
            ),
    );
  }
}
