import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'navigation/kubus_island.dart';
import 'package:latlong2/latlong.dart';

import '../models/art_marker.dart';
import '../models/artwork.dart';
import '../models/map_marker_subject.dart';
import '../utils/map_marker_subject_loader.dart';
import '../services/large_canvas_hold.dart';
import 'map/panels/kubus_marker_form_content.dart';
import '../widgets/common/kubus_account_watch.dart';

class MapMarkerFormResult {
  final String title;
  final String description;
  final String category;
  final ArtMarkerType markerType;
  final MarkerSubjectType subjectType;
  final MarkerSubjectOption? subject;
  final Artwork? linkedArtwork;
  final bool isPublic;
  final bool isCommunity;
  final bool isActive;
  final bool requiresProximity;
  final double activationRadius;
  final LatLng? positionOverride;
  final Uint8List? coverImageBytes;
  final String? coverImageFileName;
  final String? coverImageFileType;

  /// Attribution (shown in the marker info card below the description).
  final String? artistName;
  final String? imageAuthor;
  final String? imageLicense;

  /// The signed-in account declared itself the creator of the street-art work.
  /// A bare flag: the backend resolves the account from the session, and
  /// [artistName] then carries the account's own display name.
  final bool authoredBySelf;

  const MapMarkerFormResult({
    required this.title,
    required this.description,
    required this.category,
    required this.markerType,
    required this.subjectType,
    required this.isPublic,
    required this.isCommunity,
    this.isActive = true,
    this.requiresProximity = true,
    this.activationRadius = 50,
    this.subject,
    this.linkedArtwork,
    this.positionOverride,
    this.coverImageBytes,
    this.coverImageFileName,
    this.coverImageFileType,
    this.artistName,
    this.imageAuthor,
    this.imageLicense,
    this.authoredBySelf = false,
  });
}

/// Takes the browser map canvas only for a phone-sized marker placement route.
VoidCallback? holdLargeCanvasForMarkerPlacement({
  required bool isWeb,
  required double shortestSide,
}) =>
    isWeb && shortestSide < 600 ? LargeCanvasHold.acquire() : null;

class MapMarkerDialog extends StatelessWidget {
  final MarkerSubjectData subjectData;
  final Future<MarkerSubjectData?> Function({bool force}) onRefreshSubjects;
  final LatLng initialPosition;
  final bool allowManualPosition;
  final LatLng? mapCenter;
  final VoidCallback? onUseMapCenter;
  final MarkerSubjectType initialSubjectType;
  final Set<MarkerSubjectType>? allowedSubjectTypes;
  final Set<String> blockedArtworkIds;

  /// Asked before the write. The messenger is the sheet's own: a notice of the
  /// page below would stand behind it.
  final Future<bool> Function(ScaffoldMessengerState)? beforeSubmit;

  /// Writes the place while the sheet still stands, so what was filled in
  /// survives a failed write. The sheet leaves only on true.
  final Future<bool?> Function(MapMarkerFormResult, ScaffoldMessengerState)?
      persist;
  final String? nearbyRecordTitle;
  final VoidCallback? onOpenNearbyRecord;

  const MapMarkerDialog({
    super.key,
    required this.subjectData,
    required this.onRefreshSubjects,
    required this.initialPosition,
    this.allowManualPosition = false,
    this.mapCenter,
    this.onUseMapCenter,
    this.initialSubjectType = MarkerSubjectType.artwork,
    this.allowedSubjectTypes,
    this.blockedArtworkIds = const {},
    this.beforeSubmit,
    this.persist,
    this.nearbyRecordTitle,
    this.onOpenNearbyRecord,
  });

  static Future<MapMarkerFormResult?> show({
    required BuildContext context,
    required MarkerSubjectData subjectData,
    required Future<MarkerSubjectData?> Function({bool force})
        onRefreshSubjects,
    required LatLng initialPosition,
    bool allowManualPosition = false,
    LatLng? mapCenter,
    VoidCallback? onUseMapCenter,
    MarkerSubjectType initialSubjectType = MarkerSubjectType.artwork,
    Set<MarkerSubjectType>? allowedSubjectTypes,
    Set<String> blockedArtworkIds = const {},
    Future<bool> Function(ScaffoldMessengerState)? beforeSubmit,
    Future<bool?> Function(MapMarkerFormResult, ScaffoldMessengerState)?
        persist,
    String? nearbyRecordTitle,
    VoidCallback? onOpenNearbyRecord,
  }) async {
    final releaseLargeCanvas = holdLargeCanvasForMarkerPlacement(
      isWeb: kIsWeb,
      shortestSide: MediaQuery.sizeOf(context).shortestSide,
    );
    try {
      if (releaseLargeCanvas != null) {
        // MapScreen applies the existing hand-over after this frame. Do not
        // mount the placement ArtMapView until that renderer has left.
        await WidgetsBinding.instance.endOfFrame;
        if (!context.mounted) return null;
      }
      return await showAccountModalBottomSheet<MapMarkerFormResult>(
          context: context,
          isScrollControlled: true,
          enableDrag: false,
          isDismissible: false,
          showDragHandle: false,
          elevation: 0,
          shape: const RoundedRectangleBorder(),
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.transparent,
          constraints:
              BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width),
          asPanel: false,
          builder: (context) => MapMarkerDialog(
                subjectData: subjectData,
                onRefreshSubjects: onRefreshSubjects,
                initialPosition: initialPosition,
                allowManualPosition: allowManualPosition,
                mapCenter: mapCenter,
                onUseMapCenter: onUseMapCenter,
                initialSubjectType: initialSubjectType,
                allowedSubjectTypes: allowedSubjectTypes,
                blockedArtworkIds: blockedArtworkIds,
                beforeSubmit: beforeSubmit,
                persist: persist,
                nearbyRecordTitle: nearbyRecordTitle,
                onOpenNearbyRecord: onOpenNearbyRecord,
              ));
    } finally {
      releaseLargeCanvas?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final gap = KubusIslandMetrics.contentClearance(context);
    return Padding(
        padding: EdgeInsets.only(bottom: inset > gap ? inset : gap),
        child: ScaffoldMessenger(
            child: Scaffold(
                backgroundColor: KubusFamilyColors.of(context).ground,
                resizeToAvoidBottomInset: false,
                body: Builder(builder: _form))));
  }

  Widget _form(BuildContext context) => KubusMarkerFormContent(
        subjectData: subjectData,
        onRefreshSubjects: onRefreshSubjects,
        initialPosition: initialPosition,
        allowManualPosition: allowManualPosition,
        mapCenter: mapCenter,
        onUseMapCenter: onUseMapCenter,
        initialSubjectType: initialSubjectType,
        allowedSubjectTypes: allowedSubjectTypes,
        blockedArtworkIds: blockedArtworkIds,
        nearbyRecordTitle: nearbyRecordTitle,
        onOpenNearbyRecord: onOpenNearbyRecord == null
            ? null
            : () {
                onOpenNearbyRecord!();
                Navigator.of(context).pop();
              },
        onSubmit: (result) async {
          final messenger = ScaffoldMessenger.of(context);
          if (beforeSubmit != null && !await beforeSubmit!(messenger)) {
            return;
          }
          if (!context.mounted) return;
          if (persist != null && await persist!(result, messenger) != true) {
            return;
          }
          if (!context.mounted) return;
          // Keep the form disabled until the sheet has left the
          // navigator.
          final route = ModalRoute.of(context);
          Navigator.of(context).pop(result);
          await route?.completed;
        },
        ownsRoute: true,
        onCancel: () => Navigator.of(context).maybePop(),
      );
}
