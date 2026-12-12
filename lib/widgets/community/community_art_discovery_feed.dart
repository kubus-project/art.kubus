import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/art_discovery.dart';
import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/exhibition.dart';
import '../../providers/community_art_discovery_provider.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_flat_tap.dart';
import '../empty_state_card.dart';
import '../inline_loading.dart';
import '../kubus_button.dart';
import '../kubus_card.dart';

/// The Community Art tab: one scrollable discovery feed that mixes
/// personalised, nearby and new-and-noteworthy entries, each with one small
/// grounded context label and its canonical destination.
///
/// Posts are drawn by the host screen ([postBuilder]) so they keep the card,
/// actions and navigation of that surface; artworks and exhibitions use the
/// compact cards below.
class CommunityArtDiscoveryFeed extends StatelessWidget {
  const CommunityArtDiscoveryFeed({
    super.key,
    required this.postBuilder,
    required this.onRefresh,
    required this.onUseMyLocation,
    this.matches,
    this.padding = const EdgeInsets.all(KubusSpacing.lg),
    this.maxContentWidth,
    this.flat = false,
  });

  /// Builds the card for a post entry.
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

  /// The phone Feed's flat look: entries are plain lines on the ground with
  /// full-width square covers, no tile, border or radius, and the reason is a
  /// plain content line instead of an icon and a mono caption.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityArtDiscoveryProvider>();
    provider.loadWhenMissing(
        () =>
            context.mounted &&
            provider.session > 0 &&
            !provider.loaded &&
            !provider.loading &&
            provider.error == null,
        onRefresh);
    final l10n = AppLocalizations.of(context)!;
    // The filter runs over the whole ranked feed before the page is cut, so a
    // lower-ranked match stays reachable through Load more.
    final shown = provider.visibleItems(matches);
    final filtering = matches != null;

    if (provider.loading && provider.allItems.isEmpty) {
      return Center(child: _FeedLoading(flat: flat, size: 40));
    }

    final children = <Widget>[
      _DiscoveryHeader(
        provider: provider,
        onUseMyLocation: onUseMyLocation,
        flat: flat,
      ),
      const SizedBox(height: KubusSpacing.md),
      if (provider.error != null && provider.allItems.isEmpty)
        EmptyStateCard(
          flat: flat,
          icon: Icons.cloud_off_outlined,
          title: l10n.communityArtDiscoveryErrorTitle,
          description: l10n.communityArtDiscoveryErrorBody,
          showAction: true,
          actionLabel: l10n.commonRetry,
          onAction: onRefresh,
        )
      else if (shown.isEmpty && filtering)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpacing.xl),
          child: Center(
            child: Text(
              l10n.commonNoResultsFound,
              style: flat
                  ? _flatMetaStyle(context)
                  : KubusTypography.textTheme.bodyMedium?.copyWith(
                      color: KubusColorRoles.of(context).foregroundMuted,
                    ),
            ),
          ),
        )
      else if (shown.isEmpty)
        EmptyStateCard(
          flat: flat,
          icon: Icons.brush_outlined,
          title: l10n.communityArtDiscoveryEmptyTitle,
          description: l10n.communityArtDiscoveryEmptyBody,
          showAction: true,
          actionLabel: l10n.commonRefresh,
          onAction: onRefresh,
        )
      else
        for (final item in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpacing.lg),
            child: _DiscoveryEntry(
              item: item,
              postBuilder: postBuilder,
              flat: flat,
            ),
          ),
      if (provider.hasMoreMatching(matches))
        Padding(
          padding: const EdgeInsets.only(bottom: KubusSpacing.lg),
          child: Center(
            child: flat
                ? KubusFlatLink(
                    onPressed: provider.loadMore,
                    label: l10n.communityArtDiscoveryLoadMore,
                    padding: const EdgeInsets.symmetric(
                      horizontal: KubusSpacing.md,
                    ),
                  )
                : KubusButton(
                    onPressed: provider.loadMore,
                    label: l10n.communityArtDiscoveryLoadMore,
                    variant: KubusButtonVariant.secondary,
                  ),
          ),
        ),
      if (provider.loading)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpacing.lg),
          child: Center(child: _FeedLoading(flat: flat)),
        ),
    ];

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
}

class _FeedLoading extends StatelessWidget {
  const _FeedLoading({required this.flat, this.size = 20});

  final bool flat;

  /// The edge of the flat tiles: larger while the whole section loads.
  final double size;

  @override
  Widget build(BuildContext context) => flat
      ? InlineLoading.square(
          size: size,
          tileSize: size > 20 ? 6 : 3,
          color: KubusColorRoles.of(context).active,
          semanticLabel: AppLocalizations.of(context)!.commonLoading,
        )
      : const InlineLoading(expand: false, tileSize: 4);
}

