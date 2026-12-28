import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:art_kubus/models/spatial_capture_target.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/services/spatial_capture_policy.dart';
import 'package:art_kubus/services/spatial_capture_store.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'spatial_test_fixtures.dart';

/// The path from the first view to the finished record, when the app is left,
/// closed or runs out of luck on the way.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory captures;
  late Directory libraryRoot;
  late SpatialLibraryStore store;
  late DateTime time;
  final recorders = <SpatialCaptureProvider>[];
  final libraries = <SpatialLibraryProvider>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    captures = await Directory.systemTemp.createTemp('kubus_resume_capture_');
    libraryRoot = await Directory.systemTemp.createTemp('kubus_resume_lib_');
    store = SpatialLibraryStore(root: libraryRoot);
    time = DateTime.utc(2026, 12, 23, 10);
    signInSpatialAccount('account-a', 'wallet-a');
  });

  tearDown(() async {
    for (final library in libraries) {
      library.dispose();
    }
    libraries.clear();
    signOutSpatialAccount();
    for (final capture in recorders) {
      await capture.saved;
      capture.dispose();
    }
    recorders.clear();
    if (await captures.exists()) await captures.delete(recursive: true);
    if (await libraryRoot.exists()) await libraryRoot.delete(recursive: true);
  });

  SpatialCaptureProvider recorder({SpatialLibraryStore? library}) {
    final capture = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: library ?? store,
      clock: () => time,
    );
    recorders.add(capture);
    return capture;
  }

  Future<SpatialCaptureProvider> recording({
    SpatialLibraryStore? library,
    int count = 26,
  }) async {
    final capture = recorder(library: library);
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await pushOrbit(capture, count: count);
    return capture;
  }

  Future<SpatialSampleOutcome> offer(SpatialCaptureProvider capture, int at) =>
      capture.offerFrame(orbitFrame(at), isTracking: true);

  void later(Duration duration) => time = time.add(duration);

  group('the six minutes count the sitting', () {
    test('a capture resumed an hour later takes views and keeps its date',
        () async {
      final started = time;
      await recording(count: 10);
      later(const Duration(hours: 1));

      final next = recorder();
      final offered =
          (await next.findRecoverable(capturedBy: 'wallet-a')).single;
      expect(await next.resumeInterrupted(offered), isTrue);
      next.resume();
      expect(await offer(next, 10), SpatialSampleOutcome.accepted);
      await pushOrbit(next, count: 15, from: 11);
      expect((await next.finish()).capturedAt, started);
    });

    test('a record continued an hour later takes views and keeps its date',
        () async {
      final started = time;
      final capture = await recording();
      final record = await capture.finish();
      later(const Duration(hours: 1));

      expect(await capture.continueCapture(record), isTrue);
      capture.resume();
      expect(await offer(capture, 26), SpatialSampleOutcome.accepted);
      final after = await capture.finish();
      expect(after.capturedAt, started);
      expect(after.sampleCount, 27);
      final source = await SpatialCaptureStore.open(
        Directory(after.sourcePath),
      );
      expect(source!.startedAt, started);
    });

    test('a pause inside a sitting does not use up the time', () async {
      final capture = await recording(count: 4);
      later(const Duration(minutes: 3));
      capture.pause(SpatialCapturePauseReason.appBackgrounded);
      later(const Duration(hours: 1));
      capture.resume();
      later(const Duration(minutes: 2));
      expect(await offer(capture, 4), SpatialSampleOutcome.accepted);
      // Six minutes of recording in this sitting are now over.
      later(const Duration(minutes: 1));
      expect(
        await offer(capture, 5),
        SpatialSampleOutcome.durationLimitReached,
      );
    });

    test('resuming after the sitting\'s time ran out starts a new one',
        () async {
      final capture = await recording(count: 4);
      later(const Duration(minutes: 7));
      expect(
        await offer(capture, 4),
        SpatialSampleOutcome.durationLimitReached,
      );
      capture.resume();
      expect(await offer(capture, 5), SpatialSampleOutcome.accepted);
    });

    test('taking up the capture still held starts a new sitting', () async {
      final capture = await recording(count: 4);
      final offered =
          (await capture.findRecoverable(capturedBy: 'wallet-a')).single;
      later(const Duration(minutes: 7));
      await offer(capture, 4);
      expect(await capture.resumeInterrupted(offered), isTrue);
      capture.resume();
      expect(await offer(capture, 5), SpatialSampleOutcome.accepted);
    });
  });

  group('going on with a recording that is still running', () {
    test('Resume capture from the recovery offer gives it paused', () async {
      final capture = await recording(count: 4);
      final offered =
          (await capture.findRecoverable(capturedBy: 'wallet-a')).single;
      expect(await capture.resumeInterrupted(offered), isTrue);
      expect(capture.state, SpatialCaptureState.paused);
      expect(capture.frameCount, 4);
    });

    test(
        'a valid manifest with an unindexed picture can be offered and resumed',
        () async {
      final interrupted = await recording(count: 4);
      final directory = (await _directories(captures)).single;
      final index = File('${directory.path}/frames.jsonl');
      await File('${directory.path}/frames.json').writeAsString(
        '{"frames":[{"rgbPath":"rgb/00000.jpg"}]}',
      );
      expect(await index.exists(), isTrue);
      await index.delete();
      recorders.remove(interrupted);
      interrupted.dispose();

      final resumed = recorder();
      final offered = await resumed.findRecoverable(capturedBy: 'wallet-a');

      expect(offered, hasLength(1));
      expect(offered.single.sampleCount, 4);
      expect(await resumed.resumeInterrupted(offered.single), isTrue);
      expect(resumed.frameCount, 4);
      expect(
        await File('${directory.path}/frames.jsonl').readAsLines(),
        hasLength(4),
      );
    });

    test('an unindexed picture can resume after indexed pictures disappear',
        () async {
      final interrupted = await recording(count: 4);
      final directory = (await _directories(captures)).single;
      for (var index = 0; index < 4; index++) {
        await File(
          '${directory.path}/rgb/${index.toString().padLeft(5, '0')}.jpg',
        ).delete();
      }
      await File('${directory.path}/rgb/00004.jpg').writeAsBytes(<int>[1]);
      recorders.remove(interrupted);
      interrupted.dispose();

      final resumed = recorder();
      final offered = await resumed.findRecoverable(capturedBy: 'wallet-a');

      expect(offered, hasLength(1));
      expect(offered.single.sampleCount, 1);
      expect(await resumed.resumeInterrupted(offered.single), isTrue);
      expect(resumed.frameCount, 1);
    });

    test('Continue capture gives it paused', () async {
      final capture = await recording();
      final first = await capture.finish();
      expect(await capture.continueCapture(first), isTrue);
      capture.resume();
      expect(await capture.continueCapture(first), isTrue);
      expect(capture.state, SpatialCaptureState.paused);
    });
  });

  test('Continue capture keeps a picture the index does not name yet',
      () async {
    final record = await (await recording()).finish();
    // As a kill between the picture and its index entry leaves it.
    final unnamed = File('${record.sourcePath}/rgb/00026.jpg');
    await unnamed.writeAsBytes(<int>[9, 8, 7]);

    final capture = recorder();
    expect(await capture.continueCapture(record), isTrue);
    expect(capture.frameCount, 27);
    capture.resume();
    expect(await offer(capture, 27), SpatialSampleOutcome.accepted);

    expect(await unnamed.readAsBytes(), <int>[9, 8, 7]);
    expect(await File('${record.sourcePath}/rgb/00027.jpg').exists(), isTrue);
  });

  group('a missing continued record', () {
    test('later views survive when the first picture is gone', () async {
      final capture = await recording();
      final record = await capture.finish();
      expect(await capture.continueCapture(record), isTrue);

      final recordFolder = await store.recordDirectory(record.localSpatialId);
      await File('${recordFolder.path}/record.json').delete();
      await File('${record.sourcePath}/rgb/00000.jpg').delete();

      expect(
        await capture.checkContinuedRecord(),
        SpatialLostRecord.picturesKept,
      );
      expect(capture.frameCount, 25);

      final folders = await _directories(captures);
      expect(folders, hasLength(1));
      final source = await SpatialCaptureStore.open(folders.single);
      expect(source!.sampleCount, 25);
      expect(source.samples.map((sample) => sample.rgbPath),
          isNot(contains('rgb/00000.jpg')));
    });

    test(
        'Save as new rebuilds its manifest after the move despite a directory obstacle',
        () async {
      final capture = await recording();
      final record = await capture.finish();
      expect(await capture.continueCapture(record), isTrue);

      final recordFolder = await store.recordDirectory(record.localSpatialId);
      await File('${recordFolder.path}/record.json').delete();
      final manifestPath = File('${record.sourcePath}/metadata.json');
      await manifestPath.delete();
      await Directory(manifestPath.path).create();

      time = time.add(const Duration(minutes: 1));
      expect(
        await capture.checkContinuedRecord(),
        SpatialLostRecord.picturesKept,
      );
      final folders = await _directories(captures);
      expect(folders, hasLength(1));
      final movedManifest = File('${folders.single.path}/metadata.json');
      expect(await movedManifest.exists(), isTrue);
      expect(await Directory(movedManifest.path).exists(), isFalse);
      await movedManifest.delete();
      await Directory(movedManifest.path).create();
      expect(await Directory(movedManifest.path).exists(), isTrue);

      capture.resume();
      final saved = await capture.finish();
      expect(saved.localSpatialId, isNot(record.localSpatialId));
      expect(saved.sampleCount, record.sampleCount);
      expect(await Directory(saved.sourcePath).exists(), isTrue);
      expect(await Directory(folders.single.path).exists(), isFalse);
      final source =
          await SpatialCaptureStore.open(Directory(saved.sourcePath));
      expect(source!.sampleCount, saved.sampleCount);
    });
  });

  test(
      'Begin holds its id through manifest creation and ignores a second Start',
      () async {
    final manifestStarted = Completer<void>();
    final allowManifest = Completer<void>();
    final pendingId = 'capture-${time.microsecondsSinceEpoch}';
    var manifestWrites = 0;
    SpatialCaptureStore.beforeAnyAtomicRenameForTesting =
        (captureId, relativePath) async {
      if (captureId != pendingId || relativePath != 'metadata.json') return;
      manifestWrites++;
      if (manifestWrites == 1) {
        manifestStarted.complete();
        await allowManifest.future;
      }
    };
    addTearDown(
      () => SpatialCaptureStore.beforeAnyAtomicRenameForTesting = null,
    );

    final capture = recorder();
    final beginning = capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await manifestStarted.future;

    expect(store.heldCaptureIds, contains(pendingId));
    expect(await capture.findRecoverable(capturedBy: 'wallet-a'), isEmpty);
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-2'),
      capturedBy: 'wallet-a',
    );
    expect(manifestWrites, 1);

    allowManifest.complete();
    await beginning;
    expect(manifestWrites, 1);
    expect(capture.state, SpatialCaptureState.capturing);
    final folders = await _directories(captures);
    expect(folders, hasLength(1));
    final opened = await SpatialCaptureStore.open(folders.single);
    expect(opened?.artworkId, 'art-1');
  });

  group('the way on from a paused capture', () {
    /// Stopped by a view ceiling of [ceiling], after being taken up from disk
    /// when [resumed].
    Future<SpatialCaptureProvider> atCeiling(
      int ceiling, {
      required bool resumed,
    }) async {
      final policy = SpatialCapturePolicy(
        minSampleInterval: Duration.zero,
        maxAcceptedSamples: ceiling,
      );
      SpatialCaptureProvider make() {
        final capture = SpatialCaptureProvider(
          policy: policy,
          storageRoot: captures,
          libraryStore: store,
        );
        recorders.add(capture);
        return capture;
      }

      var capture = make();
      await capture.begin(
        target: const SpatialCaptureTarget(artworkId: 'art-1'),
        capturedBy: 'wallet-a',
      );
      await pushOrbit(capture, count: ceiling);
      if (resumed) {
        await capture.reset();
        capture = make();
        final offered =
            (await capture.findRecoverable(capturedBy: 'wallet-a')).single;
        await capture.resumeInterrupted(offered);
        capture.resume();
      }
      await offer(capture, ceiling);
      expect(capture.pauseReason, SpatialCapturePauseReason.limitReached);
      return capture;
    }

    test('a resumed capture that is full and too thin is kept, not discarded',
        () async {
      final capture = await atCeiling(4, resumed: true);
      expect(capture.pausedAction, SpatialPausedAction.startNew);
    });

    test('a full capture that covers enough offers Finish', () async {
      for (final resumed in <bool>[false, true]) {
        final capture = await atCeiling(26, resumed: resumed);
        expect(capture.pausedAction, SpatialPausedAction.finish);
        await capture.reset();
        await captures.delete(recursive: true);
        await captures.create();
      }
    });

    test('a new capture that is full and too thin starts over', () async {
      final capture = await atCeiling(4, resumed: false);
      expect(capture.pausedAction, SpatialPausedAction.discardAndRestart);
    });

    test('a sitting that ran out of time offers to go on', () async {
      final capture = await recording(count: 4);
      later(const Duration(minutes: 7));
      await offer(capture, 4);
      expect(capture.pausedAction, SpatialPausedAction.resume);
      expect(capture.guidance, SpatialCaptureGuidance.paused);
    });
  });

  group('a Finish whose record is written succeeds', () {
    late int removals;
    late SpatialLibraryStore stuck;

    setUp(() {
      removals = 0;
      stuck = SpatialLibraryStore(
        root: libraryRoot,
        removeCaptureFolder: (_) async {
          removals++;
          throw const FileSystemException('in use');
        },
      );
    });

    test('though the capture folder stays, which is not offered again',
        () async {
      final capture = await recording(library: stuck);

      final record = await capture.finish();
      expect(removals, 1);
      expect(record.sampleCount, 26);
      expect(capture.state, SpatialCaptureState.complete);
      final leftover =
          (await SpatialCaptureStore.findInterrupted(root: captures)).single;
      expect(leftover.transferred, isTrue);
      expect(await capture.findRecoverable(capturedBy: 'wallet-a'), isEmpty);

      // A later start cleans it and leaves the record as it is.
      await SpatialLibraryStore(root: libraryRoot).migrateLegacy(captures);
      expect(await leftover.directory.exists(), isFalse);
      expect((await store.list()).single.sampleCount, 26);
      expect(
        await Directory(record.sourcePath).exists(),
        isTrue,
      );
    });

    test(
        'and one left by an app killed right after is neither offered nor kept',
        () async {
      final capture = await recording();
      final record = await capture.finish();
      // As a kill between the record and the removal leaves it.
      final leftover = Directory('${captures.path}/${record.localSpatialId}');
      await _copy(Directory(record.sourcePath), leftover);

      expect(await capture.findRecoverable(capturedBy: 'wallet-a'), isEmpty);
      await store.migrateLegacy(captures);
      expect(await leftover.exists(), isFalse);
      expect((await store.list()).single.sampleCount, 26);
    });

    test('a left folder with a picture its index does not name is offered',
        () async {
      final record = await (await recording()).finish();
      final leftover = Directory('${captures.path}/${record.localSpatialId}');
      await _copy(Directory(record.sourcePath), leftover);
      await File('${leftover.path}/rgb/00025.jpg').rename(
        '${leftover.path}/rgb/00026.jpg',
      );

      // While a session holds the folder its index is left to that session.
      final index = File('${leftover.path}/frames.jsonl');
      final written = await index.readAsString();
      store.heldCaptureIds.add(record.localSpatialId);
      await store.holdsPicturesOf(record, leftover);
      expect(await index.readAsString(), written);
      store.heldCaptureIds.clear();

      final recovery = recorder();
      expect(
          await recovery.findRecoverable(capturedBy: 'wallet-a'), hasLength(1));
    });

    for (final damage in <String>['gone', 'cut short']) {
      test('a left folder is offered while a picture of the record is $damage',
          () async {
        final record = await (await recording()).finish();
        final leftover = Directory('${captures.path}/${record.localSpatialId}');
        await _copy(Directory(record.sourcePath), leftover);
        final picture = File('${record.sourcePath}/rgb/00003.jpg');
        final good = await picture.readAsBytes();
        damage == 'gone'
            ? await picture.delete()
            : await picture.writeAsBytes(good.sublist(0, 1));

        final recovery = recorder();
        final offered = await recovery.findRecoverable(capturedBy: 'wallet-a');
        expect(offered, hasLength(1));
        expect(await recovery.resumeInterrupted(offered.single), isTrue);
        recovery.resume();
        final saved = await recovery.finish();

        expect(saved.localSpatialId, record.localSpatialId);
        expect(saved.sampleCount, 26);
        expect(await File('${saved.sourcePath}/rgb/00003.jpg').readAsBytes(),
            good);
      });
    }

    test('a left folder with more views is finished into its record', () async {
      final capture = await recording();
      final record = await capture.finish();
      final leftover = Directory('${captures.path}/${record.localSpatialId}');
      await _copy(Directory(record.sourcePath), leftover);
      await _addViews(leftover, 2);

      final recovery = recorder();
      final offered = await recovery.findRecoverable(capturedBy: 'wallet-a');
      expect(offered, hasLength(1));
      expect(offered.single.sampleCount, record.sampleCount + 2);
      expect(await recovery.resumeInterrupted(offered.single), isTrue);
      recovery.resume();

      final saved = await recovery.finish();
      expect(saved.localSpatialId, record.localSpatialId);
      expect(saved.sampleCount, record.sampleCount + 2);
      expect(saved.sourcePath, isNot(record.sourcePath));
      final source =
          await SpatialCaptureStore.open(Directory(saved.sourcePath));
      expect(source!.sampleCount, saved.sampleCount);
      expect(await leftover.exists(), isFalse);
      expect(await recovery.findRecoverable(capturedBy: 'wallet-a'), isEmpty);
      expect((await store.list()).single.sampleCount, saved.sampleCount);
    });

    test('a stopped source replacement keeps both sources for a retry',
        () async {
      final capture = await recording();
      final record = await capture.finish();
      final leftover = Directory('${captures.path}/${record.localSpatialId}');
      await _copy(Directory(record.sourcePath), leftover);
      await _addViews(leftover, 2);

      final failingStore = SpatialLibraryStore(
        root: libraryRoot,
        beforeRecordCommit: (_) async {
          throw const FileSystemException(
            'simulated stop before record commit',
          );
        },
      );
      final firstRecovery = recorder(library: failingStore);
      final offered =
          (await firstRecovery.findRecoverable(capturedBy: 'wallet-a')).single;
      expect(await firstRecovery.resumeInterrupted(offered), isTrue);
      firstRecovery.resume();
      await expectLater(
        firstRecovery.finish(),
        throwsA(isA<FileSystemException>()),
      );

      final unchanged = (await store.get(record.localSpatialId))!;
      expect(unchanged.sampleCount, record.sampleCount);
      expect(await Directory(record.sourcePath).exists(), isTrue);
      expect(await leftover.exists(), isTrue);
      expect(
        (await SpatialCaptureStore.open(leftover))!.sampleCount,
        record.sampleCount + 2,
      );

      final retry = recorder();
      final retryOffer =
          (await retry.findRecoverable(capturedBy: 'wallet-a')).single;
      expect(await retry.resumeInterrupted(retryOffer), isTrue);
      retry.resume();
      final saved = await retry.finish();
      expect(saved.sampleCount, record.sampleCount + 2);
      expect(
        (await SpatialCaptureStore.open(Directory(saved.sourcePath)))!
            .sampleCount,
        saved.sampleCount,
      );
      expect(await leftover.exists(), isFalse);
      expect(await retry.findRecoverable(capturedBy: 'wallet-a'), isEmpty);
    });
  });

  test('migration counts pictures that remain on disk', () async {
    await recording();
    final folder = (await _directories(captures)).single;
    await File('${folder.path}/rgb/00025.jpg').delete();

    final restartedStore = SpatialLibraryStore(root: libraryRoot);
    final migrated = (await restartedStore.migrateLegacy(captures)).single;
    expect(migrated.sampleCount, 25);
    expect(migrated.qualityMetadata['acceptedSamples'], 25);
    final source =
        await SpatialCaptureStore.open(Directory(migrated.sourcePath));
    expect(source!.sampleCount, 25);
    expect(await File('${folder.path}/rgb/00025.jpg').exists(), isFalse);
  });

  group('a continued record follows the pictures on disk', () {
    test('missing pictures leave the count and coverage', () async {
      final capture = await recording();
      final record = await capture.finish();
      await File('${record.sourcePath}/rgb/00000.jpg').delete();

      expect(await capture.continueCapture(record), isTrue);
      expect(capture.frameCount, 25);

      final updated = (await store.get(record.localSpatialId))!;
      expect(updated.rawPresent, isTrue);
      expect(updated.sampleCount, capture.frameCount);
      expect(updated.sourceBytes, capture.estimatedInputBytes);
      expect(
          updated.coverageMetadata['viewpointCount'], capture.viewpointCount);
      expect(updated.qualityMetadata['acceptedSamples'], capture.frameCount);
      final source = await SpatialCaptureStore.open(
        Directory(record.sourcePath),
      );
      expect(source!.samples.map((sample) => sample.rgbPath),
          isNot(contains('rgb/00000.jpg')));
    });

    test('no pictures leaves no action that needs the raw source', () async {
      final capture = await recording();
      final record = await capture.finish();
      await for (final file in Directory('${record.sourcePath}/rgb')
          .list()
          .where((entry) => entry is File)
          .cast<File>()) {
        await file.delete();
      }

      expect(await capture.continueCapture(record), isFalse);

      final updated = (await store.get(record.localSpatialId))!;
      expect(updated.rawPresent, isFalse);
      expect(updated.canContinueCapture, isFalse);
      expect(updated.sampleCount, 0);
      expect(updated.sourceBytes, 0);
    });
  });

  group('a continuation cut off by a kill', () {
    Future<SpatialLibraryRecord> cutOff() async {
      final capture = await recording();
      final made = await capture.finish();
      await store.save(made.copyWith(nodeCaptureId: 'node-1'));
      await _addViews(Directory(made.sourcePath), 4);
      return (await store.get(made.localSpatialId))!;
    }

    Future<SpatialLibraryProvider> start() async {
      final library = SpatialLibraryProvider(
        store: store,
        legacyCaptureRoot: captures,
      );
      libraries.add(library);
      await library.initialize();
      return library;
    }

    Future<int> counted(SpatialLibraryRecord record) async =>
        (await store.get(record.localSpatialId))!.sampleCount;

    test('is in the record after the next start', () async {
      final before = await cutOff();
      final library = await start();

      final after = library.records.single;
      expect(after.sampleCount, 30);
      expect(after.sourceBytes, greaterThan(before.sourceBytes));
      expect(after.nodeCaptureId, isNull);
      expect(after.capturedAt, before.capturedAt);
      expect(after.coverageMetadata, before.coverageMetadata);
    });

    test('catch-up counts only views whose pictures remain on disk', () async {
      final before = await cutOff();
      final source = Directory(before.sourcePath);
      await _addViews(source, 2);
      for (final index in <int>[0, 1, 2, 26, 27]) {
        await File(
          '${source.path}/rgb/${index.toString().padLeft(5, '0')}.jpg',
        ).delete();
      }

      // 26 taken, 4 and 2 added, 5 pictures gone.
      final library = await start();
      final after = library.records.single;
      expect(after.sampleCount, 27);
      expect(after.qualityMetadata['acceptedSamples'], 27);
      expect(after.nodeCaptureId, isNull);
      final opened =
          await SpatialCaptureStore.open(Directory(after.sourcePath));
      expect(opened!.sampleCount, 27);
    });

    test('without a picture left there is nothing to go on with', () async {
      final before = await cutOff();
      await Directory('${before.sourcePath}/rgb').delete(recursive: true);

      final after = (await start()).records.single;
      expect(after.sampleCount, 0);
      expect(after.rawPresent, isFalse);
      expect(after.canContinueCapture, isFalse);
      expect(after.capturedAt, before.capturedAt);
    });

    test('a picture that cannot be looked at now is not counted as gone',
        () async {
      final before = await cutOff();
      final index = File('${before.sourcePath}/frames.jsonl');
      final indexed = await index.readAsString();

      final blind = _UnreadablePictures();
      final during = await IOOverrides.runWithIOOverrides(
          () async => (await start()).records.single, blind);
      expect(blind.asked, greaterThan(0));
      expect(during.sampleCount, before.sampleCount);
      expect(during.rawPresent, isTrue);
      expect(await index.readAsString(), indexed);

      final after = (await start()).records.single;
      expect(after.sampleCount, 30);
    });

    test('lost depth files change the size and the depth it tells of',
        () async {
      final made = await (await recording()).finish();
      final folder = Directory(made.sourcePath);
      final source = (await SpatialCaptureStore.open(folder))!;
      final frame = Map<String, dynamic>.from(orbitFrame(26))..remove('rgb');
      await source.writeSample(
        rgb: orbitFrame(0)['rgb'],
        depth: Uint8List.fromList(List<int>.filled(64, 7)),
        metadata: frame,
      );
      await start();
      final deep = (await store.get(made.localSpatialId))!;
      expect(deep.hasDepth, isTrue);

      await Directory('${folder.path}/depth').delete(recursive: true);
      await start();
      final flat = (await store.get(made.localSpatialId))!;
      expect(flat.sampleCount, deep.sampleCount);
      expect(flat.hasDepth, isFalse);
      expect(flat.qualityMetadata['depthAvailable'], isFalse);
      expect(flat.sourceBytes, deep.sourceBytes - 64);
    });

    test('is left alone while a session holds the capture', () async {
      final record = await cutOff();
      store.heldCaptureIds.add(record.localSpatialId);
      await start();
      expect(await counted(record), 26);
    });

    test('of another account waits until that account is in', () async {
      final record = await cutOff();
      signInSpatialAccount('account-b', 'wallet-b');
      final library = await start();
      expect(await counted(record), 26);

      signInSpatialAccount('account-a', 'wallet-a');
      for (var i = 0;
          i < 300 &&
              (library.records.isEmpty ||
                  library.records.single.sampleCount != 30);
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(library.records.single.sampleCount, 30);
    });
  });
}

