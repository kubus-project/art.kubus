import '../../../core/document_title_observer.dart';
import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:art_kubus/l10n/app_localizations.dart';

import '../../../models/artwork.dart';
import '../../../models/saved_item.dart';
import '../../../providers/artwork_provider.dart';
import '../../../providers/attendance_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/task_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/saved_items_provider.dart';
import '../../../providers/public_entity_takeover_provider.dart';
import '../../../config/config.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../services/public_entity_load_outcome.dart';
import '../../../services/map_data_controller.dart';
import '../../../services/share/share_service.dart';
import '../../../services/share/share_types.dart';
import '../../../utils/artwork_media_resolver.dart';
import '../../../utils/artwork_location_actions.dart';
import '../../../features/map/shared/map_screen_shared_helpers.dart';
import '../../../features/map/detail/work_category_label.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../widgets/artwork_gallery_view.dart';
import '../../../widgets/artwork_private_preview_image.dart';
import '../../../widgets/artwork_author_line.dart';
import '../../../widgets/detail/public_link_blocks.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/detail/detail_shell_components.dart';
import '../../../widgets/detail/artwork_provenance_section.dart';
import '../../../widgets/detail/subject_action_group.dart';
import '../../../widgets/detail/artwork_engagement_sections.dart';
import '../../web3/artist/artwork_ar_manager_screen.dart';
import '../../../widgets/common/kubus_reading_surface.dart';
import '../../../widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../../widgets/map/dialogs/street_art_claims_dialog.dart';
import '../../../widgets/spatial/artwork_spatial_archive_section.dart';
import '../../../widgets/public_entity_takeover_ready.dart';
import '../desktop_shell_scope.dart';

/// Whether the desktop shell header already shows [title] above this screen.
///
/// Opened in-app, the screen sits in a [DesktopSubScreen] titled with the
/// artwork's title, so the header carries it and the body must not repeat it.
/// A raw deep link gets a generic header label and keeps the body title. A
/// canonical public entry shows the brand label in the header, so it keeps it
/// too.
bool _repeatsShellTitle(BuildContext context, String title) {
  final host = context.findAncestorWidgetOfExactType<DesktopSubScreen>();
  if (host == null) return false;
  if (DesktopShellScope.of(context)?.isCanonicalPublicEntry ?? false) {
    return false;
  }
  return host.title.trim() == title.trim();
}

class DesktopArtworkDetailScreen extends StatefulWidget {
  final String artworkId;
  final bool showAppBar;
  final String? attendanceMarkerId;
  final ShareEntityType publicEntityType;
  final String? publicEntityId;
  String get publicEntryId => publicEntityId ?? artworkId;

  const DesktopArtworkDetailScreen({
    super.key,
    required this.artworkId,
    this.showAppBar = false,
    this.attendanceMarkerId,
    this.publicEntityType = ShareEntityType.artwork,
    this.publicEntityId,
  });

  @override
  State<DesktopArtworkDetailScreen> createState() =>
      _DesktopArtworkDetailScreenState();
}

