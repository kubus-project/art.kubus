// The names of the older plugin stay, so that its callers need no change.
// ignore_for_file: constant_identifier_names
import 'package:flutter/widgets.dart';
import 'package:vector_math/vector_math_64.dart';

class ArCorePose {
  const ArCorePose({required this.translation, required this.rotation});

  final Vector3 translation;
  final Vector4 rotation;

  factory ArCorePose.fromMap(Map<dynamic, dynamic> map) => ArCorePose(
        translation: Vector3.array(
          (map['translation'] as List)
              .map((value) => (value as num).toDouble())
              .toList(growable: false),
        ),
        rotation: Vector4.array(
          (map['rotation'] as List)
              .map((value) => (value as num).toDouble())
              .toList(growable: false),
        ),
      );
}

class ArCoreHitTestResult {
  const ArCoreHitTestResult({required this.distance, required this.pose});

  final double distance;
  final ArCorePose pose;

  factory ArCoreHitTestResult.fromMap(Map<dynamic, dynamic> map) =>
      ArCoreHitTestResult(
        distance: (map['distance'] as num).toDouble(),
        pose:
            ArCorePose.fromMap(Map<dynamic, dynamic>.from(map['pose'] as Map)),
      );
}

enum ArCorePlaneType {
  HORIZONTAL_UPWARD_FACING,
  HORIZONTAL_DOWNWARD_FACING,
  VERTICAL,
}

class ArCorePlane {
  const ArCorePlane({
    required this.extentX,
    required this.extentZ,
    required this.centerPose,
    required this.type,
  });

  final double? extentX;
  final double? extentZ;
  final ArCorePose centerPose;
  final ArCorePlaneType type;

  factory ArCorePlane.fromMap(Map<dynamic, dynamic> map) {
    final typeIndex = map['type'] is int ? map['type'] as int : 0;
    return ArCorePlane(
      extentX: (map['extentX'] as num?)?.toDouble(),
      extentZ: (map['extentZ'] as num?)?.toDouble(),
      centerPose: ArCorePose.fromMap(
          Map<dynamic, dynamic>.from(map['centerPose'] as Map)),
      type: ArCorePlaneType
          .values[typeIndex.clamp(0, ArCorePlaneType.values.length - 1)],
    );
  }
}

class ArCoreTrackingState {
  const ArCoreTrackingState({required this.state, this.failureReason});

  final String state;
  final String? failureReason;
  bool get isTracking => state == 'TRACKING';
}

@immutable
class ArCoreSessionError {
  const ArCoreSessionError({required this.code, required this.message});

  final String code;
  final String message;

  @override
  String toString() => 'ArCoreSessionError($code): $message';
}

class ArCoreInitializationException implements Exception {
  const ArCoreInitializationException(
      {required this.code, required this.message});

  final String code;
  final String message;

  @override
  String toString() => 'ArCoreInitializationException($code): $message';
}

class ArCoreMaterial {
  const ArCoreMaterial({
    required this.color,
    this.metallic = 0,
    this.reflectance = 0,
  });

  final Color color;
  final double metallic;
  final double reflectance;

  Map<String, Object> toMap() => <String, Object>{
        'color': color.toARGB32(),
        'metallic': metallic,
        'reflectance': reflectance,
      };
}

sealed class ArCoreShape {
  const ArCoreShape({required this.materials});

  final List<ArCoreMaterial> materials;
  String get kind;
  Map<String, Object?> shapeMap();

  Map<String, Object?> toMap() => <String, Object?>{
        'kind': kind,
        'materials': materials.map((material) => material.toMap()).toList(),
        ...shapeMap(),
      };
}

class ArCoreSphere extends ArCoreShape {
  const ArCoreSphere({required super.materials, required this.radius});

  final double radius;

  @override
  String get kind => 'sphere';

  @override
  Map<String, Object?> shapeMap() => <String, Object?>{'radius': radius};
}

class ArCoreCube extends ArCoreShape {
  const ArCoreCube({required super.materials, required this.size});

  final Vector3 size;

  @override
  String get kind => 'cube';

  @override
  Map<String, Object?> shapeMap() => <String, Object?>{'size': _vector3(size)};
}

class ArCoreNode {
  ArCoreNode({
    this.shape,
    String? name,
    this.position,
    this.scale,
    this.rotation,
  }) : name = name ?? UniqueKey().toString();

  final ArCoreShape? shape;
  final String name;
  final Vector3? position;
  final Vector3? scale;
  final Vector4? rotation;

  Map<String, Object?> toMap() => <String, Object?>{
        'dartType': runtimeType.toString(),
        if (shape != null) 'shape': shape!.toMap(),
        if (position != null) 'position': _vector3(position!),
        if (scale != null) 'scale': _vector3(scale!),
        if (rotation != null) 'rotation': _vector4(rotation!),
        'name': name,
      };
}

class ArCoreReferenceNode extends ArCoreNode {
  ArCoreReferenceNode({
    super.name,
    this.object3DFileName,
    this.objectUrl,
    super.position,
    super.scale,
    super.rotation,
  });

  final String? object3DFileName;
  final String? objectUrl;

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        ...super.toMap(),
        if (object3DFileName != null) 'object3DFileName': object3DFileName,
        if (objectUrl != null) 'objectUrl': objectUrl,
      };
}

/// A Gaussian scan loaded from an app-cache path by the Android SceneView
/// bridge. The anchor fields remain the same fields used for model nodes.
class ArCoreSplatNode extends ArCoreNode {
  ArCoreSplatNode({
    required super.name,
    required this.splatPath,
    required this.format,
    required this.scaleMetres,
    required this.orientation,
    required this.floorOrigin,
    required this.splatPosition,
    this.recordedScale,
    super.position,
    super.rotation,
  });

  final String splatPath;
  final String format;
  final double scaleMetres;
  final Vector3? recordedScale;
  final Vector3 splatPosition;
  final Vector4 orientation;
  final Vector3 floorOrigin;

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        ...super.toMap(),
        'splatPath': splatPath,
        'splatFormat': format,
        'scaleMetres': scaleMetres,
        if (recordedScale != null) 'recordedScale': _vector3(recordedScale!),
        'splatPosition': _vector3(splatPosition),
        'orientation': _vector4(orientation),
        'floorOrigin': _vector3(floorOrigin),
      };
}

Map<String, double> _vector3(Vector3 value) => <String, double>{
      'x': value.x,
      'y': value.y,
      'z': value.z,
    };

Map<String, double> _vector4(Vector4 value) => <String, double>{
      'x': value.x,
      'y': value.y,
      'z': value.z,
      'w': value.w,
    };
