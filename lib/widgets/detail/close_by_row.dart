import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../features/map/detail/work_category_label.dart';
import '../../features/map/filters/map_filter_state.dart';
import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../providers/artwork_provider.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/block_list_service.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_flat_tap.dart';
import '../map/map_record_drawing.dart';

typedef CloseByMarkerReader = Future<List<ArtMarker>> Function(LatLng center);
typedef CloseByBlockedReader = Future<Set<String>> Function();

/// The artwork records closest to the place, from one bounded marker read.
/// A successful empty answer removes the whole section; a failed answer keeps
/// only its sentence and Retry action.
class CloseByRow extends StatefulWidget {
  const CloseByRow({
    super.key,
    required this.artworkId,
    required this.place,
    required this.onOpenWork,
    @visibleForTesting this.readNearby,
    @visibleForTesting this.readBlockedAuthors,
  });

  static const double radiusKm = KubusMapFilterState.defaultNearMeRadiusKm;
  static const int serverLimit = 80;

  final String artworkId;
  final LatLng place;

  /// Opens one of the works; the page decides how it navigates.
  final ValueChanged<String> onOpenWork;

  /// Replaces the one server read in widget tests.
  @visibleForTesting
  final CloseByMarkerReader? readNearby;

  /// Replaces the account block-list read in widget tests.
  @visibleForTesting
  final CloseByBlockedReader? readBlockedAuthors;

  @visibleForTesting
  static String formatDistance(double metres, String localeName) {
    if (!metres.isFinite || metres < 0) return '';
    if (metres < 1000) {
      return '${metres.round().clamp(0, 999)} m';
    }
    return '${NumberFormat('0.0', localeName).format(metres / 1000)} km';
  }

  @override
  State<CloseByRow> createState() => _CloseByRowState();
}

class _CloseByRowState extends State<CloseByRow> {
  static const Distance _distance = Distance();