class _DesktopArtworkDetailScreenState
    extends State<DesktopArtworkDetailScreen> {
  final ArtworkCommentsPanelController _commentsPanelController =
      ArtworkCommentsPanelController();
  final ScrollController _pageScrollController = ScrollController();
  final GlobalKey _commentsSectionKey = GlobalKey();
  String? _prefetchedAttendanceMarkerId;
  bool _artworkLoading = true;
  String? _artworkError;
  // The API answered 404 or 410: the app's not-found screen, not a failed load.
  bool _artworkNotFound = false;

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

  Future<void> _toggleLike(ArtworkProvider provider, Artwork artwork) async {
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.artworkDetailLike.toLowerCase(),
      returnRoute: _publicReturnRoute(context),
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.artwork,
      targetId: artwork.id,
      targetLabel: artwork.title,
      sourceScreen: 'desktop_artwork_detail',
    );
    if (!authenticated || !mounted) return;
    await provider.toggleLike(artwork.id);
  }

  Future<void> _toggleSaved(ArtworkProvider provider, Artwork artwork) async {
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: _publicReturnRoute(context),
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.artwork,
      targetId: artwork.id,
      targetLabel: artwork.title,
      sourceScreen: 'desktop_artwork_detail',
    );
    if (!authenticated || !mounted) return;
    await provider.toggleArtworkSaved(artwork.id);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _loadArtworkDetails();
      if (!mounted) return;
      context.read<ArtworkProvider>().incrementViewCount(widget.artworkId);
      context.read<ArtworkProvider>().loadComments(widget.artworkId);
    });
  }

  @override
  void dispose() {
    _pageScrollController.dispose();
    super.dispose();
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
      // Only the API's own 404 or 410 says the artwork is gone (contract 7.5).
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
  /// takeover holds none.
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Consumer2<ArtworkProvider, ProfileProvider>(
      builder: (context, artworkProvider, profileProvider, child) {
        final artwork = artworkProvider.getArtworkById(widget.artworkId);
        final isSignedIn = profileProvider.isSignedIn;
        // Read here, in the builder's own build: the actions row sits inside a
        // LayoutBuilder, where a provider lookup is not allowed.
        final isSaved = artwork == null
            ? false
            : context.select<SavedItemsProvider, bool>(
                (provider) => provider.isArtworkSaved(artwork.id),
              );

        if (_artworkLoading) {
          return _holdEntryUrl(
            Scaffold(
              backgroundColor: scheme.surface,
              appBar: widget.showAppBar
                  ? AppBar(
                      title: KubusHeaderText(
                        title: l10n.artDetailLoadingTitle,
                        kind: KubusHeaderKind.screen,
                        compact: true,
                      ),
                    )
                  : null,
              body: const Center(child: InlineLoading()),
            ),
          );
        }

        if (_artworkError != null) {
          return _holdEntryUrl(
            Scaffold(
              backgroundColor: scheme.surface,
              appBar: widget.showAppBar
                  ? AppBar(
                      title: KubusHeaderText(
                        title: l10n.artDetailTitle,
                        kind: KubusHeaderKind.screen,
                        compact: true,
                      ),
                    )
                  : null,
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _artworkError!,
                      style: KubusTextStyles.sectionSubtitle.copyWith(
                        color: scheme.onSurface,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _loadArtworkDetails,
                      child: Text(l10n.commonRetry),
                    ),
                  ],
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
              backgroundColor: scheme.surface,
              appBar: widget.showAppBar
                  ? AppBar(
                      title: KubusHeaderText(
                        title: l10n.artworkNotFound,
                        kind: KubusHeaderKind.screen,
                        compact: true,
                      ),
                    )
                  : null,
              body: Center(
                child: Text(
                  l10n.artworkNotFound,
                  style: KubusTextStyles.screenTitle,
                ),
              ),
            ),
            outcome: PublicEntityOutcome.notFound,
          );
        }

        final publicLinkSections = _publicLinkSectionsFor(context);
        final isCanonicalPublicEntry = isCanonicalPublicEntityEntry(
          context,
          type: widget.publicEntityType == ShareEntityType.nft
              ? 'collectible'
              : 'artwork',
          id: widget.publicEntryId,
        );
        final coverUrl = ArtworkMediaResolver.resolveCover(
          artwork: artwork,
          metadata: artwork.metadata,
        );

        return PublicEntityTakeoverReady(
          type: widget.publicEntityType,
          entityId: widget.publicEntryId,
          child: DocumentTitle(
            title: artworkDocumentTitle(artwork.title, artwork.artist),
            child: Scaffold(
              backgroundColor: scheme.surface,
              appBar: widget.showAppBar
                  ? AppBar(
                      title: KubusHeaderText(
                        title: 'art.kubus',
                        brandTitle: true,
                        kind: KubusHeaderKind.screen,
                        compact: true,
                      ),
                    )
                  : null,
              body: _buildDesktopPage(
                isSaved: isSaved,
                artwork: artwork,
                coverUrl: coverUrl,
                artworkProvider: artworkProvider,
                isSignedIn: isSignedIn,
                isCanonicalPublicEntry: isCanonicalPublicEntry,
                publicLinkSections: publicLinkSections,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopPage({
    required bool isSaved,
    required Artwork artwork,
    required String? coverUrl,
    required ArtworkProvider artworkProvider,
    required bool isSignedIn,
    required bool isCanonicalPublicEntry,
    required List<PublicLinkSection> publicLinkSections,
  }) {
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DetailSpacing.xl,
        DetailSpacing.xl + DetailSpacing.lg,
        DetailSpacing.xl,
        DetailSpacing.xl,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useComposedHero = constraints.maxWidth >= 900 ||
              (isCanonicalPublicEntry &&
                  MediaQuery.sizeOf(context).width >= 900);
          final publicPlaceLabel = _publicEntryPlaceLabel(artwork.id);
          final identity = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(artwork),
              const SizedBox(height: DetailSpacing.md),
              ArtworkPlaceContext(
                compact: true,
                placeLabel: publicPlaceLabel,
                coordinates: ArtworkLocationActions.hasValidLocation(artwork)
                    ? '${artwork.position.latitude.toStringAsFixed(4)}, '
                        '${artwork.position.longitude.toStringAsFixed(4)}'
                    : null,
              ),
              const SizedBox(height: DetailSpacing.lg),
              _buildActionsRow(artwork, artworkProvider, isSaved),
            ],
          );
          final publicDesktopContext = isCanonicalPublicEntry
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    identity,
                    _buildDescription(artwork),
                    ArtworkProvenanceSection(artwork: artwork),
                  ],
                )
              : identity;

          return SingleChildScrollView(
            controller: _pageScrollController,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (useComposedHero)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 4,
                          child: _buildMedia(artwork, coverUrl),
                        ),
                        const SizedBox(width: 56),
                        Expanded(
                          flex: 3,
                          child: Padding(
                            // The server's artwork identity sits just below
                            // the media's top edge. Keep that hierarchy through
                            // takeover while the media remains the datum.
                            padding: const EdgeInsets.only(
                              top: DetailSpacing.lg,
                            ),
                            child: publicDesktopContext,
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _buildMedia(artwork, coverUrl),
                    const SizedBox(height: DetailSpacing.heroGap),
                    identity,
                  ],
                  const SizedBox(height: DetailSpacing.cardGap),
                  if (!isCanonicalPublicEntry || !useComposedHero)
                    _buildDescription(artwork),
                  if (!isCanonicalPublicEntry || !useComposedHero)
                    ArtworkProvenanceSection(artwork: artwork),
                  if (publicLinkSections.isNotEmpty)
                    Padding(
                      padding:
                          const EdgeInsets.only(top: DetailSpacing.cardGap),
                      child: PublicLinkBlocks(
                        sections: publicLinkSections,
                        onOpen: (item) {
                          unawaited(openPublicLinkItem(context, item));
                        },
                      ),
                    ),
                  _buildGallerySection(artwork, coverUrl),
                  Padding(
                    padding: const EdgeInsets.only(top: DetailSpacing.cardGap),
                    child: ArtworkSpatialArchiveSection(
                      artwork: artwork,
                      contextMarkerId: widget.attendanceMarkerId,
                    ),
                  ),
                  const SizedBox(height: DetailSpacing.cardGap),
                  DetailSectionLabel(label: l10n.commonDetails),
                  DetailContextCluster(
                    compact: true,
                    items: [
                      DetailContextItem(
                        icon: Icons.visibility,
                        value: '${artwork.viewsCount}',
                      ),
                      if (artwork.discoveryCount > 0)
                        DetailContextItem(
                          icon: Icons.explore,
                          value: '${artwork.discoveryCount}',
                        ),
                    ],
                  ),
                  _buildAttendanceConfirmSection(
                    artwork: artwork,
                    isSignedIn: isSignedIn,
                  ),
                  _buildArSetupSection(artwork),
                  _buildPoapInfoCard(artwork),
                  if (AppConfig.isFeatureEnabled('collabInvites') &&
                      isSignedIn) ...[
                    const SizedBox(height: DetailSpacing.cardGap),
                    ArtworkCollaboratorsExpandableCard(
                      artwork: artwork,
                      initiallyExpanded: false,
                    ),
                  ],
                  const SizedBox(height: DetailSpacing.cardGap),
                  KeyedSubtree(
                    key: _commentsSectionKey,
                    child: ArtworkCommentsExpandableCard(
                      artwork: artwork,
                      isSignedIn: isSignedIn,
                      initiallyExpanded: false,
                      controller: _commentsPanelController,
                      layoutMode: ArtworkCommentsLayoutMode.compact,
                      signInArguments: {
                        'redirectRoute': _publicReturnRoute(context),
                        'redirectArguments': {
                          'artworkId': artwork.id,
                          'attendanceMarkerId':
                              widget.attendanceMarkerId ?? artwork.arMarkerId,
                        },
                      },
                    ),
                  ),
                  const SizedBox(height: 96),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMedia(Artwork artwork, String? coverUrl) {
    final scheme = Theme.of(context).colorScheme;
    if (!artwork.canUsePublicMedia || artwork.mediaPreview != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(KubusRadius.lg),
        child: AspectRatio(
          aspectRatio: 14 / 9,
          child: ArtworkPrivatePreviewImage(
            artworkId: artwork.id,
            isPublic: false,
            slot: 'cover',
            descriptor: artwork.mediaPreview,
            descriptorProvided: artwork.mediaPreviewProvided,
            publicFallback: Container(
              color: scheme.surfaceContainerHighest,
              child: Icon(
                Icons.image_not_supported,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }
    final primaryCover = <String>[
      if (coverUrl != null && coverUrl.trim().isNotEmpty) coverUrl.trim(),
      ...artwork.galleryUrls.map((u) => u.trim()).where((u) => u.isNotEmpty),
    ].firstWhere((url) => url.isNotEmpty, orElse: () => '');

    if (primaryCover.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(KubusRadius.lg),
        child: AspectRatio(
          aspectRatio: 14 / 9,
          child: Container(
            color: scheme.surfaceContainerHighest,
            child: Icon(
              Icons.image_not_supported,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // The public server frame presents the primary artwork in a near
        // square crop; keep that media geometry through the native handoff.
        final tunedCoverHeight = constraints.maxWidth.clamp(320.0, 680.0);
        return ArtworkGalleryView(
          imageUrls: [primaryCover],
          height: tunedCoverHeight,
          semanticLabel: _artworkImageSemanticLabel(artwork),
        );
      },
    );
  }

  Widget _buildGallerySection(Artwork artwork, String? coverUrl) {
    final l10n = AppLocalizations.of(context)!;
    if (!artwork.canUsePublicMedia || artwork.mediaPreview != null) {
      final descriptor = artwork.mediaPreview;
      if (descriptor == null || descriptor.gallery.isEmpty) {
        return const SizedBox.shrink();
      }
      final slots = List<String>.generate(
        descriptor.gallery.length,
        (index) => 'gallery-$index',
        growable: false,
      );
      return Padding(
        padding: const EdgeInsets.only(top: DetailSpacing.cardGap),
        child: DetailCard(
          child: DetailSection(
            title: l10n.artistStudioTabGallery,
            collapsible: true,
            initiallyExpanded: true,
            child: Padding(
              padding: const EdgeInsets.only(top: DetailSpacing.sm),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final galleryHeight = (constraints.maxWidth / 1.9)
                      .clamp(180.0, 260.0)
                      .toDouble();
                  return ArtworkGalleryView(
                    imageUrls: List<String>.filled(
                      slots.length,
                      'private-preview-slot',
                    ),
                    privateArtwork: artwork,
                    privateSlots: slots,
                    height: galleryHeight,
                    semanticLabel: _artworkImageSemanticLabel(artwork),
                  );
                },
              ),
            ),
          ),
        ),
      );
    }
    final normalizedCover = (coverUrl ?? '').trim();
    final urls = artwork.galleryUrls
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty && u != normalizedCover)
        .toList(growable: false);

    if (urls.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: DetailSpacing.cardGap),
      child: DetailCard(
        child: DetailSection(
          title: l10n.artistStudioTabGallery,
          collapsible: true,
          initiallyExpanded: true,
          child: Padding(
            padding: const EdgeInsets.only(top: DetailSpacing.sm),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final galleryHeight =
                    (constraints.maxWidth / 1.9).clamp(180.0, 260.0).toDouble();
                return ArtworkGalleryView(
                  imageUrls: urls,
                  height: galleryHeight,
                  semanticLabel: _artworkImageSemanticLabel(artwork),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  String? _artworkImageSemanticLabel(Artwork artwork) {
    final title = artwork.title.trim();
    if (title.isEmpty) return null;
    return '$title image';
  }

  Widget _buildArSetupSection(Artwork artwork) {
    if (!artwork.arEnabled) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isOwner =
        context.read<ProfileProvider>().isCurrentAccount(artwork.walletAddress);

    String statusLabel() {
      switch (artwork.arStatus) {
        case ArtworkArStatus.ready:
          return 'AR ready';
        case ArtworkArStatus.draft:
          return 'AR draft';
        case ArtworkArStatus.error:
          return 'AR needs attention';
        case ArtworkArStatus.none:
          return 'AR not set';
      }
    }

    Color statusColor() {
      switch (artwork.arStatus) {
        case ArtworkArStatus.ready:
          return scheme.primary;
        case ArtworkArStatus.error:
          return scheme.error;
        case ArtworkArStatus.draft:
        case ArtworkArStatus.none:
          return scheme.outline;
      }
    }

    final color = statusColor();
    final ready = artwork.arStatus == ArtworkArStatus.ready;

    return Padding(
      padding: const EdgeInsets.only(top: DetailSpacing.md),
      child: Container(
        padding: const EdgeInsets.all(KubusSpacing.sm + KubusSpacing.xs),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(KubusRadius.md),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.view_in_ar_rounded, color: color),
                const SizedBox(width: KubusSpacing.sm),
                Text(
                  l10n.mapMarkerLayerArExperience,
                  style: KubusTextStyles.sectionTitle,
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KubusSpacing.md,
                    vertical: KubusSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    statusLabel(),
                    style: KubusTextStyles.navMetaLabel.copyWith(
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: KubusSpacing.sm),
            Text(
              l10n.arModeScanDescription,
              style: KubusTextStyles.sectionSubtitle.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: KubusSpacing.sm + KubusSpacing.xxs),
            if (ready)
              OutlinedButton.icon(
                onPressed: () => Navigator.pushNamed(context, '/ar'),
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: Text(l10n.commonViewInAr),
              )
            else if (isOwner)
              OutlinedButton.icon(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  await navigator.push(
                    MaterialPageRoute(
                      builder: (_) =>
                          ArtworkArManagerScreen(artworkId: artwork.id),
                    ),
                  );
                },
                icon: const Icon(Icons.qr_code_2),
                label: Text(l10n.commonOpen),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(Artwork artwork) {
    final category = localizedArtworkWorkCategory(
      l10n: AppLocalizations.of(context)!,
      artwork: artwork,
    );
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailIdentityBlock(
            title: artwork.title,
            showTitle: !_repeatsShellTitle(context, artwork.title),
            kicker:
                category != null && category.isNotEmpty && category != 'General'
                    ? category
                    : null,
            titleStyle: KubusTextStyles.responsiveTitleStyle(
              context,
              KubusTextStyles.display.copyWith(
                fontSize: 60,
                fontWeight: FontWeight.w700,
              ),
              availableWidth: constraints.maxWidth,
            ).copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              height: 1.02,
            ),
          ),
          const SizedBox(height: DetailSpacing.sm),
          ArtworkAuthorLine(
            artwork: artwork,
            style: DetailTypography.caption(context),
            maxLines: 2,
          ),
        ],
      ),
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

  Widget _buildDescription(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    final text = (artwork.description).trim();
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: DetailSpacing.cardGap),
      // Long-form reading content belongs on the quiet tonal surface, not on
      // glass, so curatorial text stays comfortable to read.
      child: KubusReadingSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: l10n.commonDescription),
            const SizedBox(height: DetailSpacing.sm),
            ExpandableDetailText(text: text),
          ],
        ),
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

    return Padding(
      padding: const EdgeInsets.only(top: DetailSpacing.lg),
      child: DetailCard(
        padding: const EdgeInsets.all(KubusSpacing.md),
        backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.exhibitionDetailPoapTitle,
              style: KubusTextStyles.sectionTitle,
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
    );
  }

  Widget _buildActionsRow(
    Artwork artwork,
    ArtworkProvider artworkProvider,
    bool isSaved,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final showArPrimaryAction =
        artwork.arEnabled && AppConfig.isFeatureEnabled('ar');
    final hasLocation = ArtworkLocationActions.hasValidLocation(artwork);

    final markerIdCandidate = (artwork.arMarkerId ?? '').toString().trim();
    final canShowStreetArtClaimCta =
        AppConfig.isFeatureEnabled('streetArtClaims') &&
            markerIdCandidate.isNotEmpty;

    final roles = KubusColorRoles.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SubjectActionGroup(
          layout: SubjectActionLayout.rowWithPrimary,
          label: l10n.subjectActionsSocialHeading,
          actions: [
            SubjectAction(
              icon: artwork.isLikedByCurrentUser
                  ? Icons.favorite
                  : Icons.favorite_border,
              label: l10n.artworkDetailLike,
              selectedLabel: l10n.artworkDetailLiked,
              isSelected: artwork.isLikedByCurrentUser,
              selectedColor: roles.likeAction,
              onPressed: () => _toggleLike(artworkProvider, artwork),
            ),
            SubjectAction(
              icon: isSaved ? Icons.bookmark : Icons.bookmark_border,
              label: l10n.commonSave,
              selectedLabel: l10n.commonSavedToast,
              isSelected: isSaved,
              onPressed: () => _toggleSaved(artworkProvider, artwork),
            ),
            SubjectAction(
              icon: Icons.comment_outlined,
              label: l10n.commonComments,
              onPressed: () {
                final commentsContext = _commentsSectionKey.currentContext;
                if (commentsContext != null) {
                  unawaited(
                    Scrollable.ensureVisible(
                      commentsContext,
                      alignment: 0.08,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                    ),
                  );
                }
                _commentsPanelController.openAndScrollToTop();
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
                sourceScreen: 'desktop_art_detail',
              ),
            ),
          ],
        ),
        if (hasLocation || showArPrimaryAction) ...[
          const SizedBox(height: DetailSpacing.md),
          SubjectActionGroup(
            layout: SubjectActionLayout.rowWithPrimary,
            label: l10n.subjectActionsSpatialHeading,
            actions: [
              if (hasLocation)
                SubjectAction(
                  icon: Icons.map_outlined,
                  label: l10n.artDetailShowOnMap,
                  onPressed: () =>
                      ArtworkLocationActions.showOnMap(context, artwork),
                ),
              if (hasLocation)
                SubjectAction(
                  icon: Icons.navigation_outlined,
                  label: l10n.commonNavigate,
                  onPressed: () => unawaited(
                    MapDestination.ofArtwork(
                      artwork,
                    ).showNavigationOptions(context),
                  ),
                ),
              if (showArPrimaryAction)
                SubjectAction(
                  icon: Icons.view_in_ar_outlined,
                  label: l10n.commonViewInAr,
                  onPressed: () => Navigator.pushNamed(context, '/ar'),
                ),
            ],
          ),
        ],
        if (canShowStreetArtClaimCta) ...[
          const SizedBox(height: DetailSpacing.md),
          SubjectActionGroup(
            label: l10n.subjectActionsMoreHeading,
            actions: [
              SubjectAction(
                icon: Icons.fact_check_outlined,
                label: l10n.mapMarkerClaimButton,
                onPressed: () => unawaited(
                  _openStreetArtClaimsForMarkerId(markerIdCandidate),
                ),
              ),
            ],
          ),
        ],
      ],
    );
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

  Widget _buildAttendanceConfirmSection({
    required Artwork artwork,
    required bool isSignedIn,
  }) {
    if (!AppConfig.isFeatureEnabled('attendance')) {
      return const SizedBox.shrink();
    }

    if (!isSignedIn) {
      return const SizedBox.shrink();
    }

    final markerIdCandidate =
        (widget.attendanceMarkerId ?? artwork.arMarkerId)?.toString().trim();
    if (markerIdCandidate == null || markerIdCandidate.isEmpty) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;

    return Consumer<AttendanceProvider>(
      builder: (context, attendanceProvider, _) {
        final state = attendanceProvider.stateFor(markerIdCandidate);
        final proximity = state.proximity;
        if (proximity == null || !state.canAttemptConfirm) {
          return const SizedBox.shrink();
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

        return Padding(
          padding: const EdgeInsets.only(top: DetailSpacing.md),
          child: DetailActionButton(
            icon: icon,
            label: label,
            backgroundColor: alreadyAttended
                ? scheme.surfaceContainerHighest.withValues(alpha: 0.35)
                : scheme.primary,
            foregroundColor:
                alreadyAttended ? scheme.onSurfaceVariant : scheme.onPrimary,
            onPressed: (alreadyAttended || isConfirming)
                ? null
                : () => unawaited(
                      _confirmAttendance(
                        markerId: markerIdCandidate,
                        artwork: artwork,
                      ),
                    ),
          ),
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
          content: Text(parts.join(' · '), style: KubusTypography.inter()),
          action: action,
          duration: const Duration(seconds: 4),
        ),
        tone: KubusSnackBarTone.success,
      );

      unawaited(
        context.read<ArtworkProvider>().refreshArtwork(artwork.id).catchError((
          e,
        ) {
          AppConfig.debugPrint(
            'DesktopArtworkDetailScreen: refreshArtwork failed: $e',
          );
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
            style: KubusTypography.inter(),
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
        SnackBar(
          content: Text(
            l10n.commonSomethingWentWrong,
            style: KubusTypography.inter(),
          ),
        ),
        tone: KubusSnackBarTone.error,
      );
    }
  }
}
