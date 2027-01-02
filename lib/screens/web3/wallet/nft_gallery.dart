import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/collectible.dart';
import '../../../providers/collectibles_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../utils/artwork_navigation.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/wallet_action_guard.dart';
import '../../../widgets/inline_loading.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/artwork_wall.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_pressable.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/wallet/reads_wallet_editions.dart';

class NFTGallery extends StatefulWidget {
  const NFTGallery({super.key});

  @override
  State<NFTGallery> createState() => _NFTGalleryState();
}

class _NFTGalleryState extends State<NFTGallery>
    with ReadsWalletEditions<NFTGallery> {
  @override
  void initState() {
    super.initState();
    // Not while the page is being built: whoever listens to the editions would
    // then stay as it is for good.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CollectiblesProvider>();
      if (!provider.isLoading &&
          provider.allSeries.isEmpty &&
          provider.allCollectibles.isEmpty) {
        unawaited(provider.initialize());
      }
    });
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
    unawaited(readEditionsAgain());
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
      onOpen: _opener(context, series),
      below: Text(
        <String>[
          _collectibleFacts(l10n, collectible, series),
          if (_transaction(l10n, collectible) case final transaction?)
            transaction,
        ].join('\n'),
        style: KubusFamilyType.of(context).small,
      ),
    );
  }

  /// An edition opens the work it was made of.
  VoidCallback? _opener(BuildContext context, CollectibleSeries? series) {
    final artworkId = series?.artworkId.trim() ?? '';
    if (artworkId.isEmpty) return null;
    return () => unawaited(
          openArtwork(context, artworkId, source: 'wallet_editions'),
        );
  }

  String? _transaction(AppLocalizations l10n, Collectible collectible) {
    final hash = collectible.transactionHash?.trim() ?? '';
    return hash.isEmpty
        ? null
        : l10n.walletGalleryTransaction(_shortenHash(hash));
  }

  Widget _buildCollectibleRow(
    BuildContext context,
    Collectible collectible,
    CollectibleSeries? series,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final title = series?.name ?? l10n.walletGalleryDigitalEditionFallbackTitle;
    final facts = _collectibleFacts(l10n, collectible, series);
    final transaction = _transaction(l10n, collectible);
    final open = _opener(context, series);
    final row = Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          KubusFamilyBrandText(
            title,
            style: KubusFamilyType.of(context).rowTitle,
          ),
          Text(facts, style: KubusFamilyType.of(context).small),
          if (transaction != null)
            Text(transaction, style: KubusFamilyType.of(context).small),
        ],
      ),
    );
    if (open == null) return Semantics(container: true, child: row);
    return KubusPressable(
      label: <String>[
        title,
        facts,
        if (transaction != null) transaction,
      ].join(', '),
      onPressed: open,
      child: row,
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
