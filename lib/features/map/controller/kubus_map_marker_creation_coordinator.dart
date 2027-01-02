import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../config/config.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/map_marker_subject.dart';
import '../../../services/map_marker_service.dart';
import '../../../services/telemetry/telemetry_uuid.dart';
import '../../../utils/grid_utils.dart';
import '../../../widgets/map_marker_dialog.dart';
import '../shared/map_screen_shared_helpers.dart';

typedef KubusStreetArtCoverUploader = Future<String?> Function({
  required Uint8List fileBytes,
  required String? fileName,
  required String? fileType,
  required String? walletAddress,
  required String source,
  required String debugLabel,
});

typedef KubusStreetArtArtworkCreator = Future<Artwork> Function({
  required String title,
  required String description,
  required String coverImageUrl,
  required String walletAddress,
  required String category,
  required LatLng position,
  required bool isPublic,
  required String? artistName,
  required String imageAuthor,
  required String imageLicense,
  required bool authoredBySelf,
});

typedef KubusStreetArtArtworkRollback = Future<void> Function(
  Artwork? artwork, {
  required bool markerPersistenceAttempted,
});

typedef KubusMarkerPersister = Future<ArtMarker?> Function({
  required LatLng location,
  required String title,
  required String description,
  required ArtMarkerType type,
  required String category,
  required String? artworkId,
  required Map<String, dynamic>? metadata,
  required List<String> tags,
  required bool isPublic,
  required double scale,
  required String? modelCID,
  required bool isActive,
  required bool requiresProximity,
  required double activationRadius,
  required String? modelURL,
});

typedef KubusExhibitionRelationWriter = Future<void> Function(
    String exhibitionId, List<String> entityIds);

@immutable
class KubusMapMarkerCreationMessages {
  const KubusMapMarkerCreationMessages({
    required this.createFailed,
    required this.walletRequired,
    required this.imageAuthorRequired,
    required this.imageLicenseRequired,
  });

  factory KubusMapMarkerCreationMessages.fromLocalizations(
    AppLocalizations localizations,
  ) {
    return KubusMapMarkerCreationMessages(
      createFailed: localizations.mapMarkerCreateFailedToast,
      walletRequired: localizations.mapMarkerCreateWalletRequired,
      imageAuthorRequired:
          localizations.mapMarkerDialogImageAuthorRequiredError,
      imageLicenseRequired:
          localizations.mapMarkerDialogImageLicenseRequiredError,
    );
  }

  final String createFailed;
  final String walletRequired;
  final String imageAuthorRequired;
  final String imageLicenseRequired;
}

@immutable
class KubusMapMarkerCreationOutcome {
  const KubusMapMarkerCreationOutcome._({
    this.marker,
    this.error,
    this.exhibitionLinkFailed = false,
  });

  const KubusMapMarkerCreationOutcome.success(
    ArtMarker marker, {
    bool exhibitionLinkFailed = false,
  }) : this._(marker: marker, exhibitionLinkFailed: exhibitionLinkFailed);

  const KubusMapMarkerCreationOutcome.failure([Object? error])
      : this._(error: error);

  final ArtMarker? marker;
  final Object? error;

  /// The marker stands, but the exhibition does not hold it or its work yet.
  final bool exhibitionLinkFailed;

  bool get succeeded => marker != null;
}

/// Owns marker persistence and its related artwork/provider side effects.
///
/// Mobile and desktop map screens supply only their current camera/UI state
/// and consume the returned marker. This keeps artwork creation, marker
/// persistence, rollback safety, metadata, and exhibition linking identical
/// across both surfaces.
class KubusMapMarkerCreationCoordinator {
  KubusMapMarkerCreationCoordinator({
    MapMarkerService? mapMarkerService,
    KubusStreetArtCoverUploader? coverUploader,
    KubusStreetArtArtworkCreator? artworkCreator,
    KubusStreetArtArtworkRollback? artworkRollback,
    KubusMarkerPersister? markerPersister,
  })  : assert(
          mapMarkerService != null || markerPersister != null,
          'A map marker service or marker persister is required.',
        ),
        _coverUploader =
            coverUploader ?? KubusMapMarkerCreationHelpers.uploadStreetArtCover,
        _artworkCreator = artworkCreator ??
            KubusMapMarkerCreationHelpers.createStreetArtArtwork,
        _artworkRollback = artworkRollback ??
            KubusMapMarkerCreationHelpers.rollbackStreetArtArtwork,
        _markerPersister = markerPersister ?? mapMarkerService!.createMarker;

