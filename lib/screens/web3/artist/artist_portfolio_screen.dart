import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../widgets/inline_loading.dart';
import 'package:provider/provider.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import '../../../config/config.dart';
import '../../../models/artwork.dart';
import '../../../models/promotion.dart';
import '../../../models/portfolio_entry.dart';
import '../../../providers/portfolio_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/promotion_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../screens/desktop/desktop_shell.dart';
import '../../../services/share/share_deep_link_parser.dart';
import '../../../services/share/share_types.dart';
import '../../../utils/artwork_media_resolver.dart';
import '../../../utils/artwork_navigation.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/artwork_edit_navigation.dart';
import '../../../utils/artwork_editorial_hold_message.dart';
import '../../../services/backend_api_service.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/share_deep_link_navigation.dart';
import '../../../utils/wallet_action_guard.dart';
import '../../../utils/kubus_entity_semantics.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/glass_components.dart';
import '../../../widgets/common/kubus_entity_card.dart';
import '../../../widgets/common/kubus_cached_image.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_pressable.dart';
import '../../../widgets/common/artwork_wall.dart';
import '../../../widgets/common/programme_cover_fallback.dart';
import '../../../widgets/artwork_private_preview_image.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../../widgets/common/subject_options_sheet.dart';
import '../../../widgets/promotion/promotion_builder_sheet.dart';
import 'artwork_ar_manager_screen.dart';

bool _artworkCanBePromoted(Artwork artwork) =>
    artwork.isPublic && artwork.isActive;

class ArtistPortfolioScreen extends StatefulWidget {
  final String walletAddress;
  final VoidCallback? onCreateRequested;

  /// Opens a studio card. Defaults to the artwork detail, the marker detail,
  /// or the collection or exhibition detail. Tests inject a spy here.
  final Future<void> Function(BuildContext context, PortfolioEntry entry)?
      onOpenEntry;
  final String? accountId;
  final ValueChanged<String>? onAccountSynchronized;

  const ArtistPortfolioScreen({
    super.key,
    required this.walletAddress,
    this.onCreateRequested,
    this.onOpenEntry,
    this.accountId,
    this.onAccountSynchronized,
  });

  @override
  State<ArtistPortfolioScreen> createState() => _ArtistPortfolioScreenState();
}

class _ArtistPortfolioScreenState extends State<ArtistPortfolioScreen> {
  /// A tile as the board draws it: its picture is this wide and 200 high.
  static const double _boardCardWidth = 209;

  final Set<String> _deleteDialogOpenArtworkIds = <String>{};
  final Set<String> _deleteInFlightArtworkIds = <String>{};
  String _requestedIdentity = '';
  String _syncedIdentity = '';
  String? _lastAccountId;

