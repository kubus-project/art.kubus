import 'dart:async';
import 'dart:io';

import 'package:art_kubus/models/spatial_capture_target.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'spatial_test_fixtures.dart';

/// A record can disappear while a continuation of it is held: deleted here, or
/// its files gone. The held session must end cleanly or be saved as new.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory captures;
  late Directory libraryRoot;
  late _SlowStore store;
  late SpatialCaptureProvider capture;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    captures = await Directory.systemTemp.createTemp('kubus_held_capture_');
    libraryRoot = await Directory.systemTemp.createTemp('kubus_held_lib_');
    store = _SlowStore(libraryRoot);
    signInSpatialAccount('account-a', 'wallet-a');
    capture = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: store,
    );
  });

  tearDown(() async {
    signOutSpatialAccount();
    await capture.saved;
    capture.dispose();
    if (await captures.exists()) await captures.delete(recursive: true);
    if (await libraryRoot.exists()) await libraryRoot.delete(recursive: true);
  });

  Future<SpatialLibraryRecord> record() async {
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await pushOrbit(capture, count: 26);
    return capture.finish();
  }

  /// Saved, opened again, a few views added, and left paused.
  Future<SpatialLibraryRecord> held() async {
    final saved = await record();
    expect(await capture.continueCapture(saved), isTrue);
    capture.resume();
    await pushOrbit(capture, count: 3, from: 26);
    capture.pause(SpatialCapturePauseReason.modeChanged);
    return saved;
  }

  Future<void> expectEnded(String id) async {
    expect(capture.state, SpatialCaptureState.idle);
    expect(capture.holdsRecord(id), isFalse);
    expect(capture.finishFailed, isFalse);
    expect(store.heldCaptureIds, isEmpty);
    capture.resume();
    expect(capture.state, SpatialCaptureState.idle);
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-2'),
      capturedBy: 'wallet-a',
    );
    expect(capture.state, SpatialCaptureState.capturing);
    await capture.discard();
  }

  for (final rawOnly in <bool>[false, true]) {
    final what = rawOnly ? 'raw pictures' : 'record';
    test('ending the continuation before deleting the $what leaves nothing',
        () async {
      final saved = await held();
      final id = saved.localSpatialId;
      expect(capture.holdsRecord(id), isTrue);

      await capture.endContinuation(id);
      if (rawOnly) {
        await store.deleteRaw(id);
      } else {
        await store.deleteRecord(id);
      }
      await capture.saved;

      expect(await Directory(saved.sourcePath).exists(), isFalse);
      if (!rawOnly) expect(await store.get(id), isNull);
      await expectEnded(id);
    });
  }

  test('a continuation that is being saved cannot be ended', () async {
    final saved = await held();
    store.gate = Completer<void>();
    final finishing = capture.finish();
    await store.reached.future;

    await expectLater(
      capture.endContinuation(saved.localSpatialId),
      throwsA(isA<SpatialCaptureStillSavingException>()),
    );
    store.gate!.complete();
    expect((await finishing).sampleCount, 29);
  });

  test('an ownerless continuation stays guarded after its account changes',
      () async {
    signOutSpatialAccount();
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
    );
    await pushOrbit(capture, count: 26);
    final saved = await capture.finish();

    signInSpatialAccount('account-a', 'wallet-a');
    expect(await capture.continueCapture(saved), isTrue);
    capture.resume();
    await pushOrbit(capture, count: 3, from: 26);
    capture.pause(SpatialCapturePauseReason.modeChanged);

    store.gate = Completer<void>();
    final finishing = capture.finish();
    await store.reached.future;

    signInSpatialAccount('account-b', 'wallet-b');
    expect(capture.holdsRecord(saved.localSpatialId), isTrue);
    await expectLater(
      capture.endContinuation(saved.localSpatialId),
      throwsA(isA<SpatialCaptureStillSavingException>()),
    );

    store.gate!.complete();
    await finishing;
    expect(capture.holdsRecord(saved.localSpatialId), isFalse);
    await capture.endContinuation(saved.localSpatialId);
    final deleted = await store.deleteRaw(saved.localSpatialId);
    expect(deleted.rawPresent, isFalse);
    expect(await Directory(saved.sourcePath).exists(), isFalse);
  });

  Future<void> loseRecordOnly(String id) async {
    final folder = await store.recordDirectory(id);
    await for (final entry in folder.list()) {
      if (entry is File) await entry.delete();
    }
    expect(await store.get(id), isNull);
  }

  test('record gone, pictures kept: saved as a new recording', () async {
    final saved = await held();
    await loseRecordOnly(saved.localSpatialId);

    expect(
      await capture.checkContinuedRecord(),
      SpatialLostRecord.picturesKept,
    );
    // Said once.
    expect(await capture.checkContinuedRecord(), SpatialLostRecord.none);
    expect(capture.isContinuingExistingCapture, isFalse);
    expect(capture.frameCount, 29);

    final fresh = await capture.finish();
    expect(fresh.localSpatialId, isNot(saved.localSpatialId));
    expect(fresh.sampleCount, 29);
    expect((await store.list()).single.localSpatialId, fresh.localSpatialId);
  });

  test('record gone, pictures kept: after a restart they are offered',
      () async {
    final saved = await held();
    await loseRecordOnly(saved.localSpatialId);
    await capture.checkContinuedRecord();

    final next = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: store,
    );
    addTearDown(next.dispose);
    final offered = await next.findRecoverable(capturedBy: 'wallet-a');
    expect(offered.single.sampleCount, 29);
  });

  test('a new version whose record is gone is not saved into its parent',
      () async {
    final parent = await record();
    final revision = await store.createRevision(
      parent.localSpatialId,
      newLocalSpatialId: 'revision-1',
    );
    expect(await capture.continueCapture(revision), isTrue);
    capture.resume();
    await pushOrbit(capture, count: 3, from: 26);
    capture.pause(SpatialCapturePauseReason.modeChanged);
    await loseRecordOnly('revision-1');

    await capture.checkContinuedRecord();
    final fresh = await capture.finish();
    expect(fresh.localSpatialId, isNot(parent.localSpatialId));
    expect(fresh.sampleCount, 29);
    expect((await store.get(parent.localSpatialId))!.sampleCount, 26);
  });

  for (final whole in <bool>[true, false]) {
    final what = whole ? 'the whole record' : 'only the pictures';
    test('$what gone: the session ends and nothing is written', () async {
      final saved = await held();
      final gone = whole
          ? await store.recordDirectory(saved.localSpatialId)
          : Directory(saved.sourcePath);
      await gone.delete(recursive: true);

      // Finish never writes into what is gone.
      await expectLater(
        capture.finish(),
        throwsA(isA<SpatialRecordGoneException>()),
      );
      expect(await gone.exists(), isFalse);
      expect(
        await capture.checkContinuedRecord(),
        SpatialLostRecord.picturesGone,
      );
      expect(await gone.exists(), isFalse);
      await expectEnded(saved.localSpatialId);
    });
  }

  test('raw pictures deleted under a held continuation: nothing is claimed',
      () async {
    final saved = await held();
    await store.deleteRaw(saved.localSpatialId);

    await expectLater(
      capture.finish(),
      throwsA(isA<SpatialRecordGoneException>()),
    );
    expect((await store.get(saved.localSpatialId))!.rawPresent, isFalse);
    expect(await Directory(p.join(saved.sourcePath)).exists(), isFalse);
  });
}

/// A record store whose save of a continuation can be held open.
class _SlowStore extends SpatialLibraryStore {
  _SlowStore(Directory root) : super(root: root);

  Completer<void>? gate;
  final Completer<void> reached = Completer<void>();

  @override
  Future<SpatialLibraryRecord> applyContinuedCapture(
    String localSpatialId, {
    required int sampleCount,
    required int sourceBytes,
    required bool hasDepth,
    Map<String, dynamic> coverageMetadata = const <String, dynamic>{},
    Map<String, dynamic> qualityMetadata = const <String, dynamic>{},
  }) async {
    if (gate != null) {
      reached.complete();
      await gate!.future;
    }
    return super.applyContinuedCapture(
      localSpatialId,
      sampleCount: sampleCount,
      sourceBytes: sourceBytes,
      hasDepth: hasDepth,
      coverageMetadata: coverageMetadata,
      qualityMetadata: qualityMetadata,
    );
  }
}
