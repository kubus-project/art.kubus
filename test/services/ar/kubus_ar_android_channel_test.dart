import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kubus_ar_android/kubus_ar_android.dart';
import 'package:vector_math/vector_math_64.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('kubus_ar_android_17');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'captureSpatialFrame') {
        return <String, Object?>{
          'rgb': Uint8List.fromList(<int>[1, 2, 3]),
          'timestampNanos': 4,
          'poseTranslation': <double>[1, 2, 3],
          'poseRotation': <double>[0, 0, 0, 1],
          'poseMatrix': List<double>.filled(16, 0),
          'intrinsics': <String, Object?>{
            'width': 2,
            'height': 1,
            'fx': 10,
            'fy': 11,
            'cx': 1,
            'cy': 0.5,
            'matrix': List<double>.filled(9, 0),
          },
          'depthAvailable': false,
        };
      }
      if (call.method == 'updateAnchoredNode') return true;
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('sends each app-used session method with its complete argument map',
      () async {
    final controller = ArCoreController(
      id: 17,
      enableTapRecognizer: true,
      enablePlaneRenderer: true,
      enableUpdateListener: true,
      debug: false,
    );

    await controller.initialize();
    await controller.addArCoreNode(
      ArCoreNode(
        shape: ArCoreSphere(
          materials: <ArCoreMaterial>[
            ArCoreMaterial(color: const Color(0xFF224466), reflectance: 0.5),
          ],
          radius: 0.2,
        ),
        position: Vector3(0, 0.5, 0),
        name: 'sphere',
      ),
    );
    await controller.addArCoreNodeWithAnchor(
      ArCoreReferenceNode(
        name: 'placed',
        objectUrl: 'https://assets.example/model.glb',
        position: Vector3(1, 2, 3),
        rotation: Vector4(0, 0, 0, 1),
      ),
      localYawRadians: 0.75,
      localScale: 1.25,
    );
    await controller.addArCoreNodeWithAnchor(
      ArCoreSplatNode(
        name: 'scan',
        splatPath: '/cache/scan.spz',
        format: 'spz',
        scaleMetres: 1.2,
        recordedScale: Vector3(1, 1, 1),
        splatPosition: Vector3(0, 0, 0),
        orientation: Vector4(0, 0, 0, 1),
        floorOrigin: Vector3(0, 1, 0),
      ),
      localYawRadians: 0.25,
      localScale: 1.5,
    );
    expect(
      await controller.updateAnchoredNode(
        nodeName: 'placed',
        anchorPosition: Vector3(4, 5, 6),
        anchorRotation: Vector4(0, 1, 0, 0),
        localYawRadians: 1.5,
        localScale: 2,
      ),
      isTrue,
    );
    await controller.removeNode(nodeName: 'placed');
    await controller.removeNode(nodeName: 'placement-preview-scan');
    final frame = await controller.captureSpatialFrame();
    expect(frame['timestampNanos'], 4);
    expect(frame['poseTranslation'], <double>[1, 2, 3]);
    await controller.pause();
    await controller.resume();
    await controller.dispose();

    expect(calls.map((call) => call.method), <String>[
      'init',
      'addArCoreNode',
      'addArCoreNodeWithAnchor',
      'addArCoreNodeWithAnchor',
      'updateAnchoredNode',
      'removeARCoreNode',
      'removeARCoreNode',
      'captureSpatialFrame',
      'pause',
      'resume',
      'dispose',
    ]);
    expect(calls[0].arguments, <String, Object?>{
      'enableTapRecognizer': true,
      'enablePlaneRenderer': true,
      'enableUpdateListener': true,
    });
    expect(calls[1].arguments, <String, Object?>{
      'dartType': 'ArCoreNode',
      'name': 'sphere',
      'position': <String, double>{'x': 0, 'y': 0.5, 'z': 0},
      'shape': <String, Object?>{
        'kind': 'sphere',
        'materials': <Map<String, Object>>[
          <String, Object>{
            'color': 0xFF224466,
            'metallic': 0,
            'reflectance': 0.5
          },
        ],
        'radius': 0.2,
      },
    });
    expect(calls[2].arguments, <String, Object?>{
      'dartType': 'ArCoreReferenceNode',
      'name': 'placed',
      'objectUrl': 'https://assets.example/model.glb',
      'position': <String, double>{'x': 1, 'y': 2, 'z': 3},
      'rotation': <String, double>{'x': 0, 'y': 0, 'z': 0, 'w': 1},
      'localYawRadians': 0.75,
      'localScale': 1.25,
    });
    expect(calls[3].arguments, <String, Object?>{
      'dartType': 'ArCoreSplatNode',
      'name': 'scan',
      'splatPath': '/cache/scan.spz',
      'splatFormat': 'spz',
      'scaleMetres': 1.2,
      'recordedScale': <String, double>{'x': 1, 'y': 1, 'z': 1},
      'splatPosition': <String, double>{'x': 0, 'y': 0, 'z': 0},
      'orientation': <String, double>{'x': 0, 'y': 0, 'z': 0, 'w': 1},
      'floorOrigin': <String, double>{'x': 0, 'y': 1, 'z': 0},
      'localYawRadians': 0.25,
      'localScale': 1.5,
    });
    expect(calls[4].arguments, <String, Object?>{
      'name': 'placed',
      'anchorPosition': <String, double>{'x': 4, 'y': 5, 'z': 6},
      'anchorRotation': <String, double>{'x': 0, 'y': 1, 'z': 0, 'w': 0},
      'localYawRadians': 1.5,
      'localScale': 2.0,
    });
    expect(calls[5].arguments, <String, Object?>{'nodeName': 'placed'});
    expect(calls[6].arguments,
        <String, Object?>{'nodeName': 'placement-preview-scan'});
    expect(calls[7].arguments, isNull);
    expect(calls[8].arguments, isNull);
    expect(calls[9].arguments, isNull);
    expect(calls[10].arguments, isNull);
  });

  test('delivers plane, tracking, and session-error event arguments', () async {
    final controller = ArCoreController(id: 17, debug: false);
    final tapEvents = <List<ArCoreHitTestResult>>[];
    final detectedPlanes = <ArCorePlane>[];
    final tracking = <ArCoreTrackingState>[];
    final errors = <ArCoreSessionError>[];
    final removedNodes = <String>[];
    controller.onPlaneTap = tapEvents.add;
    controller.onPlaneDetected = detectedPlanes.add;
    controller.onTrackingStateChanged = tracking.add;
    controller.onSessionError = errors.add;
    controller.onNodeRemoved = removedNodes.add;

    await _sendNativeEvent(messenger, channel, 'onPlaneTap', <Object?>[
      <String, Object?>{
        'distance': 2.5,
        'pose': <String, Object?>{
          'translation': <double>[1, 2, 3],
          'rotation': <double>[0, 0, 0, 1],
        },
      },
    ]);
    await _sendNativeEvent(
        messenger, channel, 'onPlaneDetected', <String, Object?>{
      'type': 0,
      'extentX': 3.5,
      'extentZ': 4.5,
      'centerPose': <String, Object?>{
        'translation': <double>[4, 5, 6],
        'rotation': <double>[0, 1, 0, 0],
      },
    });
    await _sendNativeEvent(
        messenger, channel, 'onTrackingStateChanged', <String, Object?>{
      'state': 'PAUSED',
      'failureReason': 'INSUFFICIENT_LIGHT',
    });
    await _sendNativeEvent(
        messenger, channel, 'onSessionError', <String, Object?>{
      'code': 'camera_unavailable',
      'message': 'The camera is currently unavailable.',
    });
    await _sendNativeEvent(
        messenger, channel, 'onNodeRemoved', <String, Object?>{
      'nodeName': 'placement-preview-scan',
    });

    expect(tapEvents.single.single.distance, 2.5);
    expect(tapEvents.single.single.pose.translation, Vector3(1, 2, 3));
    expect(detectedPlanes.single.extentX, 3.5);
    expect(detectedPlanes.single.centerPose.translation, Vector3(4, 5, 6));
    expect(tracking.single.state, 'PAUSED');
    expect(tracking.single.failureReason, 'INSUFFICIENT_LIGHT');
    expect(errors.single.code, 'camera_unavailable');
    expect(errors.single.message, 'The camera is currently unavailable.');
    expect(removedNodes, <String>['placement-preview-scan']);

    await controller.dispose();
  });
}

Future<void> _sendNativeEvent(
  TestDefaultBinaryMessenger messenger,
  MethodChannel channel,
  String method,
  Object? arguments,
) async {
  final completer = Completer<void>();
  messenger.handlePlatformMessage(
    channel.name,
    channel.codec.encodeMethodCall(MethodCall(method, arguments)),
    (_) => completer.complete(),
  );
  await completer.future;
}
