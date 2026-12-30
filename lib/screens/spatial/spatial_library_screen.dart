import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../features/spatial/spatial_marker_directory.dart';
import '../../features/spatial/spatial_record_actions.dart';
import '../../features/spatial/spatial_record_card.dart';
import '../../features/spatial/spatial_record_presentation.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/kubus_node_provider.dart';
import '../../providers/marker_management_provider.dart';
import '../../providers/platform_provider.dart';
import '../../providers/spatial_library_provider.dart';
import '../../services/kubus_node_service.dart';
import '../../services/spatial_library_store.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/node_state_presentation.dart';
import '../../widgets/common/kubus_empty_state.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/spatial/spatial_library_parts.dart';
import '../node/kubus_node_screen.dart';
import '../node/my_nodes_screen.dart';
import 'spatial_capture_launch.dart';
import 'spatial_library_detail_screen.dart';
import 'spatial_library_web_page.dart';

enum SpatialLibraryFilter { all, captured, processing, ready, published }

/// The phone's private capture library.
class SpatialLibraryScreen extends StatefulWidget implements KubusIslandAware {
  const SpatialLibraryScreen({
    this.viewerNodeService,
    this.markerDirectory,
    this.web,
    super.key,
  });

  @visibleForTesting
  final KubusNodeService? viewerNodeService;

  @visibleForTesting
  final SpatialMarkerDirectory? markerDirectory;

  /// [kIsWeb] unless a test says otherwise.
  @visibleForTesting
  final bool? web;

  /// Fewer recordings than this need no filter.
  static const int filtersFrom = 4;

  @override
  State<SpatialLibraryScreen> createState() => _SpatialLibraryScreenState();
}

class _SpatialLibraryScreenState extends State<SpatialLibraryScreen> {
  SpatialLibraryFilter _filter = SpatialLibraryFilter.all;

  static const double _readingWidth = 900;