class _DiscoveryHeader extends StatelessWidget {
  const _DiscoveryHeader({
    required this.provider,
    required this.onUseMyLocation,
    this.flat = false,
  });

  final CommunityArtDiscoveryProvider provider;
  final Future<void> Function() onUseMyLocation;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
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
    final usingDevice = location?.source == ArtDiscoveryLocationSource.device;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          header: true,
          child: Text(
            l10n.communityArtDiscoveryTitle,
            style: (flat
                    ? KubusTextStyles.flatSectionHead
                    : KubusTextStyles.screenTitle)
                .copyWith(color: roles.foreground),
          ),
        ),
        const SizedBox(height: KubusSpacing.xs),
        // Its own node, read after the head.
        Semantics(
          container: true,
          child: Text(
            location == null
                ? subtitle
                : '$subtitle · ${l10n.communityArtDiscoveryWithin(l10n.commonDistanceKm(provider.radiusKm.round().toString()))}',
            style: flat
                ? _flatMetaStyle(context)
                : KubusTypography.textTheme.bodySmall?.copyWith(
                    color: roles.foregroundMuted,
                  ),
          ),
        ),
        if (!usingDevice) ...[
          const SizedBox(height: KubusSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: flat
                ? KubusFlatLink(
                    onPressed: provider.loading ? null : onUseMyLocation,
                    label: l10n.communityArtDiscoveryUseMyLocation,
                    icon: Icons.near_me_outlined,
                  )
                : KubusButton(
                    onPressed: provider.loading ? null : onUseMyLocation,
                    label: l10n.communityArtDiscoveryUseMyLocation,
                    icon: Icons.near_me_outlined,
                    variant: KubusButtonVariant.secondary,
                  ),
          ),
        ],
      ],
    );
  }
}

String _reasonLabel(
  AppLocalizations l10n,
  ArtDiscoveryReason reason,
) =>
    switch (reason) {
      ArtDiscoveryReason.fromFollowed =>
        l10n.communityArtDiscoveryReasonFollowed,
      ArtDiscoveryReason.nearby => l10n.communityArtDiscoveryReasonNearby,
      ArtDiscoveryReason.exhibition =>
        l10n.communityArtDiscoveryReasonExhibition,
      ArtDiscoveryReason.recentReview => l10n.communityArtDiscoveryReasonReview,
      ArtDiscoveryReason.newArtwork =>
        l10n.communityArtDiscoveryReasonNewArtwork,
      ArtDiscoveryReason.communityDiscussion =>
        l10n.communityArtDiscoveryReasonDiscussion,
      ArtDiscoveryReason.forYou => l10n.communityArtDiscoveryReasonForYou,
    };

IconData _reasonIcon(ArtDiscoveryReason reason) => switch (reason) {
      ArtDiscoveryReason.fromFollowed => Icons.person_outline,
      ArtDiscoveryReason.nearby => Icons.place_outlined,
      ArtDiscoveryReason.exhibition => Icons.museum_outlined,
      ArtDiscoveryReason.recentReview => Icons.rate_review_outlined,
      ArtDiscoveryReason.newArtwork => Icons.auto_awesome_outlined,
      ArtDiscoveryReason.communityDiscussion => Icons.forum_outlined,
      ArtDiscoveryReason.forYou => Icons.bookmark_border,
    };

class _ReasonLabel extends StatelessWidget {
  const _ReasonLabel({required this.item, this.flat = false});

