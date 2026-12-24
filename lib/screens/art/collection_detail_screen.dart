import 'dart:async';
import 'package:art_kubus/widgets/glass_components.dart';

import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import '../../models/collection_record.dart';
import '../../providers/collections_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/contextual_auth_gate.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/artwork_authorship.dart';
import '../../utils/user_profile_navigation.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/creator/creator_kit.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/detail/subject_action_group.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/public_entity_not_found_body.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../config/config.dart';
import '../../utils/design_tokens.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

class CollectionDetailScreen extends StatefulWidget with DesktopPageHead {
  final String collectionId;
  final bool embedded;

  @override
  bool get desktopBackOverCover => !embedded;

  const CollectionDetailScreen({
    super.key,
    required this.collectionId,
    this.embedded = false,
  });

  @override
  State<CollectionDetailScreen> createState() => _CollectionDetailScreenState();
}

class _CollectionDetailScreenState extends State<CollectionDetailScreen> {
  final Set<String> _deleteDialogOpenCollectionIds = <String>{};
  final Set<String> _deleteInFlightCollectionIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_load());
    });
  }

  Future<void> _load({bool force = false}) async {
    final provider = context.read<CollectionsProvider>();
    try {
      await provider.fetchCollection(widget.collectionId, force: force);
    } catch (_) {
      // Provider handles error state.
    }
  }

  void _reload() {
    unawaited(_load(force: true));
  }

  Future<void> _toggleCollectionSaved(CollectionRecord collection) async {
    final l10n = AppLocalizations.of(context)!;
    final returnRoute =
        context.read<PublicEntityTakeoverProvider>().returnRouteFor(
                  ShareEntityType.collection,
                  collection.id,
                ) ??
            Uri.base.path;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: returnRoute,
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.collection,
      targetId: collection.id,
      targetLabel: collection.name,
      sourceScreen: 'collection_detail',
    );
    if (!authenticated || !mounted) return;
    await context.read<SavedItemsProvider>().toggleCollectionSaved(
          collection.id,
        );
  }

  void _shareCollection(CollectionRecord collection, String name) {
    ShareService().showShareSheet(
      context,
      target: ShareTarget.collection(collectionId: collection.id, title: name),
      sourceScreen: 'collection_detail',
    );
  }

  Widget _buildEmbeddedHeader({
    required CollectionRecord collection,
    required String name,
    required String? thumbnailUrl,
    required bool canEdit,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DetailSpacing.lg,
        DetailSpacing.lg,
        DetailSpacing.lg,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: KubusTypography.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              if (canEdit)
                IconButton(
                  tooltip: l10n.commonActions,
                  onPressed: () => _showCollectionOptions(collection, canEdit),
                  icon: const Icon(Icons.more_horiz),
                ),
            ],
          ),
          const SizedBox(height: DetailSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(DetailRadius.md),
            child: SizedBox(
              height: 180,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      scheme.primary.withValues(alpha: 0.22),
                      scheme.secondary.withValues(alpha: 0.18),
                    ],
                  ),
                ),
                child: thumbnailUrl == null
                    ? Center(
                        child: Icon(
                          Icons.collections,
                          size: 72,
                          color: scheme.onSurface.withValues(alpha: 0.35),
                        ),
                      )
                    : KubusCachedImage(
                        imageUrl: thumbnailUrl,
                        fit: BoxFit.cover,
                        placeholderBuilder: (_) => Center(
                          child: Icon(
                            Icons.collections,
                            size: 72,
                            color: scheme.onSurface.withValues(alpha: 0.35),
                          ),
                        ),
                        errorBuilder: (_, __, ___) => Center(
                          child: Icon(
                            Icons.image_outlined,
                            size: 56,
                            color: scheme.onSurface.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openEditor(CollectionRecord collection) async {
    await CreatorShellNavigation.openCollectionSettingsWorkspace(
      context,
      collectionId: collection.id,
      collectionIndex: -1,
      collectionName: collection.name,
    );
  }

  Future<void> _showCollectionOptions(
    CollectionRecord collection,
    bool canEdit,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    await showSubjectOptionsSheet(
      context: context,
      title: collection.name,
      subtitle: l10n.collectionSettingsTitle,
      actions: [
        if (canEdit)
          SubjectOptionsAction(
            id: 'edit',
            icon: Icons.edit_outlined,
            label: l10n.commonEdit,
            onSelected: () => _openEditor(collection),
          ),
        if (canEdit)
          SubjectOptionsAction(
            id: 'delete',
            icon: Icons.delete_outline,
            label: l10n.commonDelete,
            isDestructive: true,
            onSelected: () => _deleteCollection(collection),
          ),
      ],
    );
  }

  Future<void> _deleteCollection(CollectionRecord collection) async {
    if (_deleteDialogOpenCollectionIds.contains(collection.id) ||
        _deleteInFlightCollectionIds.contains(collection.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final collectionsProvider = context.read<CollectionsProvider>();
    _deleteDialogOpenCollectionIds.add(collection.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        backgroundColor: scheme.surfaceContainerHighest,
        title: Text(l10n.collectionSettingsDeleteDialogTitle),
        content: Text(
          l10n.collectionSettingsDeleteDialogContent(collection.name),
        ),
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
      _deleteDialogOpenCollectionIds.remove(collection.id);
    });
    if (confirmed != true) return;
    if (_deleteInFlightCollectionIds.contains(collection.id)) return;

    _deleteInFlightCollectionIds.add(collection.id);
    try {
      await collectionsProvider.deleteCollection(collection.id);
      if (!mounted) return;
      Navigator.of(context).maybePop();
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.collectionSettingsDeletedToast)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      _deleteInFlightCollectionIds.remove(collection.id);
    }
  }

  Widget _buildCollectionPage(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    final presentation = DesktopPagePresentation.maybeOf(context);
    return Scaffold(
      backgroundColor: scheme.surface,
      body: Consumer3<CollectionsProvider, ProfileProvider, SavedItemsProvider>(
        builder:
            (context, collectionsProvider, profileProvider, savedItems, _) {
          final collection = collectionsProvider.getCollectionById(
            widget.collectionId,
          );
          final isLoading = collectionsProvider.isLoading(widget.collectionId);
          final error = collectionsProvider.errorFor(widget.collectionId);

          if (collection == null && isLoading) {
            return const Center(child: InlineLoading(tileSize: 4));
          }

          if (collection == null && (error ?? '').isNotEmpty) {
            // The API's 404 or 410 is a definitive not-found (contract 7.5):
            // the owner's copy, with no retry (ruling 27). Any other error is
            // a failed load that keeps Retry.
            if (collectionsProvider.isNotFound(widget.collectionId)) {
              return PublicEntityTakeoverOutcome(
                type: ShareEntityType.collection,
                entityId: widget.collectionId,
                outcome: PublicEntityOutcome.notFound,
                child: const Center(child: PublicEntityNotFoundBody()),
              );
            }
            return PublicEntityTakeoverOutcome(
              type: ShareEntityType.collection,
              entityId: widget.collectionId,
              outcome: PublicEntityOutcome.failed,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(DetailSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline, color: scheme.error, size: 34),
                      const SizedBox(height: DetailSpacing.md),
                      Text(
                        l10n.collectionDetailLoadFailedMessage,
                        textAlign: TextAlign.center,
                        style: KubusTypography.inter(
                          fontSize: 14,
                          color: scheme.onSurface.withValues(alpha: 0.75),
                        ),
                      ),
                      const SizedBox(height: DetailSpacing.lg),
                      OutlinedButton.icon(
                        onPressed: _reload,
                        icon: const Icon(Icons.refresh),
                        label: Text(l10n.commonRetry),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          final resolved = collection ??
              CollectionRecord(
                id: widget.collectionId,
                walletAddress: '',
                name: l10n.userProfileCollectionFallbackTitle,
                description: '',
                isPublic: true,
                artworkCount: 0,
              );

          final name = resolved.name.isNotEmpty
              ? resolved.name
              : l10n.userProfileCollectionFallbackTitle;
          final description = (resolved.description ?? '').trim();
          final thumbnailUrl = MediaUrlResolver.resolveDisplayUrl(
            resolved.thumbnailUrl,
            maxWidth: MediaUrlResolver.cardMaxWidth,
          );
          final artworks = resolved.artworks;

          // Owner affordances belong to the signed-in account only.
          final canEdit =
              profileProvider.isCurrentAccount(resolved.walletAddress);

          final slivers = <Widget>[
            if (widget.embedded)
              SliverToBoxAdapter(
                child: _buildEmbeddedHeader(
                  collection: resolved,
                  name: name,
                  thumbnailUrl: thumbnailUrl,
                  canEdit: canEdit,
                ),
              )
            else
              SliverAppBar(
                automaticallyImplyLeading: presentation == null,
                pinned: true,
                expandedHeight: 220,
                backgroundColor: scheme.surface,
                elevation: 0,
                foregroundColor: scheme.onSurface,
                actions: [
                  if (canEdit)
                    CreatorSubjectActionsButton(
                      title: name,
                      subtitle: l10n.collectionSettingsTitle,
                      actions: [
                        SubjectOptionsAction(
                          id: 'edit',
                          icon: Icons.edit_outlined,
                          label: l10n.commonEdit,
                          onSelected: () => _openEditor(resolved),
                        ),
                        SubjectOptionsAction(
                          id: 'delete',
                          icon: Icons.delete_outline,
                          label: l10n.commonDelete,
                          isDestructive: true,
                          onSelected: () => _deleteCollection(resolved),
                        ),
                      ],
                    ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  // The title stays pinned beside the square as the cover folds.
                  // With the Back on the rail it starts on the page's edge.
                  titlePadding: presentation?.owner == DesktopHeadOwner.page &&
                          presentation?.onBack != null
                      ? EdgeInsetsDirectional.only(
                          start: KubusIslandScope.railHasBackOf(context)
                              ? DetailSpacing.lg
                              : DesktopSubScreen.titleInset,
                          bottom: DetailSpacing.lg,
                        )
                      : null,
                  title: Text(
                    name,
                    style: KubusTypography.inter(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              scheme.primary.withValues(alpha: 0.22),
                              scheme.secondary.withValues(alpha: 0.18),
                            ],
                          ),
                        ),
                        child: thumbnailUrl == null
                            ? Center(
                                child: Icon(
                                  Icons.collections,
                                  size: 72,
                                  color:
                                      scheme.onSurface.withValues(alpha: 0.35),
                                ),
                              )
                            : KubusCachedImage(
                                imageUrl: thumbnailUrl,
                                fit: BoxFit.cover,
                                placeholderBuilder: (_) => Center(
                                  child: Icon(
                                    Icons.collections,
                                    size: 72,
                                    color: scheme.onSurface
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                errorBuilder: (_, __, ___) => Center(
                                  child: Icon(
                                    Icons.image_outlined,
                                    size: 56,
                                    color: scheme.onSurface
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                      ),
                      // Token scrim behind the title: the surface colour fades in
                      // over the cover's bottom edge, so the title's onSurface
                      // text keeps contrast over bright and dark photos alike.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 128,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  scheme.surface.withValues(alpha: 0),
                                  scheme.surface.withValues(alpha: 0.9),
                                  scheme.surface.withValues(alpha: 0.92),
                                ],
                                // The title band sits near 0.9 alpha, so the
                                // title keeps 4.5:1 over dark and bright photos.
                                stops: const [0.0, 0.45, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                DetailSpacing.lg,
                DetailSpacing.lg,
                DetailSpacing.lg,
                DetailSpacing.xl,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  SubjectActionGroup(
                    label: l10n.subjectActionsSocialHeading,
                    actions: [
                      SubjectAction(
                        icon: savedItems.isCollectionSaved(resolved.id)
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                        label: l10n.commonSave,
                        selectedLabel: l10n.commonSavedToast,
                        isSelected: savedItems.isCollectionSaved(resolved.id),
                        onPressed: () =>
                            unawaited(_toggleCollectionSaved(resolved)),
                      ),
                      SubjectAction(
                        icon: Icons.share_outlined,
                        label: l10n.commonShare,
                        onPressed: () => _shareCollection(resolved, name),
                      ),
                    ],
                  ),
                  const SizedBox(height: DetailSpacing.lg),
                  if (AppConfig.isFeatureEnabled('collabInvites')) ...[
                    CollaborationPanel(
                      entityType: 'collections',
                      entityId: widget.collectionId,
                    ),
                    const SizedBox(height: DetailSpacing.lg + DetailSpacing.xs),
                  ],
                  if (description.isNotEmpty) ...[
                    Text(
                      l10n.collectionDetailDescription,
                      style: DetailTypography.sectionTitle(context),
                    ),
                    const SizedBox(height: DetailSpacing.sm),
                    Text(description, style: DetailTypography.body(context)),
                    const SizedBox(height: DetailSpacing.lg + DetailSpacing.xs),
                  ],
                  SectionHeader(
                    title: l10n.collectionDetailArtworks,
                    trailing: null,
                  ),
                  const SizedBox(height: DetailSpacing.md),
                  if ((error ?? '').isNotEmpty && collection != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: DetailSpacing.md),
                      child: Text(
                        l10n.collectionDetailLoadFailedMessage,
                        style: KubusTypography.inter(
                          fontSize: 12,
                          color: scheme.error,
                        ),
                      ),
                    ),
                  if (artworks.isEmpty)
                    Text(
                      l10n.collectionDetailNoArtworksYet,
                      style: DetailTypography.caption(context),
                    )
                  else
                    ...artworks.map((art) => _ArtworkRow(artwork: art)),
                  if (isLoading)
                    Padding(
                      padding: const EdgeInsets.only(top: DetailSpacing.lg),
                      child: InlineLoading(
                        height: 4,
                        borderRadius: BorderRadius.circular(2),
                        color: scheme.primary,
                      ),
                    ),
                ]),
              ),
            ),
          ];

          final content = CustomScrollView(slivers: slivers);
          return PublicEntityTakeoverReady(
            type: ShareEntityType.collection,
            entityId: collection?.id ?? widget.collectionId,
            signalReady: collection != null,
            child: content,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => KubusPhoneDetailFrame(
        place: KubusPlace.home,
        showIsland: !widget.embedded,
        child: _buildCollectionPage(context),
      );
}

class _ArtworkRow extends StatelessWidget {
  final CollectionArtworkRecord artwork;

  const _ArtworkRow({required this.artwork});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final id = artwork.id;
    final title =
        artwork.title.isNotEmpty ? artwork.title : l10n.commonUntitled;
    final imageUrl = MediaUrlResolver.firstDisplayUrl(
      <String?>[artwork.imageUrl, artwork.imageCid],
      maxWidth: MediaUrlResolver.cardMaxWidth,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: DetailSpacing.md),
      child: DetailCard(
        onTap: id.isEmpty
            ? null
            : () {
                openArtwork(context, id, source: 'collection_detail');
              },
        padding: const EdgeInsets.all(DetailSpacing.md),
        borderRadius: DetailRadius.sm,
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(DetailRadius.xs),
              child: Container(
                width: 56,
                height: 56,
                color: scheme.surfaceContainerHighest,
                child: imageUrl == null
                    ? Icon(
                        Icons.image_outlined,
                        color: scheme.onSurface.withValues(alpha: 0.4),
                      )
                    : KubusCachedImage(
                        imageUrl: imageUrl,
                        fit: BoxFit.cover,
                        placeholderBuilder: (_) => Icon(
                          Icons.image_outlined,
                          color: scheme.onSurface.withValues(alpha: 0.4),
                        ),
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.image_outlined,
                          color: scheme.onSurface.withValues(alpha: 0.4),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: DetailSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DetailTypography.cardTitle(context),
                  ),
                  CollectionArtworkCredit(artwork: artwork),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: scheme.onSurface.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the artwork's recorded credit, linking only its explicit attribution.
class CollectionArtworkCredit extends StatelessWidget {
  const CollectionArtworkCredit({super.key, required this.artwork});

  final CollectionArtworkRecord artwork;

  @override
  Widget build(BuildContext context) {
    final credit = artwork.artistName?.trim();
    if (!isRecordedArtistName(credit)) return const SizedBox.shrink();
    final author = artwork.authorProfile;
    final style = DetailTypography.caption(context);
    if (author == null) return Text(credit!, style: style);
    final label =
        AppLocalizations.of(context)!.artworkAuthorOpenProfile(credit!);
    void open() => UserProfileNavigation.open(context,
        userId: author.profileId,
        username: author.username.isEmpty ? null : author.username);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        child: Text(credit,
            style: style.copyWith(
                color: Theme.of(context).colorScheme.primary,
                decoration: TextDecoration.underline)),
      ),
    );
  }
}