  int _readEpoch = 0;
  bool _failed = false;
  bool _answered = false;
  List<_CloseByWork> _works = const <_CloseByWork>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_read());
    });
  }

  @override
  void didUpdateWidget(covariant CloseByRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artworkId != widget.artworkId ||
        oldWidget.place != widget.place) {
      unawaited(_read());
    }
  }

  Future<List<ArtMarker>> _readNearby(LatLng center) =>
      BackendApiService().getNearbyArtMarkers(
        latitude: center.latitude,
        longitude: center.longitude,
        radiusKm: CloseByRow.radiusKm,
        limit: CloseByRow.serverLimit,
        allowSnapshot: false,
      );

  Future<void> _read() async {
    final epoch = ++_readEpoch;
    final accountKey = AccountIdentity.accountKey;
    final reader = widget.readNearby ?? _readNearby;
    final blockedReader =
        widget.readBlockedAuthors ?? BlockListService().loadBlockedWallets;
    final artworkProvider = context.read<ArtworkProvider?>();
    setState(() {
      _failed = false;
      _answered = false;
      _works = const <_CloseByWork>[];
    });

    try {
      final markers = await reader(widget.place);
      final blocked = await blockedReader();
      if (!mounted || epoch != _readEpoch) return;
      if (accountKey != AccountIdentity.accountKey) return;
      final next = _rankWorks(
        markers,
        blocked,
        artworkProvider,
      );
      setState(() {
        _answered = true;
        _works = next;
      });
    } catch (_) {
      if (!mounted || epoch != _readEpoch) return;
      setState(() {
        _failed = true;
        _answered = true;
        _works = const <_CloseByWork>[];
      });
    }
  }

  List<_CloseByWork> _rankWorks(
    List<ArtMarker> markers,
    Set<String> blocked,
    ArtworkProvider? artworkProvider,
  ) {
    final nearestByWork = <String, _CloseByWork>{};
    final radiusMeters = CloseByRow.radiusKm * 1000;
    for (final marker in markers) {
      if (!marker.isPublic ||
          !marker.isActive ||
          !marker.hasValidPosition ||
          (marker.type != ArtMarkerType.artwork &&
              marker.type != ArtMarkerType.streetArt)) {
        continue;
      }

      final workId = (marker.artworkId ?? marker.subjectId ?? '').trim();
      if (workId.isEmpty ||
          workId == widget.artworkId ||
          marker.id == widget.artworkId ||
          marker.subjectId == widget.artworkId) {
        continue;
      }

      if (BlockListService.blocksAuthor(
        blocked,
        wallet: marker.ownerWalletAddress ?? marker.createdBy,
        accountId: marker.createdBy,
      )) {
        continue;
      }

      final artwork = artworkProvider?.getArtworkById(workId);
      if (artwork != null && (!artwork.isPublic || !artwork.isActive)) {
        continue;
      }

      final metres =
          _distance.as(LengthUnit.Meter, widget.place, marker.position);
      if (!metres.isFinite || metres > radiusMeters) continue;
      final row = _CloseByWork(
        id: workId,
        marker: marker,
        artwork: artwork,
        metres: metres,
      );
      final current = nearestByWork[workId];
      if (current == null || row.metres < current.metres) {
        nearestByWork[workId] = row;
      }
    }

    final sorted = nearestByWork.values.toList()
      ..sort((a, b) => a.metres.compareTo(b.metres));
    return sorted.take(3).toList(growable: false);
  }

  @override
  void dispose() {
    _readEpoch++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_answered) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    if (_failed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.commonDidNotLoad),
          TextButton(
            style: TextButton.styleFrom(
              textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 15,
                  ),
            ),
            onPressed: () => unawaited(_read()),
            child: Text(l10n.commonRetry),
          ),
        ],
      );
    }
    if (_works.isEmpty) return const SizedBox.shrink();

    final headingStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
          fontSize: 21,
          height: 26 / 21,
          fontWeight: FontWeight.w600,
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.artworkCloseByTitle, style: headingStyle),
        ),
        const SizedBox(height: KubusSpacing.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            if (width >= 600) {
              final itemWidth = math.min(
                313.0,
                (width - 2 * KubusSpacing.lg) / 3,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var index = 0; index < _works.length; index++) ...[
                    if (index > 0) const SizedBox(width: KubusSpacing.lg),
                    SizedBox(
                      width: itemWidth,
                      child: _CloseByItemView(
                        work: _works[index],
                        onOpen: () => widget.onOpenWork(_works[index].id),
                      ),
                    ),
                  ],
                ],
              );
            }
            final itemWidth = math.min(313.0, width);
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var index = 0; index < _works.length; index++) ...[
                    if (index > 0) const SizedBox(width: KubusSpacing.lg),
                    SizedBox(
                      width: itemWidth,
                      child: _CloseByItemView(
                        work: _works[index],
                        onOpen: () => widget.onOpenWork(_works[index].id),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _CloseByWork {
  const _CloseByWork({
    required this.id,
    required this.marker,
    required this.artwork,
    required this.metres,
  });

  final String id;
  final ArtMarker marker;
  final Artwork? artwork;
  final double metres;
}

class _CloseByItemView extends StatelessWidget {
  const _CloseByItemView({required this.work, required this.onOpen});

  final _CloseByWork work;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final artwork = work.artwork;
    final title = artwork?.title.trim().isNotEmpty == true
        ? artwork!.title.trim()
        : (work.marker.subjectTitle?.trim().isNotEmpty == true
            ? work.marker.subjectTitle!.trim()
            : work.marker.name.trim());
    final category = artwork?.category.trim().isNotEmpty == true
        ? artwork!.category.trim()
        : (work.marker.subjectCategory?.trim().isNotEmpty == true
            ? work.marker.subjectCategory!.trim()
            : work.marker.category.trim());
    final categoryLabel = category.toLowerCase() == 'mosaic'
        ? l10n.markerWorkMosaic
        : localizedArtworkWorkCategory(
              l10n: l10n,
              artwork: artwork,
              marker: work.marker,
            ) ??
            category;
    final distance = CloseByRow.formatDistance(work.metres, l10n.localeName);
    final summary = <String>[
      if (categoryLabel.trim().isNotEmpty) categoryLabel.trim(),
      if (distance.isNotEmpty) distance,
    ].join(' · ');
    final coverUrl = artwork?.canUsePublicMedia == false
        ? null
        : ArtworkMediaResolver.resolveCover(
            artwork: artwork,
            metadata: work.marker.metadata,
            maxWidth: 626,
          );

    return KubusFlatTap(
      key: Key('close-by-work-${work.id}'),
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 313 / 176,
            child: coverUrl == null
                ? MapRecordDrawing(
                    key: Key('close-by-artwork-drawing-${work.id}'),
                    type: work.marker.type,
                    recordId: work.id,
                  )
                : KubusCachedImage(
                    imageUrl: coverUrl,
                    maxDisplayWidth: 626,
                    decodeToDisplaySize: true,
                    excludeFromSemantics: true,
                    placeholderBuilder: (_) => MapRecordDrawing(
                      type: work.marker.type,
                      recordId: work.id,
                    ),
                    errorBuilder: (_, __, ___) => MapRecordDrawing(
                      type: work.marker.type,
                      recordId: work.id,
                    ),
                  ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          Text(
            title,
            style:
                Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 16),
          ),
          if (summary.isNotEmpty) ...[
            const SizedBox(height: KubusSpacing.sm),
            Text(
              summary,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 15,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
