import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../models/map_marker_subject.dart';
import '../../../utils/map_marker_subject_loader.dart';
import '../../map_marker_dialog.dart';
import '../../map_overlay_blocker.dart';
import 'kubus_marker_form_content.dart';

class KubusCreateMarkerPanel extends StatelessWidget {
  const KubusCreateMarkerPanel({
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
    this.nearbyRecordTitle,
    this.onOpenNearbyRecord,
    required this.onSubmit,
    required this.onCancel,
    this.leave,
  });

  final MarkerSubjectData subjectData;
  final Future<MarkerSubjectData?> Function({bool force}) onRefreshSubjects;
  final LatLng initialPosition;
  final bool allowManualPosition;
  final LatLng? mapCenter;
  final VoidCallback? onUseMapCenter;
  final MarkerSubjectType initialSubjectType;
  final Set<MarkerSubjectType>? allowedSubjectTypes;
  final Set<String> blockedArtworkIds;
  final String? nearbyRecordTitle;
  final VoidCallback? onOpenNearbyRecord;
  final Future<void> Function(MapMarkerFormResult) onSubmit;
  final VoidCallback onCancel;
  final MarkerFormLeave? leave;

  @override
  Widget build(BuildContext context) {
    return MapOverlayBlocker(
      child: KubusMarkerFormContent(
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
        onOpenNearbyRecord: onOpenNearbyRecord,
        onSubmit: onSubmit,
        onCancel: onCancel,
        leave: leave,
      ),
    );
  }
}
