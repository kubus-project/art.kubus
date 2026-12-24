import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/models/spatial_capture_target.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/services/spatial_capture_policy.dart';
import 'package:art_kubus/services/spatial_capture_store.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'spatial_test_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory captures;
  late Directory libraryRoot;
  late SpatialLibraryStore library;
  late SpatialCaptureProvider capture;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SpatialCaptureStore.beforeSampleWriteForTesting = null;
    captures = await Directory.systemTemp.createTemp('kubus_finish_capture_');
    libraryRoot = await Directory.systemTemp.createTemp('kubus_finish_lib_');
    library = SpatialLibraryStore(root: libraryRoot);
    signInSpatialAccount();
    capture = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: library,
    );
  });

  tearDown(() async {
    SpatialCaptureStore.beforeSampleWriteForTesting = null;
    signOutSpatialAccount();
    await capture.saved;
    capture.dispose();
    if (await captures.exists()) await captures.delete(recursive: true);
    if (await libraryRoot.exists()) await libraryRoot.delete(recursive: true);
  });

  for (final failWrite in <bool>[false, true]) {
    test(
      'Finish waits for the held ${failWrite ? 'failed' : 'successful'} sample write',
      () async {
        final writeReached = Completer<void>();
        final releaseWrite = Completer<void>();
        await capture.begin(
          target: const SpatialCaptureTarget(artworkId: 'art-1'),
          capturedBy: 'wallet-1',
        );
        await pushOrbit(capture, count: 26);
        SpatialCaptureStore.beforeSampleWriteForTesting = (_, metadata) async {
          if (metadata['timestampNanos'] != 26) return;
          writeReached.complete();
          await releaseWrite.future;
          if (failWrite) throw StateError('synthetic sample write failure');
        };
        final sampleWrite =
            capture.offerFrame(orbitFrame(26), isTracking: true);
        await writeReached.future;

        final finishing = capture.finish();
        expect(capture.state, SpatialCaptureState.transferring);
        expect(
          await capture.offerFrame(orbitFrame(27), isTracking: true),
          SpatialSampleOutcome.captureInactive,
        );

        final sampleFinished = failWrite
            ? expectLater(sampleWrite, throwsA(isA<StateError>()))
            : sampleWrite.then<void>(
                (outcome) => expect(outcome, SpatialSampleOutcome.accepted),
              );
        releaseWrite.complete();
        await sampleFinished;
        final record = await finishing;
        final framesDocument = jsonDecode(
          await File(p.join(record.sourcePath, 'frames.json')).readAsString(),
        ) as Map<String, dynamic>;
        final frames = framesDocument['frames'] as List<dynamic>;
        final matchingSamples = frames
            .whereType<Map<String, dynamic>>()
            .where((sample) => sample['timestampNanos'] == 26)
            .length;
        final expectedCount = failWrite ? 26 : 27;

        expect(record.sampleCount, expectedCount);
        expect(frames, hasLength(expectedCount));
        expect(matchingSamples, failWrite ? 0 : 1);
      },
    );
  }
}
