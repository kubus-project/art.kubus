import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/art_discovery.dart';
import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/exhibition.dart';
import '../../providers/community_art_discovery_provider.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/kubus_distance_format.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_cached_image.dart';
import '../common/programme_cover_fallback.dart';
import '../common/programme_relation_row.dart';
import '../home/home_parts.dart' show HomeLink, HomeMessage;
import '../inline_loading.dart';

/// The Community Art tab: ranked artworks lead in the shared family wall,
/// followed by the remaining exhibitions and posts in their ranked order.
class CommunityArtDiscoveryFeed extends StatelessWidget {
  const CommunityArtDiscoveryFeed({
    super.key,
    required this.postBuilder,
    required this.onRefresh,
    required this.onUseMyLocation,
    this.matches,
    this.padding = const EdgeInsets.all(KubusSpace.s21),
    this.maxContentWidth,
    this.columnInset = 0,
  });

  /// Builds a post row with the host screen's actions and navigation.
  final Widget Function(BuildContext context, CommunityPost post) postBuilder;

  /// Re-runs discovery (pull to refresh and the retry action).
  final Future<void> Function() onRefresh;

  /// Re-runs discovery after asking for the device position.
  final Future<void> Function() onUseMyLocation;

  /// Optional text filter (the tab's search field).
  final bool Function(ArtDiscoveryItem item)? matches;

  final EdgeInsets padding;

  /// Reading column cap for wide layouts.
  final double? maxContentWidth;

  /// Steps everything but the posts in from the left, for a host whose post
  /// row hangs its actions that far outside the column of its words.
  final double columnInset;

  Widget _onColumn(Widget child) => Padding(
        padding: EdgeInsets.only(left: columnInset),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityArtDiscoveryProvider>();
    provider.loadWhenMissing(
      () => context.mounted && provider.needsRefresh,
      onRefresh,
    );
    final l10n = AppLocalizations.of(context)!;
    final shown = provider.visibleItems(matches);
    final filtering = matches != null;
    final failed = provider.error != null;

    final children = <Widget>[];
    if (provider.loading && provider.allItems.isEmpty) {
      children.add(_onColumn(const _FeedLoading(size: 40)));
    } else {
      if (failed) {
        children.add(
          Padding(
            padding: EdgeInsets.only(
              left: columnInset,
              bottom: KubusSpace.s21,
            ),
            child: HomeMessage(
              l10n.commonDidNotLoad,
              retry: () => unawaited(onRefresh()),
            ),
          ),
        );
      }

      if (!failed || shown.isNotEmpty) {
        children.add(
          _onColumn(
            _DiscoveryHeader(
              provider: provider,
              onUseMyLocation: onUseMyLocation,
            ),
          ),
        );
        children.add(const SizedBox(height: KubusSpace.s21));
      }

      if (failed) {
        if (shown.isNotEmpty) {
          _addResults(children, context, provider, shown);
        }
      } else if (shown.isEmpty && filtering) {
        children.add(
          _onColumn(
            Semantics(
              container: true,
              child: Text(
                l10n.commonNoResultsFound,
                style: KubusFamilyType.of(context).subheading,
              ),
            ),
          ),
        );
      } else if (shown.isEmpty) {
        children.add(
          _onColumn(
            HomeMessage(
              l10n.communityArtDiscoveryEmptyTitle,
              action: HomeLink(
                l10n.commonRefresh,
                () => unawaited(onRefresh()),
                start: true,
              ),
            ),
          ),
        );
      } else {
        _addResults(children, context, provider, shown);
      }

      if (provider.hasMoreMatching(matches)) {
        children.add(const SizedBox(height: KubusSpace.s21));
        children.add(
          _onColumn(
            HomeLink(
              l10n.communityArtDiscoveryLoadMore,
              provider.loadMore,
              start: true,
            ),
          ),
        );
      }
      if (provider.loading) {
        children.add(const SizedBox(height: KubusSpace.s21));
        children.add(_onColumn(const _FeedLoading()));
      }
    }

    Widget list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      children: children,
    );
    final cap = maxContentWidth;
    if (cap != null) {
      list = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: cap),
          child: list,
        ),
      );
    }
    return RefreshIndicator(onRefresh: onRefresh, child: list);
  }

  void _addResults(
    List<Widget> children,
    BuildContext context,
    CommunityArtDiscoveryProvider provider,
    List<ArtDiscoveryItem> shown,
  ) {
    final artworks = shown
        .where((item) => item.kind == ArtDiscoveryKind.artwork)
        .toList(growable: false);
    final rows = shown
        .where((item) => item.kind != ArtDiscoveryKind.artwork)
        .toList(growable: false);

    if (artworks.isNotEmpty) {
      children.add(
        _onColumn(
          ArtworkWall(
            items: [for (final item in artworks) _wallItem(context, item)],
            // Paging belongs to the ranked feed below the wall. This budget
            // keeps the wall's local control from showing a second
            // continuation link.
            pageSize: provider.allItems.length + provider.pageSize,
          ),
        ),
      );
    }

    if (rows.isNotEmpty) {
      if (artworks.isNotEmpty) {
        children.add(const SizedBox(height: KubusSpace.s55));
      }
      for (var index = 0; index < rows.length; index++) {
        final item = rows[index];
        children.add(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _onColumn(_ReasonLabel(item: item)),
              switch (item.kind) {
                ArtDiscoveryKind.post => postBuilder(context, item.post!),
                ArtDiscoveryKind.exhibition =>
                  _onColumn(_ExhibitionRow(item: item)),
                ArtDiscoveryKind.artwork => const SizedBox.shrink(),
              },
            ],
          ),
        );
        if (index < rows.length - 1) {
          children.add(const SizedBox(height: KubusSpace.s34));
        }
      }
    }
  }

  ArtworkWallItem _wallItem(BuildContext context, ArtDiscoveryItem item) {
    final artwork = item.artwork!;
    final artist = artwork.artist.trim();
    return ArtworkWallItem(
      id: item.id,
      title: artwork.title,
      credit: artist.isEmpty ? null : artist,
      imageUrl: ArtworkMediaResolver.resolveCover(
        artwork: artwork,
        maxWidth: MediaUrlResolver.cardMaxWidth,
      ),
      onOpen: () => openArtwork(context, item.id, source: 'art_discovery'),
      below: item.reason == ArtDiscoveryReason.forYou
          ? null
          : _WorkReason(item: item),
    );
  }
}

