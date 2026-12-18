import '../../core/document_title_observer.dart';
import 'dart:convert';

import 'dart:async';

import '../../services/telemetry/telemetry_service.dart';

import 'package:flutter/material.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/artwork_author_line.dart';
import '../../widgets/artwork_gallery_view.dart';
import '../../widgets/artwork_private_preview_image.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/detail/artwork_provenance_section.dart';
import '../../widgets/detail/public_link_blocks.dart';
import '../../widgets/detail/subject_action_group.dart';
import '../web3/artist/artwork_ar_manager_screen.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../models/saved_item.dart';
import '../../models/artwork.dart';
import '../../models/artwork_comment.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/map_data_controller.dart';
import '../../services/nft_minting_service.dart';
import '../../services/profile_package_mutation_tracker.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../models/collectible.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/artwork_editorial_hold_message.dart';
import '../../features/map/shared/map_screen_shared_helpers.dart';
import '../../features/map/detail/work_category_label.dart';
import '../../utils/artwork_location_actions.dart';
import '../../utils/artwork_edit_navigation.dart';
import '../../utils/wallet_action_guard.dart';
import '../../widgets/collaboration_panel.dart';
import '../../config/config.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/common/keyboard_inset_padding.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../widgets/map/dialogs/street_art_claims_dialog.dart';
import '../../widgets/spatial/artwork_spatial_archive_section.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../providers/activation_prompt_provider.dart';
import '../../services/meta/meta_conversion_adapter.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../widgets/navigation/kubus_place.dart';

class ArtDetailScreen extends StatefulWidget with DesktopPageHead {
  final String artworkId;
  final String? attendanceMarkerId;
  final ShareEntityType publicEntityType;
  final String? publicEntityId;
  String get publicEntryId => publicEntityId ?? artworkId;

  const ArtDetailScreen({
    super.key,
    required this.artworkId,
    this.attendanceMarkerId,
    this.publicEntityType = ShareEntityType.artwork,
    this.publicEntityId,
  });

  @override
  State<ArtDetailScreen> createState() => _ArtDetailScreenState();
}

class _ArtDetailScreenState extends State<ArtDetailScreen> {
  late TextEditingController _commentController;
  late ScrollController _scrollController;
  final GlobalKey _commentsSectionKey = GlobalKey();
  bool _showComments = false;
  int _commentsScrollGeneration = 0;

  Future<void> _openCommentsAndScroll(ArtworkProvider provider) async {
    final generation = ++_commentsScrollGeneration;
    if (!_isCommentsScrollCurrent(generation)) return;
    final loading = provider.loadComments(widget.artworkId);
    await _scrollToComments(generation);
    if (!_isCommentsScrollCurrent(generation)) return;
    await loading;
    if (!_isCommentsScrollCurrent(generation)) return;
    await _scrollToComments(generation);
  }

  bool _isCommentsScrollCurrent(int generation) =>
      mounted && _showComments && _commentsScrollGeneration == generation;

  Future<void> _scrollToComments(int generation) async {
    if (!_isCommentsScrollCurrent(generation)) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        !_showComments ||
        _commentsScrollGeneration != generation ||
        !_scrollController.hasClients) {
      return;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 250);

    for (var attempt = 0; attempt < 3; attempt++) {
      if (!_isCommentsScrollCurrent(generation)) return;
      final targetContext = _commentsSectionKey.currentContext;
      if (targetContext != null) {
        if (!targetContext.mounted) return;
        await Scrollable.ensureVisible(
          targetContext,
          alignment: 0.08,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
        return;
      }

      final position = _scrollController.position;
      if (!position.hasContentDimensions) return;
      await _scrollController.animateTo(
        position.maxScrollExtent,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
      if (!_isCommentsScrollCurrent(generation)) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!_isCommentsScrollCurrent(generation)) return;
    }
  }

  String _publicReturnRoute(BuildContext context) {
    try {
      return context.read<PublicEntityTakeoverProvider>().returnRouteFor(
                widget.publicEntityType,
                widget.publicEntryId,
              ) ??
          '/${widget.publicEntityType == ShareEntityType.nft ? 'n' : 'a'}/${Uri.encodeComponent(widget.publicEntryId)}';
    } catch (_) {
      return '/${widget.publicEntityType == ShareEntityType.nft ? 'n' : 'a'}/${Uri.encodeComponent(widget.publicEntryId)}';
    }
  }

