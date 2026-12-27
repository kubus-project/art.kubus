import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/collectible.dart';
import '../../../providers/collectibles_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/wallet_action_guard.dart';
import '../../../widgets/inline_loading.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/artwork_wall.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';

class NFTGallery extends StatefulWidget {
  const NFTGallery({super.key});

  @override
  State<NFTGallery> createState() => _NFTGalleryState();
}

class _NFTGalleryState extends State<NFTGallery> {
  bool _requestedInit = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requestedInit) return;
    _requestedInit = true;

    final provider = Provider.of<CollectiblesProvider>(context, listen: false);
    if (!provider.isLoading &&
        provider.allSeries.isEmpty &&
        provider.allCollectibles.isEmpty) {
      unawaited(provider.initialize());
    }

    final walletAddress = (Provider.of<WalletProvider>(
              context,
              listen: false,
            ).currentWalletAddress ??
            '')
        .trim();
    if (walletAddress.isNotEmpty) {
      unawaited(provider.refreshWalletCollectibleIndex(walletAddress));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final titleWord =
        l10n.walletHomeActionNfts.trim().split(RegExp(r'\s+')).last;
    final pageTitle = '${titleWord[0].toUpperCase()}${titleWord.substring(1)}';
    return KubusPage(
      title: pageTitle,
      place: KubusPlace.wallet,
      onBack: () => Navigator.of(context).pop(),
      slivers: <Widget>[
        Consumer2<WalletProvider, CollectiblesProvider>(
            builder: (context, walletProvider, collectiblesProvider, _) {
          final walletAddress =
              (walletProvider.currentWalletAddress ?? '').trim();
          if (walletAddress.isEmpty) {
            return SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.walletGalleryConnectDescription,
                    style: KubusFamilyType.of(context).body,
                  ),
                  KubusFlatLink(
                    label: l10n.walletGalleryConnectAction,
                    onPressed: () => WalletActionGuard.ensureSignerAccess(
                      context: context,
                      profileProvider: context.read<ProfileProvider>(),
                      walletProvider: walletProvider,
                    ),
                  ),
                ],
              ),
            );
          }

          if (collectiblesProvider.isLoading &&
              collectiblesProvider.allSeries.isEmpty &&
              collectiblesProvider.allCollectibles.isEmpty) {
            return const SliverToBoxAdapter(
              child: Center(child: InlineLoading()),
            );
          }

          final owned = collectiblesProvider.getCollectiblesByOwner(
            walletAddress,
          );
          if (owned.isEmpty &&
              walletAddress.isNotEmpty &&
              !collectiblesProvider.hasReadCollectiblesOf(walletAddress)) {
            return SliverToBoxAdapter(
              child:
                  collectiblesProvider.collectiblesReadFailedFor(walletAddress)
                      ? KubusProblemLine(
                          l10n.commonDidNotLoad,
                          retryLabel: l10n.commonRetry,
                          onRetry: _refresh,
                        )
                      : const Center(child: InlineLoading()),
            );
          }
          if (owned.isEmpty) {
            return SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.walletHomeNoCollectiblesDescription,
                    style: KubusFamilyType.of(context).body,
                  ),
                  KubusFlatLink(
                    label: l10n.commonRefresh,
                    onPressed: _refresh,
                  ),
                ],
              ),
            );
          }

          final seriesById = <String, CollectibleSeries>{
            for (final series in collectiblesProvider.allSeries)
              series.id: series,
          };

          final hasPicture = owned.any((collectible) {
            final series = seriesById[collectible.seriesId];
            final image = series?.imageUrl ?? series?.animationUrl;
            return image != null && image.trim().isNotEmpty;
          });
          if (!hasPicture) {
            return SliverMainAxisGroup(
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: KubusFlatLink(
                    label: l10n.commonRefresh,
                    onPressed: _refresh,
                  ),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: KubusSpace.s34),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      if (index.isOdd) {
                        return const SizedBox(height: KubusSpace.s13);
                      }
                      final collectible = owned[index ~/ 2];
                      return _buildCollectibleRow(
                        context,
                        collectible,
                        seriesById[collectible.seriesId],
                      );
                    },
                    childCount: owned.length * 2 - 1,
                  ),
                ),
              ],
            );
          }
          return SliverMainAxisGroup(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: KubusFlatLink(
                  label: l10n.commonRefresh,
                  onPressed: _refresh,
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: KubusSpace.s34),
              ),
              SliverToBoxAdapter(
                child: ArtworkWall(
                  items: <ArtworkWallItem>[
                    for (final collectible in owned)
                      _artworkItem(
                        context,
                        collectible,
                        seriesById[collectible.seriesId],
                      ),
                  ],
                ),
              ),
            ],
          );
        }),
      ],
    );
  }

  void _refresh() {
    final provider = Provider.of<CollectiblesProvider>(context, listen: false);
    unawaited(provider.initialize());
    final walletAddress = (Provider.of<WalletProvider>(context, listen: false)
                .currentWalletAddress ??
            '')
        .trim();
    if (walletAddress.isNotEmpty) {
      unawaited(
        provider.refreshWalletCollectibleIndex(walletAddress, force: true),
      );
    }
  }

  ArtworkWallItem _artworkItem(
    BuildContext context,
    Collectible collectible,
    CollectibleSeries? series,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final title = series?.name ?? l10n.walletGalleryDigitalEditionFallbackTitle;
    final rawImage = series?.imageUrl ?? series?.animationUrl;
    final resolvedImage =
        rawImage == null ? null : MediaUrlResolver.resolveDisplayUrl(rawImage);
    return ArtworkWallItem(
      id: collectible.id,
      title: title,
      imageUrl: resolvedImage,
      below: Text(
        '${_collectibleFacts(l10n, collectible, series)}\n'
        '${(collectible.transactionHash ?? '').isNotEmpty ? l10n.walletGalleryTransaction(
            _shortenHash(collectible.transactionHash ?? ''),
          ) : l10n.walletGalleryTransactionUnavailable}',
        style: KubusFamilyType.of(context).small,
      ),
    );
  }

  Widget _buildCollectibleRow(
    BuildContext context,
    Collectible collectible,
    CollectibleSeries? series,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final title = series?.name ?? l10n.walletGalleryDigitalEditionFallbackTitle;
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: KubusFamilyType.of(context).rowTitle),
                  Text(
                    _collectibleFacts(l10n, collectible, series),
                    style: KubusFamilyType.of(context).small,
                  ),
                  Text(
                    (collectible.transactionHash ?? '').isNotEmpty
                        ? l10n.walletGalleryTransaction(
                            _shortenHash(collectible.transactionHash ?? ''),
                          )
                        : l10n.walletGalleryTransactionUnavailable,
                    style: KubusFamilyType.of(context).small,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _collectibleStatusLabel(
    AppLocalizations l10n,
    CollectibleStatus status,
  ) {
    return switch (status) {
      CollectibleStatus.minted => l10n.walletGalleryStatusMinted,
      CollectibleStatus.listed => l10n.walletGalleryStatusListed,
      CollectibleStatus.sold => l10n.walletGalleryStatusSold,
      CollectibleStatus.transferred => l10n.walletGalleryStatusTransferred,
      CollectibleStatus.burned => l10n.walletGalleryStatusBurned,
    };
  }

  /// Status, rarity and token number in one quiet line.
  String _collectibleFacts(
    AppLocalizations l10n,
    Collectible collectible,
    CollectibleSeries? series,
  ) =>
      <String>[
        _collectibleStatusLabel(l10n, collectible.status),
        if (series?.rarity case final rarity?)
          switch (rarity) {
            CollectibleRarity.common => l10n.collectibleRarityCommon,
            CollectibleRarity.uncommon => l10n.collectibleRarityUncommon,
            CollectibleRarity.rare => l10n.collectibleRarityRare,
            CollectibleRarity.epic => l10n.collectibleRarityEpic,
            CollectibleRarity.legendary => l10n.collectibleRarityLegendary,
            CollectibleRarity.mythic => l10n.collectibleRarityMythic
          },
        l10n.walletGalleryTokenId(collectible.tokenId),
      ].join(' · ');

  String _shortenHash(String hash) {
    final value = hash.trim();
    if (value.length <= 14) return value;
    return '${value.substring(0, 6)}…${value.substring(value.length - 6)}';
  }
}