class _FeedLoading extends StatelessWidget {
  const _FeedLoading({this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: InlineLoading.square(
          size: size,
          tileSize: size > 20 ? 6 : 3,
          color: KubusFamilyColors.of(context).active,
          semanticLabel: AppLocalizations.of(context)!.commonLoading,
        ),
      );
}

class _DiscoveryHeader extends StatelessWidget {
  const _DiscoveryHeader({
    required this.provider,
    required this.onUseMyLocation,
  });

  final CommunityArtDiscoveryProvider provider;
  final Future<void> Function() onUseMyLocation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final location = provider.location;
    final subtitle = switch (location?.source) {
      ArtDiscoveryLocationSource.mapCenter ||
      ArtDiscoveryLocationSource.selected =>
        l10n.communityArtDiscoverySubtitleMap,
      ArtDiscoveryLocationSource.device =>
        l10n.communityArtDiscoverySubtitleDevice,
      ArtDiscoveryLocationSource.saved =>
        l10n.communityArtDiscoverySubtitleSaved,
      null => l10n.communityArtDiscoverySubtitlePublic,
    };
    final radius = l10n.commonDistanceKm(provider.radiusKm.round().toString());
    final contextLine = location == null
        ? subtitle
        : '$subtitle \u00b7 ${l10n.communityArtDiscoveryWithin(radius)}';
    final usingDevice = location?.source == ArtDiscoveryLocationSource.device;
    final showLocationAction = !usingDevice && !provider.loading;

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final words = Text(
          contextLine,
          style: KubusFamilyType.of(context).small,
        );
        if (!showLocationAction) return words;
        final action = HomeLink(
          l10n.communityArtDiscoveryUseMyLocation,
          () => unawaited(onUseMyLocation()),
          start: true,
        );
        if (scale >= 1.5 || constraints.maxWidth < 320) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              words,
              const SizedBox(height: KubusSpace.s8),
              action,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: words),
            const SizedBox(width: KubusSpace.s13),
            action,
          ],
        );
      },
    );
  }
}