  Future<void> _toggleSaved(ArtworkProvider provider, String artworkId) async {
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: _publicReturnRoute(context),
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.artwork,
      targetId: artworkId,
      targetLabel: provider.getArtworkById(artworkId)?.title,
      sourceScreen: 'artwork_detail',
    );
    if (!authenticated || !mounted) return;
    await provider.toggleArtworkSaved(artworkId);
  }

  Future<void> _toggleArtworkLike(
    ArtworkProvider provider,
    String artworkId,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.artworkDetailLike.toLowerCase(),
      returnRoute: _publicReturnRoute(context),
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.artwork,
      targetId: artworkId,
      targetLabel: provider.getArtworkById(artworkId)?.title,
      sourceScreen: 'artwork_detail',
    );
    if (!authenticated || !mounted) return;
    await provider.toggleLike(artworkId);
  }

  String? _replyToCommentId;
  String? _replyToAuthorName;
  String? _prefetchedAttendanceMarkerId;
  bool _artworkLoading = true;
  String? _artworkError;
  // The API answered 404 or 410: the app's not-found screen, not a failed load.
  bool _artworkNotFound = false;
  final Set<String> _deleteDialogOpenArtworkIds = <String>{};
  final Set<String> _deleteInFlightArtworkIds = <String>{};
  final Set<String> _deleteDialogOpenCommentIds = <String>{};
  final Set<String> _deleteInFlightCommentIds = <String>{};

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController();
    _scrollController = ScrollController();
    // Defer context-dependent work until after the first frame so inherited
    // widgets (localizations/theme) are available.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadArtworkDetails();
      context.read<ArtworkProvider>().incrementViewCount(widget.artworkId);
      unawaited(TelemetryService().trackArtworkViewed(widget.artworkId));
      ActivationPromptProvider.recordEntityViewFor(context);
      unawaited(
        MetaConversionAdapter.instance.trackViewContent(
          contentType: 'artwork',
          contentId: widget.artworkId,
        ),
      );
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Loading, error and not-found views hold the requested entity's URL without
  /// telling the takeover it is ready (see [PublicEntityTakeoverReady]).
  Widget _holdEntryUrl(Widget child, {PublicEntityOutcome? outcome}) =>
      PublicEntityTakeoverReady(
        type: widget.publicEntityType,
        entityId: widget.publicEntryId,
        signalReady: false,
        child: outcome == null
            ? child
            : PublicEntityTakeoverOutcome(
                type: widget.publicEntityType,
                entityId: widget.publicEntryId,
                outcome: outcome,
                child: child,
              ),
      );

  /// The link blocks the takeover holds for this artwork (contract 3.2 and 7.7), in page order. Empty when the
  /// takeover holds none, for example on any visit after the first frame.
  List<PublicLinkSection> _publicLinkSectionsFor(BuildContext context) {
    final links = publicLinksForEntity(
      context,
      type: widget.publicEntityType == ShareEntityType.nft
          ? 'collectible'
          : 'artwork',
      id: widget.publicEntryId,
    );
    return publicArtworkLinkSections(
      links: links,
      l10n: AppLocalizations.of(context)!,
    );
  }

  Widget _withPhoneIsland(BuildContext context, Widget child) {
    final entityType = widget.publicEntityType == ShareEntityType.nft
        ? 'collectible'
        : 'artwork';
    return KubusPhoneDetailFrame(
      place: KubusPlace.map,
      showIsland: !isCanonicalPublicEntityEntry(
        context,
        type: entityType,
        id: widget.publicEntryId,
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) =>
      _withPhoneIsland(context, _buildPage(context));

  Widget _buildPage(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer3<ArtworkProvider, ProfileProvider, SavedItemsProvider>(
      builder: (
        context,
        artworkProvider,
        profileProvider,
        savedItemsProvider,
        child,
      ) {
        final artwork = artworkProvider.getArtworkById(widget.artworkId);
        final isSignedIn = profileProvider.isSignedIn;
        // Owning an artwork is an account fact: nobody owns it without a session.
        final isOwner =
            profileProvider.isCurrentAccount(artwork?.walletAddress);
        final canManage = isOwner;

        final hosted = DesktopPagePresentation.maybeOf(context) != null;
        if (_artworkLoading) {
          return _holdEntryUrl(
            AnimatedGradientBackground(
              child: Scaffold(
                backgroundColor: Theme.of(context).colorScheme.surface,
                appBar: hosted
                    ? null
                    : AppBar(
                        title: Text(
                          l10n.artDetailLoadingTitle,
                          style: KubusTypography.inter(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        elevation: 0,
                      ),
                body: const Center(child: InlineLoading()),
              ),
            ),
          );
        }

        if (_artworkError != null) {
          return _holdEntryUrl(
            Scaffold(
              backgroundColor: Theme.of(context).colorScheme.surface,
              appBar: hosted
                  ? null
                  : AppBar(
                      title: Text(
                        l10n.artDetailTitle,
                        style:
                            KubusTypography.inter(fontWeight: FontWeight.w600),
                      ),
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      elevation: 0,
                    ),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(DetailSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(height: DetailSpacing.lg),
                      Text(
                        _artworkError!,
                        style: KubusTypography.inter(
                          fontSize: 15,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.8),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DetailSpacing.xl),
                      FilledButton.icon(
                        onPressed: _loadArtworkDetails,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(
                          l10n.commonRetry,
                          style: KubusTypography.inter(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            outcome: PublicEntityOutcome.failed,
          );
        }

        if (_artworkNotFound ||
            artwork == null ||
            (widget.publicEntityType == ShareEntityType.nft &&
                (!artwork.isNft || !artwork.isPublic || !artwork.isActive))) {
          return _holdEntryUrl(
            Scaffold(
              backgroundColor: Theme.of(context).colorScheme.surface,
              appBar: hosted
                  ? null
                  : AppBar(
                      title: Text(
                        l10n.artworkNotFound,
                        style:
                            KubusTypography.inter(fontWeight: FontWeight.w600),
                      ),
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      elevation: 0,
                    ),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(DetailSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.image_not_supported_outlined,
                        size: 56,
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: DetailSpacing.lg),
                      Text(
                        l10n.artworkNotFound,
                        style: KubusTypography.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            outcome: PublicEntityOutcome.notFound,
          );
        }

        final publicLinkSections = _publicLinkSectionsFor(context);
        return PublicEntityTakeoverReady(
          type: widget.publicEntityType,
          entityId: widget.publicEntryId,
          child: DocumentTitle(
            title: artworkDocumentTitle(artwork.title, artwork.artist),
            child: AnimatedGradientBackground(
              child: Scaffold(
                backgroundColor: Theme.of(context).colorScheme.surface,
                body: CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    if (!hosted) _buildAppBar(artwork),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          DetailSpacing.lg,
                          DetailSpacing.md,
                          DetailSpacing.lg,
                          0,
                        ),
                        child: AspectRatio(
                          // The server frame uses the portrait public
                          // artwork crop at this same compact width.
                          aspectRatio: 0.77,
                          child: _buildPreviewCoverImage(
                            artwork,
                            ArtworkMediaResolver.detailCover(artwork),
                            semanticLabel: artwork.title.trim().isEmpty
                                ? 'Artwork image'
                                : '${artwork.title} image',
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        DetailSpacing.lg,
                        DetailSpacing.xl,
                        DetailSpacing.lg,
                        DetailSpacing.xl,
                      ),
                      sliver: SliverList(
                        // Editorial rhythm: major zones breathe with the
                        // larger card gap instead of packing tightly.
                        delegate: SliverChildListDelegate([
                          _buildArtInfo(artwork),
                          const SizedBox(height: DetailSpacing.cardGap),
                          _buildPrimaryActionButtons(artwork),
                          const SizedBox(height: DetailSpacing.cardGap),
                          _buildDescription(artwork),
                          const SizedBox(height: DetailSpacing.cardGap),
                          if (publicLinkSections.isNotEmpty) ...[
                            PublicLinkBlocks(
                              sections: publicLinkSections,
                              onOpen: (item) {
                                unawaited(openPublicLinkItem(context, item));
                              },
                            ),
                            const SizedBox(height: DetailSpacing.cardGap),
                          ],
                          ArtworkProvenanceSection(artwork: artwork),
                          const SizedBox(height: DetailSpacing.cardGap),
                          _buildGallerySection(artwork),
                          if (_hasGalleryMedia(artwork))
                            const SizedBox(height: DetailSpacing.cardGap),
                          ArtworkSpatialArchiveSection(
                            artwork: artwork,
                            contextMarkerId: widget.attendanceMarkerId,
                          ),
                          const SizedBox(height: DetailSpacing.cardGap),
                          _buildSocialStats(artwork),
                          const SizedBox(height: DetailSpacing.cardGap),
                          _buildAdditionalActions(
                            artwork,
                            isOwner: isOwner,
                            canManage: canManage,
                          ),
                          const SizedBox(height: DetailSpacing.cardGap),
                          if (AppConfig.isFeatureEnabled('collabInvites') &&
                              isSignedIn) ...[
                            CollaborationPanel(
                              entityType: 'artworks',
                              entityId: artwork.id,
                              myRole: isOwner ? 'owner' : null,
                            ),
                            const SizedBox(height: DetailSpacing.xl),
                          ],
                          _buildCommentsSection(artwork, artworkProvider),
                          const SizedBox(height: 100), // Bottom padding
                        ]),
                      ),
                    ),
                  ],
                ),
                floatingActionButton: (_showComments && isSignedIn)
                    ? _buildCommentFAB(artwork)
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _loadArtworkDetails() async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<ArtworkProvider>();
    final existing = provider.getArtworkById(widget.artworkId);
    final savedItemsProvider = context.read<SavedItemsProvider>();

    if (existing != null) {
      if (mounted) {
        setState(() {
          _artworkLoading = true;
          _artworkError = null;
          _artworkNotFound = false;
        });
      }
      final refreshed =
          await provider.refreshArtworkDetailMetadata(widget.artworkId);
      if (!mounted) return;
      if (refreshed == null) {
        final notFound = provider.detailRefreshFoundNotFound(widget.artworkId);
        setState(() {
          _artworkLoading = false;
          _artworkNotFound = notFound;
          _artworkError = notFound ? null : l10n.artDetailLoadFailedMessage;
        });
        return;
      }
    }

    if (existing != null) {
      await savedItemsProvider.hydrateSavedStatus(
        type: SavedItemType.artwork,
        ids: [widget.artworkId],
      );
      if (mounted) {
        setState(() {
          _artworkLoading = false;
          _artworkError = null;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _artworkLoading = true;
        _artworkError = null;
        _artworkNotFound = false;
      });
    }

    try {
      final fetched = await provider.fetchArtworkIfNeeded(widget.artworkId);
      if (fetched == null) {
        // The provider returns null with no error only when an account change
        // discarded the read. That is a failed load, never a missing artwork
        // (contract 7.5).
        if (mounted) {
          setState(() {
            _artworkNotFound = false;
            _artworkError = l10n.artDetailLoadFailedMessage;
          });
        }
        return;
      }

      await savedItemsProvider.hydrateSavedStatus(
        type: SavedItemType.artwork,
        ids: [widget.artworkId],
      );
    } catch (e) {
      if (!mounted) return;
      // Only the API's own 404 or 410 says the artwork is gone. Any other
      // error is a failed load and keeps Retry (contract 7.5).
      final notFound = isEntityNotFoundError(e);
      setState(() {
        _artworkNotFound = notFound;
        _artworkError = notFound ? null : l10n.artDetailLoadFailedMessage;
      });
    } finally {
      if (mounted) {
        setState(() {
          _artworkLoading = false;
        });
      }
    }
  }

  Widget _buildAppBar(Artwork artwork) {
    final scheme = Theme.of(context).colorScheme;

    return SliverAppBar(
      expandedHeight: kToolbarHeight,
      collapsedHeight: kToolbarHeight,
      toolbarHeight: kToolbarHeight,
      floating: false,
      pinned: true,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      title: const KubusFamilyBrandText('art.kubus'),
      leading: IconButton(
        onPressed: () => Navigator.pop(context),
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        icon: const Icon(Icons.arrow_back),
      ),
    );
  }

  bool _hasGalleryMedia(Artwork artwork) => artwork.canUsePublicMedia
      ? ArtworkMediaResolver.detailGallery(artwork).isNotEmpty
      : artwork.mediaPreview?.gallery.isNotEmpty == true;

  Widget _buildPreviewCoverImage(
    Artwork artwork,
    String? imageUrl, {
    required String semanticLabel,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final resolved = (imageUrl ?? '').trim();
    final placeholder = Container(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.image_not_supported,
          color: scheme.outline.withValues(alpha: 0.8),
          size: 40,
        ),
      ),
    );

    void openCover() => ArtworkGalleryView.openLightbox(
          context,
          urls: [resolved],
          semanticLabel: semanticLabel,
        );
    final fallback = resolved.isEmpty ||
            !artwork.canUsePublicMedia ||
            artwork.mediaPreview != null
        ? placeholder
        : Semantics(
            button: true,
            image: true,
            label: 'Open $semanticLabel',
            onTap: openCover,
            excludeSemantics: true,
            child: InkWell(
              onTap: openCover,
              child: KubusCachedImage(
                imageUrl: resolved,
                fit: BoxFit.cover,
                semanticLabel: semanticLabel,
                errorBuilder: (_, __, ___) => placeholder,
              ),
            ),
          );
    return ArtworkPrivatePreviewImage(
      artworkId: artwork.id,
      isPublic: artwork.canUsePublicMedia,
      slot: 'cover',
      descriptor: artwork.mediaPreview,
      descriptorProvided: artwork.mediaPreviewProvided,
      publicFallback: fallback,
      fit: BoxFit.cover,
    );
  }

  Widget _buildArtInfo(Artwork artwork) {
    final workCategory = resolveWorkCategory(
      l10n: AppLocalizations.of(context)!,
      artwork: artwork,
    );
    final category = workCategory.label;
    final tags = artworkDetailTags(artwork.tags, workCategory);
    final publicPlaceLabel = _publicEntryPlaceLabel(artwork.id);
    final showKicker =
        category != null && category.isNotEmpty && category != 'General';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Editorial opening: the category reads as a quiet kicker line above
        // the title instead of competing as a chip below it.
        if (showKicker) ...[
          Text(
            category.toUpperCase(),
            style: DetailTypography.label(
              context,
            ).copyWith(letterSpacing: 1.4, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: DetailSpacing.sm),
        ],
        Text(
          artwork.title,
          style: KubusTextStyles.responsiveTitleStyle(
            context,
            KubusTypography.textTheme.displayLarge!,
            availableWidth:
                MediaQuery.sizeOf(context).width - (DetailSpacing.lg * 2),
          ).copyWith(
            color: Theme.of(context).colorScheme.onSurface,
            height: 1.08,
          ),
        ),
        const SizedBox(height: DetailSpacing.sm),
        ArtworkAuthorLine(
          artwork: artwork,
          style: DetailTypography.caption(context),
        ),
        const SizedBox(height: DetailSpacing.heroGap),
        Wrap(
          spacing: DetailSpacing.sm,
          runSpacing: DetailSpacing.sm,
          children: [
            if (publicPlaceLabel != null)
              _buildInfoChip(Icons.place_outlined, publicPlaceLabel),
            if (ArtworkLocationActions.hasValidLocation(artwork))
              _buildInfoChip(
                Icons.my_location_outlined,
                '${artwork.position.latitude.toStringAsFixed(4)}, '
                '${artwork.position.longitude.toStringAsFixed(4)}',
              ),
            if (artwork.arEnabled)
              _buildInfoChip(
                Icons.view_in_ar_rounded,
                _arStatusLabel(artwork.arStatus),
              ),
            if (artwork.averageRating != null)
              _buildInfoChip(
                Icons.star_rounded,
                '${artwork.averageRating?.toStringAsFixed(1)} (${artwork.ratingsCount})',
              ),
            _buildInfoChip(
              Icons.schedule_outlined,
              artwork.createdAt.toString().split(' ')[0],
            ),
          ],
        ),
        const SizedBox(height: DetailSpacing.lg),
        if (tags.isNotEmpty)
          Wrap(
            spacing: DetailSpacing.sm,
            runSpacing: DetailSpacing.sm,
            children: tags.map((tag) => _buildTag(tag)).toList(),
          ),
      ],
    );
  }

  String? _publicEntryPlaceLabel(String artworkId) {
    try {
      return context
          .read<PublicEntityTakeoverProvider>()
          .publicPlaceLabelForCanonicalPath(
            type: widget.publicEntityType == ShareEntityType.nft
                ? 'collectible'
                : 'artwork',
            id: widget.publicEntryId,
            pathname: Uri.base.path,
          );
    } catch (_) {
      return null;
    }
  }

  Widget _buildPrimaryActionButtons(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    final hasLocation = ArtworkLocationActions.hasValidLocation(artwork);
    final roles = KubusColorRoles.of(context);

    return Consumer2<ArtworkProvider, SavedItemsProvider>(
      builder: (context, artworkProvider, savedItemsProvider, _) {
        final isLiked = artwork.isLikedByCurrentUser;
        final isSaved = savedItemsProvider.isArtworkSaved(artwork.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SubjectActionGroup(
              label: l10n.subjectActionsSocialHeading,
              actions: [
                SubjectAction(
                  icon: isLiked ? Icons.favorite : Icons.favorite_border,
                  label: l10n.artworkDetailLike,
                  selectedLabel: l10n.artworkDetailLiked,
                  isSelected: isLiked,
                  selectedColor: roles.likeAction,
                  onPressed: () =>
                      _toggleArtworkLike(artworkProvider, artwork.id),
                ),
                SubjectAction(
                  icon: isSaved ? Icons.bookmark : Icons.bookmark_border,
                  label: l10n.commonSave,
                  selectedLabel: l10n.commonSavedToast,
                  isSelected: isSaved,
                  onPressed: () => _toggleSaved(artworkProvider, artwork.id),
                ),
                SubjectAction(
                  icon: _showComments
                      ? Icons.chat_bubble
                      : Icons.chat_bubble_outline,
                  label: l10n.commonComments,
                  selectedLabel: l10n.artworkDetailHideComments,
                  isSelected: _showComments,
                  onPressed: () {
                    final shouldShow = !_showComments;
                    if (!shouldShow) _commentsScrollGeneration++;
                    setState(() => _showComments = shouldShow);
                    if (shouldShow) {
                      unawaited(_openCommentsAndScroll(artworkProvider));
                    }
                  },
                ),
                SubjectAction(
                  icon: Icons.share_outlined,
                  label: l10n.commonShare,
                  onPressed: () => ShareService().showShareSheet(
                    context,
                    target: ShareTarget.artworkDetail(
                      artworkId: artwork.id,
                      publicEntityType: widget.publicEntityType,
                      publicEntityId: widget.publicEntryId,
                      title: artwork.title,
                    ),
                    sourceScreen: 'art_detail',
                  ),
                ),
              ],
            ),
            if (hasLocation) ...[
              const SizedBox(height: DetailSpacing.md),
              SubjectActionGroup(
                label: l10n.subjectActionsSpatialHeading,
                actions: [
                  SubjectAction(
                    icon: Icons.map_outlined,
                    label: l10n.artDetailShowOnMap,
                    onPressed: () =>
                        ArtworkLocationActions.showOnMap(context, artwork),
                  ),
                  SubjectAction(
                    icon: Icons.navigation_outlined,
                    label: l10n.commonNavigate,
                    onPressed: () => MapDestination.ofArtwork(
                      artwork,
                    ).showNavigationOptions(context),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  String _arStatusLabel(ArtworkArStatus status) {
    final l10n = AppLocalizations.of(context)!;
    switch (status) {
      case ArtworkArStatus.ready:
        return l10n.artDetailArStatusReady;
      case ArtworkArStatus.draft:
        return l10n.artDetailArStatusDraft;
      case ArtworkArStatus.error:
        return l10n.artDetailArStatusNeedsAttention;
      case ArtworkArStatus.none:
        return l10n.artDetailArStatusNotSet;
    }
  }

  Widget _buildGallerySection(Artwork artwork) {
    final hasPrivatePreview = artwork.mediaPreview != null;
    final canUsePublicMedia = artwork.canUsePublicMedia && !hasPrivatePreview;
    if (!canUsePublicMedia && !hasPrivatePreview) {
      return const SizedBox.shrink();
    }

    if (!canUsePublicMedia) {
      final descriptor = artwork.mediaPreview!;
      final slots = <String>[
        if (descriptor.cover != null) 'cover',
        for (var index = 0; index < descriptor.gallery.length; index++)
          'gallery-$index',
      ];
      if (slots.isEmpty) return const SizedBox.shrink();
      final title = artwork.title.trim();
      return ArtworkGalleryView(
        imageUrls: List<String>.filled(slots.length, 'private-preview-slot'),
        privateArtwork: artwork,
        privateSlots: slots,
        semanticLabel: title.isEmpty ? null : '$title image',
      );
    }

    final unique = ArtworkMediaResolver.detailGallery(artwork);
    if (unique.isEmpty) return const SizedBox.shrink();

    final title = artwork.title.trim();
    return ArtworkGalleryView(
      imageUrls: unique,
      creditArtwork: artwork,
      semanticLabel: title.isEmpty ? null : '$title image',
    );
  }

  Widget _buildInfoChip(IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DetailSpacing.md,
        vertical: DetailSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(DetailRadius.xl),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSurface.withValues(alpha: 0.65)),
          const SizedBox(width: DetailSpacing.xs),
          Text(label, style: DetailTypography.label(context)),
        ],
      ),
    );
  }

  Widget _buildTag(String tag) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DetailSpacing.sm + 2,
        vertical: DetailSpacing.xs + 1,
      ),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(DetailRadius.lg),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.2)),
      ),
      child: Text(
        '#$tag',
        style: DetailTypography.label(
          context,
        ).copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildPoapInfoCard(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    final metadata = artwork.metadata;
    if (metadata == null) return const SizedBox.shrink();
    final raw = metadata['poap'] ?? {};
    if (raw is! Map) return const SizedBox.shrink();

    final poap = Map<String, dynamic>.from(raw);
    final enabled = poap['enabled'] == true ||
        poap['poapEnabled'] == true ||
        poap['poap_enabled'] == true;
    final eventId = (poap['eventId'] ?? poap['poapEventId'] ?? poap['event_id'])
        ?.toString()
        .trim();
    final claimUrl =
        (poap['claimUrl'] ?? poap['poapClaimUrl'] ?? poap['claim_url'])
            ?.toString()
            .trim();
    final rewardAmount = poap['rewardAmount'] ?? poap['poapRewardAmount'];
    final validFromRaw =
        (poap['validFrom'] ?? poap['poapValidFrom'])?.toString();
    final validToRaw = (poap['validTo'] ?? poap['poapValidTo'])?.toString();
    final validFrom =
        validFromRaw != null ? DateTime.tryParse(validFromRaw) : null;
    final validTo = validToRaw != null ? DateTime.tryParse(validToRaw) : null;

    final hasReference = (eventId != null && eventId.isNotEmpty) ||
        (claimUrl != null && claimUrl.isNotEmpty);
    if (!enabled && !hasReference) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final infoLines = <String>[
      l10n.exhibitionDetailPoapAttendanceHint,
      if (rewardAmount != null)
        l10n.exhibitionDetailAttendanceRewardPending(rewardAmount.toString()),
      if (validFrom != null || validTo != null)
        '${l10n.commonAvailable}: ${(validFrom != null) ? validFrom.toLocal().toIso8601String().split('T').first : '…'} → ${(validTo != null) ? validTo.toLocal().toIso8601String().split('T').first : '…'}',
      if (eventId != null && eventId.isNotEmpty)
        '${l10n.commonEvent}: $eventId',
    ];

    final uri = (claimUrl != null && claimUrl.isNotEmpty)
        ? Uri.tryParse(claimUrl)
        : null;
    final canOpenClaim =
        uri != null && (uri.scheme == 'https' || uri.scheme == 'http');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: DetailSpacing.lg),
        DetailCard(
          padding: const EdgeInsets.all(DetailSpacing.md),
          backgroundColor: scheme.surfaceContainerHighest.withValues(
            alpha: 0.25,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.exhibitionDetailPoapTitle,
                style: DetailTypography.sectionTitle(context),
              ),
              const SizedBox(height: DetailSpacing.sm),
              Text(infoLines.join('\n'), style: DetailTypography.body(context)),
              if (canOpenClaim) ...[
                const SizedBox(height: DetailSpacing.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => unawaited(
                      launchUrl(uri, mode: LaunchMode.externalApplication),
                    ),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: Text(l10n.commonOpen),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDescription(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    if (artwork.description.trim().isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.commonDescription,
          style: DetailTypography.sectionTitle(context),
        ),
        const SizedBox(height: DetailSpacing.md),
        ExpandableDetailText(text: artwork.description),
      ],
    );
  }

  Widget _buildSocialStats(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final hairline = Divider(
      height: KubusSizes.hairline,
      thickness: KubusSizes.hairline,
      color: scheme.outlineVariant.withValues(alpha: 0.4),
    );
    // Quiet editorial figures between hairlines instead of another card box.
    return Column(
      children: [
        hairline,
        Padding(
          padding: const EdgeInsets.symmetric(vertical: DetailSpacing.lg),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStatItem(
                Icons.favorite_rounded,
                artwork.likesCount,
                l10n.commonLikes,
              ),
              _buildStatItem(
                Icons.chat_bubble_outline_rounded,
                artwork.commentsCount,
                l10n.commonComments,
              ),
              _buildStatItem(
                Icons.visibility_outlined,
                artwork.viewsCount,
                l10n.artistGalleryStatViewsLabel,
              ),
              _buildStatItem(
                Icons.explore_outlined,
                artwork.discoveryCount,
                l10n.profilePerformanceDiscoveriesTitle,
              ),
            ],
          ),
        ),
        hairline,
      ],
    );
  }

  Widget _buildStatItem(IconData icon, int count, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: scheme.primary.withValues(alpha: 0.8)),
        const SizedBox(height: DetailSpacing.xs),
        Text(count.toString(), style: DetailTypography.cardTitle(context)),
        const SizedBox(height: 2),
        Text(label, style: DetailTypography.label(context)),
      ],
    );
  }

  Widget _buildAdditionalActions(
    Artwork artwork, {
    required bool isOwner,
    required bool canManage,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final canMint = canManage &&
        AppConfig.isFeatureEnabled('web3') &&
        AppConfig.isFeatureEnabled('nftMinting');

    final markerIdCandidate = (artwork.arMarkerId ?? '').toString().trim();
    final canShowStreetArtClaimCta =
        AppConfig.isFeatureEnabled('streetArtClaims') &&
            markerIdCandidate.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canManage) ...[
          const SizedBox(height: DetailSpacing.md),
          DetailActionButton(
            icon: Icons.more_horiz,
            label: l10n.commonActions,
            backgroundColor: scheme.primaryContainer.withValues(alpha: 0.35),
            foregroundColor: scheme.primary,
            onPressed: () => _showArtworkOptions(artwork, canManage: canManage),
          ),
        ],
        _buildAttendanceConfirmSection(artwork),
        if (artwork.arEnabled &&
            (artwork.arStatus == ArtworkArStatus.ready || isOwner))
          SizedBox(
            width: double.infinity,
            child: artwork.arStatus == ArtworkArStatus.ready
                ? DetailActionButton(
                    icon: Icons.qr_code_scanner_rounded,
                    label: l10n.artDetailScanArAction,
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    onPressed: () => Navigator.pushNamed(context, '/ar'),
                  )
                : DetailActionButton(
                    icon: Icons.qr_code_2,
                    label: l10n.artDetailFinishArSetupAction,
                    backgroundColor: scheme.primaryContainer.withValues(
                      alpha: 0.35,
                    ),
                    foregroundColor: scheme.primary,
                    onPressed: () async {
                      final navigator = Navigator.of(context);
                      await navigator.push(
                        MaterialPageRoute(
                          builder: (_) =>
                              ArtworkArManagerScreen(artworkId: artwork.id),
                        ),
                      );
                    },
                  ),
          ),
        if (canShowStreetArtClaimCta) ...[
          const SizedBox(height: DetailSpacing.md),
          Row(
            children: [
              Expanded(
                child: DetailActionButton(
                  icon: Icons.fact_check_outlined,
                  label: l10n.mapMarkerClaimButton,
                  backgroundColor: scheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  foregroundColor: scheme.onPrimaryContainer,
                  onPressed: () => unawaited(
                    _openStreetArtClaimsForMarkerId(markerIdCandidate),
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: DetailSpacing.md),
        if (canMint)
          SizedBox(
            width: double.infinity,
            child: DetailActionButton(
              icon: Icons.diamond_rounded,
              label: l10n.artworkDetailMintNft,
              backgroundColor: scheme.tertiaryContainer.withValues(alpha: 0.85),
              foregroundColor: scheme.onTertiaryContainer,
              onPressed: () async {
                if (!canMint) return;
                final profileProvider = context.read<ProfileProvider>();
                final walletProvider = context.read<WalletProvider>();
                final canProceed = await WalletActionGuard.ensureSignerAccess(
                  context: context,
                  profileProvider: profileProvider,
                  walletProvider: walletProvider,
                );
                if (!mounted || !canProceed) {
                  return;
                }
                _showMintNFTDialog(artwork);
              },
            ),
          ),
        _buildPoapInfoCard(artwork),
      ],
    );
  }

  Future<void> _showArtworkOptions(
    Artwork artwork, {
    required bool canManage,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    await showSubjectOptionsSheet(
      context: context,
      title: artwork.title.isNotEmpty ? artwork.title : l10n.commonUntitled,
      subtitle: l10n.artistGalleryTitle,
      actions: [
        if (canManage)
          SubjectOptionsAction(
            id: 'edit',
            icon: Icons.edit_outlined,
            label: l10n.commonEdit,
            onSelected: () =>
                openArtworkEditor(context, artwork.id, source: 'art_detail'),
          ),
        SubjectOptionsAction(
          id: 'share',
          icon: Icons.share_outlined,
          label: l10n.commonShare,
          onSelected: () {
            ShareService().showShareSheet(
              context,
              target: ShareTarget.artworkDetail(
                artworkId: artwork.id,
                publicEntityType: widget.publicEntityType,
                publicEntityId: widget.publicEntryId,
                title: artwork.title,
              ),
              sourceScreen: 'art_detail',
            );
          },
        ),
        if (canManage)
          SubjectOptionsAction(
            id: artwork.isPublic ? 'unpublish' : 'publish',
            icon: artwork.isPublic
                ? Icons.visibility_off_outlined
                : Icons.publish_outlined,
            label: artwork.isPublic ? l10n.commonUnpublish : l10n.commonPublish,
            onSelected: () => _toggleArtworkPublication(artwork),
          ),
        if (canManage)
          SubjectOptionsAction(
            id: 'delete',
            icon: Icons.delete_outline,
            label: l10n.commonDelete,
            isDestructive: true,
            onSelected: () => _deleteArtwork(artwork),
          ),
      ],
    );
  }

  Future<void> _toggleArtworkPublication(Artwork artwork) async {
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = context.read<ProfileProvider>();
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ArtworkProvider>();

    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
    );
    if (!mounted || !canProceed) return;

    try {
      final updated = artwork.isPublic
          ? await provider.unpublishArtwork(artwork.id)
          : await provider.publishArtwork(artwork.id);
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            updated != null
                ? l10n.commonSavedToast
                : l10n.commonActionFailedToast,
          ),
        ),
      );
    } on ArtworkEditorialHoldException catch (hold) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(artworkEditorialHoldMessage(l10n, hold))),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    }
  }

  Future<void> _deleteArtwork(Artwork artwork) async {
    if (_deleteDialogOpenArtworkIds.contains(artwork.id) ||
        _deleteInFlightArtworkIds.contains(artwork.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    _deleteDialogOpenArtworkIds.add(artwork.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        backgroundColor: scheme.surfaceContainerHighest,
        title: Text(l10n.artistGalleryDeleteArtworkTitle),
        content: Text(l10n.artistGalleryDeleteConfirmBody(artwork.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: scheme.error),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    ).whenComplete(() {
      _deleteDialogOpenArtworkIds.remove(artwork.id);
    });
    if (confirmed != true) return;
    if (!mounted) return;
    if (_deleteInFlightArtworkIds.contains(artwork.id)) return;

    final profileProvider = context.read<ProfileProvider>();
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final artworkProvider = context.read<ArtworkProvider>();

    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
    );
    if (!mounted || !canProceed) return;

    _deleteInFlightArtworkIds.add(artwork.id);
    try {
      final deleted = await BackendApiService().deleteArtwork(artwork.id);
      if (!mounted) return;
      if (!deleted) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.commonActionFailedToast)),
        );
        return;
      }
      ProfilePackageMutationTracker.artworkChanged(
        artwork,
        kind: ProfilePackageMutationKind.artworkDeleted,
      );
      artworkProvider.removeArtwork(artwork.id);
      navigator.maybePop();
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.artistGalleryDeletedToast(artwork.title))),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      _deleteInFlightArtworkIds.remove(artwork.id);
    }
  }

  Future<void> _openStreetArtClaimsForMarkerId(String markerId) async {
    if (!AppConfig.isFeatureEnabled('streetArtClaims')) return;

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final marker = await MapDataController().getArtMarkerById(markerId);
    if (!mounted) return;

    if (marker == null ||
        !KubusMarkerOverlayHelpers.canOpenStreetArtClaims(marker)) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonNotAvailable)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    final isMarkerOwner = KubusMarkerOverlayHelpers.markerOwnedByCurrentUser(
      marker: marker,
      profile: context.read<ProfileProvider>(),
    );

    await StreetArtClaimsDialog.show(
      context: context,
      marker: marker,
      isMarkerOwner: isMarkerOwner,
      canUseDaoReviewActions: false,
    );
  }

  Widget _buildAttendanceConfirmSection(Artwork artwork) {
    if (!AppConfig.isFeatureEnabled('attendance')) {
      return const SizedBox(height: DetailSpacing.md);
    }

    final markerIdCandidate =
        (widget.attendanceMarkerId ?? artwork.arMarkerId)?.toString().trim();
    if (markerIdCandidate == null || markerIdCandidate.isEmpty) {
      return const SizedBox(height: DetailSpacing.md);
    }

    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    if (!isSignedIn) {
      return const SizedBox(height: DetailSpacing.md);
    }

    return Consumer<AttendanceProvider>(
      builder: (context, attendanceProvider, _) {
        final l10n = AppLocalizations.of(context)!;
        final state = attendanceProvider.stateFor(markerIdCandidate);
        final proximity = state.proximity;
        if (proximity == null || !state.canAttemptConfirm) {
          return const SizedBox(height: DetailSpacing.md);
        }

        if (state.challenge == null &&
            !state.isFetchingChallenge &&
            _prefetchedAttendanceMarkerId != markerIdCandidate) {
          _prefetchedAttendanceMarkerId = markerIdCandidate;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            unawaited(
              attendanceProvider
                  .ensureChallenge(markerIdCandidate)
                  .catchError((_) => null),
            );
          });
        }

        final scheme = Theme.of(context).colorScheme;
        final alreadyAttended = state.challenge?.alreadyAttended == true;
        final isConfirming = state.isConfirming;

        final label = isConfirming
            ? l10n.exhibitionDetailAttendanceConfirmingAction
            : (alreadyAttended
                ? l10n.exhibitionDetailAttendanceAlreadyCheckedIn
                : l10n.exhibitionDetailAttendanceConfirmAction);
        final icon = isConfirming
            ? Icons.hourglass_top
            : (alreadyAttended ? Icons.check_circle : Icons.verified_user);

        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: DetailActionButton(
                    icon: icon,
                    label: label,
                    backgroundColor: alreadyAttended
                        ? scheme.surfaceContainerHighest.withValues(alpha: 0.35)
                        : scheme.primary,
                    foregroundColor: alreadyAttended
                        ? scheme.onSurfaceVariant
                        : scheme.onPrimary,
                    onPressed: (alreadyAttended || isConfirming)
                        ? null
                        : () => unawaited(
                              _confirmAttendance(
                                markerId: markerIdCandidate,
                                artwork: artwork,
                              ),
                            ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: DetailSpacing.md),
          ],
        );
      },
    );
  }

  Future<void> _confirmAttendance({
    required String markerId,
    required Artwork artwork,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = AppLocalizations.of(context)!;

    final attendanceProvider = context.read<AttendanceProvider>();
    final state = attendanceProvider.stateFor(markerId);
    final proximity = state.proximity;

    if (proximity == null ||
        !state.hasFreshProximity ||
        !proximity.withinRadius) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailAttendanceMoveCloserHint)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    try {
      final result = await attendanceProvider.confirmAttendance(markerId);
      if (!mounted) return;

      if (result == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.exhibitionDetailAttendanceUnableToConfirmToast),
          ),
          tone: KubusSnackBarTone.warning,
        );
        return;
      }

      final kub8 = result.kub8;
      final rawAmount = kub8?['awardedAmount'] ?? kub8?['awarded_amount'];
      final awarded = rawAmount is num
          ? rawAmount.toDouble()
          : double.tryParse('${rawAmount ?? ''}');

      final poap = result.poap;
      final poapStatus = (poap?['status'] ?? '').toString().trim();
      final claimUrl =
          (poap?['claimUrl'] ?? poap?['claim_url'])?.toString().trim();

      final wasIdempotent =
          result.attendanceRecorded != true && result.viewedAdded != true;
      final parts = <String>[
        wasIdempotent
            ? l10n.exhibitionDetailAttendanceAlreadyCheckedIn
            : l10n.exhibitionDetailAttendanceConfirmedToast,
      ];
      if (awarded != null && awarded > 0) {
        parts.add(
          l10n.exhibitionDetailAttendanceRewardPending(
            awarded.toStringAsFixed(awarded % 1 == 0 ? 0 : 1),
          ),
        );
      }
      if (poapStatus.isNotEmpty &&
          poapStatus != 'none' &&
          poapStatus != 'not_configured') {
        parts.add('${l10n.exhibitionDetailPoapTitle}: $poapStatus');
      }

      SnackBarAction? action;
      if (claimUrl != null && claimUrl.isNotEmpty) {
        final uri = Uri.tryParse(claimUrl);
        if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
          action = SnackBarAction(
            label: l10n.exhibitionDetailPoapClaimAction,
            onPressed: () =>
                unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
          );
        }
      }

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(parts.join(' · ')),
          action: action,
          duration: const Duration(seconds: 4),
        ),
        tone: KubusSnackBarTone.success,
      );

      unawaited(
        context.read<ArtworkProvider>().refreshArtwork(artwork.id).catchError((
          e,
        ) {
          AppConfig.debugPrint('ArtDetailScreen: refreshArtwork failed: $e');
          return null;
        }),
      );
      final wallet = context.read<WalletProvider>().currentWalletAddress;
      if (wallet != null && wallet.trim().isNotEmpty) {
        unawaited(context.read<TaskProvider>().loadProgressFromBackend(wallet));
      }
    } on BackendApiRequestException catch (e) {
      if (!mounted) return;
      final authRequired = e.statusCode == 401 || e.statusCode == 403;
      String? backendMessage;
      if (!authRequired) {
        try {
          final raw = (e.body ?? '').trim();
          if (raw.isNotEmpty) {
            final decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) {
              final msg = (decoded['error'] ?? decoded['message'] ?? '')
                  .toString()
                  .trim();
              if (msg.isNotEmpty) backendMessage = msg;
            }
          }
        } catch (_) {
          // ignore
        }
      }

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            authRequired
                ? l10n.communityCommentAuthRequiredToast
                : (backendMessage ??
                    '${l10n.commonSomethingWentWrong} (${e.statusCode})'),
          ),
          action: authRequired
              ? SnackBarAction(
                  label: l10n.commonSignIn,
                  onPressed: () {
                    navigator.pushNamed(
                      '/sign-in',
                      arguments: {
                        'redirectRoute': _publicReturnRoute(context),
                        'redirectArguments': {
                          'artworkId': artwork.id,
                          'attendanceMarkerId': markerId,
                        },
                      },
                    );
                  },
                )
              : null,
        ),
        tone:
            authRequired ? KubusSnackBarTone.warning : KubusSnackBarTone.error,
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSomethingWentWrong)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Widget _buildCommentsSection(Artwork artwork, ArtworkProvider provider) {
    if (!_showComments) return const SizedBox.shrink();

    final comments = provider.getComments(artwork.id);
    final isLoading = provider.isLoading('load_comments_${artwork.id}');
    final error = provider.commentLoadError(artwork.id);
    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KeyedSubtree(
          key: _commentsSectionKey,
          child: Text(
            '${l10n.commonComments} (${artwork.commentsCount})',
            key: const ValueKey('art-detail-comments-heading'),
            style: DetailTypography.sectionTitle(context),
          ),
        ),
        const SizedBox(height: DetailSpacing.lg),
        if (error != null)
          DetailCard(
            padding: const EdgeInsets.all(DetailSpacing.md),
            child: Row(
              children: [
                Icon(Icons.warning, color: Theme.of(context).colorScheme.error),
                const SizedBox(width: DetailSpacing.sm),
                Expanded(
                  child: Text(error, style: DetailTypography.body(context)),
                ),
                TextButton(
                  onPressed: () =>
                      provider.loadComments(artwork.id, force: true),
                  child: Text(
                    l10n.commonRetry,
                    style: DetailTypography.button(context),
                  ),
                ),
              ],
            ),
          ),
        if (isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: DetailSpacing.lg),
            child: Center(child: InlineLoading()),
          )
        else if (comments.isEmpty)
          DetailCard(
            padding: const EdgeInsets.all(DetailSpacing.xl),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.postDetailNoCommentsTitle,
                    style: DetailTypography.cardTitle(context),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: DetailSpacing.xs),
                  Text(
                    l10n.postDetailNoCommentsDescription,
                    style: DetailTypography.caption(context),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          ...comments.expand(
            (comment) => _buildCommentTree(
              artwork: artwork,
              comment: comment,
              provider: provider,
              depth: 0,
            ),
          ),
        const SizedBox(height: DetailSpacing.md),
        if (!isSignedIn)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                final nav = Navigator.of(context);
                nav.pushNamed(
                  '/sign-in',
                  arguments: {
                    'redirectRoute': _publicReturnRoute(context),
                    'redirectArguments': {'artworkId': artwork.id},
                  },
                );
              },
              icon: const Icon(Icons.login),
              label: Text(
                l10n.commonSignIn,
                style: DetailTypography.button(context),
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _buildCommentTree({
    required Artwork artwork,
    required ArtworkComment comment,
    required ArtworkProvider provider,
    required int depth,
  }) {
    final widgets = <Widget>[
      _buildCommentItem(
        artwork: artwork,
        comment: comment,
        provider: provider,
        depth: depth,
      ),
    ];

    for (final r in comment.replies) {
      widgets.addAll(
        _buildCommentTree(
          artwork: artwork,
          comment: r,
          provider: provider,
          depth: depth + 1,
        ),
      );
    }

    return widgets;
  }

  Future<void> _showCommentOptions({
    required ArtworkComment comment,
    required ArtworkProvider provider,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    await showSubjectOptionsSheet(
      context: context,
      title: comment.userName,
      subtitle: l10n.commonComments,
      actions: [
        SubjectOptionsAction(
          id: 'edit',
          icon: Icons.edit_outlined,
          label: l10n.commonEdit,
          onSelected: () => _editComment(comment: comment, provider: provider),
        ),
        SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
          label: l10n.commonDelete,
          isDestructive: true,
          onSelected: () =>
              _deleteComment(comment: comment, provider: provider),
        ),
      ],
    );
  }

  Future<void> _editComment({
    required ArtworkComment comment,
    required ArtworkProvider provider,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(text: comment.content);
    bool saving = false;

    await showKubusDialog<void>(
      context: context,
      barrierDismissible: !saving,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return KubusAlertDialog(
              title: Text(l10n.commentEditTitle),
              content: TextField(
                controller: controller,
                maxLines: null,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.postDetailWriteCommentHint,
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      saving ? null : () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.commonCancel),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final next = controller.text.trim();
                          if (next.isEmpty) return;
                          setDialogState(() => saving = true);
                          try {
                            await provider.editArtworkComment(
                              artworkId: widget.artworkId,
                              commentId: comment.id,
                              content: next,
                            );
                            if (!mounted || !dialogContext.mounted) return;
                            Navigator.of(dialogContext).pop();
                            messenger.showKubusSnackBar(
                              SnackBar(content: Text(l10n.commentUpdatedToast)),
                            );
                          } catch (_) {
                            if (!mounted) return;
                            messenger.showKubusSnackBar(
                              SnackBar(
                                content: Text(l10n.commentEditFailedToast),
                                backgroundColor: scheme.errorContainer,
                              ),
                            );
                          } finally {
                            if (dialogContext.mounted) {
                              setDialogState(() => saving = false);
                            }
                          }
                        },
                  child: Text(l10n.commonSave),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
  }

  Future<void> _deleteComment({
    required ArtworkComment comment,
    required ArtworkProvider provider,
  }) async {
    if (_deleteDialogOpenCommentIds.contains(comment.id) ||
        _deleteInFlightCommentIds.contains(comment.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);

    _deleteDialogOpenCommentIds.add(comment.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return KubusAlertDialog(
          size: KubusDialogSize.compact,
          title: Text(l10n.commentDeleteConfirmTitle),
          content: Text(l10n.commentDeleteConfirmMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              child: Text(l10n.commonDelete),
            ),
          ],
        );
      },
    ).whenComplete(() {
      _deleteDialogOpenCommentIds.remove(comment.id);
    });

    if (confirmed != true) return;
    if (_deleteInFlightCommentIds.contains(comment.id)) return;
    _deleteInFlightCommentIds.add(comment.id);
    try {
      await provider.deleteArtworkComment(
        artworkId: widget.artworkId,
        commentId: comment.id,
      );
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commentDeletedToast)),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.commentDeleteFailedToast),
          backgroundColor: scheme.errorContainer,
        ),
      );
    } finally {
      _deleteInFlightCommentIds.remove(comment.id);
    }
  }

  Widget _buildCommentItem({
    required Artwork artwork,
    required ArtworkComment comment,
    required ArtworkProvider provider,
    required int depth,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final canModify =
        context.read<ProfileProvider>().isCurrentAccount(comment.userId);

    final isReply = depth > 0;

    return Padding(
      padding: EdgeInsets.only(left: depth * 56.0, bottom: DetailSpacing.md),
      child: DetailCard(
        padding: const EdgeInsets.all(DetailSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                KubusIdentityAvatar(
                  avatarUrl: comment.userAvatarUrl,
                  wallet: comment.userId,
                  radius: isReply ? 12 : 16,
                  enableProfileNavigation: true,
                ),
                const SizedBox(width: DetailSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        comment.userName,
                        style: DetailTypography.cardTitle(context),
                      ),
                      Row(
                        children: [
                          Text(
                            comment.timeAgo,
                            style: DetailTypography.label(context),
                          ),
                          if (comment.isEdited) ...[
                            const SizedBox(width: DetailSpacing.sm),
                            Text(
                              l10n.commonEditedTag,
                              style: DetailTypography.label(context),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (canModify)
                  IconButton(
                    tooltip: l10n.commonMore,
                    onPressed: () => _showCommentOptions(
                      comment: comment,
                      provider: provider,
                    ),
                    icon: const Icon(Icons.more_horiz),
                  ),
                IconButton(
                  tooltip: comment.isLikedByCurrentUser
                      ? l10n.commentUnlikeTooltip
                      : l10n.commentLikeTooltip,
                  onPressed: () =>
                      provider.toggleCommentLike(widget.artworkId, comment.id),
                  icon: Icon(
                    comment.isLikedByCurrentUser
                        ? Icons.favorite
                        : Icons.favorite_border,
                    size: 16,
                    color: comment.isLikedByCurrentUser ? scheme.error : null,
                  ),
                ),
                if (comment.likesCount > 0)
                  Text(
                    comment.likesCount.toString(),
                    style: DetailTypography.label(context),
                  ),
              ],
            ),
            const SizedBox(height: DetailSpacing.sm),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: (comment.isEdited && comment.originalContent != null)
                  ? () {
                      showKubusDialog<void>(
                        context: context,
                        builder: (dialogContext) {
                          return KubusAlertDialog(
                            title: Text(l10n.commentHistoryTitle),
                            content: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.commentHistoryCurrentLabel,
                                    style: DetailTypography.cardTitle(context),
                                  ),
                                  const SizedBox(height: DetailSpacing.sm),
                                  SelectableText(
                                    comment.content,
                                    style: DetailTypography.body(context),
                                  ),
                                  const SizedBox(height: DetailSpacing.lg),
                                  Text(
                                    l10n.commentHistoryOriginalLabel,
                                    style: DetailTypography.cardTitle(context),
                                  ),
                                  const SizedBox(height: DetailSpacing.sm),
                                  SelectableText(
                                    comment.originalContent ?? '',
                                    style: DetailTypography.body(context),
                                  ),
                                ],
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                child: Text(l10n.commonClose),
                              ),
                            ],
                          );
                        },
                      );
                    }
                  : null,
              child: Text(
                comment.content,
                style: DetailTypography.body(context),
              ),
            ),
            const SizedBox(height: DetailSpacing.sm),
            Row(
              children: [
                TextButton(
                  onPressed: () {
                    setState(() {
                      _replyToCommentId = comment.id;
                      _replyToAuthorName = comment.userName;
                    });
                    _commentController.text = '@${comment.userName} ';
                    _commentController.selection = TextSelection.fromPosition(
                      TextPosition(offset: _commentController.text.length),
                    );
                    _showAddCommentDialog(artwork);
                  },
                  child: Text(
                    l10n.commonReply,
                    style: DetailTypography.button(context),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentFAB(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    return FloatingActionButton.extended(
      onPressed: () => _showAddCommentDialog(artwork),
      icon: const Icon(Icons.add_comment),
      label: Text(
        l10n.artworkCommentAddButton,
        style: KubusTypography.inter(fontWeight: FontWeight.w600),
      ),
    );
  }

  void _showAddCommentDialog(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => KeyboardInsetPadding(
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(KubusRadius.xl),
              topRight: Radius.circular(KubusRadius.xl),
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(KubusSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: KubusSpacing.lg),
                  Text(
                    l10n.artworkCommentAddTitle,
                    style: KubusTypography.inter(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: KubusSpacing.lg),
                  if (_replyToAuthorName != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: KubusSpacing.md),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.postDetailReplyingToLabel(
                                _replyToAuthorName!,
                              ),
                              style: KubusTypography.inter(
                                fontSize: 13,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              setState(() {
                                _replyToAuthorName = null;
                                _replyToCommentId = null;
                              });
                              _commentController.clear();
                            },
                          ),
                        ],
                      ),
                    ),
                  TextField(
                    controller: _commentController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: l10n.artworkCommentAddHint,
                      hintStyle: KubusTypography.inter(),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(KubusRadius.md),
                      ),
                    ),
                    style: KubusTypography.inter(),
                  ),
                  const SizedBox(height: KubusSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () {
                            _commentController.clear();
                            setState(() {
                              _replyToAuthorName = null;
                              _replyToCommentId = null;
                            });
                            Navigator.pop(context);
                          },
                          child: Text(
                            l10n.commonCancel,
                            style: KubusTypography.inter(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: KubusSpacing.md),
                      Expanded(
                        child: Consumer<ArtworkProvider>(
                          builder: (context, provider, child) {
                            final scheme = Theme.of(context).colorScheme;
                            return ElevatedButton(
                              onPressed: () =>
                                  _submitComment(artwork, provider),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: scheme.primary,
                                foregroundColor: scheme.onPrimary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: KubusSpacing.md,
                                ),
                              ),
                              child: provider.isLoading('comment_${artwork.id}')
                                  ? SizedBox(
                                      width: KubusSpacing.lg,
                                      height: KubusSpacing.lg,
                                      child: InlineLoading(
                                        shape: BoxShape.circle,
                                        tileSize: 4.0,
                                        color: scheme.onPrimary,
                                      ),
                                    )
                                  : Text(
                                      l10n.artworkCommentPostButton,
                                      style: KubusTypography.inter(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _submitComment(Artwork artwork, ArtworkProvider provider) async {
    final content = _commentController.text.trim();
    if (content.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonComments.toLowerCase(),
      returnRoute: _publicReturnRoute(context),
    );
    if (!authenticated || !mounted) return;

    final parentId = _replyToCommentId;
    setState(() {
      _replyToCommentId = null;
      _replyToAuthorName = null;
    });

    try {
      await provider.addComment(
        artworkId: artwork.id,
        content: content,
        parentCommentId: parentId,
      );

      if (!mounted) return;
      _commentController.clear();
      navigator.pop();

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.artworkCommentAddedToast,
            style: KubusTypography.inter(),
          ),
          backgroundColor: Theme.of(context).colorScheme.primary,
          duration: const Duration(seconds: 2),
        ),
      );
    } on BackendApiRequestException catch (e) {
      if (!mounted) return;
      final authRequired = e.statusCode == 401 || e.statusCode == 403;
      String? backendMessage;
      if (!authRequired) {
        try {
          final raw = (e.body ?? '').trim();
          if (raw.isNotEmpty) {
            final decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) {
              final msg = (decoded['error'] ?? decoded['message'] ?? '')
                  .toString()
                  .trim();
              if (msg.isNotEmpty) {
                backendMessage =
                    msg.length > 140 ? '${msg.substring(0, 140)}\u2026' : msg;
              }
            }
          }
        } catch (_) {
          // Ignore body parse failures and fall back to a generic message.
        }
      }

      backendMessage = backendMessage
          ?.replaceAll('\u00C3\u00A2\u00E2\u201A\u00AC\u00C2\u00A6', '\u2026')
          .replaceAll(
            '\u00C3\u0192\u00C2\u00A2\u00C3\u00A2\u20AC\u0161\u00C2\u00AC\u00C3\u201A\u00C2\u00A6',
            '\u2026',
          );

      final fallbackMessage = authRequired
          ? l10n.communityCommentAuthRequiredToast
          : (backendMessage ??
              '${l10n.commonSomethingWentWrong} (${e.statusCode})');
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(fallbackMessage, style: KubusTypography.inter()),
          action: authRequired
              ? SnackBarAction(
                  label: l10n.commonSignIn,
                  onPressed: () {
                    navigator.pushNamed(
                      '/sign-in',
                      arguments: {
                        'redirectRoute': _publicReturnRoute(context),
                        'redirectArguments': {'artworkId': artwork.id},
                      },
                    );
                  },
                )
              : null,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      final looksLikeNetwork = raw.contains('XMLHttpRequest error') ||
          raw.contains('ClientException') ||
          raw.contains('Failed to fetch') ||
          raw.contains('fetch failed') ||
          raw.contains('Failed host lookup') ||
          raw.contains('Connection refused') ||
          raw.contains('NetworkError') ||
          raw.contains('CORS');
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            looksLikeNetwork
                ? l10n.commonNetworkErrorToast
                : l10n.commonSomethingWentWrong,
            style: KubusTypography.inter(),
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _showMintNFTDialog(Artwork artwork) async {
    final profileProvider = context.read<ProfileProvider>();
    final walletProvider = context.read<WalletProvider>();
    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
    );
    if (!mounted || !canProceed) {
      return;
    }

    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;
    final nameController = TextEditingController(text: artwork.title);
    final descController = TextEditingController(text: artwork.description);
    final supplyController = TextEditingController(text: '100');
    final priceController = TextEditingController(text: '50.0');
    final royaltyController = TextEditingController(text: '10');

    CollectibleType selectedType = CollectibleType.nft;

    showKubusDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => KubusAlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Text(
            l10n.artworkEditionSeriesDialogTitle,
            style: KubusTypography.inter(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.artworkEditionSeriesDialogDescription,
                  style: KubusTypography.inter(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: l10n.artworkEditionSeriesNameLabel,
                    labelStyle: KubusTypography.inter(),
                    border: const OutlineInputBorder(),
                  ),
                  style: KubusTypography.inter(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descController,
                  decoration: InputDecoration(
                    labelText: l10n.commonDescription,
                    labelStyle: KubusTypography.inter(),
                    border: const OutlineInputBorder(),
                  ),
                  style: KubusTypography.inter(),
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: supplyController,
                  decoration: InputDecoration(
                    labelText: l10n.artworkEditionSizeLabel,
                    labelStyle: KubusTypography.inter(),
                    border: const OutlineInputBorder(),
                  ),
                  style: KubusTypography.inter(),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: priceController,
                  decoration: InputDecoration(
                    labelText: l10n.artworkEditionPriceLabel,
                    labelStyle: KubusTypography.inter(),
                    border: const OutlineInputBorder(),
                  ),
                  style: KubusTypography.inter(),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: royaltyController,
                  decoration: InputDecoration(
                    labelText: l10n.artworkEditionCreatorRoyaltyLabel,
                    labelStyle: KubusTypography.inter(),
                    border: const OutlineInputBorder(),
                    helperText: l10n.artworkEditionCreatorRoyaltyHelp,
                    helperStyle: KubusTypography.inter(fontSize: 12),
                  ),
                  style: KubusTypography.inter(),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<CollectibleType>(
                  initialValue: selectedType,
                  decoration: InputDecoration(
                    labelText: l10n.artworkEditionTypeLabel,
                    labelStyle: KubusTypography.inter(),
                    border: const OutlineInputBorder(),
                  ),
                  style: KubusTypography.inter(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  dropdownColor: Theme.of(context).colorScheme.surface,
                  items: CollectibleType.values.map((type) {
                    return DropdownMenuItem(
                      value: type,
                      child: Text(
                        _collectibleTypeLabel(l10n, type),
                        style: KubusTypography.inter(
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => selectedType = value);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                l10n.commonCancel,
                style: KubusTypography.inter(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: KubusColorRoles.of(context).achievementGold,
                foregroundColor: Colors.black,
              ),
              onPressed: () async {
                Navigator.pop(context);
                await _mintNFT(
                  artwork: artwork,
                  name: nameController.text,
                  description: descController.text,
                  totalSupply: int.tryParse(supplyController.text) ?? 100,
                  mintPrice: double.tryParse(priceController.text) ?? 0.1,
                  royaltyPercentage:
                      double.tryParse(royaltyController.text) ?? 10.0,
                  type: selectedType,
                );
              },
              child: Text(
                l10n.artworkEditionCreateAction,
                style: KubusTypography.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _collectibleTypeLabel(AppLocalizations l10n, CollectibleType type) {
    return switch (type) {
      CollectibleType.nft => l10n.artworkEditionTypeStandard,
      CollectibleType.poap => l10n.artworkEditionTypeAttendanceRecord,
      CollectibleType.achievement => l10n.artworkEditionTypeAchievement,
      CollectibleType.limitedEdition => l10n.artworkEditionTypeLimited,
    };
  }

  Future<void> _mintNFT({
    required Artwork artwork,
    required String name,
    required String description,
    required int totalSupply,
    required double mintPrice,
    required double royaltyPercentage,
    required CollectibleType type,
  }) async {
    final walletProvider = context.read<WalletProvider>();
    final profileProvider = context.read<ProfileProvider>();
    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
    );
    if (!mounted || !canProceed) {
      return;
    }

    final walletAddress = (walletProvider.currentWalletAddress ?? '').trim();
    if (walletAddress.isEmpty) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(
              context,
            )!
                .walletActionConnectWalletRequiredToast,
          ),
        ),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;

    showKubusDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: InlineLoading(
                shape: BoxShape.circle,
                color: Theme.of(context).colorScheme.primary,
                tileSize: 8.0,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.pushArchiveObjectCreatingTitle,
              style: KubusTypography.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.archiveObjectCreationPleaseWait,
              style: KubusTypography.inter(
                fontSize: 14,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      final mintingService = NFTMintingService();
      final result = await mintingService.mintNFT(
        artworkId: artwork.id,
        artworkTitle: artwork.title,
        artistName: artwork.artist,
        ownerAddress: walletAddress,
        seriesName: name,
        seriesDescription: description,
        rarity: CollectibleRarity.rare,
        requiresARInteraction: artwork.arEnabled,
        type: type,
        totalSupply: totalSupply,
        mintPrice: mintPrice,
        royaltyPercentage: royaltyPercentage,
      );

      if (mounted) {
        Navigator.pop(context); // Close progress dialog

        if (result.success) {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.archiveObjectCreatedToast,
                      style: KubusTypography.inter(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 3),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(
              content: Text(
                l10n.archiveObjectCreateFailedWithError(result.error ?? ''),
                style: KubusTypography.inter(),
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Close progress dialog
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(
              l10n.archiveObjectCreateError(e),
              style: KubusTypography.inter(),
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
}
