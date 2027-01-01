import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart' as vector;

import 'ar_manager.dart';
import 'ar_placement_controller.dart';
import 'ar_splat_placement.dart';

abstract class SpatialTrackingAdapter {
  Future<bool> initialize();
  Widget buildTrackedView({
    required ValueChanged<Object?> onReady,
    ValueChanged<SpatialTrackingSessionError>? onError,
    bool enableTapRecognizer = true,
    bool enablePlaneDetection = true,
  });
  Future<void> addModel({
    required String modelPath,
    required vector.Vector3 position,
    vector.Vector3? scale,
    double yawRadians = 0,
    String? name,
  });

  /// Creates a stable anchor/content hierarchy for an adjustable placement.
  ///
  /// [anchor] is world space. [localYawRadians] and [localScale] apply only
  /// to the content child. No world position is ever a content transform.
  Future<void> addAnchoredModel({
    required String modelPath,
    required ArPlacementAnchorPose anchor,
    required double localYawRadians,
    required double localScale,
    required String name,
  });

  /// Adds a preflighted Gaussian scan beneath the same adjustable world anchor
  /// used by ordinary model placements.
  Future<void> addAnchoredSplat({
    required String splatPath,
    required String format,
    required ArSplatPlacementMetadata metadata,
    required ArPlacementAnchorPose anchor,
    required double localYawRadians,
    required double localScale,
    required String name,
  });

  /// Replaces the anchor pose and/or adjusts its content child in place.
  ///
  /// Returns false when no anchored node exists. Repositioning supplies an
  /// [anchor]; gestures supply only local values.
  Future<bool> updateAnchoredNode({
    required String name,
    ArPlacementAnchorPose? anchor,
    double? localYawRadians,
    double? localScale,
  });

  /// Removes a node, so a cancelled preview leaves nothing behind.
  Future<void> removeNode(String name);

  Future<Map<String, dynamic>> captureFrame();
  String get platformDescription;
  bool get isReady;
  ValueListenable<bool> get isTracking;

  /// Why tracking is currently degraded, or `null` while tracking is healthy.
  ///
  /// Platform-neutral reason strings so the UI can show one localized
  /// explanation regardless of ARCore or ARKit underneath.
  ValueListenable<String?> get trackingFailureReason;

  /// Hit-tested world poses from a tap on a tracked surface, nearest
  /// first. Empty when the tap missed every tracked surface.
  set onSurfaceTap(void Function(List<ArPlacementAnchorPose> hits)? handler);

  /// Fired when the session first has a usable surface.
  set onSurfaceDetected(void Function()? handler);

  /// A typed, recoverable failure raised while the native session is being
  /// installed, configured, resumed, or torn down.  This is deliberately part
  /// of the adapter contract: a platform view is not allowed to fail silently
  /// behind a cached Flutter widget.
  set onSessionError(ValueChanged<SpatialTrackingSessionError>? handler);

  /// Fired when native scene policy removes a node to meet its memory policy.
  set onNodeRemoved(void Function(String nodeName)? handler);

  /// Tears the AR session down and waits for the camera to be released.
  ///
  /// Awaitable so another camera owner can be started only once this one has
  /// actually let go.
  Future<void> disposeSession();

  /// Suspends/resumes camera and rendering without replacing the platform view.
  Future<void> pauseSession();
  Future<void> resumeSession();

  void dispose();
}

class SpatialTrackingSessionError {
  const SpatialTrackingSessionError({required this.code, this.message});

  final String code;
  final String? message;
}

class PlatformSpatialTrackingAdapter implements SpatialTrackingAdapter {
  PlatformSpatialTrackingAdapter({ARManager? manager})
      : _manager = manager ?? ARManager();

  final ARManager _manager;

  @override
  Future<bool> initialize() => _manager.initialize();