String _reasonText(AppLocalizations l10n, ArtDiscoveryItem item) {
  final reason = switch (item.reason) {
    ArtDiscoveryReason.fromFollowed => l10n.communityArtDiscoveryReasonFollowed,
    ArtDiscoveryReason.nearby => l10n.communityArtDiscoveryReasonNearby,
    ArtDiscoveryReason.exhibition => l10n.communityArtDiscoveryReasonExhibition,
    ArtDiscoveryReason.recentReview => l10n.communityArtDiscoveryReasonReview,
    ArtDiscoveryReason.newArtwork => l10n.communityArtDiscoveryReasonNewArtwork,
    ArtDiscoveryReason.communityDiscussion =>
      l10n.communityArtDiscoveryReasonDiscussion,
    ArtDiscoveryReason.forYou => l10n.communityArtDiscoveryReasonForYou,
  };
  final distance = item.reason == ArtDiscoveryReason.nearby
      ? formatOptionalDistanceKm(l10n, item.distanceKm, away: true)
      : null;
  return distance == null ? reason : '$reason \u00b7 $distance';
}

class _ReasonLabel extends StatelessWidget {
  const _ReasonLabel({required this.item});

  final ArtDiscoveryItem item;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: KubusSpace.s8),
        child: Semantics(
          container: true,
          child: Text(
            _reasonText(AppLocalizations.of(context)!, item),
            style: KubusFamilyType.of(context).small,
          ),
        ),
      );
}

class _WorkReason extends StatelessWidget {
  const _WorkReason({required this.item});

  final ArtDiscoveryItem item;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: KubusSpace.s8),
        child: Semantics(
          container: true,
          child: Text(
            _reasonText(AppLocalizations.of(context)!, item),
            style: KubusFamilyType.of(context).small,
          ),
        ),
      );
}

class _ExhibitionRow extends StatelessWidget {
  const _ExhibitionRow({required this.item});

  final ArtDiscoveryItem item;

  @override
  Widget build(BuildContext context) {
    final exhibition = item.exhibition!;
    final material = MaterialLocalizations.of(context);
    final dates = [
      exhibition.startWall,
      exhibition.endWall,
    ].nonNulls.map(material.formatMediumDate).join(' \u2013 ');
    final place = (exhibition.locationName ?? '').trim();
    final lines = [if (dates.isNotEmpty) dates, if (place.isNotEmpty) place];
    return ProgrammeRelationRow(
      leading: _ExhibitionCover(exhibition: exhibition),
      title: exhibition.title,
      kind: KubusEntityKind.exhibition,
      lines: lines,
      onOpen: () => CreatorShellNavigation.openExhibitionDetailWorkspace(
        context,
        exhibitionId: exhibition.id,
        initialExhibition: exhibition,
      ),
    );
  }
}

class _ExhibitionCover extends StatelessWidget {
  const _ExhibitionCover({required this.exhibition});

  final Exhibition exhibition;

  @override
  Widget build(BuildContext context) {
    final url = MediaUrlResolver.resolveDisplayUrl(
      exhibition.coverUrl,
      maxWidth: ProgrammeRelationRow.leadingWidth.toInt(),
    );
    final cover = url == null
        ? ProgrammeCoverFallback(
            kind: ProgrammeCoverKind.exhibition,
            recordId: exhibition.id,
          )
        : KubusCachedImage(
            imageUrl: url,
            width: ProgrammeRelationRow.leadingWidth,
            height: ProgrammeRelationRow.leadingWidth,
            fit: BoxFit.cover,
            decodeToDisplaySize: true,
            excludeFromSemantics: true,
          );
    return SizedBox.square(
      dimension: ProgrammeRelationRow.leadingWidth,
      child: cover,
    );
  }
}