  @override
  void initState() {
    super.initState();
    if (widget.web ?? kIsWeb) return;
    // Warm-up does not run for every way in. This does nothing if it did.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(context.read<SpatialLibraryProvider>().initialize());
    });
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<SpatialLibraryProvider>();
    final l10n = AppLocalizations.of(context)!;
    if (widget.web ?? kIsWeb) return const SpatialLibraryWebPage();
    final type = KubusFamilyType.of(context);
    final wide = KubusGrid.of(context).isDesktop;
    final failed = library.error != null;
    final loading =
        library.sessionChanging || (library.loading && library.records.isEmpty);
    final failedRead = failed && !loading;
    // Nothing to count or filter when the read failed or the records are hidden:
    // zeros there would claim the phone holds nothing.
    final hidden = library.hidesOthers && !loading && !failedRead;
    final unknown = loading ||
        library.signInToSee ||
        failedRead ||
        (hidden && library.records.isEmpty);
    final listed = !unknown && library.records.isNotEmpty;
    final filtering =
        listed && library.records.length >= SpatialLibraryScreen.filtersFrom;
    // A filter whose line is gone must not keep hiding records.
    final filter = filtering ? _filter : SpatialLibraryFilter.all;
    final shown = !listed
        ? const <SpatialLibraryRecord>[]
        : library.records
            .where((record) => _matches(filter, record))
            .toList(growable: false);
    final lead = _leadOf(shown);
    final raw =
        library.records.fold<int>(0, (sum, item) => sum + item.sourceBytes);
    final processed =
        library.records.fold<int>(0, (sum, item) => sum + item.resultBytes);
    final directory = widget.markerDirectory ??
        SpatialMarkerDirectory(
          management: context.read<MarkerManagementProvider?>(),
        );

    // A sum of only one's own would read as the phone's whole, so while
    // others' records are hidden none is given.
    final storage = !listed || hidden
        ? null
        : Text(
            l10n.spatialLibraryStorageSentence(
              NodeStatePresentation.formatBytes(raw),
              NodeStatePresentation.formatBytes(processed),
              NodeStatePresentation.formatBytes(raw + processed),
            ),
            style: type.body,
          );
    // The library itself is not gated on the Node rollout, so the Node
    // affordance has to be: offering it while the flag is off would reach a
    // provider bootstrap deliberately never initialized.
    final node = !failedRead && AppConfig.isFeatureEnabled('availabilityNodes')
        ? const _NodeLine()
        : null;
    final filters = !filtering
        ? null
        : SpatialFilterLine(
            labels: <String>[
              for (final value in SpatialLibraryFilter.values)
                _filterLabel(l10n, value),
            ],
            index: _filter.index,
            onChanged: (index) => setState(
              () => _filter = SpatialLibraryFilter.values[index],
            ),
          );

    final body = <Widget>[
      if (failedRead)
        KubusProblemLine(
          l10n.commonDidNotLoad,
          retryLabel: l10n.commonRetry,
          onRetry: () => unawaited(library.reload()),
        )
      else if (loading)
        const Align(
          alignment: Alignment.centerLeft,
          child: InlineLoading(width: 55, height: 55),
        )
      else if (library.signInToSee)
        KubusEmptyState(
          message: l10n.spatialLibrarySignIn,
          actionLabel: l10n.commonSignIn,
          onAction: () => Navigator.of(context).pushNamed('/sign-in'),
        )
      else if (hidden && library.records.isEmpty)
        KubusEmptyState(message: l10n.spatialLibraryOtherAccount)
      else if (library.records.isEmpty)
        _empty(context, l10n)
      else ...<Widget>[
        if (!wide && filters != null) ...<Widget>[
          filters,
          const SizedBox(height: KubusSpace.s13),
        ],
        if (lead == null) ...<Widget>[
          Text(l10n.spatialLibraryFilterNoHit, style: type.body),
          HomeLink(
            l10n.spatialLibraryFilterClear,
            () => setState(() => _filter = SpatialLibraryFilter.all),
            start: true,
          ),
        ] else
          _lead(context, lead, directory),
        for (final record in shown)
          if (record.localSpatialId != lead?.localSpatialId)
            Padding(
              // Keyed by the record, so a list change moves rows rather than
              // re-associating one row's state with another record.
              key: ValueKey<String>(record.localSpatialId),
              padding: const EdgeInsets.only(top: KubusSpace.s21),
              child: SpatialRecordCard(
                record: record,
                markerDirectory: directory,
                onTap: () => _open(record),
              ),
            ),
      ],
      if (hidden && library.records.isNotEmpty) ...<Widget>[
        const SizedBox(height: KubusSpace.s21),
        Text(l10n.spatialLibraryOtherAccount, style: type.small),
      ],
      if (!wide && (storage != null || node != null)) ...<Widget>[
        const SizedBox(height: KubusSpace.s34),
        if (storage != null) storage,
        if (node != null) node,
      ],
    ];

    return KubusPage(
      title: l10n.spatialLibraryWord,
      place: KubusPlace.ar,
      onRefresh: library.reload,
      side: <Widget>[
        if (wide) ...<Widget>[
          const SizedBox(height: KubusSpace.s21),
          if (storage != null) storage,
          if (node != null) node,
          if (filters != null) filters,
          if (!failedRead && !library.loading && library.records.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: HomeLink(
                l10n.commonRefresh,
                () => unawaited(library.reload()),
                start: true,
              ),
            ),
        ],
      ],
      slivers: <Widget>[
        SliverList.list(
          children: <Widget>[
            for (final part in body)
              // The key stays on the outermost child of the list.
              Align(
                key: part.key,
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _readingWidth),
                  child: SizedBox(width: double.infinity, child: part),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// The one at work now, otherwise the newest.
  static SpatialLibraryRecord? _leadOf(List<SpatialLibraryRecord> records) {
    SpatialLibraryRecord? newest;
    for (final record in records) {
      if (record.isBusy || record.hasActiveNetworkRequest) return record;
      if (newest == null || record.capturedAt.isAfter(newest.capturedAt)) {
        newest = record;
      }
    }
    return newest;
  }

  Widget _lead(
    BuildContext context,
    SpatialLibraryRecord record,
    SpatialMarkerDirectory directory,
  ) =>
      Builder(
        key: ValueKey<String>(record.localSpatialId),
        builder: (context) {
          final artwork = context.select<ArtworkProvider, Artwork?>(
            (provider) => provider.getArtworkById(record.artworkId),
          );
          return SpatialLeadRecord(
            record: record,
            artwork: artwork,
            display: SpatialRecordDisplay.resolve(
              AppLocalizations.of(context)!,
              record,
              artwork: artwork,
              marker: (record.markerId ?? '').isEmpty
                  ? null
                  : directory.resolve(record.markerId),
            ),
            onOpen: () => _open(record),
            onAction: (action) => _open(record, action),
          );
        },
      );

  /// Opens the record page. With [run] the page takes that step itself, with
  /// its own guards and confirmations.
  void _open(SpatialLibraryRecord record, [SpatialLibraryAction? run]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SpatialLibraryDetailScreen(
          localSpatialId: record.localSpatialId,
          viewerNodeService: widget.viewerNodeService,
          markerDirectory: widget.markerDirectory,
          runOnOpen: run,
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, AppLocalizations l10n) {
    // The camera's 3D capture, only where this device can do AR.
    final canRecord =
        context.read<PlatformProvider?>()?.supportsARFeatures ?? false;
    return KubusEmptyState(
      message:
          canRecord ? l10n.spatialLibraryEmpty : l10n.spatialLibraryEmptyNoAr,
      actionLabel: canRecord ? l10n.spatialArtworkCaptureCta : null,
      onAction: canRecord
          ? () => unawaited(
                openArSpatialCapture(
                  context,
                  const SpatialCaptureLaunchRequest.chooseTarget(),
                ),
              )
          : null,
    );
  }

  static bool _matches(
    SpatialLibraryFilter filter,
    SpatialLibraryRecord record,
  ) =>
      switch (filter) {
        SpatialLibraryFilter.all => true,
        SpatialLibraryFilter.captured => const <SpatialLibraryProcessingState>{
            SpatialLibraryProcessingState.capturedPrivate,
            SpatialLibraryProcessingState.waitingForProcessor,
            SpatialLibraryProcessingState.failedRetryable,
          }.contains(record.processingState),
        SpatialLibraryFilter.processing =>
          record.isBusy || record.hasActiveNetworkRequest,
        SpatialLibraryFilter.ready =>
          record.processingState == SpatialLibraryProcessingState.readyPrivate,
        SpatialLibraryFilter.published => record.isPublished,
      };

  static String _filterLabel(
    AppLocalizations l10n,
    SpatialLibraryFilter filter,
  ) =>
      switch (filter) {
        SpatialLibraryFilter.all => l10n.spatialLibraryFilterAll,
        SpatialLibraryFilter.captured => l10n.spatialLibraryFilterCaptured,
        SpatialLibraryFilter.processing => l10n.spatialLibraryFilterProcessing,
        SpatialLibraryFilter.ready => l10n.spatialLibraryFilterReady,
        SpatialLibraryFilter.published => l10n.spatialLibraryFilterPublished,
      };
}

/// The person's Node in one line: a square and the way to it. It reaches
/// pairing (or the Node screen) from the point of need, so a visitor with a raw
/// capture never has to hunt through Settings before processing something.
class _NodeLine extends StatelessWidget {
  const _NodeLine();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final paired = context.watch<KubusNodeProvider>().isPaired;

    return Row(
      children: <Widget>[
        ColoredBox(
          color: paired
              ? KubusColorRoles.of(context).positiveAction
              : KubusFamilyColors.of(context).offset,
          child: const SizedBox.square(dimension: KubusSpace.s13),
        ),
        const SizedBox(width: KubusSpace.s8),
        Flexible(
          child: HomeLink(
            paired
                ? l10n.spatialLibraryNodeConnected
                : l10n.spatialLibraryNodeConnect,
            () {
              if (paired) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const KubusNodeScreen(),
                    settings: const RouteSettings(name: '/node'),
                  ),
                );
              } else {
                MyNodesScreen.show(context);
              }
            },
            start: true,
          ),
        ),
      ],
    );
  }
}
