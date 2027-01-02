import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vector_math/vector_math_64.dart';

import 'ar_models.dart';

typedef ArCoreHitResultHandler = void Function(List<ArCoreHitTestResult> hits);
typedef ArCorePlaneHandler = void Function(ArCorePlane plane);
typedef ArCoreTrackingStateHandler = void Function(ArCoreTrackingState state);
typedef ArCoreSessionErrorHandler = void Function(ArCoreSessionError error);
typedef ArCoreNodeRemovedHandler = void Function(String nodeName);

enum ArCoreControllerLifecycle {
  created,
  initializing,
  ready,
  error,
  disposing,
  disposed,
}

class ArCoreController {
  static Future<ArCoreController> create({
    required int id,
    bool? enableTapRecognizer,
    bool? enablePlaneRenderer,
    bool? enableUpdateListener,
    bool? debug = false,
  }) async {
    final controller = ArCoreController(
      id: id,
      enableTapRecognizer: enableTapRecognizer,
      enablePlaneRenderer: enablePlaneRenderer,
      enableUpdateListener: enableUpdateListener,
      debug: debug,
    );
    await controller.initialize();
    return controller;
  }

  ArCoreController({
    required this.id,
    this.enableTapRecognizer,
    this.enablePlaneRenderer,
    this.enableUpdateListener,
    this.debug = false,
  }) : _channel = MethodChannel('kubus_ar_android_$id') {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  final int id;
  final bool? enableTapRecognizer;
  final bool? enablePlaneRenderer;
  final bool? enableUpdateListener;
  final bool? debug;
  final MethodChannel _channel;

  ArCoreHitResultHandler? onPlaneTap;
  ArCorePlaneHandler? onPlaneDetected;
  ArCoreTrackingStateHandler? onTrackingStateChanged;
  ArCoreSessionErrorHandler? onSessionError;
  ArCoreNodeRemovedHandler? onNodeRemoved;
  String trackingState = '';

  ArCoreControllerLifecycle _lifecycle = ArCoreControllerLifecycle.created;
  Future<void>? _initialization;
  Future<void>? _disposal;

  ArCoreControllerLifecycle get lifecycle => _lifecycle;
  bool get isReady => _lifecycle == ArCoreControllerLifecycle.ready;
  bool get isDisposed =>
      _lifecycle == ArCoreControllerLifecycle.disposing ||
      _lifecycle == ArCoreControllerLifecycle.disposed;

  Future<void> initialize() {
    if (isDisposed) {
      throw StateError('ARCore controller cannot initialize after disposal.');
    }
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    _lifecycle = ArCoreControllerLifecycle.initializing;
    try {
      await _channel.invokeMethod<void>('init', <String, Object?>{
        'enableTapRecognizer': enableTapRecognizer,
        'enablePlaneRenderer': enablePlaneRenderer,
        'enableUpdateListener': enableUpdateListener,
      });
      if (!isDisposed) _lifecycle = ArCoreControllerLifecycle.ready;
    } on PlatformException catch (error, stack) {
      _lifecycle = ArCoreControllerLifecycle.error;
      Error.throwWithStackTrace(
        ArCoreInitializationException(
          code: error.code,
          message: error.message ?? 'The AR camera could not start.',
        ),
        stack,
      );
    } on MissingPluginException catch (error, stack) {
      _lifecycle = ArCoreControllerLifecycle.error;
      Error.throwWithStackTrace(
        ArCoreInitializationException(
          code: 'missing_plugin',
          message: error.message ?? 'The AR camera is unavailable.',
        ),
        stack,
      );
    }
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (isDisposed) return null;
    switch (call.method) {
      case 'onPlaneTap':
        final values = (call.arguments as List<dynamic>)
            .map((value) => ArCoreHitTestResult.fromMap(
                  Map<dynamic, dynamic>.from(value as Map),
                ))
            .toList(growable: false);
        onPlaneTap?.call(values);
      case 'onPlaneDetected':
        if (enableUpdateListener ?? true) {
          onPlaneDetected?.call(
            ArCorePlane.fromMap(
              Map<dynamic, dynamic>.from(call.arguments as Map),
            ),
          );
        }
      case 'onTrackingStateChanged':
        final values = Map<dynamic, dynamic>.from(call.arguments as Map);
        trackingState = values['state']?.toString() ?? 'STOPPED';
        onTrackingStateChanged?.call(
          ArCoreTrackingState(
            state: trackingState,
            failureReason: values['failureReason']?.toString(),
          ),
        );
      case 'onSessionError':
        final values = Map<dynamic, dynamic>.from(call.arguments as Map);
        onSessionError?.call(
          ArCoreSessionError(
            code: values['code']?.toString() ?? 'arcore_session_unavailable',
            message: values['message']?.toString() ?? 'The AR camera stopped.',
          ),
        );
      case 'onNodeRemoved':
        final values = Map<dynamic, dynamic>.from(call.arguments as Map);
        final nodeName = values['nodeName'];
        if (nodeName is String && nodeName.isNotEmpty) {
          onNodeRemoved?.call(nodeName);
        }
      default:
        if (debug ?? false) debugPrint('Unknown AR event ${call.method}');
    }
    return null;
  }

  Future<void> addArCoreNode(ArCoreNode node, {String? parentNodeName}) =>
      _channel.invokeMethod<void>('addArCoreNode', <String, Object?>{
        ...node.toMap(),
        if (parentNodeName != null) 'parentNodeName': parentNodeName,
      });

  Future<void> addArCoreNodeWithAnchor(
    ArCoreNode node, {
    String? parentNodeName,
    double localYawRadians = 0,
    double localScale = 1,
  }) =>
      _channel.invokeMethod<void>('addArCoreNodeWithAnchor', <String, Object?>{
        ...node.toMap(),
        if (parentNodeName != null) 'parentNodeName': parentNodeName,
        'localYawRadians': localYawRadians,
        'localScale': localScale,
      });

  Future<bool> updateAnchoredNode({
    required String nodeName,
    Vector3? anchorPosition,
    Vector4? anchorRotation,
    double? localYawRadians,
    double? localScale,
  }) async {
    if (isDisposed) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'updateAnchoredNode',
            <String, Object?>{
              'name': nodeName,
              if (anchorPosition != null)
                'anchorPosition': <String, double>{
                  'x': anchorPosition.x,
                  'y': anchorPosition.y,
                  'z': anchorPosition.z,
                },
              if (anchorRotation != null)
                'anchorRotation': <String, double>{
                  'x': anchorRotation.x,
                  'y': anchorRotation.y,
                  'z': anchorRotation.z,
                  'w': anchorRotation.w,
                },
              if (localYawRadians != null) 'localYawRadians': localYawRadians,
              if (localScale != null) 'localScale': localScale,
            },
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> removeNode({required String nodeName}) =>
      _channel.invokeMethod<void>(
        'removeARCoreNode',
        <String, Object?>{'nodeName': nodeName},
      );

  Future<Map<String, dynamic>> captureSpatialFrame() async {
    final value = await _channel.invokeMapMethod<String, dynamic>(
      'captureSpatialFrame',
    );
    if (value == null) {
      throw StateError('ARCore did not return a spatial frame.');
    }
    return value;
  }

  Future<void> pause() => _invokeBestEffort('pause');
  Future<void> resume() => _invokeBestEffort('resume');

  Future<void> _invokeBestEffort(String method) async {
    if (isDisposed) return;
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // The platform view was already detached.
    } on PlatformException catch (error) {
      if (debug ?? false) debugPrint('AR $method failed: ${error.code}');
    }
  }

  Future<void> dispose() => _disposal ??= _dispose();

  Future<void> _dispose() async {
    _lifecycle = ArCoreControllerLifecycle.disposing;
    trackingState = '';
    onPlaneTap = null;
    onPlaneDetected = null;
    onTrackingStateChanged = null;
    onSessionError = null;
    onNodeRemoved = null;
    try {
      await _channel.invokeMethod<void>('dispose');
    } catch (_) {
      // Teardown is idempotent and can race platform-view removal.
    }
    _channel.setMethodCallHandler(null);
    _lifecycle = ArCoreControllerLifecycle.disposed;
  }
}
