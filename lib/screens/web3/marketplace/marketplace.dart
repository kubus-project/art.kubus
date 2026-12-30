import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/web3/web3_capabilities.dart';
import '../../../models/collectible.dart';
import '../../../providers/artwork_provider.dart';
import '../../../providers/collectibles_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../services/share/share_service.dart';
import '../../../services/share/share_types.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/wallet_action_guard.dart';
import '../../../utils/wallet_utils.dart';
import '../../../widgets/common/kubus_empty_state.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_personal_page.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/glass_components.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/marketplace/edition_controls.dart';
import '../../../widgets/marketplace/edition_mine.dart';
import '../../../widgets/marketplace/edition_offer_sheet.dart';
import '../../../widgets/marketplace/edition_results.dart';
import '../../../widgets/marketplace/edition_sheet.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/wallet/reads_wallet_editions.dart';
import '../../desktop/desktop_shell_scope.dart';
import '../../support_center_screen.dart';

/// "Market.": digital editions, all of them, the newest ones, and the
/// reader's own. One page for phone and desktop.
class Marketplace extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const Marketplace({super.key});

  @override
  KubusPlace? get desktopPlace => KubusPlace.wallet;

  @override
  State<Marketplace> createState() => _MarketplaceState();
}

class _MarketplaceState extends State<Marketplace>
    with ReadsWalletEditions<Marketplace> {
  static const int _editions = 0;
  static const int _trending = 1;
  static const int _mine = 2;

  final TextEditingController _search = TextEditingController();
  int _section = _editions;
  EditionFilter _filter = const EditionFilter();
  EditionView _view = EditionView.wall;
  bool _didRequestCollectiblesInit = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      context.read<NavigationProvider>().trackScreenVisit('marketplace');
      if (_didRequestCollectiblesInit) return;
      _didRequestCollectiblesInit = true;
      final collectibles = context.read<CollectiblesProvider>();
      if (!collectibles.isLoading && collectibles.allSeries.isEmpty) {
        await collectibles.initialize();
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearFilter() {
    _search.clear();
    setState(() => _filter = const EditionFilter());
  }

  void _retry() {
    unawaited(context.read<CollectiblesProvider>().initialize());
    final works = context.read<ArtworkProvider?>();
    if (works?.artworksReadFailed ?? false) {
      unawaited(works!.loadArtworks(refresh: true));
    }
    unawaited(readEditionsAgain());
  }

  Web3Capabilities _capabilities({
    String? ownerAddress,
    bool isListed = false,
  }) =>
      Web3CapabilityResolver.resolve(
        Web3CapabilityContext.fromProviders(
          profileProvider: context.read<ProfileProvider>(),
          walletProvider: context.read<WalletProvider>(),
          entityOwnerAddress: ownerAddress,
          entityIsListed: isListed,
        ),
      );

  Future<bool> _ensureSigner() => WalletActionGuard.ensureSignerAccess(
        context: context,
        profileProvider: context.read<ProfileProvider>(),
        walletProvider: context.read<WalletProvider>(),
        returnRoute: '/marketplace',
      );

  void _openHelp() {
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(const SupportCenterScreen());
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const SupportCenterScreen()),
    );
  }

  void _openStudio() {
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.navigateToRoute('/artist-studio');
      return;
    }
    Navigator.of(context).pushNamed('/artist-studio');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final wide = KubusGrid.of(context).isDesktop;
    final wallet = context.watch<WalletProvider>();
    context.watch<ProfileProvider>();
    final collectibles = context.watch<CollectiblesProvider>();
    final capabilities = _capabilities();
    final network = wallet.currentSolanaNetwork.trim().toLowerCase();
    // Said to everyone, with a wallet or without (R80.2).
    final isTestNetwork =
        network.contains('devnet') || network.contains('testnet');
    final browsing = _section != _mine;
    // Nothing to search, to filter or to sort.
    final canFilter = browsing && _browsed(collectibles).isNotEmpty;

    return KubusPage(
      title: l10n.marketplacePageTitle,
      place: KubusPlace.wallet,
      actions: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HomeSquare(
            KubusGlyph.help,
            l10n.helpTitle,
            _openHelp,
            key: const ValueKey<String>('market-help'),
          ),
          if (!wide && canFilter)
            HomeSquare(
              KubusGlyph.filter,
              l10n.marketplaceFilterTitle,
              _openFilterSheet,
              key: const ValueKey<String>('market-filter'),
            ),
        ],
      ),
      // Under the word's high end, where it cannot run into the word.
      underHighEnd: isTestNetwork
          ? Text(l10n.walletHomeTestNetworkLabel, style: type.small)
          : null,
      underHighAtEnd: true,
      side: [
        if (wide) ...[
          if (canFilter) _filterControls(capabilities),
          if (capabilities.canCreateEdition)
            KubusFlatLink(label: l10n.commonCreate, onPressed: _openStudio),
        ],
      ],
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s21),
            child: HomeChoices(
              [
                l10n.marketplaceSectionEditions,
                l10n.marketplaceTrendingTab,
                l10n.marketplaceSectionMine,
              ],
              _section,
              (index) => setState(() => _section = index),
              choiceKeyPrefix: 'market-tab',
              gap: KubusSpace.s13,
            ),
          ),
        ),
        if (browsing)
          ..._browseSlivers(collectibles)
        else
          ..._mineSlivers(collectibles, wallet, capabilities, wide),
        if (!wide && capabilities.canCreateEdition)
          SliverToBoxAdapter(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: KubusFlatLink(
                label: l10n.commonCreate,
                onPressed: _openStudio,
              ),
            ),
          ),
      ],
    );
  }

  Widget _filterControls(
    Web3Capabilities capabilities, {
    VoidCallback? changed,
  }) {
    final web3 = context.read<Web3Provider>();
    return EditionFilterControls(
      filter: _filter,
      view: _view,
      canShowMine: capabilities.hasWalletIdentity,
      network: web3.currentNetwork,
      walletAddress: web3.walletAddress,
      onFilter: (next) {
        setState(() => _filter = next);
        changed?.call();
      },
      onView: (next) {
        setState(() => _view = next);
        changed?.call();
      },
      onClear: () {
        _clearFilter();
        changed?.call();
      },
    );
  }

  void _openFilterSheet() {
    final capabilities = _capabilities();
    showKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.marketplaceFilterTitle,
      builder: (_) => StatefulBuilder(
        builder: (_, setSheetState) => _filterControls(
          capabilities,
          changed: () => setSheetState(() {}),
        ),
      ),
    );
  }

  Widget _problem() {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: KubusProblemLine(
        l10n.commonDidNotLoad,
        retryLabel: l10n.commonRetry,
        onRetry: _retry,
      ),
    );
  }

  Widget _nothingYet() {
    final l10n = AppLocalizations.of(context)!;
    return KubusEmptyState(
      message: l10n.marketplaceEmpty,
      actionLabel: l10n.commonOpenMap,
      onAction: () => openMapDiscovery(context),
    );
  }

  bool _isMine(MarketplaceArtworkEntry entry) {
    final wallet = context.read<WalletProvider>().currentWalletAddress ?? '';
    return entry.collectibles
        .any((item) => WalletUtils.equals(item.ownerAddress, wallet));
  }

  List<MarketplaceArtworkEntry> _browsed(CollectiblesProvider collectibles) =>
      _section == _trending
          ? collectibles.getTrendingMarketplaceEntries()
          : collectibles.marketplaceEntries;

  List<Widget> _browseSlivers(CollectiblesProvider collectibles) {
    final all = _browsed(collectibles);
    final entries = _filter.apply(all, isMine: _isMine);
    // The editions are read with the public list of works.
    final failed = collectibles.error != null ||
        (context.watch<ArtworkProvider?>()?.artworksReadFailed ?? false);

    final Widget body;
    if (collectibles.isLoading && all.isEmpty) {
      body = const Center(child: InlineLoading());
    } else if (all.isEmpty && failed) {
      body = const SizedBox.shrink();
    } else {
      body = EditionResults(
        entries: entries,
        view: _view,
        onOpen: _openEntry,
        onClear: _clearFilter,
      );
    }

    if (all.isEmpty && !failed && !collectibles.isLoading) {
      return [SliverToBoxAdapter(child: _nothingYet())];
    }

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: KubusSpace.s21),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: EditionSearchField(
              controller: _search,
              onChanged: (value) => setState(
                () => _filter = _filter.copyWith(query: value),
              ),
            ),
          ),
        ),
      ),
      if (failed) SliverToBoxAdapter(child: _problem()),
      SliverToBoxAdapter(child: body),
    ];
  }

  List<Widget> _mineSlivers(
    CollectiblesProvider collectibles,
    WalletProvider wallet,
    Web3Capabilities capabilities,
    bool wide,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    Widget one(Widget child) => SliverToBoxAdapter(child: child);

    if (!capabilities.hasWalletIdentity) {
      return [
        one(KubusEmptyState(
          message: l10n.marketplaceConnectWalletDescription,
          actionLabel: l10n.authConnectWalletButton,
          onAction: () => unawaited(_ensureSigner()),
        )),
      ];
    }

    final address = wallet.authority.walletAddress ?? '';
    final mine = <(Collectible, MarketplaceArtworkEntry)>[
      for (final item in collectibles.getCollectiblesByOwner(address))
        if (collectibles.getMarketplaceEntryForCollectible(item)
            case final entry?)
          (item, entry),
    ];
    final readFailed = collectibles.collectiblesReadFailedFor(address) ||
        collectibles.error != null;

    if (mine.isEmpty) {
      if (readFailed) return [one(_problem())];
      if (collectibles.isLoading ||
          !collectibles.hasReadCollectiblesOf(address)) {
        return [one(const Center(child: InlineLoading()))];
      }
      return [one(_nothingYet())];
    }

    final forSale = [
      for (final m in mine)
        if (m.$1.isForSale) m
    ];
    final others = [
      for (final m in mine)
        if (!m.$1.isForSale) m
    ];
    final readOnly = capabilities.hasAccount && !capabilities.signerReady;

    return [
      if (readFailed) one(_problem()),
      if (readOnly)
        one(Padding(
          padding: const EdgeInsets.only(bottom: KubusSpace.s21),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.walletReconnectManualRequiredToast,
                style: type.body,
              ),
              KubusFlatLink(
                label: l10n.commonReconnect,
                onPressed: () => unawaited(_ensureSigner()),
              ),
            ],
          ),
        )),
      for (final (heading, list) in [
        (l10n.commonForSale, forSale),
        (l10n.marketplaceYoursTitle, others),
      ])
        if (list.isNotEmpty) ...[
          one(Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s13),
            child: Semantics(
              header: true,
              child: Text(heading, style: type.subheading),
            ),
          )),
          one(Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s34),
            child: MineEditions(
              wide: wide,
              items: [
                for (final (item, entry) in list)
                  (entry: entry, edition: _owned(entry, item)),
              ],
              onOpen: (mine) => _openEntry(
                mine.entry,
                focus: mine.edition.collectible,
              ),
            ),
          )),
        ],
    ];
  }

  OwnedEdition _owned(MarketplaceArtworkEntry entry, Collectible collectible,
      {bool closesSheet = false}) {
    final capabilities = _capabilities(
      ownerAddress: collectible.ownerAddress,
      isListed: collectible.isForSale,
    );
    // A sheet leaves before the next step asks its own question.
    VoidCallback act(Future<void> Function() step) => () {
          if (closesSheet) Navigator.of(context, rootNavigator: false).pop();
          unawaited(step());
        };
    return OwnedEdition(
      collectible: collectible,
      value: context
          .read<CollectiblesProvider>()
          .getDisplayValueForCollectible(collectible),
      onOffer: capabilities.canListEdition
          ? act(() => _offerForSale(collectible, entry.title))
          : null,
      onTakeOff: capabilities.canUnlistEdition
          ? act(() => _takeOffSale(collectible))
          : null,
    );
  }

  void _openEntry(MarketplaceArtworkEntry entry, {Collectible? focus}) {
    final wallet = context.read<WalletProvider>().currentWalletAddress ?? '';
    final mine = [
      for (final item in entry.collectibles)
        if (WalletUtils.equals(item.ownerAddress, wallet)) item,
    ];
    final owned = [
      for (final item in mine) _owned(entry, item, closesSheet: true),
    ];
    final capabilities = _capabilities();
    final readOnly = (owned.isNotEmpty || focus != null) &&
        capabilities.hasAccount &&
        !capabilities.signerReady;

    showKubusSheet<void>(
      context: context,
      title: entry.title,
      builder: (sheetContext) => EditionSheetBody(
        entry: entry,
        owned: owned,
        focus: focus == null ? null : _owned(entry, focus, closesSheet: true),
        onReconnect: readOnly
            ? () {
                Navigator.of(sheetContext).pop();
                unawaited(_ensureSigner());
              }
            : null,
        onShare: () => unawaited(ShareService().showShareSheet(
          sheetContext,
          target: ShareTarget.artwork(
            artworkId: entry.artwork.id,
            title: entry.title,
          ),
          sourceScreen: 'marketplace_series',
        )),
      ),
    );
  }

  Future<void> _offerForSale(Collectible collectible, String entryTitle) async {
    final canProceed = await _ensureSigner();
    if (!mounted || !canProceed) return;

    final l10n = AppLocalizations.of(context)!;
    final number = l10n.marketplaceNumber(collectible.tokenId);
    final price = await showEditionOfferSheet(
      context: context,
      editionName: entryTitle.isEmpty ? number : '$entryTitle, $number',
    );
    if (price == null || !mounted) return;
    await _processOffer(collectible, price);
  }

  Future<void> _processOffer(Collectible collectible, String price) async {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final canProceed = await _ensureSigner();
    if (!mounted || !canProceed) return;

    final collectibles = context.read<CollectiblesProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await collectibles.listCollectibleForSale(
        collectibleId: collectible.id,
        price: price,
      );
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.marketplaceListForSaleSuccessToast),
          backgroundColor: scheme.primary,
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Marketplace: list for sale failed: $e');
      }
      // The toast says it; the page's lists did load.
      collectibles.clearError();
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.marketplaceListForSaleFailedToast),
          backgroundColor: scheme.error,
        ),
      );
    }
  }

  Future<void> _takeOffSale(Collectible collectible) async {
    final capabilities = _capabilities(
      ownerAddress: collectible.ownerAddress,
      isListed: collectible.isForSale,
    );
    if (!capabilities.canUnlistEdition) return;

    final canProceed = await _ensureSigner();
    if (!mounted || !canProceed) return;

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final collectibles = context.read<CollectiblesProvider>();
    final messenger = ScaffoldMessenger.of(context);
    showKubusDialog(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.marketplaceRemoveFromSaleTitle),
        content: Text(l10n.marketplaceRemoveFromSaleConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: kubusDestructiveStyle(dialogContext),
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              try {
                await collectibles.removeCollectibleFromSale(
                  collectibleId: collectible.id,
                );
                if (!mounted) return;
                messenger.showKubusSnackBar(
                  SnackBar(
                    content: Text(l10n.marketplaceRemoveFromSaleSuccessToast),
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                );
              } catch (e) {
                if (kDebugMode) {
                  debugPrint('Marketplace: remove from sale failed: $e');
                }
                collectibles.clearError();
                if (!mounted) return;
                messenger.showKubusSnackBar(
                  SnackBar(
                    content: Text(l10n.marketplaceRemoveFromSaleFailedToast),
                    backgroundColor: scheme.error,
                  ),
                );
              }
            },
            child: Text(l10n.marketplaceRemoveFromSaleTitle),
          ),
        ],
      ),
    );
  }
}