Future<void> _copy(Directory from, Directory to) async {
  await to.create(recursive: true);
  await for (final entity in from.list()) {
    final name = entity.uri.pathSegments.lastWhere((part) => part.isNotEmpty);
    if (entity is File) {
      await entity.copy('${to.path}/$name');
    } else if (entity is Directory) {
      await _copy(entity, Directory('${to.path}/$name'));
    }
  }
}

Future<List<Directory>> _directories(Directory folder) async {
  final directories = <Directory>[];
  await for (final entry in folder.list()) {
    if (entry is Directory) directories.add(entry);
  }
  return directories;
}

/// Views written to a capture folder by a session that never got to Finish.
Future<void> _addViews(Directory folder, int count) async {
  final source = (await SpatialCaptureStore.open(folder))!;
  for (var i = 0; i < count; i++) {
    final frame = Map<String, dynamic>.from(orbitFrame(26 + i))..remove('rgb');
    await source.writeSample(rgb: orbitFrame(0)['rgb'], metadata: frame);
  }
}

/// The disk answers with an error for every picture, as a locked phone does.
base class _UnreadablePictures extends IOOverrides {
  int asked = 0;

  // The default answer under overrides names no path right.
  @override
  Future<FileSystemEntityType> fseGetType(String path, bool followLinks) =>
      Zone.root
          .run(() => FileSystemEntity.type(path, followLinks: followLinks));

  @override
  File createFile(String path) {
    final file = super.createFile(path);
    if (!path.endsWith('.jpg')) return file;
    asked++;
    return _UnreadableFile(file);
  }
}

class _UnreadableFile implements File {
  _UnreadableFile(this._file);

  final File _file;

  @override
  String get path => _file.path;

  @override
  Future<bool> exists() => _file.exists();

  @override
  Future<int> length() async =>
      throw FileSystemException('synthetic read failure', path);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