  @override
  Widget buildTrackedView({
    required ValueChanged<Object?> onReady,
    ValueChanged<SpatialTrackingSessionError>? onError,
    bool enableTapRecognizer = true,
    bool enablePlaneDetection = true,
  }) =>
      _manager.createARView(
        onARViewCreated: onReady,
        onArCoreViewFailed: onError == null
            ? null
            : (error) => onError(
                  SpatialTrackingSessionError(
                    code: error.code,
                    message: error.message,
                  ),
                ),
        enableTapRecognizer: enableTapRecognizer,
        enablePlaneDetection: enablePlaneDetection,
      );

  @override
  Future<void> addModel({
    required String modelPath,
    required vector.Vector3 position,
    vector.Vector3? scale,
    double yawRadians = 0,
    String? name,
  }) =>
      _manager.addModel(
        modelPath: modelPath,
        position: position,
        scale: scale,
        yawRadians: yawRadians,
        name: name,
      );

  @override
  Future<void> addAnchoredModel({
    required String modelPath,
    required ArPlacementAnchorPose anchor,
    required double localYawRadians,
    required double localScale,
    required String name,
  }) =>
      _manager.addAnchoredModel(
        modelPath: modelPath,
        anchor: anchor,
        localYawRadians: localYawRadians,
        localScale: localScale,
        name: name,
      );

  @override
  Future<void> addAnchoredSplat({
    required String splatPath,
    required String format,
    required ArSplatPlacementMetadata metadata,
    required ArPlacementAnchorPose anchor,
    required double localYawRadians,
    required double localScale,
    required String name,
  }) =>
      _manager.addAnchoredSplat(
        splatPath: splatPath,
        format: format,
        metadata: metadata,
        anchor: anchor,
        localYawRadians: localYawRadians,
        localScale: localScale,
        name: name,
      );

  @override
  Future<bool> updateAnchoredNode({
    required String name,
    ArPlacementAnchorPose? anchor,
    double? localYawRadians,
    double? localScale,
  }) =>
      _manager.updateAnchoredNode(
        name: name,
        anchor: anchor,
        localYawRadians: localYawRadians,
        localScale: localScale,
      );

  @override
  Future<void> removeNode(String name) => _manager.removeNode(name);

  @override
  Future<Map<String, dynamic>> captureFrame() => _manager.captureSpatialFrame();

  @override
  bool get isReady => _manager.isControllerReady;

  @override
  ValueListenable<bool> get isTracking => _manager.isTracking;

  @override
  ValueListenable<String?> get trackingFailureReason =>
      _manager.trackingFailureReason;

  @override
  set onSurfaceTap(void Function(List<ArPlacementAnchorPose> hits)? handler) {
    if (handler == null) {
      _manager.onPlaneTap = null;
      return;
    }
    _manager.onPlaneTap = (hits) {
      // Nearest first: the native side has already discarded anything outside
      // a tracked plane polygon.
      final sorted = hits.toList()
        ..sort((a, b) => a.distance.compareTo(b.distance));
      handler(sorted
          .map(
            (hit) => ArPlacementAnchorPose(
              position: hit.pose.translation,
              rotation: hit.pose.rotation,
            ),
          )
          .toList(growable: false));
    };
  }

  @override
  set onSurfaceDetected(void Function()? handler) {
    _manager.onSurfaceDetected = handler;
  }

  @override
  set onSessionError(ValueChanged<SpatialTrackingSessionError>? handler) {
    _manager.onSessionError = handler == null
        ? null
        : (error) => handler(
              SpatialTrackingSessionError(
                code: error.code,
                message: error.message,
              ),
            );
  }

  @override
  set onNodeRemoved(void Function(String nodeName)? handler) {
    _manager.onNodeRemoved = handler;
  }

  @override
  String get platformDescription => _manager.platformInfo;

  @override
  Future<void> disposeSession() => _manager.dispose();

  @override
  Future<void> pauseSession() => _manager.pauseSession();

  @override
  Future<void> resumeSession() => _manager.resumeSession();

  @override
  void dispose() => unawaited(_manager.dispose());
}
