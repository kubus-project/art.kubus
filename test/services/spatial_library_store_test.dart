import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/services/spatial_capture_store.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late Directory libraryRoot;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('capture-temp-');
    libraryRoot = Directory('${root.path}-library');
  });
  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
    if (await libraryRoot.exists()) await libraryRoot.delete(recursive: true);
  });

  test('promotes a meaningful private capture before Node transfer', () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'local-spatial-1',
      artworkId: 'art-1',
      capturedBy: 'owner-1',
      root: root,
    );
    await capture.writeSample(
      rgb: Uint8List.fromList(List<int>.filled(32, 4)),
      metadata: const {'timestampNanos': 1},
    );

    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(capture);
    final afterRestart = await library.list();

    expect(record.localSpatialId, 'local-spatial-1');
    expect(
        record.processingState, SpatialLibraryProcessingState.capturedPrivate);
    expect(record.rawPresent, isTrue);
    expect(await Directory(record.sourcePath).exists(), isTrue);
    expect(afterRestart.single.localSpatialId, record.localSpatialId);
    expect(afterRestart.single.sampleCount, 1);
  });

  test('promotion keeps the original recoverable until record commit',
      () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'commit-interruption',
      artworkId: 'art-1',
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final interrupted = SpatialLibraryStore(
      root: libraryRoot,
      beforeRecordCommit: (_) async => throw FileSystemException('simulated'),
    );

    await expectLater(interrupted.promoteCapture(capture), throwsA(anything));

    expect(await capture.directory.exists(), isTrue);
    expect(await interrupted.get(capture.captureId), isNull);
    final recovered =
        await SpatialLibraryStore(root: libraryRoot).promoteCapture(capture);
    expect(
        await File(
                '${(await SpatialLibraryStore(root: libraryRoot).recordDirectory(recovered.localSpatialId)).path}${Platform.pathSeparator}record.json')
            .exists(),
        isTrue);
    expect(await Directory(recovered.sourcePath).exists(), isTrue);
  });

  test('restart normalizes abandoned processing states to retryable records',
      () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'interrupted-processing',
      artworkId: 'art-1',
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(capture);
    await library.updateProcessing(
      record.localSpatialId,
      SpatialLibraryProcessingState.processing,
    );

    final recovered = await library.recoverInterruptedProcessing();

    expect(recovered.single.processingState,
        SpatialLibraryProcessingState.failedRetryable);
    expect(recovered.single.lastErrorCode, 'processing_interrupted');
    expect((await library.get(record.localSpatialId))!.rawPresent, isTrue);
  });

  test('migrates legacy capture-temp idempotently without deleting raw data',
      () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'legacy-1',
      artworkId: 'art-1',
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList([1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);

    expect(await library.migrateLegacy(root), hasLength(1));
    expect(await library.migrateLegacy(root), isEmpty);
    final record = (await library.list()).single;
    expect(await Directory(record.sourcePath).exists(), isTrue);
    expect(record.rawPresent, isTrue);
  });

  test('migration ignores empty and corrupt folders without deleting them',
      () async {
    final empty = await SpatialCaptureStore.create(
      captureId: 'empty',
      artworkId: 'art-1',
      root: root,
    );
    final corrupt = Directory('${root.path}${Platform.pathSeparator}corrupt');
    await corrupt.create(recursive: true);
    await File('${corrupt.path}${Platform.pathSeparator}metadata.json')
        .writeAsString('{truncated');
    await File('${corrupt.path}${Platform.pathSeparator}rgb.jpg')
        .writeAsBytes(<int>[1, 2, 3]);

    final migrated =
        await SpatialLibraryStore(root: libraryRoot).migrateLegacy(root);

    expect(migrated, isEmpty);
    expect(await empty.directory.exists(), isTrue);
    expect(await corrupt.exists(), isTrue);
  });

  test('migration preserves all valid lines before a truncated frame entry',
      () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'truncated-index',
      artworkId: 'art-1',
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    await capture.writeSample(rgb: Uint8List.fromList(<int>[4, 5, 6]));
    await File('${capture.directory.path}${Platform.pathSeparator}frames.jsonl')
        .writeAsString('{"index":', mode: FileMode.writeOnlyAppend);

    final migrated =
        await SpatialLibraryStore(root: libraryRoot).migrateLegacy(root);

    expect(migrated.single.sampleCount, 2);
    expect(await Directory(migrated.single.sourcePath).exists(), isTrue);
  });

  test('an unreadable legacy index leaves its record and folder for retry',
      () async {
    final startedAt = DateTime.utc(2026, 12, 24);
    final original = await SpatialCaptureStore.create(
      captureId: 'legacy-index-retry',
      artworkId: 'art-1',
      startedAt: startedAt,
      root: root,
    );
    await original.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(original);
    final legacyRoot = Directory(
      '${root.path}${Platform.pathSeparator}index-retry',
    );
    final leftover = await SpatialCaptureStore.create(
      captureId: record.localSpatialId,
      artworkId: 'art-1',
      startedAt: startedAt,
      root: legacyRoot,
    );
    await leftover.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final index = File(
      '${leftover.directory.path}${Platform.pathSeparator}frames.jsonl',
    );
    final contents = await index.readAsString();
    await index.delete();
    final obstruction = Directory(index.path);
    await obstruction.create();
    final other = await SpatialCaptureStore.create(
      captureId: 'legacy-index-retry-other',
      artworkId: 'art-1',
      root: legacyRoot,
    );
    await other.writeSample(rgb: Uint8List.fromList(<int>[8, 9]));

    final migrated = await library.migrateLegacy(legacyRoot);

    expect(migrated.single.localSpatialId, other.captureId);
    expect(await leftover.directory.exists(), isTrue);
    final unchanged = await library.get(record.localSpatialId);
    expect(unchanged!.sourcePath, record.sourcePath);
    expect(unchanged.rawPresent, isTrue);
    expect(unchanged.sampleCount, record.sampleCount);

    await obstruction.delete();
    await File(index.path).writeAsString(contents);
    expect(await library.migrateLegacy(legacyRoot), isEmpty);
    expect(await leftover.directory.exists(), isFalse);
  });

  test('migration recovers a picture written before its index entry', () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'legacy-unindexed-picture',
      artworkId: 'art-1',
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final unindexed = File(
      '${capture.directory.path}${Platform.pathSeparator}rgb'
      '${Platform.pathSeparator}00001.jpg',
    );
    await unindexed.writeAsBytes(<int>[4, 5, 6, 7]);

    final migrated =
        await SpatialLibraryStore(root: libraryRoot).migrateLegacy(root);
    final source = await SpatialCaptureStore.open(
      Directory(migrated.single.sourcePath),
    );
    final recovered = source!;

    expect(migrated.single.sampleCount, 2);
    expect(
      recovered.samples.map((sample) => sample.rgbPath),
      <String>['rgb/00000.jpg', 'rgb/00001.jpg'],
    );
    expect(
      await File(
        '${recovered.directory.path}${Platform.pathSeparator}rgb'
        '${Platform.pathSeparator}00001.jpg',
      ).length(),
      4,
    );
  });

  test('a matching record does not retire a leftover with a missing picture',
      () async {
    final startedAt = DateTime.utc(2026, 12, 24);
    final original = await SpatialCaptureStore.create(
      captureId: 'legacy-incomplete-match',
      artworkId: 'art-1',
      startedAt: startedAt,
      root: root,
    );
    await original.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    await original.writeSample(rgb: Uint8List.fromList(<int>[4, 5, 6]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(original);
    final missing = File(
      '${record.sourcePath}${Platform.pathSeparator}rgb'
      '${Platform.pathSeparator}00001.jpg',
    );
    await missing.delete();

    final leftoverRoot = Directory(
      '${root.path}${Platform.pathSeparator}leftover',
    );
    final leftover = await SpatialCaptureStore.create(
      captureId: record.localSpatialId,
      artworkId: 'art-1',
      startedAt: startedAt,
      root: leftoverRoot,
    );
    await leftover.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    await leftover.writeSample(rgb: Uint8List.fromList(<int>[4, 5, 6]));

    expect(await library.migrateLegacy(leftoverRoot), isEmpty);

    final unchanged = await library.get(record.localSpatialId);
    expect(await leftover.directory.exists(), isTrue);
    expect(unchanged!.sourcePath, record.sourcePath);
    expect(unchanged.rawPresent, isTrue);
    expect(unchanged.sampleCount, 2);
  });

  test('an unreadable record picture stays pending for a second migration',
      () async {
    final startedAt = DateTime.utc(2026, 12, 24);
    final original = await SpatialCaptureStore.create(
      captureId: 'legacy-picture-retry',
      artworkId: 'art-1',
      startedAt: startedAt,
      root: root,
    );
    await original.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(original);
    final sourcePicture = File(
      '${record.sourcePath}${Platform.pathSeparator}rgb'
      '${Platform.pathSeparator}00000.jpg',
    );
    final contents = await sourcePicture.readAsBytes();
    final leftoverRoot = Directory(
      '${root.path}${Platform.pathSeparator}picture-retry',
    );
    final leftover = await SpatialCaptureStore.create(
      captureId: record.localSpatialId,
      artworkId: 'art-1',
      startedAt: startedAt,
      root: leftoverRoot,
    );
    await leftover.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));

    await sourcePicture.delete();
    final obstruction = Directory(sourcePicture.path);
    await obstruction.create();
    expect(await library.migrateLegacy(leftoverRoot), isEmpty);
    expect(await leftover.directory.exists(), isTrue);
    final unchanged = await library.get(record.localSpatialId);
    expect(unchanged!.sourcePath, record.sourcePath);
    expect(unchanged.rawPresent, isTrue);
    expect(unchanged.sampleCount, 1);

    await obstruction.delete();
    await sourcePicture.writeAsBytes(contents);
    expect(await library.migrateLegacy(leftoverRoot), isEmpty);
    expect(await leftover.directory.exists(), isFalse);
  });

  test('migration does not retire the folder still named by its record',
      () async {
    final startedAt = DateTime.utc(2026, 12, 24);
    final original = await SpatialCaptureStore.create(
      captureId: 'legacy-current-source',
      artworkId: 'art-1',
      startedAt: startedAt,
      root: root,
    );
    await original.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(original);
    final currentSourceRoot = Directory(
      '${root.path}${Platform.pathSeparator}current-source',
    );
    final currentSource = await SpatialCaptureStore.create(
      captureId: record.localSpatialId,
      artworkId: 'art-1',
      startedAt: startedAt,
      root: currentSourceRoot,
    );
    await currentSource.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    await library.save(
      record.copyWith(sourcePath: currentSource.directory.path),
    );

    expect(await library.migrateLegacy(currentSourceRoot), isEmpty);

    final unchanged = await library.get(record.localSpatialId);
    expect(await currentSource.directory.exists(), isTrue);
    expect(unchanged!.sourcePath, currentSource.directory.path);
    expect(unchanged.rawPresent, isTrue);
    expect(unchanged.sampleCount, 1);
  });

  test('pictures stay when the app folder moved and the stored path is stale',
      () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'moved-app-folder',
      artworkId: 'art-1',
      startedAt: DateTime.utc(2026, 12, 24),
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(capture);
    // iOS gives the app another folder with every update.
    await library.save(
      record.copyWith(sourcePath: '${root.path}/before-update/source'),
    );

    await library.migrateLegacy(root);

    expect(await Directory(record.sourcePath).exists(), isTrue);
    expect(await File('${record.sourcePath}/rgb/00000.jpg').exists(), isTrue);
  });

  test('a stopped source replacement keeps both sources and retries cleanup',
      () async {
    final startedAt = DateTime.utc(2026, 12, 24);
    final original = await SpatialCaptureStore.create(
      captureId: 'replacement-retry',
      artworkId: 'art-1',
      startedAt: startedAt,
      root: root,
    );
    await original.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(original);
    final leftoverRoot = Directory(
      '${root.path}${Platform.pathSeparator}replacement',
    );
    final leftover = await SpatialCaptureStore.create(
      captureId: record.localSpatialId,
      artworkId: 'art-1',
      startedAt: startedAt,
      root: leftoverRoot,
    );
    await leftover.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    await leftover.writeSample(rgb: Uint8List.fromList(<int>[4, 5, 6]));
    final stopped = SpatialLibraryStore(
      root: libraryRoot,
      beforeRecordCommit: (_) async => throw FileSystemException('stopped'),
    );

    await expectLater(stopped.promoteCapture(leftover), throwsA(anything));

    expect(await Directory(record.sourcePath).exists(), isTrue);
    expect(await leftover.directory.exists(), isTrue);
    expect((await library.get(record.localSpatialId))!.sourcePath,
        record.sourcePath);
    final recordFolder = await library.recordDirectory(record.localSpatialId);
    final failedAttempts =
        (await recordFolder.list(followLinks: false).toList())
            .whereType<Directory>()
            .where((folder) =>
                folder.path.split(Platform.pathSeparator).last.startsWith(
                      'source-reconciled-',
                    ))
            .toList(growable: false);
    expect(failedAttempts, isNotEmpty);

    var failOldSourceRemoval = true;
    final retrying = SpatialLibraryStore(
      root: libraryRoot,
      removeCaptureFolder: (folder) async {
        if (failOldSourceRemoval && folder.path == record.sourcePath) {
          failOldSourceRemoval = false;
          throw FileSystemException('stopped cleanup');
        }
        await folder.delete(recursive: true);
      },
    );
    final updated = await retrying.promoteCapture(leftover);
    expect(updated.sourcePath, isNot(record.sourcePath));
    expect(await Directory(updated.sourcePath).exists(), isTrue);
    expect(await Directory(record.sourcePath).exists(), isTrue);
    expect(await leftover.directory.exists(), isFalse);
    for (final attempt in failedAttempts) {
      expect(await attempt.exists(), isFalse);
    }

    await retrying.migrateLegacy(leftoverRoot);
    expect(await Directory(record.sourcePath).exists(), isFalse);

    final staleAttempt = Directory(
      '${(await retrying.recordDirectory(record.localSpatialId)).path}'
      '${Platform.pathSeparator}source-reconciled-failed',
    );
    await staleAttempt.create();
    await File('${staleAttempt.path}${Platform.pathSeparator}view.jpg')
        .writeAsBytes(<int>[9]);
    final withoutRaw = await retrying.deleteRaw(record.localSpatialId);

    expect(withoutRaw.rawPresent, isFalse);
    expect(await Directory(updated.sourcePath).exists(), isFalse);
    expect(await staleAttempt.exists(), isFalse);
  });

  test('existing destination is idempotent and leaves a new source untouched',
      () async {
    final first = await SpatialCaptureStore.create(
      captureId: 'existing',
      artworkId: 'art-1',
      root: root,
    );
    await first.writeSample(rgb: Uint8List.fromList(<int>[1]));
    final library = SpatialLibraryStore(root: libraryRoot);
    await library.migrateLegacy(root);

    final later = await SpatialCaptureStore.create(
      captureId: 'existing',
      artworkId: 'art-1',
      root: root,
    );
    await later.writeSample(rgb: Uint8List.fromList(<int>[2, 3]));

    expect(await library.migrateLegacy(root), isEmpty);
    expect(await later.directory.exists(), isTrue);
    expect((await library.get('existing'))!.sampleCount, 1);
  });

  test('recovers a complete orphan record.json.tmp after interruption',
      () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'atomic-recovery',
      artworkId: 'art-1',
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(capture);
    final folder = await library.recordDirectory(record.localSpatialId);
    final destination =
        File('${folder.path}${Platform.pathSeparator}record.json');
    final temporary = File('${destination.path}.tmp');
    await temporary.writeAsString(
      jsonEncode(record
          .copyWith(
            processingState: SpatialLibraryProcessingState.processing,
          )
          .toJson()),
      flush: true,
    );
    await destination.delete();

    final recovered = await library.get(record.localSpatialId);

    expect(
        recovered!.processingState, SpatialLibraryProcessingState.processing);
    expect(await destination.exists(), isTrue);
    expect(await temporary.exists(), isFalse);
    expect(await Directory(recovered.sourcePath).exists(), isTrue);
  });

  test('state updates retain raw and never serialize credentials', () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'retention',
      artworkId: 'art-1',
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    final record = await library.promoteCapture(capture);
    await library.recordNodeTransfer(
      record.localSpatialId,
      nodeId: 'node-1',
      draftId: 'draft-1',
      uploadedBytes: 2,
      totalBytes: 3,
    );
    await library.recordJob(
      record.localSpatialId,
      jobId: 'job-1',
      state: SpatialLibraryProcessingState.processing,
    );
    await library.recordFailure(
      record.localSpatialId,
      code: 'node_offline',
      waitingForProcessor: true,
    );

    final current = (await library.get(record.localSpatialId))!;
    final json = jsonEncode(current.toJson());
    expect(current.rawPresent, isTrue);
    expect(await Directory(current.sourcePath).exists(), isTrue);
    expect(json, isNot(contains('bearer')));
    expect(json, isNot(contains('pairingSecret')));
    expect(json, isNot(contains('authToken')));
  });

  test('raw, processed, and local-record deletion have separate semantics',
      () async {
    final capture = await SpatialCaptureStore.create(
      captureId: 'delete-semantics',
      artworkId: 'art-1',
      root: root,
    );
    await capture.writeSample(rgb: Uint8List.fromList(<int>[1, 2, 3]));
    final library = SpatialLibraryStore(root: libraryRoot);
    var record = await library.promoteCapture(capture);
    final folder = await library.recordDirectory(record.localSpatialId);
    final result = Directory('${folder.path}${Platform.pathSeparator}result');
    await result.create(recursive: true);
    final manifest =
        File('${result.path}${Platform.pathSeparator}manifest.json');
    final variant = File('${result.path}${Platform.pathSeparator}mobile.spz');
    await manifest.writeAsString('{}');
    await variant.writeAsBytes(<int>[4, 5, 6]);
    record = await library.recordResult(
      record.localSpatialId,
      manifestPath: manifest.path,
      manifestCid: 'Qmaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      variantPaths: <String, String>{'spatial_mobile': variant.path},
      bytes: 5,
      format: 'gaussianSplat',
    );
    record = await library.recordPublication(
      record.localSpatialId,
      state: SpatialLibraryPublicationState.published,
      publicSpatialId: 'public-1',
      version: 1,
      canonicalManifestCid: 'Qmbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      canonicalRecordCid: 'Qmcccccccccccccccccccccccccccccccccccccccccccc',
      publishedAt: DateTime.utc(2026, 8, 18),
    );

    record = await library.deleteRaw(record.localSpatialId);
    expect(record.rawPresent, isFalse);
    expect(record.hasLocalResult, isTrue);
    expect(record.publicationState, SpatialLibraryPublicationState.published);
    expect(await variant.exists(), isTrue);

    record = await library.deleteProcessed(record.localSpatialId);
    expect(record.rawPresent, isFalse);
    expect(record.hasLocalResult, isFalse);
    expect(record.publicationState, SpatialLibraryPublicationState.published);
    expect(await result.exists(), isFalse);

    await library.deleteRecord(record.localSpatialId);
    expect(await library.get(record.localSpatialId), isNull);
    // No unpublish client exists in the local deletion path.
    expect(record.publicSpatialId, 'public-1');
  });
}
