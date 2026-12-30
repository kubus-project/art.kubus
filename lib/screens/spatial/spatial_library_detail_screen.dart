import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/spatial/spatial_artwork_thumbnail.dart';
import '../../features/spatial/spatial_capture_target_picker.dart';
import '../../features/spatial/spatial_detail_sections.dart';
import '../../features/spatial/spatial_linked_entities.dart';
import '../../features/spatial/spatial_marker_directory.dart';
import '../../features/spatial/spatial_metadata_sheet.dart';
import '../../features/spatial/spatial_process_sheet.dart';
import '../../features/spatial/spatial_record_actions.dart';
import '../../features/spatial/spatial_record_presentation.dart';
import '../../features/spatial/spatial_status_presentation.dart';
import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../models/kubus_node_models.dart';
import '../../models/spatial_capture_target.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/kubus_node_provider.dart';
import '../../providers/marker_management_provider.dart';
import '../../providers/spatial_capture_provider.dart';
import '../../providers/spatial_library_provider.dart';
import '../../services/kubus_node_service.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/spatial_library_store.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/node_state_presentation.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_empty_state.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/spatial/spatial_library_parts.dart';
import '../../widgets/spatial/spatial_upload_progress.dart';
import '../../widgets/spatial/spatial_viewer.dart';
import '../node/my_nodes_screen.dart';
import 'spatial_capture_launch.dart';

/// The management surface for one capture.
///
/// Structured as sections — what it is linked to, what was captured, what has
/// been done to it, and where it stands publicly — each ending in the action
/// that section actually enables. The single primary action lives at the top,
/// and everything destructive lives behind the overflow, so the screen reads
/// as a task rather than a control panel.
class SpatialLibraryDetailScreen extends StatefulWidget
    implements KubusIslandAware {
  const SpatialLibraryDetailScreen({
    required this.localSpatialId,
    this.viewerNodeService,
    this.markerDirectory,
    this.runOnOpen,
    super.key,
  });

  final String localSpatialId;

  @visibleForTesting
  final KubusNodeService? viewerNodeService;

  @visibleForTesting
  final SpatialMarkerDirectory? markerDirectory;

  /// The next step pressed in the library's list, taken here once, with this
  /// page's guards and confirmations.
  final SpatialLibraryAction? runOnOpen;

  @override
  State<SpatialLibraryDetailScreen> createState() =>
      _SpatialLibraryDetailScreenState();
}