  static const String _source = 'map_marker_creation_coordinator';
  static const String _debugLabel = 'KubusMapMarkerCreationCoordinator';

  final KubusStreetArtCoverUploader _coverUploader;
  final KubusStreetArtArtworkCreator _artworkCreator;
  final KubusStreetArtArtworkRollback _artworkRollback;
  final KubusMarkerPersister _markerPersister;

  /// The street work of a draft whose marker was not written. The work stays on
  /// the server, so sending the same draft again places it instead of adding a
  /// second one.
  ({
    Object draft,
    String coverUrl,
    Artwork artwork,
    LatLng position,
  })? _unplaced;

  /// The last submission without a marker. Its nonce finds a marker that was
  /// written although its answer never arrived.
  ({Object draft, String nonce})? _unanswered;

  /// Whether the person who sent those two is still the one here: another
  /// account's try is never taken up.
  bool Function()? _isSenderCurrent;

  Future<KubusMapMarkerCreationOutcome> createMarker({
    required LatLng position,
    required double currentZoom,
    required MapMarkerFormResult form,
    required String? walletAddress,
    required KubusMapMarkerCreationMessages messages,
    required ValueChanged<ArtMarker> ingestMarker,
    required ValueChanged<Artwork> upsertArtwork,
    required KubusExhibitionRelationWriter linkExhibitionMarkers,
    required KubusExhibitionRelationWriter linkExhibitionArtworks,
    LatLng Function(LatLng position, double cameraZoom)? snapToVisibleGrid,
    bool Function()? isAccountCurrent,
  }) async {
    // Nothing more is written or shown once the person who started this has
    // left: the next request would be signed by another account.
    bool left() => !(isAccountCurrent?.call() ?? true);
    const abandoned = KubusMapMarkerCreationOutcome.failure();
    Artwork? createdStreetArtArtwork;
    var markerPersistenceAttempted = false;

    try {
      final requestedPosition = form.positionOverride ?? position;
      final gridCell = GridUtils.gridCellForZoom(
        requestedPosition,
        currentZoom,
      );
      final resolvedCategory = form.category.isNotEmpty
          ? form.category
          : form.subject?.type.defaultCategory ??
              form.subjectType.defaultCategory;
      final Object draft = (
        (walletAddress ?? '').trim(),
        form.title,
        form.description,
        resolvedCategory,
        requestedPosition,
        form.coverImageBytes,
        form.isPublic,
        form.artistName,
        form.imageAuthor,
        form.imageLicense,
        form.authoredBySelf,
      );
      if (!(_isSenderCurrent?.call() ?? true)) {
        _unplaced = null;
        _unanswered = null;
      }
      _isSenderCurrent = isAccountCurrent;
      final unplaced = _unplaced?.draft == draft &&
              KubusMapMarkerCreationHelpers.shouldCreateStreetArtArtwork(
                markerType: form.markerType,
                subjectType: form.subjectType,
                linkedArtwork: form.linkedArtwork,
              )
          ? _unplaced
          : null;
      final snappedPosition = unplaced?.position ??
          snapToVisibleGrid?.call(requestedPosition, currentZoom) ??
          gridCell.center;
      final Object submission = (
        draft,
        form.subjectType,
        form.subject?.id,
        form.linkedArtwork?.id,
      );
      final nonce = _unanswered?.draft == submission
          ? _unanswered!.nonce
          : TelemetryUuid.v4();
      _unanswered = (draft: submission, nonce: nonce);

      String? coverImageUrl = unplaced?.coverUrl;
      if (unplaced == null &&
          KubusMapMarkerCreationHelpers.shouldUploadStreetArtCover(
            markerType: form.markerType,
            subjectType: form.subjectType,
            coverImageBytes: form.coverImageBytes,
          )) {
        coverImageUrl = await _coverUploader(
          fileBytes: form.coverImageBytes!,
          fileName: form.coverImageFileName,
          fileType: form.coverImageFileType,
          walletAddress: walletAddress,
          source: _source,
          debugLabel: _debugLabel,
        );
        if (coverImageUrl == null) {
          return const KubusMapMarkerCreationOutcome.failure();
        }
      }
      if (left()) return abandoned;

      var linkedArtwork = form.linkedArtwork;
      if (KubusMapMarkerCreationHelpers.shouldCreateStreetArtArtwork(
        markerType: form.markerType,
        subjectType: form.subjectType,
        linkedArtwork: linkedArtwork,
      )) {
        final normalizedWallet = (walletAddress ?? '').trim();
        final normalizedAuthor = (form.imageAuthor ?? '').trim();
        final normalizedLicense = (form.imageLicense ?? '').trim();
        if (coverImageUrl == null || coverImageUrl.isEmpty) {
          throw StateError(messages.createFailed);
        }
        if (normalizedWallet.isEmpty) {
          throw StateError(messages.walletRequired);
        }
        if (normalizedAuthor.isEmpty) {
          throw StateError(messages.imageAuthorRequired);
        }
        if (normalizedLicense.isEmpty) {
          throw StateError(messages.imageLicenseRequired);
        }

        createdStreetArtArtwork = unplaced?.artwork ??
            await _artworkCreator(
              title: form.title,
              description: form.description,
              coverImageUrl: coverImageUrl,
              walletAddress: normalizedWallet,
              category: resolvedCategory,
              position: snappedPosition,
              isPublic: form.isPublic,
              artistName: form.artistName,
              imageAuthor: normalizedAuthor,
              imageLicense: normalizedLicense,
              authoredBySelf: form.authoredBySelf,
            );
        // A marker may already have been asked for: never taken back.
        if (unplaced != null) markerPersistenceAttempted = true;
        linkedArtwork = createdStreetArtArtwork;
        if (left()) return abandoned;
      }

      markerPersistenceAttempted = true;
      final unwritten = createdStreetArtArtwork;
      _unplaced = unwritten == null
          ? null
          : (
              draft: draft,
              coverUrl: coverImageUrl!,
              artwork: unwritten,
              position: snappedPosition,
            );
      final marker = await _markerPersister(
        location: snappedPosition,
        title: form.title,
        description: form.description,
        type: form.markerType,
        category: resolvedCategory,
        artworkId: linkedArtwork?.id,
        modelCID: linkedArtwork?.model3DCID,
        modelURL: linkedArtwork?.model3DURL,
        tags: const <String>[],
        isPublic: form.isPublic,
        isActive: form.isActive,
        requiresProximity: form.requiresProximity,
        activationRadius: form.activationRadius,
        scale: 1.0,
        metadata: <String, dynamic>{
          'snapZoom': currentZoom,
          'gridAnchor': gridCell.anchorKey,
          'gridLevel': gridCell.gridLevel,
          'gridIndices': <String, dynamic>{
            'u': gridCell.uIndex,
            'v': gridCell.vIndex,
          },
          'createdFrom': _source,
          'clientNonce': nonce,
          'subjectType': form.subjectType.name,
          'subjectLabel': form.subjectType.label,
          if (form.subject != null) ...<String, dynamic>{
            'subjectId': form.subject!.id,
            'subjectTitle': form.subject!.title,
            'subjectSubtitle': form.subject!.subtitle,
          },
          if (linkedArtwork != null) ...<String, dynamic>{
            'linkedArtworkId': linkedArtwork.id,
            'linkedArtworkTitle': linkedArtwork.title,
          },
          if (coverImageUrl != null && coverImageUrl.isNotEmpty)
            'coverImageUrl': coverImageUrl,
          if ((form.artistName ?? '').isNotEmpty) 'artistName': form.artistName,
          if ((form.imageAuthor ?? '').isNotEmpty)
            'imageAuthor': form.imageAuthor,
          if ((form.imageLicense ?? '').isNotEmpty)
            'imageLicense': form.imageLicense,
          if ((form.imageAuthor ?? '').isNotEmpty ||
              (form.imageLicense ?? '').isNotEmpty)
            'coverImageAttribution': <String?>[
              if ((form.imageAuthor ?? '').isNotEmpty) form.imageAuthor,
              if ((form.imageLicense ?? '').isNotEmpty) form.imageLicense,
            ].join(' / '),
          if (form.isCommunity) ...<String, dynamic>{
            'isCommunity': true,
            'community': 'community',
          },
          'visibility': form.isPublic ? 'public' : 'private',
          if (form.subject?.metadata != null) ...form.subject!.metadata!,
        },
      );

      if (marker == null) {
        await _rollbackArtworkIfSafe(
          createdStreetArtArtwork,
          markerPersistenceAttempted: markerPersistenceAttempted,
        );
        return const KubusMapMarkerCreationOutcome.failure();
      }

      final persistedStreetArtArtwork = createdStreetArtArtwork;
      // By now the two may be the next account's.
      if (left()) return abandoned;
      _unplaced = null;
      _unanswered = null;
      // A persisted marker may already reference the artwork. From this point
      // onward, no local/provider failure may roll that artwork back.
      createdStreetArtArtwork = null;
      _runLocalSync(
        label: 'marker management',
        action: () => ingestMarker(marker),
      );
      if (persistedStreetArtArtwork != null) {
        _runLocalSync(
          label: 'artwork provider',
          action: () => upsertArtwork(persistedStreetArtArtwork),
        );
      }

      var linked = true;
      if (form.subjectType == MarkerSubjectType.exhibition) {
        final exhibitionId = (form.subject?.id ?? '').trim();
        if (exhibitionId.isNotEmpty) {
          linked = await _writeRelation(
            label: 'exhibition marker',
            action: () => linkExhibitionMarkers(exhibitionId, [marker.id]),
          );
          final linkedArtworkId = (linkedArtwork?.id ?? '').trim();
          if (linkedArtworkId.isNotEmpty && !left()) {
            linked = await _writeRelation(
                  label: 'exhibition artwork',
                  action: () =>
                      linkExhibitionArtworks(exhibitionId, [linkedArtworkId]),
                ) &&
                linked;
          }
        }
      }

      return KubusMapMarkerCreationOutcome.success(
        marker,
        exhibitionLinkFailed: !linked,
      );
    } catch (error) {
      await _rollbackArtworkIfSafe(
        createdStreetArtArtwork,
        markerPersistenceAttempted: markerPersistenceAttempted,
      );
      return KubusMapMarkerCreationOutcome.failure(error);
    }
  }

  Future<void> _rollbackArtworkIfSafe(
    Artwork? artwork, {
    required bool markerPersistenceAttempted,
  }) async {
    if (!KubusMapMarkerCreationHelpers.shouldRollbackStreetArtArtwork(
      artwork: artwork,
      markerPersistenceAttempted: markerPersistenceAttempted,
    )) {
      return;
    }
    await _artworkRollback(artwork, markerPersistenceAttempted: false);
  }

  void _runLocalSync({required String label, required VoidCallback action}) {
    try {
      action();
    } catch (error) {
      AppConfig.debugPrint(
        '$_debugLabel: non-fatal $label update failed: $error',
      );
    }
  }

  /// Whether the link was written. A refusal does not take the marker back.
  Future<bool> _writeRelation({
    required String label,
    required Future<void> Function() action,
  }) async {
    try {
      await action();
      return true;
    } catch (error) {
      AppConfig.debugPrint(
        '$_debugLabel: non-fatal $label link failed: $error',
      );
      return false;
    }
  }
}
