import 'dart:async';
import 'dart:math' as math;

import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/services/ar_placement_controller.dart';
import 'package:art_kubus/services/ar_placement_preview.dart';
import 'package:art_kubus/services/ar_splat_placement.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/spatial_content_proxy.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vector;

import '../support/fake_spatial_tracking_adapter.dart';

class _HeldProxy implements SpatialContentProxy {
  bool closed = false;

  @override
  Uri get uri => Uri.parse('http://127.0.0.1:1234/test/spatial');

  @override
  Future<void> close() async => closed = true;
}

void main() {
  late FakeSpatialTrackingAdapter tracking;
  late ArPlacementController placement;
  late ArPlacementPreview preview;
  late List<Object> errors;

  setUp(() {
    tracking = FakeSpatialTrackingAdapter(
      initialState: FakeArSessionState.tracking,
    );
    placement = ArPlacementController();
    errors = <Object>[];
    preview = ArPlacementPreview(
      tracking: tracking,
      // Resolution is a no-op here: content routing is exercised elsewhere.
      resolveModel: (raw) async => 'file:///resolved/$raw',
      onError: (_, error) => errors.add(error),
    );
  });

  tearDown(() {
    preview.dispose();
    placement.dispose();
  });

  ArPlacementAnchorPose pose(
    vector.Vector3 position, [
    vector.Vector4? rotation,
  ]) =>
      ArPlacementAnchorPose(
        position: position,
        rotation: rotation ?? vector.Vector4(0, 0, 0, 1),
      );

  /// Brings the controller to a previewed placement at [position].
  Future<void> place(vector.Vector3 position) async {
    placement.selectArtwork(artworkId: 'art-1', modelPath: 'model.glb');
    placement.setTracking(true);
    placement.setSurfaceAvailable(true);
    placement.applyHitTest(pose(position));
    await preview.sync(placement);
  }

  SpatialVariant scan(String cid) => SpatialVariant(
        role: 'spatial_preview',
        cid: cid,
        sizeBytes: 1024,
        mimeType: 'application/octet-stream',
        format: 'splat',
        storageClass: 'ipfs',
      );

  void placeScan(String artworkId, SpatialVariant variant) {
    placement.selectSplat(
      artworkId: artworkId,
      variant: variant,
      metadata: const ArSplatPlacementMetadata(),
    );
    placement.setTracking(true);
    placement.setSurfaceAvailable(true);
    placement.applyHitTest(pose(vector.Vector3(0, 0, -1)));
  }

  void placeModel(String artworkId, String path) {
    placement.selectArtwork(artworkId: artworkId, modelPath: path);
    placement.setTracking(true);
    placement.setSurfaceAvailable(true);
    placement.applyHitTest(pose(vector.Vector3(0, 0, -1)));
  }

  group('a preview is rendered before confirmation', () {
    test('selecting an artwork alone adds nothing to the scene', () async {
      placement.selectArtwork(artworkId: 'art-1', modelPath: 'model.glb');
      placement.setTracking(true);
      placement.setSurfaceAvailable(true);
      await preview.sync(placement);

      expect(tracking.nodes, isEmpty,
          reason: 'choosing an artwork is not placing it');
      expect(preview.hasPreview, isFalse);
    });

    test('the first hit test puts a visible node at the chosen pose', () async {
      await place(vector.Vector3(1, 0, -2));

      expect(placement.state, ArPlacementState.placed);
      expect(
        placement.state,
        isNot(ArPlacementState.confirmed),
        reason: 'the model is in the scene while the user is still deciding',
      );
      expect(tracking.nodes, hasLength(1));

      final node = tracking.nodes.values.single;
      expect(node.name, ArPlacementPreview.nodeNameFor('art-1'));
      expect(node.position.x, 1);
      expect(node.position.z, -2);
      expect(node.modelPath, 'file:///resolved/model.glb');
      expect(preview.hasPreview, isTrue);
    });
  });

  group('adjustments reach the platform node', () {
    test('rotation is applied to the scene node, not just Dart state',
        () async {
      await place(vector.Vector3(0, 0, -1));
      expect(tracking.nodes.values.single.yawRadians, 0);

      placement.rotateBy(math.pi / 2);
      await preview.sync(placement);

      expect(placement.transform!.localYawRadians, closeTo(math.pi / 2, 1e-9));
      expect(
        tracking.nodes.values.single.yawRadians,
        closeTo(math.pi / 2, 1e-9),
        reason: 'Rotate must change what the user can see',
      );
      expect(
          tracking.calls,
          contains('updateAnchoredNode:'
              '${ArPlacementPreview.nodeNameFor('art-1')}'
              '(anchor:false,yaw:true,scale:false)'));
    });

    test('scale is applied to the scene node', () async {
      await place(vector.Vector3(0, 0, -1));
      expect(tracking.nodes.values.single.scale, 1.0);

      placement.scaleBy(2.0);
      await preview.sync(placement);

      expect(placement.transform!.localScale, closeTo(2.0, 1e-9));
      expect(tracking.nodes.values.single.scale, closeTo(2.0, 1e-9));
      expect(
        tracking.calls.last,
        'updateAnchoredNode:${ArPlacementPreview.nodeNameFor('art-1')}'
        '(anchor:false,yaw:false,scale:true)',
        reason: 'pinch changes only content scale; it never replaces anchor P',
      );
    });

    test('scale stays inside the controller bounds all the way to the node',
        () async {
      await place(vector.Vector3(0, 0, -1));

      placement.scaleBy(100);
      await preview.sync(placement);

      expect(placement.transform!.localScale, placement.maxScale);
      expect(tracking.nodes.values.single.scale, placement.maxScale);
    });

    test('repositioning moves the existing node rather than adding another',
        () async {
      await place(vector.Vector3(0, 0, -1));
      final nodeName = tracking.nodes.keys.single;

      final moved = placement.repositionTo(pose(vector.Vector3(3, 0.5, -4)));
      await preview.sync(placement);

      expect(moved, isTrue);
      expect(tracking.nodes, hasLength(1),
          reason: 'reposition must not leave the old node behind');
      expect(tracking.nodes.keys.single, nodeName);
      final node = tracking.nodes.values.single;
      expect(node.position.x, 3);
      expect(node.position.y, 0.5);
      expect(node.position.z, -4);
      expect(
        tracking.calls.last,
        'updateAnchoredNode:$nodeName(anchor:true,yaw:false,scale:false)',
        reason: 'reposition explicitly replaces the anchor, not a child offset',
      );
    });

    test('rotation and scale survive a reposition', () async {
      await place(vector.Vector3(0, 0, -1));
      placement.rotateBy(math.pi / 4);
      placement.scaleBy(1.5);
      await preview.sync(placement);

      placement.repositionTo(pose(vector.Vector3(2, 0, -2)));
      await preview.sync(placement);

      final node = tracking.nodes.values.single;
      expect(node.yawRadians, closeTo(math.pi / 4, 1e-9));
      expect(node.scale, closeTo(1.5, 1e-9));
      expect(node.position.x, 2);
    });

    test('the doubled-translation regression cannot be reintroduced', () async {
      await place(vector.Vector3(1, 0, -2));
      placement.scaleBy(2);
      await preview.sync(placement);
      placement.rotateBy(math.pi / 3);
      await preview.sync(placement);

      final node = tracking.nodes.values.single;
      expect(node.position, vector.Vector3(1, 0, -2));
      expect(node.scale, 2);
      expect(node.yawRadians, closeTo(math.pi / 3, 1e-9));
      expect(node.position, isNot(vector.Vector3(2, 0, -4)));
    });
  });

  group('the scene never keeps an orphan', () {
    test('cancelling removes the preview node', () async {
      await place(vector.Vector3(0, 0, -1));
      expect(tracking.nodes, hasLength(1));

      placement.cancelPlacement();
      await preview.sync(placement);

      expect(tracking.nodes, isEmpty);
      expect(preview.hasPreview, isFalse);
      expect(
          tracking.calls,
          contains('removeNode:'
              '${ArPlacementPreview.nodeNameFor('art-1')}'));
    });

    test('clear() removes the preview node', () async {
      await place(vector.Vector3(0, 0, -1));

      await preview.clear();

      expect(tracking.nodes, isEmpty);
      expect(preview.hasPreview, isFalse);
    });

    test('choosing a different artwork replaces the node', () async {
      await place(vector.Vector3(0, 0, -1));

      placement.selectArtwork(artworkId: 'art-2', modelPath: 'other.glb');
      placement.applyHitTest(pose(vector.Vector3(1, 0, -1)));
      await preview.sync(placement);

      expect(tracking.nodes, hasLength(1));
      expect(
        tracking.nodes.keys.single,
        ArPlacementPreview.nodeNameFor('art-2'),
      );
    });

    test('committing hands the node over without removing it', () async {
      await place(vector.Vector3(0, 0, -1));
      final nodeName = tracking.nodes.keys.single;

      final committed = await preview.commit();

      expect(committed, nodeName);
      expect(preview.hasPreview, isFalse);
      expect(
        tracking.nodes,
        hasLength(1),
        reason: 'the previewed node becomes the placed node; nothing blinks',
      );
    });

    test(
      'confirming after a commit does not rebuild a second node',
      () async {
        // The screen commits the preview and then marks the placement
        // confirmed, which notifies listeners and syncs again. Without a guard
        // that second sync sees "no preview node but a transform exists" and
        // adds another node with the same name, on top of the placed artwork.
        await place(vector.Vector3(0, 0, -1));
        await preview.commit();
        final addsBeforeConfirm =
            tracking.calls.where((c) => c.startsWith('addModel:')).length;

        placement.confirm();
        await preview.sync(placement);

        expect(placement.state, ArPlacementState.confirmed);
        expect(
          tracking.calls.where((c) => c.startsWith('addModel:')).length,
          addsBeforeConfirm,
          reason: 'a confirmed placement is owned by the scene, not the '
              'preview, so no second node is created',
        );
        expect(preview.hasPreview, isFalse);
      },
    );
  });

  group('overtaken placement work stays silent and out of the scene', () {
    test('a scan resolved after a newer scan is never added', () async {
      final oldFile = Completer<String>();
      final oldResolveStarted = Completer<void>();
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (raw) async => raw,
        resolveSplat: (variant) {
          if (variant.cid == 'scan-a') {
            oldResolveStarted.complete();
            return oldFile.future;
          }
          return Future<String>.value('path-${variant.cid}');
        },
        onError: (_, error) => errors.add(error),
      );
      placeScan('art-a', scan('scan-a'));
      final first = preview.sync(placement);
      await oldResolveStarted.future;

      placeScan('art-b', scan('scan-b'));
      final second = preview.sync(placement);
      oldFile.complete('/cache/scan-a.splat');
      await Future.wait<void>([first, second]);

      expect(
        tracking.calls.where((call) => call.startsWith('addAnchoredSplat:')),
        <String>['addAnchoredSplat:placement-preview-art-b:splat'],
      );
      expect(tracking.nodes.keys, <String>['placement-preview-art-b']);
      expect(errors, isEmpty);
    });

    test('choosing another work ends the fetch of the scan before it',
        () async {
      final oldFile = Completer<String>();
      final oldResolveStarted = Completer<void>();
      var cancelled = 0;
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (raw) async => raw,
        resolveSplat: (variant) {
          if (variant.cid == 'scan-a') {
            oldResolveStarted.complete();
            return oldFile.future;
          }
          return Future<String>.value('path-${variant.cid}');
        },
        cancelSplat: () {
          cancelled++;
          oldFile.completeError(const ArSplatLoadCancelled());
        },
        onError: (_, error) => errors.add(error),
      );
      placeScan('art-a', scan('scan-a'));
      final first = preview.sync(placement);
      await oldResolveStarted.future;
      // The same choice asked for again keeps its fetch.
      final again = preview.sync(placement);
      expect(cancelled, 0);

      placeScan('art-b', scan('scan-b'));
      final second = preview.sync(placement);
      await Future.wait<void>([first, again, second])
          .timeout(const Duration(seconds: 5));

      expect(cancelled, 1);
      expect(tracking.nodes.keys, <String>['placement-preview-art-b']);
      expect(errors, isEmpty);
      // Nothing is being fetched now, so a new choice cancels nothing.
      placement.reset();
      await preview.sync(placement);
      expect(cancelled, 1);
    });

    test('the same scan tapped again right after Cancel reports no failure',
        () async {
      final firstFile = Completer<String>();
      final started = Completer<void>();
      var asked = 0;
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (raw) async => raw,
        resolveSplat: (variant) {
          asked++;
          if (asked == 1) {
            started.complete();
            return firstFile.future;
          }
          return Future<String>.value('path-${variant.cid}');
        },
        cancelSplat: () {},
        onError: (_, error) => errors.add(error),
      );
      placeScan('art-a', scan('scan-a'));
      final first = preview.sync(placement);
      await started.future;

      placement.reset();
      final cancelled = preview.sync(placement);
      placeScan('art-a', scan('scan-a'));
      final again = preview.sync(placement);
      // The old fetch says that it was ended only now.
      firstFile.completeError(const ArSplatLoadCancelled());
      await Future.wait<void>([first, cancelled, again])
          .timeout(const Duration(seconds: 5));

      expect(errors, isEmpty);
      expect(asked, 2);
      expect(tracking.nodes.keys, <String>['placement-preview-art-a']);
    });

    test('a scan overtaken during native add is removed after add returns',
        () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextSplatAdd = nativeAdd;
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (raw) async => raw,
        resolveSplat: (_) async {
          if (!addStarted.isCompleted) addStarted.complete();
          return '/cache/scan-a.splat';
        },
        onError: (_, error) => errors.add(error),
      );
      placeScan('art-a', scan('scan-a'));
      final first = preview.sync(placement);
      await addStarted.future;
      await Future<void>.delayed(Duration.zero);

      placeScan('art-b', scan('scan-b'));
      final second = preview.sync(placement);
      nativeAdd.complete();
      await Future.wait<void>([first, second]);

      expect(tracking.nodes.keys, <String>['placement-preview-art-b']);
      expect(
        tracking.calls,
        contains('removeNode:placement-preview-art-a'),
      );
      expect(errors, isEmpty);
    });

    test(
        'an overtaken model lookup error does not report or replace the new work',
        () async {
      final oldFile = Completer<String>();
      final oldResolveStarted = Completer<void>();
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (raw) {
          if (raw == 'old.glb') {
            oldResolveStarted.complete();
            return oldFile.future;
          }
          return Future<String>.value('/models/$raw');
        },
        onError: (_, error) => errors.add(error),
      );
      placement.selectArtwork(artworkId: 'art-a', modelPath: 'old.glb');
      placement.setTracking(true);
      placement.setSurfaceAvailable(true);
      placement.applyHitTest(pose(vector.Vector3(0, 0, -1)));
      final first = preview.sync(placement);
      await oldResolveStarted.future;

      placement.selectArtwork(artworkId: 'art-b', modelPath: 'new.glb');
      placement.applyHitTest(pose(vector.Vector3(1, 0, -1)));
      final second = preview.sync(placement);
      oldFile.completeError(StateError('old model no longer available'));
      await Future.wait<void>([first, second]);

      expect(tracking.nodes.keys, <String>['placement-preview-art-b']);
      expect(tracking.nodes.values.single.modelPath, '/models/new.glb');
      expect(errors, isEmpty);
    });

    test('a model overtaken during native add is removed after add returns',
        () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (raw) async => '/models/$raw',
        onError: (_, error) => errors.add(error),
      );
      placement.selectArtwork(artworkId: 'art-a', modelPath: 'old.glb');
      placement.setTracking(true);
      placement.setSurfaceAvailable(true);
      placement.applyHitTest(pose(vector.Vector3(0, 0, -1)));
      final first = preview.sync(placement);
      await addStarted.future;

      placement.selectArtwork(artworkId: 'art-b', modelPath: 'new.glb');
      placement.applyHitTest(pose(vector.Vector3(1, 0, -1)));
      final second = preview.sync(placement);
      nativeAdd.complete();
      await Future.wait<void>([first, second]);

      expect(tracking.nodes.keys, <String>['placement-preview-art-b']);
      expect(tracking.calls, contains('removeNode:placement-preview-art-a'));
      expect(errors, isEmpty);
    });
  });

  group('model preview load lifecycle', () {
    test('a failed model load leaves no node and reports onError', () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      placeModel('art-model-fail', 'failed.glb');

      final adding = preview.sync(placement);
      await addStarted.future;
      nativeAdd.completeError(
        PlatformException(
          code: 'model_load_failed',
          message: 'The model could not be loaded.',
          details: <String, String>{'type': 'load'},
        ),
      );
      await adding;

      expect(errors, hasLength(1));
      expect(errors.single, isA<PlatformException>());
      expect(preview.nodeName, isNull);
      expect(tracking.nodes, isEmpty);
    });

    test('Cancel removes a pending model without waiting for its load',
        () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      placeModel('art-model-cancel', 'cancel.glb');

      final adding = preview.sync(placement);
      await addStarted.future;
      placement.reset();
      var cancelledSyncFinished = false;
      final cancelling = preview.sync(placement).then((_) {
        cancelledSyncFinished = true;
      });
      await Future<void>.delayed(Duration.zero);

      try {
        expect(cancelledSyncFinished, isTrue);
        expect(
          tracking.calls,
          contains('removeNode:placement-preview-art-model-cancel'),
        );
      } finally {
        if (!nativeAdd.isCompleted) {
          nativeAdd.completeError(
            PlatformException(
              code: 'model_load_failed',
              message: 'The model could not be loaded.',
              details: <String, String>{'type': 'cancelled'},
            ),
          );
        }
      }
      await Future.wait<void>([adding, cancelling]);

      expect(errors, isEmpty);
      expect(preview.nodeName, isNull);
      expect(tracking.nodes, isEmpty);
    });

    test('another work starts while the previous model is loading', () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      placeModel('art-model-old', 'old.glb');

      final first = preview.sync(placement);
      await addStarted.future;
      placeModel('art-model-new', 'new.glb');
      final second = preview.sync(placement);
      var secondFinished = false;
      second.then((_) => secondFinished = true);
      await Future<void>.delayed(Duration.zero);

      try {
        expect(secondFinished, isTrue);
        expect(
            tracking.nodes.keys, <String>['placement-preview-art-model-new']);
      } finally {
        if (!nativeAdd.isCompleted) {
          nativeAdd.completeError(
            PlatformException(
              code: 'model_load_failed',
              message: 'The model could not be loaded.',
              details: <String, String>{'type': 'cancelled'},
            ),
          );
        }
      }
      await Future.wait<void>([first, second]);

      expect(errors, isEmpty);
      expect(tracking.nodes.keys, <String>['placement-preview-art-model-new']);
    });

    test('the same work can start again before its cancelled add replies',
        () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      placeModel('art-model-again', 'again.glb');

      final first = preview.sync(placement);
      await addStarted.future;
      placement.reset();
      final cancelling = preview.sync(placement);
      placeModel('art-model-again', 'again.glb');
      final second = preview.sync(placement);

      nativeAdd.completeError(
        PlatformException(
          code: 'model_load_failed',
          message: 'The model could not be loaded.',
          details: <String, String>{'type': 'cancelled'},
        ),
      );
      await Future.wait<void>([first, cancelling, second]);

      expect(errors, isEmpty);
      expect(
        tracking.nodes.keys,
        <String>['placement-preview-art-model-again'],
      );
    });

    test('confirming never waits for a model nobody wants any more', () async {
      final address = Completer<String>();
      final loading = <(String, bool)>[];
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (raw) => address.future,
        onPreviewLoading: (_, artworkId, busy) =>
            loading.add((artworkId, busy)),
        onError: (_, error) => errors.add(error),
      );
      placeModel('art-model-slow', 'slow.glb');
      final first = preview.sync(placement);
      await Future<void>.delayed(Duration.zero);

      placement.reset();
      await preview.sync(placement).timeout(const Duration(seconds: 1));
      await first.timeout(const Duration(seconds: 1));
      expect(loading, <(String, bool)>[
        ('art-model-slow', true),
        ('art-model-slow', false),
      ]);
      expect(
        await preview.commit().timeout(const Duration(seconds: 1)),
        isNull,
      );

      address.complete('/models/slow.glb');
      await Future<void>.delayed(Duration.zero);
      expect(tracking.nodes, isEmpty);
      expect(loading, hasLength(2));
      expect(errors, isEmpty);
    });

    test('two choices during one slow address lookup add one node only',
        () async {
      final address = Completer<String>();
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (raw) =>
            raw == 'slow.glb' ? address.future : Future.value('/models/$raw'),
        onError: (_, error) => errors.add(error),
      );
      placeModel('art-model-slow', 'slow.glb');
      final first = preview.sync(placement);
      placeModel('art-model-b', 'b.glb');
      final second = preview.sync(placement);
      placement.applyHitTest(pose(vector.Vector3(2, 0, -1)));
      final third = preview.sync(placement);
      address.complete('/models/slow.glb');
      await Future.wait<void>([first, second, third]);

      expect(
        tracking.calls.where((call) => call.startsWith('addAnchoredModel')),
        hasLength(1),
      );
      expect(tracking.nodes.keys, <String>['placement-preview-art-model-b']);
      expect(tracking.nodes.values.single.position.x, 2);
      expect(errors, isEmpty);
    });

    test('a pose chosen while the model loads is the one it ends at', () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      placeModel('art-model-moved', 'moved.glb');
      final first = preview.sync(placement);
      await addStarted.future;

      placement.applyHitTest(pose(vector.Vector3(3, 0, -4)));
      final second = preview.sync(placement);
      nativeAdd.complete();
      await Future.wait<void>([first, second]);

      final node = tracking.nodes.values.single;
      expect(node.position.x, 3);
      expect(node.position.z, -4);
      placement.confirm();
      expect(await preview.commit(), 'placement-preview-art-model-moved');
    });

    test('a late first load never takes away the same work placed again',
        () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      placeModel('art-model-twice', 'twice.glb');
      final first = preview.sync(placement);
      await addStarted.future;
      placement.reset();
      await preview.sync(placement);
      placeModel('art-model-twice', 'twice.glb');
      await preview.sync(placement);
      nativeAdd.complete();
      await first;
      await Future<void>.delayed(Duration.zero);

      expect(
        tracking.nodes.keys,
        <String>['placement-preview-art-model-twice'],
      );
      expect(preview.nodeName, 'placement-preview-art-model-twice');
    });

    test('clearing while a model loads leaves nothing behind', () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      placeModel('art-model-clear', 'clear.glb');
      final first = preview.sync(placement);
      await addStarted.future;
      placement.applyHitTest(pose(vector.Vector3(1, 0, -1)));
      final second = preview.sync(placement);

      await preview.clear().timeout(const Duration(seconds: 1));
      nativeAdd.complete();
      await Future.wait<void>([first, second]);
      await Future<void>.delayed(Duration.zero);

      expect(tracking.nodes, isEmpty);
      expect(preview.nodeName, isNull);
      expect(errors, isEmpty);
    });

    test('confirm after a failed model load cannot promote a missing node',
        () async {
      final nativeAdd = Completer<void>();
      final addStarted = Completer<void>();
      tracking.holdNextModelAdd = nativeAdd;
      tracking.modelAddStarted = addStarted;
      placeModel('art-model-confirm', 'confirm.glb');

      final adding = preview.sync(placement);
      await addStarted.future;
      nativeAdd.completeError(
        PlatformException(
          code: 'model_load_failed',
          message: 'The model could not be loaded.',
          details: <String, String>{'type': 'load'},
        ),
      );
      await adding;
      placement.confirm();
      final committed = await preview.commit();

      expect(committed, isNull);
      expect(preview.nodeName, isNull);
      expect(tracking.nodes, isEmpty);
    });
  });

  test('commit waits for a pending splat add and promotes exactly that node',
      () async {
    final nativeAdd = Completer<void>();
    final addStarted = Completer<void>();
    tracking.holdNextSplatAdd = nativeAdd;
    preview.dispose();
    preview = ArPlacementPreview(
      tracking: tracking,
      resolveModel: (raw) async => raw,
      resolveSplat: (_) async {
        addStarted.complete();
        return '/cache/scan-commit.splat';
      },
      onError: (_, error) => errors.add(error),
    );
    placeScan('art-commit', scan('scan-commit'));
    final syncing = preview.sync(placement);
    await addStarted.future;
    await Future<void>.delayed(Duration.zero);

    var committed = false;
    final commit = preview.commit().then((name) {
      committed = true;
      return name;
    });
    await Future<void>.delayed(Duration.zero);
    expect(committed, isFalse);

    nativeAdd.complete();
    await syncing;
    expect(await commit, 'placement-preview-art-commit');
    expect(
      tracking.calls.where((call) => call.startsWith('addAnchoredSplat:')),
      <String>['addAnchoredSplat:placement-preview-art-commit:splat'],
    );
    expect(tracking.nodes.keys, <String>['placement-preview-art-commit']);
  });

  group('tracking loss', () {
    test('the preview is preserved while tracking is lost', () async {
      await place(vector.Vector3(0, 0, -1));

      placement.setTracking(false);
      await preview.sync(placement);

      expect(placement.hasPlacement, isTrue);
      expect(placement.isRecoveringTracking, isTrue);
      expect(placement.canAdjust, isFalse,
          reason:
              'moving an anchor the session cannot localize is meaningless');
      expect(placement.canConfirm, isFalse);
      expect(tracking.nodes, hasLength(1),
          reason: 'the node stays; only the operations are disabled');
    });

    test('adjustment resumes when tracking returns', () async {
      await place(vector.Vector3(0, 0, -1));
      placement.setTracking(false);
      await preview.sync(placement);

      placement.setTracking(true);
      await preview.sync(placement);

      expect(placement.canAdjust, isTrue);
      expect(placement.canConfirm, isTrue);

      placement.scaleBy(1.5);
      await preview.sync(placement);
      expect(tracking.nodes.values.single.scale, closeTo(1.5, 1e-9));
    });
  });

  group('failures are reported, not thrown at the user', () {
    test('an unresolvable model surfaces through the error hook', () async {
      preview.dispose();
      preview = ArPlacementPreview(
        tracking: tracking,
        resolveModel: (_) async => throw StateError('no content route'),
        onError: (_, error) => errors.add(error),
      );

      await place(vector.Vector3(0, 0, -1));

      expect(errors, hasLength(1));
      expect(tracking.nodes, isEmpty);
      expect(preview.hasPreview, isFalse);
    });

    test(
      'a rejected scan reaches the existing page-viewer fallback hook',
      () async {
        preview.dispose();
        preview = ArPlacementPreview(
          tracking: tracking,
          resolveModel: (raw) async => raw,
          resolveSplat: (_) async => throw const ArSplatLoadLimitException(),
          onError: (_, error) => errors.add(error),
        );
        final variant = SpatialVariant(
          role: 'spatial_preview',
          cid: 'scan-cid',
          sizeBytes: ArSplatPlacementRules.maxBytes + 1,
          mimeType: 'application/octet-stream',
          format: 'splat',
          storageClass: 'ipfs',
        );
        placement.selectSplat(
          artworkId: 'art-1',
          variant: variant,
          metadata: const ArSplatPlacementMetadata(),
        );
        placement.setTracking(true);
        placement.setSurfaceAvailable(true);
        placement.applyHitTest(pose(vector.Vector3(0, 0, -1)));

        await preview.sync(placement);

        expect(errors.single, isA<ArSplatLoadLimitException>());
        expect(tracking.nodes, isEmpty);
        expect(preview.hasPreview, isFalse);
      },
    );
  });

  test('a missing native node is rebuilt from anchor and local transform',
      () async {
    await place(vector.Vector3(1, 0, -2));
    placement.scaleBy(1.5);
    placement.rotateBy(math.pi / 4);
    await preview.sync(placement);
    tracking.nodes.clear();

    await preview.sync(placement);

    final rebuilt = tracking.nodes.values.single;
    expect(rebuilt.position, vector.Vector3(1, 0, -2));
    expect(rebuilt.scale, 1.5);
    expect(rebuilt.yawRadians, closeTo(math.pi / 4, 1e-9));
  });

  test('leaving during route resolution never starts a proxy or places a node',
      () async {
    final candidates = Completer<List<KubusContentCandidate>>();
    var alive = true;
    var starts = 0;
    preview.dispose();
    preview = ArPlacementPreview(
      tracking: tracking,
      resolveModel: (_) => resolveArPlacementAsset(
        resolveCandidates: () => candidates.future,
        startProxy: (_) async {
          starts++;
          return _HeldProxy();
        },
        isAlive: () => alive,
        retainProxy: (_) {},
      ),
      onError: (_, error) => errors.add(error),
    );
    placement.selectArtwork(artworkId: 'art-1', modelPath: 'model.glb');
    placement.setTracking(true);
    placement.setSurfaceAvailable(true);
    placement.applyHitTest(pose(vector.Vector3(0, 0, -1)));
    final syncing = preview.sync(placement);
    await Future<void>.delayed(Duration.zero);

    alive = false;
    preview.dispose();
    candidates.complete([
      KubusContentCandidate(
        uri: Uri.parse('https://content.example.test'),
        source: 'test',
      ),
    ]);
    await syncing;

    expect(starts, 0);
    expect(tracking.nodes, isEmpty);
  });

  test('leaving during proxy startup closes it before placement', () async {
    final proxyStarted = Completer<void>();
    final startResult = Completer<SpatialContentProxy>();
    final proxy = _HeldProxy();
    var alive = true;
    preview.dispose();
    preview = ArPlacementPreview(
      tracking: tracking,
      resolveModel: (_) => resolveArPlacementAsset(
        resolveCandidates: () async => <KubusContentCandidate>[
          KubusContentCandidate(
            uri: Uri.parse('https://content.example.test'),
            source: 'test',
          ),
        ],
        startProxy: (_) {
          proxyStarted.complete();
          return startResult.future;
        },
        isAlive: () => alive,
        retainProxy: (_) {},
      ),
      onError: (_, error) => errors.add(error),
    );
    placement.selectArtwork(artworkId: 'art-1', modelPath: 'model.glb');
    placement.setTracking(true);
    placement.setSurfaceAvailable(true);
    placement.applyHitTest(pose(vector.Vector3(0, 0, -1)));
    final syncing = preview.sync(placement);
    await proxyStarted.future;

    alive = false;
    preview.dispose();
    startResult.complete(proxy);
    await syncing;

    expect(proxy.closed, isTrue);
    expect(tracking.nodes, isEmpty);
  });
}