  String get _widgetIdentity =>
      '${widget.accountId ?? ''}|${widget.walletAddress.trim().toLowerCase()}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWallet();
  }

  @override
  void didUpdateWidget(covariant ArtistPortfolioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.walletAddress.trim() == widget.walletAddress.trim() &&
        oldWidget.accountId == widget.accountId) {
      return;
    }
    _syncWallet();
  }

  /// Hands the wallet to the provider after the current build. The provider
  /// notifies synchronously when the wallet changes, and a notification during
  /// build would mark the studio dirty while it is being built.
  void _syncWallet() {
    final wallet = widget.walletAddress;
    final accountId = widget.accountId;
    final identity = _widgetIdentity;
    if (_requestedIdentity == identity) return;
    _requestedIdentity = identity;
    Future.microtask(() {
      if (!mounted || _requestedIdentity != identity) return;
      final provider = context.read<PortfolioProvider>();
      if (_lastAccountId != accountId) provider.setWalletAddress('');
      provider.setOwner(walletAddress: wallet, accountId: accountId);
      _lastAccountId = accountId;
      setState(() => _syncedIdentity = identity);
      widget.onAccountSynchronized?.call(identity);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Consumer<PortfolioProvider>(
      builder: (context, provider, _) {
        if (_syncedIdentity != _widgetIdentity) {
          return const Center(
            child: InlineLoading(height: 4, borderRadius: BorderRadius.zero),
          );
        }
        return _buildStudioPortfolio(context, l10n, provider);
      },
    );
  }

  Widget _buildStudioPortfolio(
    BuildContext context,
    AppLocalizations l10n,
    PortfolioProvider provider,
  ) {
    final authoredStatus =
        provider.statusFor(PortfolioStudioSection.authoredArtworks);
    final authored = _studioEntries(
      provider,
      PortfolioStudioSection.authoredArtworks,
    );
    final publicStatus = provider.statusFor(PortfolioStudioSection.publicArt);
    final publicArt =
        _studioEntries(provider, PortfolioStudioSection.publicArt);
    final combinedStatus =
        provider.statusFor(PortfolioStudioSection.collectionsAndExhibitions);
    final collectionsAndExhibitions = _studioEntries(
      provider,
      PortfolioStudioSection.collectionsAndExhibitions,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStudioWall(
          provider,
          PortfolioStudioSection.authoredArtworks,
          authored,
          l10n,
        ),
        if (authoredStatus.error != null)
          _buildStudioReadFailure(provider)
        else if (!authoredStatus.loaded && authoredStatus.isLoading)
          const InlineLoading(height: 4, borderRadius: BorderRadius.zero)
        else if (authoredStatus.loaded && !authoredStatus.honoured)
          _buildNotice(context,
              message: l10n.artistPortfolioAuthoredUnsupported),
        if (authoredStatus.loaded &&
            authoredStatus.error == null &&
            authoredStatus.honoured &&
            authored.isEmpty &&
            provider
                .entriesFor(PortfolioStudioSection.authoredArtworks)
                .isEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          Text(
            l10n.artistGalleryEmptyDescription,
            style: KubusFamilyType.of(context).body,
          ),
        ],
        if (authoredStatus.hasMore)
          _buildStudioLoadMore(
            l10n,
            provider,
            PortfolioStudioSection.authoredArtworks,
            authoredStatus,
          ),
        const SizedBox(height: KubusSpace.s55),
        LayoutBuilder(
          builder: (context, constraints) {
            final publicSection = _buildStudioSection(
              l10n: l10n,
              provider: provider,
              section: PortfolioStudioSection.publicArt,
              status: publicStatus,
              entries: publicArt,
              title: l10n.artistPortfolioSectionPublicArt,
              emptyDescription: l10n.artistPortfolioPublicArtEmptyDescription,
              unsupportedMessage: l10n.artistPortfolioPublicArtUnsupported,
            );
            final combinedTitle = _collectionsHeading(l10n);
            final combinedDescription = !AppConfig.web3Enabled
                ? l10n.exhibitionListEmptyMineDescriptionCanCreate
                : AppConfig.isFeatureEnabled('exhibitions')
                    ? l10n.artistPortfolioCollectionsEmptyDescription
                    : l10n.userProfileNoCollectionsDescription;
            final combinedSection = _buildStudioSection(
              l10n: l10n,
              provider: provider,
              section: PortfolioStudioSection.collectionsAndExhibitions,
              status: combinedStatus,
              entries: collectionsAndExhibitions,
              title: combinedTitle,
              emptyDescription: combinedDescription,
              unsupportedMessage: l10n.stateUnsupportedDescription,
            );
            if (constraints.maxWidth >= 800) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: publicSection),
                  const SizedBox(width: KubusSpace.s21),
                  Expanded(child: combinedSection),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                publicSection,
                const SizedBox(height: KubusSpace.s55),
                combinedSection,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildStudioSection({
    required AppLocalizations l10n,
    required PortfolioProvider provider,
    required PortfolioStudioSection section,
    required PortfolioSectionStatus status,
    required List<PortfolioEntry> entries,
    required String title,
    required String emptyDescription,
    required String unsupportedMessage,
  }) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          key: ValueKey('studio-list-heading-${section.name}'),
          style: type.subheading,
        ),
        const SizedBox(height: KubusSpace.s13),
        if (status.error != null && entries.isEmpty)
          _buildStudioReadFailure(provider)
        else if (!status.loaded && status.isLoading)
          const InlineLoading(height: 4, borderRadius: BorderRadius.zero)
        else if (status.loaded && !status.honoured)
          _buildNotice(context, message: unsupportedMessage)
        else if (status.loaded && entries.isEmpty)
          Text(
            emptyDescription,
            style: type.body.copyWith(color: colors.secondary),
          )
        else
          for (final entry in entries) ...[
            _buildStudioRecordRow(l10n, provider, entry),
            if (entry != entries.last) const SizedBox(height: KubusSpace.s13),
          ],
        // What was read stays on the page beside what did not load.
        if (status.error != null && entries.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          _buildStudioReadFailure(provider),
        ],
        if (status.hasMore)
          _buildStudioLoadMore(l10n, provider, section, status),
      ],
    );
  }

  Widget _buildStudioRecordRow(
    AppLocalizations l10n,
    PortfolioProvider provider,
    PortfolioEntry entry,
  ) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final kindLabel = switch (entry.type) {
      PortfolioEntryType.artwork ||
      PortfolioEntryType.publicArtMarker =>
        entry.publishState == PortfolioPublishState.draft
            ? l10n.commonDraft
            : _workKindLabel(l10n, entry.subtitle),
      PortfolioEntryType.collection => l10n.commonCollection,
      PortfolioEntryType.exhibition => l10n.commonExhibition,
    };
    final title =
        entry.title.trim().isEmpty ? l10n.commonUntitled : entry.title;
    final canManage = entry.type == PortfolioEntryType.collection ||
        entry.type == PortfolioEntryType.exhibition;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ClipRect(child: _studioRecordPicture(entry)),
        const SizedBox(width: KubusSpace.s13),
        Expanded(
          child: KubusPressable(
            label: [if (kindLabel != null) kindLabel, title].join(', '),
            onPressed: () => _activate(context, entry, provider),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kindLabel != null) ...[
                  Text(
                    kindLabel,
                    style: type.small.copyWith(color: colors.secondary),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                ],
                Text(title, style: type.rowTitle),
              ],
            ),
          ),
        ),
        if (canManage)
          _actionsButton(l10n, title, () {
            unawaited(_showEntryOptionsSheet(context, provider, entry));
          }),
      ],
    );
  }

  Widget _studioRecordPicture(PortfolioEntry entry) {
    final defaultPicture = SizedBox.square(
      dimension: KubusSpace.s55,
      child: switch (entry.type) {
        PortfolioEntryType.artwork ||
        PortfolioEntryType.publicArtMarker ||
        PortfolioEntryType.collection =>
          ArtworkWallDrawing(
            recordId: entry.id,
            width: KubusSpace.s55,
            height: KubusSpace.s55,
          ),
        PortfolioEntryType.exhibition => ProgrammeCoverFallback(
            kind: ProgrammeCoverKind.exhibition,
            recordId: entry.id,
          ),
      },
    );
    final imageUrl = MediaUrlResolver.resolve(entry.coverUrl);
    if (imageUrl == null || imageUrl.isEmpty) return defaultPicture;
    return KubusCachedImage(
      imageUrl: imageUrl,
      width: KubusSpace.s55,
      height: KubusSpace.s55,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      placeholderBuilder: (_) => defaultPicture,
      errorBuilder: (_, __, ___) => defaultPicture,
    );
  }

  String? _workKindLabel(AppLocalizations l10n, String? rawKind) {
    switch (rawKind?.trim().toLowerCase()) {
      case 'mural':
      case 'wall mural':
        return l10n.markerWorkMural;
      case 'sculpture':
        return l10n.artworkCreatorKindSculpture;
      case 'digital':
      case 'digital art':
        return l10n.artworkCreatorKindDigital;
      case 'street':
      case 'street art':
        return l10n.artworkCreatorKindStreet;
      case 'photography':
        return l10n.artworkCreatorKindPhotography;
      case 'installation':
        return l10n.eventCreatorCategoryInstallation;
      case 'mixed media':
        return l10n.eventCreatorCategoryMixedMedia;
      default:
        return null;
    }
  }

  List<PortfolioEntry> _studioEntries(
    PortfolioProvider provider,
    PortfolioStudioSection section,
  ) {
    final statusFilter = section == PortfolioStudioSection.authoredArtworks
        ? provider.statusFilter
        : null;
    return provider.entriesFor(section).where((entry) {
      if (section == PortfolioStudioSection.collectionsAndExhibitions &&
          ((!AppConfig.web3Enabled &&
                  entry.type == PortfolioEntryType.collection) ||
              (!AppConfig.isFeatureEnabled('exhibitions') &&
                  entry.type == PortfolioEntryType.exhibition))) {
        return false;
      }
      return statusFilter == null || entry.publishState == statusFilter;
    }).toList(growable: false);
  }

  String _collectionsHeading(AppLocalizations l10n) => AppConfig.web3Enabled
      ? l10n.artistPortfolioSectionCollections
      : l10n.artistStudioTabExhibitions;

  Widget _buildStudioReadFailure(PortfolioProvider provider) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: KubusSpace.s13,
      children: [
        Text(l10n.stateReadFailedTitle, style: type.body),
        InkWell(
          key: const ValueKey('studio-portfolio-retry'),
          onTap: () => unawaited(provider.refresh(force: true)),
          focusColor: colors.active.withValues(alpha: 0.16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                l10n.commonRetry,
                style: type.link.copyWith(
                  color: colors.active,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStudioLoadMore(
    AppLocalizations l10n,
    PortfolioProvider provider,
    PortfolioStudioSection section,
    PortfolioSectionStatus status,
  ) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: InkWell(
        onTap: status.isLoadingMore
            ? null
            : () => unawaited(provider.loadMore(section)),
        focusColor: colors.active.withValues(alpha: 0.16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              l10n.artistPortfolioLoadMore,
              style: type.link.copyWith(
                color: colors.active,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStudioWall(
    PortfolioProvider provider,
    PortfolioStudioSection section,
    List<PortfolioEntry> entries,
    AppLocalizations l10n,
  ) {
    final items = <ArtworkWallItem>[
      ArtworkWallItem(
        id: 'studio-new-work',
        title: l10n.artistStudioNewWorkLabel,
        contentBuilder: (context, width) =>
            _buildStudioNewWorkTile(l10n, width),
      ),
      for (final entry in entries)
        ArtworkWallItem(
          id: '${entry.type.name}:${entry.id}',
          title: entry.title,
          contentBuilder: (context, width) => SizedBox(
            width: width,
            child: _buildEntryCard(
              context,
              entry,
              provider,
              l10n,
              mediaAspectRatio: _boardCardWidth / 200,
              mediaWidth: width,
            ),
          ),
        ),
    ];
    return ArtworkWall(items: items, riseToRight: true);
  }

  Widget _buildStudioNewWorkTile(AppLocalizations l10n, double width) {
    final colors = KubusFamilyColors.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    return SizedBox(
      width: width,
      height: width * (200 / _boardCardWidth) + KubusSpace.s89 * textScale,
      child: Semantics(
        button: true,
        label: l10n.artistStudioNewWorkLabel,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey('studio-new-work-tile'),
            onTap: _openArtworkCreator,
            child: CustomPaint(
              painter: _DashedGalleryOutline(color: colors.secondary),
              child: Padding(
                padding: const EdgeInsets.all(KubusSpace.s13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    KubusIcon(KubusGlyph.add, size: 32, color: colors.ink),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.artistStudioNewWorkLabel,
                            style: KubusFamilyType.of(context).rowTitle),
                        const SizedBox(height: KubusSpace.s8),
                        Text(
                          l10n.artistStudioNewWorkTileDescription,
                          style: KubusFamilyType.of(context).small,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openArtworkCreator() {
    final callback = widget.onCreateRequested;
    if (callback != null) {
      callback();
      return;
    }
    unawaited(CreatorShellNavigation.openArtworkCreatorWorkspace(context));
  }

  Widget _buildNotice(
    BuildContext context, {
    required String message,
  }) {
    final colors = KubusFamilyColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
      child: Text(
        message,
        style: KubusFamilyType.of(context).body.copyWith(
              color: colors.secondary,
            ),
      ),
    );
  }

  /// One studio card with its owner menu in the drawn top-left ground notch.
  Widget _buildEntryCard(
    BuildContext context,
    PortfolioEntry entry,
    PortfolioProvider provider,
    AppLocalizations l10n, {
    required double mediaAspectRatio,
    required double mediaWidth,
  }) {
    final artwork = provider.artworkById(entry.id);
    final coverUrl = artwork != null
        ? (ArtworkMediaResolver.resolveCover(artwork: artwork) ??
            MediaUrlResolver.resolve(entry.coverUrl))
        : MediaUrlResolver.resolve(entry.coverUrl);

    final title =
        entry.title.trim().isEmpty ? l10n.commonUntitled : entry.title;
    final secondaryLine = entry.publishState == PortfolioPublishState.draft
        ? l10n.commonDraft
        : _workKindLabel(l10n, artwork?.category) ??
            _workKindLabel(l10n, entry.subtitle);
    final defaultPicture = ArtworkWallDrawing(
      recordId: entry.id,
      width: mediaWidth,
      height: mediaWidth / mediaAspectRatio,
    );

    final privateArtwork = artwork != null && !artwork.isPublic;
    // A list row may leave the descriptor out; the preview then asks the detail.
    // Only a descriptor that names no cover says there is none.
    final mayHavePrivateCover = privateArtwork &&
        (artwork.mediaPreview?.pathFor('cover') != null ||
            (artwork.mediaPreview == null && !artwork.mediaPreviewProvided));
    final card = KubusEntityCard(
      variant: KubusEntityCardVariant.media,
      galleryMediaAspectRatio: mediaAspectRatio,
      kind: KubusEntityKind.artwork,
      imageUrl: privateArtwork ? null : coverUrl,
      mediaFallback: defaultPicture,
      mediaChild: mayHavePrivateCover
          ? ArtworkPrivatePreviewImage(
              artworkId: artwork.id,
              isPublic: false,
              slot: 'cover',
              descriptor: artwork.mediaPreview,
              descriptorProvided: artwork.mediaPreviewProvided,
              publicFallback: defaultPicture,
              missingFallback: defaultPicture,
            )
          : privateArtwork || coverUrl == null || coverUrl.isEmpty
              ? defaultPicture
              : null,
      title: title,
      subtitle: secondaryLine,
      onTap: () => _activate(context, entry, provider),
      actions: const <Widget>[],
    );
    final canManage = artwork != null;
    if (!canManage) return card;
    return Stack(
      children: [
        card,
        PositionedDirectional(
          top: 0,
          start: 0,
          child: _actionsButton(l10n, title, () {
            unawaited(_showEntryOptionsSheet(context, provider, entry));
          }),
        ),
      ],
    );
  }

  Widget _actionsButton(
    AppLocalizations l10n,
    String title,
    VoidCallback onPressed,
  ) {
    final label = l10n.artistPortfolioCardActionsLabel(title);
    final colors = KubusFamilyColors.of(context);
    return KubusPressable(
      label: label,
      tooltip: label,
      onPressed: onPressed,
      child: DecoratedBox(
        decoration: BoxDecoration(color: colors.ground),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: KubusIcon(KubusGlyph.more, color: colors.ink),
          ),
        ),
      ),
    );
  }

  void _activate(
    BuildContext context,
    PortfolioEntry entry,
    PortfolioProvider provider,
  ) {
    final seam = widget.onOpenEntry;
    if (seam != null) {
      unawaited(seam(context, entry));
      return;
    }
    unawaited(_openEntry(context, entry, provider));
  }

  Future<void> _openEntry(
    BuildContext context,
    PortfolioEntry entry,
    PortfolioProvider provider,
  ) async {
    switch (entry.type) {
      case PortfolioEntryType.artwork:
        await openArtwork(context, entry.id);
        return;
      case PortfolioEntryType.publicArtMarker:
        await ShareDeepLinkNavigation.open(
          context,
          ShareDeepLinkTarget(type: ShareEntityType.marker, id: entry.id),
          ensureShell: true,
        );
        return;
      case PortfolioEntryType.collection:
        await CreatorShellNavigation.openCollectionDetailWorkspace(
          context,
          collectionId: entry.id,
        );
        return;
      case PortfolioEntryType.exhibition:
        await CreatorShellNavigation.openExhibitionDetailWorkspace(
          context,
          exhibitionId: entry.id,
        );
        return;
    }
  }

  Future<void> _handleAction(
    BuildContext context,
    PortfolioProvider provider,
    PortfolioEntry entry,
    String action,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    // Handle non-artwork open action first so we don't trip the async context lint.
    if (action == 'open' && entry.type != PortfolioEntryType.artwork) {
      await _openEntry(context, entry, provider);
      return;
    }

    if (entry.type != PortfolioEntryType.artwork) return;

    final artwork = provider.artworkById(entry.id);
    if (artwork == null) return;

    switch (action) {
      case 'edit':
        await openArtworkEditor(
          context,
          artwork.id,
          source: 'artist_portfolio',
        );
        return;
      case 'ar':
        if (!AppConfig.web3Enabled || !AppConfig.markerWritesEnabled) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ArtworkArManagerScreen(artworkId: artwork.id),
          ),
        );
        return;
      case 'publish':
        await _runPublishActionWithGuard(
          context: context,
          provider: provider,
          artworkId: artwork.id,
          publish: true,
        );
        return;
      case 'unpublish':
        await _runPublishActionWithGuard(
          context: context,
          provider: provider,
          artworkId: artwork.id,
          publish: false,
        );
        return;
      case 'delete':
        if (_deleteDialogOpenArtworkIds.contains(artwork.id) ||
            _deleteInFlightArtworkIds.contains(artwork.id)) {
          return;
        }
        final confirmed = await _confirmDeleteArtwork(
          context,
          artwork.id,
          artwork.title,
        );
        if (confirmed != true) return;
        if (!mounted) return;
        if (_deleteInFlightArtworkIds.contains(artwork.id)) return;
        _deleteInFlightArtworkIds.add(artwork.id);
        try {
          await provider.deleteArtwork(artwork.id);
          if (!mounted) return;
          messenger.showKubusSnackBar(
            SnackBar(
              content: KubusFamilyBrandText(
                l10n.artistGalleryDeletedToast(artwork.title),
              ),
            ),
          );
        } catch (_) {
          if (!mounted) return;
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.commonActionFailedToast)),
          );
        } finally {
          _deleteInFlightArtworkIds.remove(artwork.id);
        }
        return;
      case 'promote':
        if (!AppConfig.web3Enabled ||
            context.read<PromotionProvider?>()?.isOpen != true) {
          return;
        }
        if (!_artworkCanBePromoted(artwork)) {
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.artistGalleryPromoteUnavailableToast)),
          );
          return;
        }
        await showPromotionBuilderSheet(
          context: context,
          entityType: PromotionEntityType.artwork,
          entityId: artwork.id,
          entityLabel: artwork.title,
        );
        return;
    }
  }

  Future<void> _showEntryOptionsSheet(
    BuildContext context,
    PortfolioProvider provider,
    PortfolioEntry entry,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final artwork = entry.type == PortfolioEntryType.artwork
        ? provider.artworkById(entry.id)
        : null;

    final actions = <SubjectOptionsAction>[];
    if (entry.type == PortfolioEntryType.artwork) {
      if (artwork == null) return;
      final isPublished = artwork.isPublic;
      actions.addAll([
        SubjectOptionsAction(
          id: 'edit',
          icon: Icons.edit_outlined,
          label: l10n.commonEdit,
          onSelected: () => _handleAction(context, provider, entry, 'edit'),
        ),
        if (AppConfig.web3Enabled && AppConfig.markerWritesEnabled)
          SubjectOptionsAction(
            id: 'ar-marker',
            icon: Icons.view_in_ar_outlined,
            label: l10n.arMarkerManagerTitle,
            onSelected: () => _handleAction(context, provider, entry, 'ar'),
          ),
        if (AppConfig.web3Enabled)
          SubjectOptionsAction(
            id: isPublished ? 'unpublish' : 'publish',
            icon: isPublished
                ? Icons.visibility_off_outlined
                : Icons.publish_outlined,
            label: isPublished ? l10n.commonUnpublish : l10n.commonPublish,
            onSelected: () => _handleAction(
              context,
              provider,
              entry,
              isPublished ? 'unpublish' : 'publish',
            ),
          ),
        if (AppConfig.web3Enabled &&
            context.read<PromotionProvider?>()?.isOpen == true &&
            _artworkCanBePromoted(artwork))
          SubjectOptionsAction(
            id: 'promote',
            icon: Icons.campaign_outlined,
            label: l10n.eventDetailPromoteLabel,
            onSelected: () =>
                _handleAction(context, provider, entry, 'promote'),
          ),
        SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
          label: l10n.commonDelete,
          isDestructive: true,
          onSelected: () => _handleAction(context, provider, entry, 'delete'),
        ),
      ]);
    } else {
      actions.add(
        SubjectOptionsAction(
          id: 'open',
          icon: Icons.visibility_outlined,
          label: l10n.commonViewDetails,
          onSelected: () => _handleAction(context, provider, entry, 'open'),
        ),
      );
    }

    // Desktop gets a centered management dialog; the phone keeps the bottom
    // sheet unchanged.
    final presentation = DesktopBreakpoints.isDesktop(context)
        ? SubjectOptionsPresentation.centeredDialog
        : SubjectOptionsPresentation.adaptive;

    await showSubjectOptionsSheet(
      context: context,
      title: entry.title,
      subtitle: entry.type == PortfolioEntryType.artwork
          ? l10n.commonArtwork
          : (entry.type == PortfolioEntryType.collection
              ? l10n.commonCollection
              : l10n.commonExhibition),
      actions: actions,
      presentation: presentation,
    );
  }

  Future<bool?> _confirmDeleteArtwork(
    BuildContext context,
    String artworkId,
    String title,
  ) {
    final l10n = AppLocalizations.of(context)!;
    _deleteDialogOpenArtworkIds.add(artworkId);
    return showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return KubusAlertDialog(
          size: KubusDialogSize.compact,
          title: Text(l10n.artistGalleryDeleteArtworkTitle),
          content: KubusFamilyBrandText(
            l10n.artistGalleryDeleteConfirmBody(title),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.commonCancel),
            ),
            ElevatedButton(
              style: kubusDestructiveStyle(context),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.commonDelete),
            ),
          ],
        );
      },
    ).whenComplete(() {
      _deleteDialogOpenArtworkIds.remove(artworkId);
    });
  }

  Future<void> _runPublishActionWithGuard({
    required BuildContext context,
    required PortfolioProvider provider,
    required String artworkId,
    required bool publish,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final savedToastMessage = l10n.commonSavedToast;
    final mutationEpoch = provider.accountEpoch;
    final profileProvider = context.read<ProfileProvider>();
    final walletProvider = context.read<WalletProvider>();
    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
    );
    if (!mounted || !canProceed || mutationEpoch != provider.accountEpoch) {
      return;
    }

    try {
      final updated = publish
          ? await provider.publishArtwork(artworkId)
          : await provider.unpublishArtwork(artworkId);
      if (updated == null || mutationEpoch != provider.accountEpoch) return;
    } on ArtworkEditorialHoldException catch (hold) {
      // An editor's hold is a decision to explain, not a failure to retry.
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(artworkEditorialHoldMessage(l10n, hold))),
      );
      return;
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    if (!mounted) return;
    messenger.showKubusSnackBar(SnackBar(content: Text(savedToastMessage)));
  }
}

class _DashedGalleryOutline extends CustomPainter {
  const _DashedGalleryOutline({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const dash = 8.0;
    const gap = 8.0;
    final path = Path();
    void line(Offset start, Offset end) {
      final length = (end - start).distance;
      final direction = (end - start) / length;
      for (var offset = 0.0; offset < length; offset += dash + gap) {
        final finish = math.min(offset + dash, length);
        path.moveTo(
            start.dx + direction.dx * offset, start.dy + direction.dy * offset);
        path.lineTo(
            start.dx + direction.dx * finish, start.dy + direction.dy * finish);
      }
    }

    line(Offset.zero, Offset(size.width, 0));
    line(Offset(size.width, 0), Offset(size.width, size.height));
    line(Offset(size.width, size.height), Offset(0, size.height));
    line(Offset(0, size.height), Offset.zero);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DashedGalleryOutline oldDelegate) =>
      oldDelegate.color != color;
}
