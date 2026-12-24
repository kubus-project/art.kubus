import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../features/spatial/spatial_marker_directory.dart';
import '../../features/spatial/spatial_record_card.dart';
import '../../features/spatial/spatial_status_presentation.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/kubus_node_provider.dart';
import '../../providers/marker_management_provider.dart';
import '../../providers/spatial_library_provider.dart';
import '../../services/kubus_node_service.dart';
import '../../services/spatial_library_store.dart';
import '../../utils/node_state_presentation.dart';
import '../../widgets/kubus_kit.dart';
import '../node/kubus_node_screen.dart';
import '../node/my_nodes_screen.dart';
import 'spatial_library_detail_screen.dart';

enum SpatialLibraryFilter { all, captured, processing, ready, published }

/// The phone's private capture library.
class SpatialLibraryScreen extends StatefulWidget {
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

  @override
  State<SpatialLibraryScreen> createState() => _SpatialLibraryScreenState();
}

class _SpatialLibraryScreenState extends State<SpatialLibraryScreen> {
  SpatialLibraryFilter _filter = SpatialLibraryFilter.all;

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
    // The web build keeps no recordings, so it has no list to read or retry.
    if (widget.web ?? kIsWeb) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.spatialLibraryTitle)),
        body: ListView(
          padding: const EdgeInsets.all(KubusSpacing.md),
          children: <Widget>[
            EmptyStateCard(
              icon: Icons.view_in_ar_outlined,
              title: l10n.spatialLibraryTitle,
              description: l10n.spatialLibraryOnPhone,
            ),
          ],
        ),
      );
    }
    final filtered = library.records.where(_matchesFilter).toList();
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
    final raw =
        library.records.fold<int>(0, (sum, item) => sum + item.sourceBytes);
    final processed =
        library.records.fold<int>(0, (sum, item) => sum + item.resultBytes);
    final directory = widget.markerDirectory ??
        SpatialMarkerDirectory(
          management: context.read<MarkerManagementProvider?>(),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.spatialLibraryTitle),
        actions: failedRead
            ? const <Widget>[]
            : <Widget>[
                IconButton(
                  tooltip: MaterialLocalizations.of(context)
                      .refreshIndicatorSemanticLabel,
                  onPressed: library.loading
                      ? null
                      : () => unawaited(library.reload()),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
      ),
      body: RefreshIndicator(
        onRefresh: library.reload,
        child: ListView(
          padding: const EdgeInsets.all(KubusSpacing.md),
          children: <Widget>[
            if (!unknown) ...[
              _StorageSummary(raw: raw, processed: processed),
              const SizedBox(height: KubusSpacing.sm),
            ],
            // The library itself is not gated on the Node rollout, so the Node
            // affordance has to be: offering it while the flag is off would
            // reach a provider bootstrap deliberately never initialized.
            if (!failedRead &&
                AppConfig.isFeatureEnabled('availabilityNodes')) ...[
              const _NodeStatusPill(),
              const SizedBox(height: KubusSpacing.md),
            ],
            if (!unknown) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: SpatialLibraryFilter.values
                      .map(
                        (filter) => Padding(
                          padding:
                              const EdgeInsets.only(right: KubusSpacing.sm),
                          child: KubusGlassChip(
                            label: _filterLabel(l10n, filter),
                            icon: _filterIcon(filter),
                            active: _filter == filter,
                            onPressed: () => setState(() => _filter = filter),
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
              ),
              const SizedBox(height: KubusSpacing.md),
            ],
            if (failedRead)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(KubusSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        l10n.commonDidNotLoad,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: KubusSpacing.sm),
                      TextButton(
                        onPressed: () => unawaited(library.reload()),
                        child: Text(l10n.commonRetry),
                      ),
                    ],
                  ),
                ),
              )
            else if (loading)
              const Center(child: InlineLoading(width: 72, height: 72))
            else if (library.signInToSee)
              EmptyStateCard(
                icon: Icons.view_in_ar_outlined,
                title: l10n.spatialLibraryTitle,
                description: l10n.spatialLibrarySignIn,
              )
            else if (filtered.isEmpty)
              EmptyStateCard(
                icon: Icons.view_in_ar_outlined,
                title: l10n.spatialLibraryTitle,
                description: hidden && library.records.isEmpty
                    ? l10n.spatialLibraryOtherAccount
                    : l10n.spatialLibraryEmpty,
              )
            else
              for (final record in filtered) ...<Widget>[
                SpatialRecordCard(
                  // Keyed by the record, so a list change moves cards rather
                  // than re-associating one card's state with another record.
                  key: ValueKey<String>(record.localSpatialId),
                  record: record,
                  markerDirectory: directory,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SpatialLibraryDetailScreen(
                        localSpatialId: record.localSpatialId,
                        viewerNodeService: widget.viewerNodeService,
                        markerDirectory: widget.markerDirectory,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: KubusSpacing.sm),
              ],
            if (hidden && library.records.isNotEmpty)
              Text(
                l10n.spatialLibraryOtherAccount,
                style: KubusTextStyles.sheetSubtitle,
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
    );
  }

  bool _matchesFilter(SpatialLibraryRecord record) => switch (_filter) {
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

  static IconData _filterIcon(SpatialLibraryFilter filter) => switch (filter) {
        SpatialLibraryFilter.all => Icons.grid_view_rounded,
        SpatialLibraryFilter.captured => Icons.camera_alt_outlined,
        SpatialLibraryFilter.processing => Icons.memory_rounded,
        SpatialLibraryFilter.ready => Icons.check_circle_outline_rounded,
        SpatialLibraryFilter.published => Icons.public_rounded,
      };
}

/// Compact Node connectivity affordance for the library list.
///
/// Not a dashboard — one glass pill that reads at a glance and reaches
/// pairing (or the full Node status screen) from the point of need, so a
/// visitor with a raw capture never has to go hunting through Settings to
/// connect their own Node before they can process something (Part 3.1).
class _NodeStatusPill extends StatelessWidget {
  const _NodeStatusPill();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final node = context.watch<KubusNodeProvider>();
    final roles = KubusColorRoles.of(context);
    final isPaired = node.isPaired;

    return Align(
      alignment: Alignment.centerLeft,
      child: KubusGlassChip(
        label: isPaired
            ? l10n.spatialLibraryNodeConnected
            : l10n.spatialLibraryNodeConnect,
        icon: isPaired ? Icons.dns_rounded : Icons.add_link_rounded,
        active: isPaired,
        accentColor: isPaired ? roles.positiveAction : null,
        onPressed: () {
          if (isPaired) {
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
      ),
    );
  }
}

class _StorageSummary extends StatelessWidget {
  const _StorageSummary({required this.raw, required this.processed});

  final int raw;
  final int processed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Columns are chosen from the width a stat tile actually needs at the
        // reader's text size, not from the raw viewport width. A 320dp phone
        // at a 2x text scale cannot hold two of these side by side, and
        // forcing it to overflows the row.
        final scaler = MediaQuery.textScalerOf(context);
        final minCardWidth = scaler.scale(KubusChromeMetrics.statLabel) * 10;
        final columns = constraints.maxWidth >= 520 ? 3 : 2;
        final fittingColumns =
            (constraints.maxWidth / minCardWidth).floor().clamp(1, columns);
        final cardWidth =
            (constraints.maxWidth - (KubusSpacing.sm * (fittingColumns - 1))) /
                fittingColumns;
        return Wrap(
          spacing: KubusSpacing.sm,
          runSpacing: KubusSpacing.sm,
          children: <Widget>[
            SizedBox(
              width: cardWidth,
              child: KubusStatCard(
                title: l10n.spatialLibraryRawStorage,
                value: NodeStatePresentation.formatBytes(raw),
                icon: Icons.camera_alt_outlined,
                accent: SpatialStatusTone.captured
                    .resolve(roles, Theme.of(context).colorScheme),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: KubusStatCard(
                title: l10n.spatialLibraryProcessedStorage,
                value: NodeStatePresentation.formatBytes(processed),
                icon: Icons.view_in_ar_outlined,
                accent: SpatialStatusTone.active
                    .resolve(roles, Theme.of(context).colorScheme),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: KubusStatCard(
                title: l10n.spatialLibraryTotalStorage,
                value: NodeStatePresentation.formatBytes(raw + processed),
                icon: Icons.storage_rounded,
              ),
            ),
          ],
        );
      },
    );
  }
}