class _SpatialLibraryDetailScreenState
    extends State<SpatialLibraryDetailScreen> {
  bool _busy = false;

  /// The viewer's content future, memoized against the identity of the result
  /// it renders. Rebuilding this on every provider notification — a Node
  /// status poll, an unrelated record changing — tore down and re-created the
  /// whole 3D surface while the user was looking at it.
  Future<SpatialContent>? _contentFuture;
  String? _contentKey;

  static const double _readingWidth = 900;
  static const double _actionWidth = 420;

  @override
  void initState() {
    super.initState();
    final run = widget.runOnOpen;
    if (run == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<SpatialLibraryProvider>();
      final record = provider.recordFor(widget.localSpatialId);
      // Only while it is still the record's next step.
      if (record == null || SpatialRecordActions.of(record).primary != run) {
        return;
      }
      unawaited(_invoke(context, provider, record, run));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<SpatialLibraryProvider>();
    final record = provider.recordFor(widget.localSpatialId);
    if (record == null) {
      return KubusPage(
        title: l10n.spatialLibraryWord,
        place: KubusPlace.ar,
        slivers: <Widget>[
          SliverToBoxAdapter(
            // A record can be hidden and still be on the phone.
            child: provider.sessionChanging
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: InlineLoading(width: 55, height: 55),
                  )
                : provider.signInToSee
                    ? KubusEmptyState(
                        message: l10n.spatialLibrarySignIn,
                        actionLabel: l10n.commonSignIn,
                        onAction: () =>
                            Navigator.of(context).pushNamed('/sign-in'),
                      )
                    : KubusEmptyState(
                        message: provider.hidesOthers
                            ? l10n.spatialLibraryOtherAccount
                            : l10n.publicEntityGoneSentence,
                      ),
          ),
        ],
      );
    }

    final artwork = context.select<ArtworkProvider, Artwork?>(
      (p) => p.getArtworkById(record.artworkId),
    );
    final directory = widget.markerDirectory ??
        SpatialMarkerDirectory(
          management: context.read<MarkerManagementProvider?>(),
        );
    final ArtMarker? marker = (record.markerId ?? '').isEmpty
        ? null
        : directory.resolve(record.markerId);
    final display = SpatialRecordDisplay.resolve(
      l10n,
      record,
      artwork: artwork,
      marker: marker,
    );
    final actions = SpatialRecordActions.of(record);
    final lineage = provider.lineageOf(record);
    // Live, byte-level progress for a transfer in flight. Absent otherwise:
    // the record's own status carries everything else.
    final transfer = provider.transferFor(widget.localSpatialId);

    final picture = SpatialFullWidth(
      builder: (_, __) => SpatialArtworkThumbnail(
        record: record,
        capturePath: display.thumbnailPath,
        artwork: artwork,
        semanticLabel: display.artworkLabel,
      ),
    );
    final parts = <Widget>[
      if (record.hasLocalResult)
        _viewer(context, provider, record, l10n, picture)
      else
        picture,
      if (transfer != null) SpatialUploadProgress(progress: transfer),
      SpatialProcessingStatus(record: record),
      if (actions.primary != null)
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _actionWidth),
            child: KubusButton(
              form: true,
              isFullWidth: true,
              isLoading: _busy,
              label: spatialActionLabel(l10n, actions.primary!, record),
              onPressed: _busy
                  ? null
                  : () => _invoke(context, provider, record, actions.primary!),
            ),
          ),
        ),
      SpatialDetailSection(
        title: l10n.spatialLibrarySectionCapture,
        children: <Widget>[SpatialCaptureQuality(record: record)],
      ),
      SpatialDetailSection(
        title: l10n.spatialLibrarySectionArchive,
        children: <Widget>[_archiveSummary(context, record, l10n)],
      ),
      if (lineage.length > 1)
        _VersionHistory(lineage: lineage, current: record),
      SpatialLinkedEntities(
        display: display,
        artworkId: record.artworkId,
        artwork: artwork,
        marker: marker,
      ),
    ];

    return KubusPage(
      title: display.title,
      place: KubusPlace.ar,
      // The head is the person's own title, not a word of ours in squares.
      showTitle: false,
      // Back over the head, as where a word falls.
      slant: KubusSlant.falling,
      side: <Widget>[
        _head(context, provider, record, display, actions),
        const SizedBox(height: KubusSpace.s21),
      ],
      slivers: <Widget>[
        SliverList.list(
          children: <Widget>[
            for (final part in parts)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpace.s34),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _readingWidth),
                    child: SizedBox(width: double.infinity, child: part),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _head(
    BuildContext context,
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
    SpatialRecordDisplay display,
    SpatialRecordActions actions,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    // Every action but the next step, in the order of the record's sections.
    // The result itself is on the page, so it has no row.
    final more = <SpatialLibraryAction>[
      for (final action in SpatialLibraryAction.values)
        if (action != SpatialLibraryAction.viewResult &&
            actions.secondary.contains(action))
          action,
    ];
    final title = Semantics(
      header: true,
      child: KubusWholeWords(
        child: KubusFamilyBrandText(
          display.title,
          // The title column beside the reading column is narrow.
          style:
              KubusGrid.of(context).isDesktop ? type.heading : type.objectTitle,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: title),
            if (more.isNotEmpty || actions.overflow.isNotEmpty)
              HomeSquare(
                KubusGlyph.more,
                l10n.spatialLibraryMoreActions,
                () {
                  if (_busy) return;
                  unawaited(
                    _showMore(provider, record, more, actions.overflow),
                  );
                },
              ),
          ],
        ),
        if (display.subtitle != null) Text(display.subtitle!, style: type.body),
        if (record.revision > 1)
          Text(
            l10n.spatialLibraryRevisionOf(record.revision),
            style: type.small,
          ),
        if (record.note != null) ...<Widget>[
          const SizedBox(height: KubusSpace.s8),
          Text(record.note!, style: type.body),
        ],
      ],
    );
  }

  /// The result in 3D. Where it cannot be read, the picture and why.
  Widget _viewer(
    BuildContext context,
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
    AppLocalizations l10n,
    Widget picture,
  ) {
    // The identity of the *result*, not of the record: only a new result is a
    // reason to reload the scene.
    final key = '${record.localSpatialId}:'
        '${record.resultManifestCid ?? record.resultManifestPath ?? ''}';
    if (_contentKey != key) {
      _contentKey = key;
      _contentFuture = provider.loadLocalContent(record.localSpatialId);
    }
    return FutureBuilder<SpatialContent>(
      future: _contentFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              picture,
              const SizedBox(height: KubusSpace.s13),
              // Retry stays beside its sentence on a wide column.
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _actionWidth),
                  child: KubusProblemLine(
                    l10n.commonDidNotLoad,
                    retryLabel: l10n.commonRetry,
                    onRetry: () => setState(() => _contentKey = null),
                  ),
                ),
              ),
            ],
          );
        }
        return SpatialFullWidth(
          height: KubusSizes.detailPreviewHeight,
          builder: (_, __) => snapshot.hasData
              ? SpatialViewer(
                  key: ValueKey<String>(key),
                  content: snapshot.data!,
                  nodeService: widget.viewerNodeService ??
                      context.read<KubusNodeProvider>().service,
                )
              : const Center(child: InlineLoading(width: 55, height: 55)),
        );
      },
    );
  }

  Widget _archiveSummary(
    BuildContext context,
    SpatialLibraryRecord record,
    AppLocalizations l10n,
  ) {
    final publication = SpatialStatusPresentation.forPublication(l10n, record);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SpatialStateLine(publication.label, publication.accent(context)),
        const SizedBox(height: KubusSpace.s8),
        if (record.resultBytes > 0)
          SpatialDetailMetric(
            label: l10n.spatialLibraryProcessedStorage,
            value: NodeStatePresentation.formatBytes(record.resultBytes),
          ),
        if (record.publishedAt != null)
          SpatialDetailMetric(
            label: l10n.spatialLibraryStatusPublished,
            value: MaterialLocalizations.of(context)
                .formatMediumDate(record.publishedAt!.toLocal()),
          ),
      ],
    );
  }

  Future<void> _showMore(
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
    List<SpatialLibraryAction> actions,
    List<SpatialLibraryAction> removals,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final choice = await showKubusSheet<SpatialLibraryAction>(
      context: context,
      title: l10n.spatialLibraryMoreActions,
      builder: (sheetContext) {
        Widget row(SpatialLibraryAction action, {bool destructive = false}) =>
            KubusOptionRow(
              label: spatialActionLabel(l10n, action, record),
              destructive: destructive,
              onTap: () => Navigator.of(sheetContext).pop(action),
            );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final action in actions) row(action),
            if (removals.isNotEmpty) ...<Widget>[
              const SizedBox(height: KubusSpace.s21),
              Text(
                l10n.spatialLibraryStorageTitle,
                style: KubusFamilyType.of(sheetContext).small,
              ),
              for (final action in removals) row(action, destructive: true),
            ],
          ],
        );
      },
    );
    if (!mounted || choice == null) return;
    await _invoke(context, provider, record, choice);
  }

  Future<void> _invoke(
    BuildContext context,
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
    SpatialLibraryAction action,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    switch (action) {
      case SpatialLibraryAction.continueCapture:
        await _continueCapture(record);
      case SpatialLibraryAction.newRevision:
        await _createRevision(provider, record);
      case SpatialLibraryAction.editAssociation:
        await _editAssociation(provider, record);
      case SpatialLibraryAction.editMetadata:
        await _editMetadata(provider, record);
      case SpatialLibraryAction.process:
      case SpatialLibraryAction.retryProcessing:
      case SpatialLibraryAction.changeProcessor:
        await _chooseProcessor(provider, record);
      case SpatialLibraryAction.cancelProcessingRequest:
        await _run(() => provider.cancelNetworkRequest(record.localSpatialId));
      case SpatialLibraryAction.viewResult:
        // The scene is already rendered at the top of this screen.
        break;
      case SpatialLibraryAction.viewPublicArchive:
        // The public archive lives on the artwork, with its full version
        // history, rather than being duplicated here.
        await openArtwork(context, record.artworkId, source: 'spatial_library');
      case SpatialLibraryAction.publish:
        await _run(() => provider.publish(record.localSpatialId));
      case SpatialLibraryAction.share:
        ShareService().showShareSheet(
          context,
          target: ShareTarget.artwork(artworkId: record.artworkId),
          sourceScreen: 'spatial_library',
        );
      case SpatialLibraryAction.deleteRaw:
        await _deleteRaw(provider, record, l10n);
      case SpatialLibraryAction.deleteProcessed:
        await _deleteProcessed(provider, record, l10n);
      case SpatialLibraryAction.deleteLocalRecord:
        await _confirmDeleteRecord(provider, record, l10n);
    }
  }

  Future<void> _continueCapture(SpatialLibraryRecord record) async {
    final l10n = AppLocalizations.of(context)!;
    if (!record.rawPresent) {
      _showError(l10n.spatialCaptureSourceUnavailable);
      return;
    }
    await openArSpatialCapture(
      context,
      SpatialCaptureLaunchRequest.continueCapture(
        localSpatialId: record.localSpatialId,
        target: SpatialCaptureTarget(
          artworkId: record.artworkId,
          markerId: record.markerId,
          artworkTitleSnapshot: record.artworkTitleSnapshot,
          artistNameSnapshot: record.artistNameSnapshot,
          markerLabelSnapshot: record.markerLabelSnapshot,
        ),
      ),
    );
  }

  Future<void> _createRevision(
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
  ) async {
    final created = await _run(
      () => provider.createRevision(record.localSpatialId),
    );
    if (!mounted || created is! SpatialLibraryRecord) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => SpatialLibraryDetailScreen(
          localSpatialId: created.localSpatialId,
          viewerNodeService: widget.viewerNodeService,
          markerDirectory: widget.markerDirectory,
        ),
      ),
    );
  }

  Future<void> _editAssociation(
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    if (record.hasLocalResult) {
      final proceed = await showKubusDialog<bool>(
            context: context,
            builder: (dialogContext) => KubusAlertDialog(
              size: KubusDialogSize.compact,
              title: Text(l10n.spatialEditAssociationTitle),
              content: Text(l10n.spatialEditAssociationProcessedWarning),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.commonCancel),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(l10n.spatialEditAssociationConfirm),
                ),
              ],
            ),
          ) ??
          false;
      if (!mounted || !proceed) return;
    }
    final target = await SpatialCaptureTargetPicker.show(
      context,
      initialArtworkId: record.artworkId,
    );
    if (!mounted || target == null) return;
    await _run(
      () => provider.updateAssociation(record.localSpatialId, target),
    );
  }

  Future<void> _editMetadata(
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final artwork = context.read<ArtworkProvider>().getArtworkById(
          record.artworkId,
        );
    final fallback = artwork?.title.trim().isNotEmpty == true
        ? artwork!.title
        : record.artworkTitleSnapshot ?? l10n.spatialLibraryTitle;
    final edit = await SpatialMetadataSheet.show(
      context,
      initialDisplayName: record.displayName,
      initialNote: record.note,
      fallbackName: fallback,
    );
    if (!mounted || edit == null) return;
    await _run(
      () => provider.updateMetadata(
        record.localSpatialId,
        displayName: edit.displayName,
        note: edit.note,
      ),
    );
  }

  Future<void> _chooseProcessor(
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    // Discovery is informational only. It decides what the sheet *says*, not
    // whether the network option is shown - that only depends on pairing
    // (see SpatialProcessSheet's doc comment for why network processing
    // needs a paired Node too).
    var providersAvailableNow = false;
    if (provider.ownNodeReachability != SpatialOwnNodeReachability.unpaired) {
      try {
        providersAvailableNow =
            (await provider.loadNetworkCandidates(record)).isNotEmpty;
      } catch (_) {
        providersAvailableNow = false;
      }
    }
    if (!mounted) return;
    final choice = await SpatialProcessSheet.show(
      context,
      ownNode: provider.ownNodeReachability,
      providersAvailableNow: providersAvailableNow,
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case SpatialProcessorChoice.connectOwnNode:
        // Pairing is reachable from the point of need — not a detour through
        // Settings. On success, drop straight back into the same processing
        // flow with the Node's freshly paired state already reflected.
        final paired = await MyNodesScreen.show(context);
        if (!mounted || paired != true) return;
        await _chooseProcessor(provider, record);
      case SpatialProcessorChoice.ownNode:
        // The user's own Node needs no third-party privacy consent: the data
        // never leaves their own hardware.
        await _run(() => provider.processWithOwnNode(record.localSpatialId));
      case SpatialProcessorChoice.kubusNetwork:
        if (context.read<KubusNodeProvider>().state !=
            KubusNodeConnectionState.paired) {
          final connected =
              await MyNodesScreen.show(context, networkProcessing: true);
          if (!mounted || connected != true) return;
        }
        final consent = await showKubusDialog<bool>(
              context: context,
              builder: (dialogContext) => KubusAlertDialog(
                size: KubusDialogSize.compact,
                title: KubusFamilyBrandText(l10n.spatialRemotePrivacyTitle),
                content: Text(l10n.spatialRemotePrivacyBody),
                actions: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: Text(l10n.commonCancel),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: Text(l10n.spatialRemotePrivacyConfirm),
                  ),
                ],
              ),
            ) ??
            false;
        if (!mounted || !consent) return;
        await _run(
          () => provider.requestNetworkProcessing(record.localSpatialId),
        );
    }
  }

  Future<void> _confirmDeleteRecord(
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
    AppLocalizations l10n,
  ) async {
    final capture = context.read<SpatialCaptureProvider?>();
    final held = capture?.holdsRecord(record.localSpatialId) ?? false;
    final confirmed = await _askDelete(
      l10n.spatialLibraryDeleteRecord,
      <String>[
        l10n.spatialLibraryDeleteRecordWarning,
        if (held) l10n.spatialLibraryDeleteHeldWarning,
      ],
    );
    if (!mounted || !confirmed) return;
    final deleted = await _delete(
      capture,
      record.localSpatialId,
      () => provider.deleteRecord(record.localSpatialId),
    );
    if (mounted && deleted) Navigator.of(context).pop();
  }

  Future<void> _deleteRaw(
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
    AppLocalizations l10n,
  ) async {
    final capture = context.read<SpatialCaptureProvider?>();
    final held = capture?.holdsRecord(record.localSpatialId) ?? false;
    final confirmed = await _askDelete(
      l10n.spatialLibraryDeleteRaw,
      <String>[
        l10n.spatialLibraryDeleteRawWarning,
        if (record.publishedAt != null) l10n.spatialLibraryDeletePublishedStays,
        if (held) l10n.spatialLibraryDeleteHeldWarning,
      ],
    );
    if (!mounted || !confirmed) return;
    await _delete(
      capture,
      record.localSpatialId,
      () => provider.deleteRaw(record.localSpatialId),
    );
  }

  Future<void> _deleteProcessed(
    SpatialLibraryProvider provider,
    SpatialLibraryRecord record,
    AppLocalizations l10n,
  ) async {
    final confirmed = await _askDelete(
      l10n.spatialLibraryDeleteProcessed,
      <String>[
        record.rawPresent
            ? l10n.spatialLibraryDeleteProcessedWarning
            : l10n.spatialLibraryDeleteProcessedFinalWarning,
        if (record.publishedAt != null) l10n.spatialLibraryDeletePublishedStays,
      ],
    );
    if (!mounted || !confirmed) return;
    await _run(() => provider.deleteProcessed(record.localSpatialId));
  }

  /// Says what goes and what stays before anything goes. Leaving is not a
  /// failure: nothing is said.
  Future<bool> _askDelete(String action, List<String> warnings) async {
    final l10n = AppLocalizations.of(context)!;
    return await showKubusDialog<bool>(
          context: context,
          builder: (dialogContext) => KubusAlertDialog(
            size: KubusDialogSize.compact,
            title: Text(action),
            content: Text(warnings.join('\n\n')),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.commonCancel),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor:
                      KubusColorRoles.of(dialogContext).destructive,
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  /// Ends a held recording of the record before [delete]. If it cannot be
  /// ended, nothing is deleted.
  Future<bool> _delete(
    SpatialCaptureProvider? capture,
    String localSpatialId,
    Future<Object?> Function() delete,
  ) async =>
      await _run(() async {
        await capture?.endContinuation(localSpatialId);
        await delete();
        return true;
      }) ==
      true;

  Future<Object?> _run(Future<Object?> Function() action) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await action();
    } on SpatialCaptureStillSavingException {
      if (mounted) {
        _showError(
            AppLocalizations.of(context)!.spatialLibraryDeleteWhileSaving);
      }
      return null;
    } catch (_) {
      if (mounted) {
        _showError(AppLocalizations.of(context)!.spatialLibraryOperationFailed);
      }
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(message)),
      tone: KubusSnackBarTone.error,
    );
  }
}

class _VersionHistory extends StatelessWidget {
  const _VersionHistory({required this.lineage, required this.current});

  final List<SpatialLibraryRecord> lineage;
  final SpatialLibraryRecord current;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final publicCurrent = lineage.lastWhere(
      (item) => item.isPublished,
      orElse: () => lineage.first,
    );
    return SpatialDetailSection(
      title: l10n.spatialLibraryVersionsTitle,
      children: <Widget>[
        if (publicCurrent.isPublished && publicCurrent.version != null)
          SpatialDetailMetric(
            label: l10n.spatialLibraryCurrentPublicVersion,
            value: l10n.spatialLibraryVersionLabel(publicCurrent.version!),
          ),
        for (final item in lineage.reversed)
          SpatialDetailMetric(
            strong: item.localSpatialId == current.localSpatialId,
            label: l10n.spatialLibraryRevisionOf(item.revision),
            value: item.isPublished
                ? l10n.spatialLibraryStatusPublished
                : l10n.spatialLibraryLocalDraft,
          ),
      ],
    );
  }
}