  final ArtDiscoveryItem item;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final distance = item.distanceKm;
    final text = distance != null && item.reason == ArtDiscoveryReason.nearby
        ? '${_reasonLabel(l10n, item.reason)} · ${l10n.commonDistanceKmAway(distance < 10 ? distance.toStringAsFixed(1) : distance.round().toString())}'
        : _reasonLabel(l10n, item.reason);
    if (flat) {
      // Content type, no icon, no mono caption.
      // Its own node: the entry under it speaks for itself.
      return Padding(
        padding: const EdgeInsets.only(bottom: KubusSpacing.xs),
        child: Semantics(
          container: true,
          // Whole at every text size: it is the only word on why this is here.
          child: Text(text, style: _flatMetaStyle(context)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpacing.xs),
      child: Row(
        children: [
          Icon(
            _reasonIcon(item.reason),
            size: 14,
            color: roles.foregroundMuted,
          ),
          const SizedBox(width: KubusSpacing.xs),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KubusTypography.structural(
                fontSize: 12,
                color: roles.foregroundMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoveryEntry extends StatelessWidget {
  const _DiscoveryEntry({
    required this.item,
    required this.postBuilder,
    this.flat = false,
  });

  final ArtDiscoveryItem item;
  final bool flat;
  final Widget Function(BuildContext context, CommunityPost post) postBuilder;

  @override
  Widget build(BuildContext context) {
    final Widget body;
    switch (item.kind) {
      case ArtDiscoveryKind.post:
        body = postBuilder(context, item.post!);
      case ArtDiscoveryKind.artwork:
        body = _ArtworkCard(artwork: item.artwork!, flat: flat);
      case ArtDiscoveryKind.exhibition:
        body = _ExhibitionCard(exhibition: item.exhibition!, flat: flat);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ReasonLabel(item: item, flat: flat),
        body,
      ],
    );
  }
}

class _CoverImage extends StatelessWidget {
  const _CoverImage({
    required this.url,
    required this.label,
    this.flat = false,
  });

  final String? url;
  final String label;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final resolved = MediaUrlResolver.resolveDisplayUrl(
      url,
      maxWidth: MediaUrlResolver.cardMaxWidth,
    );
    return ClipRRect(
      borderRadius:
          flat ? BorderRadius.zero : BorderRadius.circular(KubusRadius.surface),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: KubusCachedImage(
          imageUrl: resolved,
          fit: BoxFit.cover,
          decodeToDisplaySize: true,
          semanticLabel: label,
        ),
      ),
    );
  }
}

class _ArtworkCard extends StatelessWidget {
  const _ArtworkCard({required this.artwork, this.flat = false});

  final Artwork artwork;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final artist = artwork.artist.trim();
    return _EntryFrame(
      flat: flat,
      label: [artwork.title, if (artist.isNotEmpty) artist].join(', '),
      onTap: () => openArtwork(context, artwork.id, source: 'art_discovery'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CoverImage(url: artwork.imageUrl, label: artwork.title, flat: flat),
          const SizedBox(height: KubusSpacing.sm),
          Text(
            artwork.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: (flat
                    ? KubusTextStyles.flatListHead
                    : KubusTextStyles.screenTitle)
                .copyWith(color: roles.foreground),
          ),
          if (artist.isNotEmpty) ...[
            const SizedBox(height: KubusSpacing.xxs),
            Text(
              artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: flat
                  ? _flatMetaStyle(context)
                  : KubusTypography.textTheme.bodySmall?.copyWith(
                      color: roles.foregroundMuted,
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExhibitionCard extends StatelessWidget {
  const _ExhibitionCard({required this.exhibition, this.flat = false});

  final Exhibition exhibition;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    String? when;
    final start = exhibition.startsAt;
    final end = exhibition.endsAt;
    if (start != null || end != null) {
      String fmt(DateTime d) =>
          MaterialLocalizations.of(context).formatMediumDate(d.toLocal());
      when = [
        if (start != null) fmt(start),
        if (end != null) fmt(end),
      ].join(' – ');
    }
    final place = (exhibition.locationName ?? '').trim();
    final facts = [
      if (when != null) when,
      if (place.isNotEmpty) place,
    ];
    final meta = facts.join(' · ');
    assert(locale.isNotEmpty);
    return _EntryFrame(
      flat: flat,
      label: [exhibition.title, ...facts].join(', '),
      // Shell-aware: the desktop shell keeps its sidebar and header, mobile
      // keeps a normal route.
      onTap: () => CreatorShellNavigation.openExhibitionDetailWorkspace(
        context,
        exhibitionId: exhibition.id,
        initialExhibition: exhibition,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((exhibition.coverUrl ?? '').trim().isNotEmpty) ...[
            _CoverImage(
              url: exhibition.coverUrl,
              label: exhibition.title,
              flat: flat,
            ),
            const SizedBox(height: KubusSpacing.sm),
          ],
          Text(
            exhibition.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: (flat
                    ? KubusTextStyles.flatListHead
                    : KubusTextStyles.screenTitle)
                .copyWith(color: roles.foreground),
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: KubusSpacing.xxs),
            Text(
              meta,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: flat
                  ? _flatMetaStyle(context)
                  : KubusTypography.textTheme.bodySmall?.copyWith(
                      color: roles.foregroundMuted,
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The tile around an artwork or exhibition entry: a [KubusCard] on desktop, a
/// plain tappable area (no fill, border or radius) in the phone Feed. Either
/// way it is spoken once, as one button called [label]: the cover and the
/// lines under it repeat those words.
class _EntryFrame extends StatelessWidget {
  const _EntryFrame({
    required this.flat,
    required this.label,
    required this.onTap,
    required this.child,
  });

  final bool flat;
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (flat) {
      return KubusFlatTap(onTap: onTap, semanticLabel: label, child: child);
    }
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: label,
        child: KubusCard(
          onTap: onTap,
          padding: const EdgeInsets.all(KubusSpacing.md),
          child: ExcludeSemantics(child: child),
        ),
      ),
    );
  }
}

/// The phone Feed's small text: no text below 15 px (contract 4.2), the muted
/// role, as the flat post's meta lines.
TextStyle _flatMetaStyle(BuildContext context) => KubusTypography.content(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: KubusColorRoles.of(context).foregroundMuted,
    );
