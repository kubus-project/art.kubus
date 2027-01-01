import 'dart:math' as math;

import '../models/kubus_node_models.dart';
import 'spatial_web_delivery.dart';

class ArSplatPlacementRules {
  const ArSplatPlacementRules._();

  /// Matches the phone viewer's 50 MiB confirmation threshold. The camera
  /// refuses larger files because SceneView must decode and retain the cloud.
  static const int maxBytes = SpatialWebDelivery.mobileConfirmBytes;

  /// SplatNode keeps decoded arrays and several sort/render buffers. At its
  /// documented 128 bytes per point, this leaves about 50 MiB for that node.
  static const int maxPoints = 400000;

  static SpatialVariant? preferredVariant(
    ArtworkSpatialHistory? history, {
    required bool isAndroid,
    required bool isWeb,
    required bool hasModel,
  }) {
    if (!isAndroid || isWeb || hasModel || history == null) return null;
    final current =
        history.history.where((capture) => capture.isCurrent).firstOrNull;
    if (current == null) return null;
    return preferredContentVariant(current.content, constrained: true);
  }

  static SpatialVariant? preferredContentVariant(
    SpatialContent content, {
    required bool constrained,
  }) {
    if (content.unpublished || content.type != 'gaussianSplat') return null;
    final readable = content.variants
        .where(SpatialWebDelivery.isViewable)
        .where(isSupportedVariant)
        .toList();
    // Archive is an explicit choice in the spatial viewer. The AR picker has
    // no tier chooser, so it only follows the viewer's automatic tiers.
    for (final role in SpatialWebDelivery.defaultRoles(
      constrained: constrained,
    )) {
      final selected =
          readable.where((variant) => variant.role == role).firstOrNull;
      if (selected != null) return selected;
    }
    return null;
  }

  static bool isSupportedVariant(SpatialVariant variant) {
    final type = SpatialWebDelivery.fileTypeOf(variant);
    return const <String>{'splat', 'spz', 'ply'}.contains(type);
  }

  static String? formatOf(SpatialVariant variant) {
    final type = SpatialWebDelivery.fileTypeOf(variant);
    return const <String>{'splat', 'spz', 'ply'}.contains(type) ? type : null;
  }

  static bool acceptsByteCounts({
    required int? declaredBytes,
    required int receivedBytes,
  }) =>
      (declaredBytes == null || declaredBytes <= maxBytes) &&
      receivedBytes >= 0 &&
      receivedBytes <= maxBytes;

  static bool acceptsPointCount(int points) =>
      points > 0 && points <= maxPoints;
}

class ArSplatLoadCancelled implements Exception {
  const ArSplatLoadCancelled();
}

class ArSplatLoadLimitException implements Exception {
  const ArSplatLoadLimitException();
}

/// Local framing for a scan. A server scale/orientation is kept when present;
/// otherwise the node fits the subject to 1.2 metres and rests its Y-down
/// capture origin on the room floor.
class ArSplatPlacementMetadata {
  const ArSplatPlacementMetadata({
    this.scaleMetres = defaultScaleMetres,
    this.recordedScale,
    this.position = const <double>[0, 0, 0],
    this.orientation = const <double>[1, 0, 0, 0],
    this.floorOrigin = const <double>[0, 1, 0],
  });

  static const double defaultScaleMetres = 1.2;

  final double scaleMetres;
  final List<double>? recordedScale;
  final List<double> position;
  final List<double> orientation;
  final List<double> floorOrigin;

  factory ArSplatPlacementMetadata.fromViewerTransform(
    Map<String, dynamic>? raw,
  ) {
    if (raw == null) return const ArSplatPlacementMetadata();
    var transform = raw;
    final matrix = raw['matrix'];
    if (matrix is List) {
      final decomposed = SpatialWebDelivery.decomposePlacementMatrix(matrix);
      if (decomposed != null) transform = decomposed;
    }

    List<double>? vector(Object? value, int length) {
      if (value is! List || value.length != length) return null;
      if (!value.every((item) => item is num && item.isFinite)) return null;
      return value
          .map((item) => (item as num).toDouble())
          .toList(growable: false);
    }

    final position =
        vector(transform['position'], 3) ?? const <double>[0, 0, 0];
    final floor = vector(raw['floorOrigin'], 3) ??
        vector(raw['centerOrigin'], 3) ??
        vector(transform['floorOrigin'], 3) ??
        vector(transform['centerOrigin'], 3) ??
        const <double>[0, 1, 0];
    final rawScale = transform['scale'];
    final recordedScale = rawScale is num && rawScale.isFinite && rawScale > 0
        ? <double>[
            rawScale.toDouble(),
            rawScale.toDouble(),
            rawScale.toDouble()
          ]
        : vector(rawScale, 3);
    final scaleMetres = transform['scaleMetres'] is num &&
            (transform['scaleMetres'] as num).isFinite &&
            (transform['scaleMetres'] as num) > 0
        ? (transform['scaleMetres'] as num).toDouble()
        : defaultScaleMetres;
    List<double>? eulerXyzQuaternion(List<double>? radians) {
      if (radians == null) return null;
      final halfX = radians[0] / 2;
      final halfY = radians[1] / 2;
      final halfZ = radians[2] / 2;
      final sinX = math.sin(halfX);
      final cosX = math.cos(halfX);
      final sinY = math.sin(halfY);
      final cosY = math.cos(halfY);
      final sinZ = math.sin(halfZ);
      final cosZ = math.cos(halfZ);
      return <double>[
        sinX * cosY * cosZ - cosX * sinY * sinZ,
        cosX * sinY * cosZ + sinX * cosY * sinZ,
        cosX * cosY * sinZ - sinX * sinY * cosZ,
        cosX * cosY * cosZ + sinX * sinY * sinZ,
      ];
    }

    final rawRotation = transform['rotation'];
    final orientation = vector(transform['orientation'], 4) ??
        vector(rawRotation, 4) ??
        eulerXyzQuaternion(vector(rawRotation, 3)) ??
        // SceneView's Y-down convention turns the file upright around its
        // bottom origin. A recorded quaternion or Euler rotation above wins.
        const <double>[1, 0, 0, 0];
    return ArSplatPlacementMetadata(
      scaleMetres: scaleMetres,
      recordedScale: recordedScale,
      position: position,
      orientation: orientation,
      floorOrigin: floor,
    );
  }
}
