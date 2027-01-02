import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/models/spatial_capture_target.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/spatial_capture_store.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'spatial_test_fixtures.dart';

/// A recording belongs to the account that made it. Another account on the same
/// phone never sees it, changes it or sends it, and nothing is taken off disk.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory captures;
  late Directory libraryRoot;
  late SpatialLibraryStore store;
  final libraries = <SpatialLibraryProvider>[];
  final recorders = <SpatialCaptureProvider>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    captures = await Directory.systemTemp.createTemp('kubus_owner_capture_');
    libraryRoot = await Directory.systemTemp.createTemp('kubus_owner_library_');
    store = SpatialLibraryStore(root: libraryRoot);
    signOutSpatialAccount();
  });

  tearDown(() async {
    for (final library in libraries) {
      library.dispose();
    }
    libraries.clear();
    signOutSpatialAccount();
    // A capture let go of is still being written to the folders removed here.
    for (final capture in recorders) {
      await capture.saved;
      capture.dispose();
    }
    recorders.clear();
    // Windows refuses while the last read of a disposed library still runs.
    for (final folder in [captures, libraryRoot]) {
      for (var tries = 0; await folder.exists(); tries++) {
        try {
          await folder.delete(recursive: true);
        } on FileSystemException {
          if (tries == 20) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    }
  });

  Future<SpatialLibraryProvider> open({KubusNodeProvider? node}) async {
    final library = SpatialLibraryProvider(
      store: store,
      legacyCaptureRoot: captures,
      pollInterval: const Duration(milliseconds: 1),
      providerSearchInterval: const Duration(milliseconds: 1),
    );
    libraries.add(library);
    if (node != null) library.bindNode(node);
    await library.reload();
    return library;
  }

  SpatialCaptureProvider recorder() {
    final capture = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: store,
    );
    recorders.add(capture);
    return capture;
  }

  /// A record as earlier builds wrote it: an owner id, no account id.
  Future<void> seed(String id, {String? owner, String artwork = 'art-1'}) =>
      store.save(
        recordFixture(localSpatialId: id, artworkId: artwork)
            .copyWith(ownerId: owner),
      );

  Set<String> ids(Iterable<SpatialLibraryRecord> records) =>
      records.map((record) => record.localSpatialId).toSet();

  Future<String> onDisk(String id) async => File(
        '${(await store.recordDirectory(id)).path}'
        '${Platform.pathSeparator}record.json',
      ).readAsString();

  Future<SpatialCaptureProvider> recording({
    required String? capturedBy,
  }) async {
    final capture = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: store,
    );
    recorders.add(capture);
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: capturedBy,
    );
    await pushOrbit(capture, count: 26);
    return capture;
  }

  test('each account sees its own and the ownerless ones, and no other',
      () async {
    await seed('mine', owner: 'wallet-a');
    await seed('theirs', owner: 'wallet-b');
    await seed('nobody');
    signInSpatialAccount('account-a', 'wallet-a');
    final library = await open();
    var announced = 0;
    library.addListener(() => announced++);

    expect(ids(library.records), <String>{'mine', 'nobody'});
    expect(library.recordFor('theirs'), isNull);
    expect(ids(library.recordsForArtwork('art-1')), <String>{'mine', 'nobody'});

    signInSpatialAccount('account-b', 'wallet-b');
    expect(announced, greaterThan(0));
    expect(ids(library.records), <String>{'theirs', 'nobody'});
    expect(library.recordFor('mine'), isNull);
    expect(
      ids(library.recordsForArtwork('art-1')),
      <String>{'theirs', 'nobody'},
    );

    signOutSpatialAccount();
    expect(library.records, isEmpty);
    expect(library.recordsForArtwork('art-1'), isEmpty);
    expect(library.recordFor('nobody'), isNull);

    signInSpatialAccount('account-a', 'wallet-a');
    expect(ids(library.records), <String>{'mine', 'nobody'});
    expect(ids(await store.list()), <String>{'mine', 'theirs', 'nobody'});
  });

  test('nothing is shown once another account has started to sign in',
      () async {
    await seed('mine', owner: 'wallet-a');
    signInSpatialAccount('account-a', 'wallet-a');
    final library = await open();
    expect(library.records, hasLength(1));

    final commit = BackendApiService()
        .setAuthToken(spatialSessionToken('account-b', wallet: 'wallet-b'))
        .then((_) {}, onError: (_) {});
    // Before the new credential is stored: the live token is still A's.
    expect(library.records, isEmpty);
    await commit;
    expect(library.records, isEmpty);
  });

  test('another account cannot change, publish or delete a record', () async {
    await seed('mine', owner: 'wallet-a');
    signInSpatialAccount('account-b', 'wallet-b');
    final library = await open();
    final before = await onDisk('mine');

    final attempts = <Future<Object?> Function()>[
      () => library.updateMetadata('mine', note: 'seen'),
      () => library.updateAssociation(
            'mine',
            const SpatialCaptureTarget(artworkId: 'art-2'),
          ),
      () => library.createRevision('mine'),
      () => library.deleteRaw('mine'),
      () => library.deleteProcessed('mine'),
      () async => library.deleteRecord('mine'),
      () => library.openNetworkRequest('mine'),
      () => library.requestNetworkProcessing('mine'),
      () => library.cancelNetworkRequest('mine'),
      () => library.processWithOwnNode('mine'),
      () => library.publish('mine'),
      () => library.loadLocalContent('mine'),
    ];
    for (final attempt in attempts) {
      await expectLater(attempt(), throwsStateError);
    }

    expect(await onDisk('mine'), before);
    expect(ids(await store.list()), <String>{'mine'});
  });

  test('reading a library never rewrites a current record', () async {
    await seed('nobody');
    final before = await onDisk('nobody');
    signInSpatialAccount('account-a', 'wallet-a');
    await open();
    expect(await onDisk('nobody'), before);
  });

  test(
      'a new recording is the account that started it, whatever wallet the '
      'phone holds', () async {
    signInSpatialAccount('account-a', 'wallet-a');
    // The phone still holds a wallet that is B's.
    final capture = await recording(capturedBy: 'wallet-b');
    final record = await capture.finish();
    final library = await open();
    expect(library.recordFor(record.localSpatialId), isNotNull);

    signInSpatialAccount('account-b', 'wallet-b');
    expect(library.recordFor(record.localSpatialId), isNull);
    expect(library.records, isEmpty);
  });

  test('signing out while a recording is saved keeps it for its account',
      () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-a');
    final saving = capture.finish();
    signOutSpatialAccount();
    signInSpatialAccount('account-b', 'wallet-b');
    final record = await saving;

    final library = await open();
    expect(library.records, isEmpty);
    signInSpatialAccount('account-a', 'wallet-a');
    expect(ids(library.records), <String>{record.localSpatialId});
    expect(await Directory(record.sourcePath).exists(), isTrue);
  });

  test('an unfinished recording is offered only to its account', () async {
    signInSpatialAccount('account-a', 'wallet-a');
    await recording(capturedBy: 'wallet-b');
    signInSpatialAccount('account-b', 'wallet-b');
    expect(await SpatialCaptureStore.findInterrupted(root: captures), isEmpty);
    signInSpatialAccount('account-a', 'wallet-a');
    expect(
      await SpatialCaptureStore.findInterrupted(root: captures),
      hasLength(1),
    );
  });

  test('an ownerless unfinished recording can be resumed by each account',
      () async {
    final ownerless = recorder();
    await ownerless.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: '',
    );
    await pushOrbit(ownerless, count: 26);
    recorders.remove(ownerless);
    ownerless.dispose();

    final guest = recorder();
    expect(await guest.findRecoverable(capturedBy: ''), isEmpty);
    recorders.remove(guest);
    guest.dispose();

    signInSpatialAccount('account-a', 'wallet-a');
    final firstAccount = recorder();
    final firstOffer =
        (await firstAccount.findRecoverable(capturedBy: '')).single;
    expect(await firstAccount.resumeInterrupted(firstOffer), isTrue);
    expect(firstAccount.frameCount, 26);

    signInSpatialAccount('account-b', 'wallet-b');
    await firstAccount.saved;
    final secondAccount = recorder();
    final secondOffer =
        (await secondAccount.findRecoverable(capturedBy: '')).single;
    expect(await secondAccount.resumeInterrupted(secondOffer), isTrue);
    expect(secondAccount.frameCount, 26);
  });

  test('a wallet-named unfinished recording stays with that wallet account',
      () async {
    final walletOwned = recorder();
    await walletOwned.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await pushOrbit(walletOwned, count: 26);
    recorders.remove(walletOwned);
    walletOwned.dispose();

    signInSpatialAccount('account-b', 'wallet-b');
    final otherAccount = recorder();
    expect(
      await otherAccount.findRecoverable(capturedBy: 'account-b'),
      isEmpty,
    );

    signInSpatialAccount('account-a', 'wallet-current');
    final owningAccount = recorder();
    final offered = await owningAccount.findRecoverable(
      capturedBy: 'account-a',
      alsoCapturedBy: <String>{'wallet-a'},
    );
    expect(offered, hasLength(1));
    expect(await owningAccount.resumeInterrupted(offered.single), isTrue);
  });

  test('a waiting request is sent only under its own account', () async {
    final node = _CountingNode();
    signInSpatialAccount('account-a', 'wallet-a');
    await seed('mine', owner: 'wallet-a');
    final library = await open(node: node);
    await library.openNetworkRequest('mine');
    final before = await onDisk('mine');

    signInSpatialAccount('account-b', 'wallet-b');
    expect(await library.advanceNetworkRequest('mine'), isFalse);
    signOutSpatialAccount();
    expect(await library.advanceNetworkRequest('mine'), isFalse);
    expect(node.searches, 0);
    expect(await onDisk('mine'), before);

    signInSpatialAccount('account-a', 'wallet-a');
    expect(await library.advanceNetworkRequest('mine'), isFalse);
    expect(node.searches, 1);
  });

  test('a request left open at start waits for its account', () async {
    final node = _CountingNode();
    signInSpatialAccount('account-a', 'wallet-a');
    await seed('mine', owner: 'wallet-a');
    await (await open(node: node)).openNetworkRequest('mine');
    signOutSpatialAccount();

    final restarted = SpatialLibraryProvider(
      store: store,
      legacyCaptureRoot: captures,
      pollInterval: const Duration(milliseconds: 1),
      providerSearchInterval: const Duration(milliseconds: 1),
    );
    libraries.add(restarted);
    restarted.bindNode(node);
    await restarted.initialize();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(node.searches, 0);

    signInSpatialAccount('account-a', 'wallet-a');
    // A busy machine takes longer than the search's own pause.
    for (var i = 0; i < 100 && node.searches == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(node.searches, greaterThan(0));
  });

  Future<SpatialCaptureProvider> pausedByA() async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-a');
    capture.pause(SpatialCapturePauseReason.user);
    return capture;
  }

  Future<List<InterruptedSpatialCapture>> unfinished() =>
      SpatialCaptureStore.findInterrupted(root: captures, allAccounts: true);

  test('a paused capture is not the next account\'s to use', () async {
    final capture = await pausedByA();
    final directory = (await unfinished()).single.directory;

    signInSpatialAccount('account-b', 'wallet-b');
    expect(capture.state, SpatialCaptureState.idle);
    expect(capture.frameCount, 0);
    expect(capture.artworkId, isNull);
    capture.resume();
    expect(capture.state, SpatialCaptureState.idle);
    await expectLater(
      capture.finish(),
      throwsA(isA<SpatialCaptureNotReadyException>()),
    );
    await capture.discard();
    expect(await directory.exists(), isTrue);
    expect(await store.list(), isEmpty);
  });

  test('A pauses, B records the same artwork, A gets all of it back', () async {
    final capture = await pausedByA();
    final mine = (await unfinished()).single;

    signOutSpatialAccount();
    signInSpatialAccount('account-b', 'wallet-b');
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-b',
    );
    await pushOrbit(capture, count: 5);
    await capture.discard();

    signInSpatialAccount('account-a', 'wallet-a');
    final offered = await capture.findRecoverable(capturedBy: 'wallet-a');
    expect(offered.single.directory.path, mine.directory.path);
    expect(await capture.resumeInterrupted(offered.single), isTrue);
    expect(capture.frameCount, 26);
    final record = await capture.finish();
    expect(record.sampleCount, 26);
    expect(record.ownerAccountId, 'account-a');
  });

  test('a sample being written when the account changes is kept', () async {
    final capture = await pausedByA();
    capture.resume();
    final writing = capture.offerFrame(orbitFrame(26), isTracking: true);
    signInSpatialAccount('account-b', 'wallet-b');
    await writing;
    expect(capture.frameCount, 0);

    signInSpatialAccount('account-a', 'wallet-a');
    final offered = await capture.findRecoverable(capturedBy: 'wallet-a');
    expect(await capture.resumeInterrupted(offered.single), isTrue);
    expect(capture.frameCount, 27);
  });

  test('an offer left open cannot be taken up by another account', () async {
    final capture = await pausedByA();
    signInSpatialAccount('account-b', 'wallet-b');
    signInSpatialAccount('account-a', 'wallet-a');
    final offered =
        (await capture.findRecoverable(capturedBy: 'wallet-a')).single;

    signInSpatialAccount('account-b', 'wallet-b');
    expect(await capture.resumeInterrupted(offered), isFalse);
    await capture.discardInterrupted(offered);
    expect(capture.state, SpatialCaptureState.idle);
    expect(await offered.directory.exists(), isTrue);
  });

  test(
      'an unfinished recording is offered to its account whatever wallet '
      'the phone holds now', () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-gone');
    expect(
      await capture.findRecoverable(capturedBy: 'account-a'),
      hasLength(1),
    );
  });

  test('a continuation saved while the account changes stays one record',
      () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-a');
    final first = await capture.finish();
    expect(await capture.continueCapture(first), isTrue);
    capture.resume();
    await pushOrbit(capture, count: 4, from: 26);
    final saving = capture.finish();
    signInSpatialAccount('account-b', 'wallet-b');
    final second = await saving;

    expect(second.localSpatialId, first.localSpatialId);
    expect(second.sampleCount, 30);
    expect(await store.list(), hasLength(1));
    expect(capture.state, SpatialCaptureState.idle);
    expect(capture.captureId, isNull);
  });

  test('another account\'s record cannot be continued', () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-a');
    final record = await capture.finish();
    signInSpatialAccount('account-b', 'wallet-b');
    // Not loaded yet: the lookup reads the disk itself.
    final library = SpatialLibraryProvider(store: store);
    libraries.add(library);
    expect(await library.ownedRecord(record.localSpatialId), isNull);
    expect(await capture.continueCapture(record), isFalse);
    expect(capture.state, isNot(SpatialCaptureState.paused));

    signInSpatialAccount('account-a', 'wallet-a');
    expect(await library.ownedRecord(record.localSpatialId), isNotNull);
  });

  test('a wallet record looked up by A cannot continue after B signs in',
      () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-a');
    final made = await capture.finish();
    final legacy = made.copyWith(ownerAccountId: null, ownerId: 'wallet-a');
    await store.save(legacy);

    final library = await open();
    final ownership = library.ownership;
    final lookedUp = await library.ownedRecord(
      legacy.localSpatialId,
      ownership: ownership,
    );
    expect(lookedUp, isNotNull);
    final before = await onDisk(legacy.localSpatialId);

    signInSpatialAccount('account-b', 'wallet-b');

    expect(await library.ownedRecord(legacy.localSpatialId), isNull);
    expect(
      await capture.continueCapture(lookedUp!, ownership: ownership),
      isFalse,
    );
    expect(await onDisk(legacy.localSpatialId), before);
  });

  test('a capture with no account or wallet owner can still be continued',
      () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-a');
    final made = await capture.finish();
    final unowned = made.copyWith(ownerAccountId: null, ownerId: null);
    await store.save(unowned);

    final manifestFile = File('${made.sourcePath}/metadata.json');
    final manifest =
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    final metadata = Map<String, dynamic>.from(
      manifest['metadata'] as Map<String, dynamic>,
    )
      ..remove('ownerAccountId')
      ..['capturedBy'] = null;
    manifest['metadata'] = metadata;
    await manifestFile.writeAsString(jsonEncode(manifest));

    signInSpatialAccount('account-b', 'wallet-b');
    final library = await open();
    final owner = library.ownership;
    final lookedUp = await library.ownedRecord(
      unowned.localSpatialId,
      ownership: owner,
    );

    expect(lookedUp, isNotNull);
    expect(await capture.continueCapture(lookedUp!, ownership: owner), isTrue);
    expect(capture.frameCount, 26);
  });

  test(
      'an old record filed under the wallet whose key is on the phone is '
      'shown, and is not claimed', () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-key');
    final made = await capture.finish();
    await store.save(made.copyWith(ownerAccountId: null));
    final library = await open();
    final wallet = _Signer('wallet-key')..signing = false;
    library.bindSigner(wallet);

    // An address the app remembers is not a key on this phone.
    expect(library.records, isEmpty);
    expect(library.hidesOthers, isTrue);

    var announced = 0;
    library.addListener(() => announced++);
    wallet.sign(true);
    expect(announced, 1);
    expect(library.records, hasLength(1));
    expect(library.hidesOthers, isFalse);
    expect(library.ownerAliases, contains('wallet-key'));

    final branch = await library.createRevision(made.localSpatialId);
    expect(branch.ownerAccountId, isNull);
    expect(branch.ownerId, 'wallet-key');
    expect((await store.get(made.localSpatialId))!.ownerAccountId, isNull);

    wallet.sign(false);
    expect(library.records, isEmpty);
    signOutSpatialAccount();
    expect(library.hidesOthers, isFalse);
    expect(library.ownerAliases, isEmpty);
  });

  test(
      'a failed start-up pass is run again by Retry, without taking the '
      'capture in hand', () async {
    final failing = _FailingPass(libraryRoot);
    signInSpatialAccount('account-a', 'wallet-a');
    final library = SpatialLibraryProvider(
      store: failing,
      legacyCaptureRoot: captures,
    );
    libraries.add(library);
    await library.initialize();
    expect(library.error, isNotNull);

    final capture = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: failing,
    );
    recorders.add(capture);
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
    );
    await pushOrbit(capture, count: 3);
    final held = (await unfinished()).single.directory;

    failing.fail = false;
    await library.reload();
    expect(library.error, isNull);
    expect(await held.exists(), isTrue);
    expect(library.records, isEmpty);
  });
  test('resuming the capture that is still held goes on with it', () async {
    final capture = await pausedByA();
    final offered =
        (await capture.findRecoverable(capturedBy: 'wallet-a')).single;

    expect(await capture.resumeInterrupted(offered), isTrue);
    expect(await offered.directory.exists(), isTrue);
    expect(capture.frameCount, 26);
    expect((await capture.finish()).sampleCount, 26);
  });

  test('continuing another record saves the unfinished capture first',
      () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = await recording(capturedBy: 'wallet-a');
    final record = await capture.finish();
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await pushOrbit(capture, count: 7);

    expect(await capture.continueCapture(record), isTrue);
    expect(capture.frameCount, 26);
    final offered = await capture.findRecoverable(capturedBy: 'wallet-a');
    expect(offered.single.sampleCount, 7);
    expect(await capture.resumeInterrupted(offered.single), isTrue);
    expect(capture.frameCount, 7);
  });

  test('neither a new capture nor a reset throws an unfinished one away',
      () async {
    final capture = await pausedByA();
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await pushOrbit(capture, count: 3);
    await capture.reset();

    final offered = await capture.findRecoverable(capturedBy: 'wallet-a');
    expect(
      offered.map((item) => item.sampleCount).toList()..sort(),
      <int>[3, 26],
    );
  });

  test('a finish that fails after a switch leaves the capture for its account',
      () async {
    signInSpatialAccount('account-a', 'wallet-a');
    final failing = SpatialLibraryStore(
      root: libraryRoot,
      beforeRecordCommit: (_) async {
        signInSpatialAccount('account-b', 'wallet-b');
        throw const FileSystemException('disk full');
      },
    );
    final capture = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: failing,
    );
    recorders.add(capture);
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await pushOrbit(capture, count: 26);

    await expectLater(capture.finish(), throwsA(isA<FileSystemException>()));
    expect(capture.state, SpatialCaptureState.idle);
    expect(capture.error, isNull);

    signInSpatialAccount('account-a', 'wallet-a');
    final offered = await capture.findRecoverable(capturedBy: 'wallet-a');
    expect(await capture.resumeInterrupted(offered.single), isTrue);
    expect(capture.frameCount, 26);
  });

  /// A recording and a record store whose next [failures] saves fail.
  Future<(SpatialCaptureProvider, _FullDisk)> onFullDisk() async {
    signInSpatialAccount('account-a', 'wallet-a');
    final disk = _FullDisk(libraryRoot);
    final capture = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: disk,
    );
    recorders.add(capture);
    await capture.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await pushOrbit(capture, count: 26);
    return (capture, disk);
  }

  void expectResumable(SpatialCaptureProvider capture) {
    expect(capture.state, SpatialCaptureState.paused);
    expect(capture.pauseReason, SpatialCapturePauseReason.user);
    expect(capture.error, isNull);
    expect(capture.canFinish, isTrue);
  }

  test('Resume works after each failed Finish, and every frame is kept',
      () async {
    final (capture, disk) = await onFullDisk();
    disk.failures = 3;
    for (var attempt = 0; attempt < 3; attempt++) {
      await expectLater(capture.finish(), throwsA(isA<FileSystemException>()));
      expect(capture.state, SpatialCaptureState.error);
      final offered =
          (await capture.findRecoverable(capturedBy: 'wallet-a')).single;
      expect(await capture.resumeInterrupted(offered), isTrue);
      expectResumable(capture);
      capture.resume();
      await pushOrbit(capture, count: 4, from: 26 + attempt * 4);
    }

    final record = await capture.finish();
    expect(record.sampleCount, 38);
    final source = await SpatialCaptureStore.open(Directory(record.sourcePath));
    expect(source!.sampleCount, 38);
    for (final sample in source.samples) {
      expect(
        await File('${record.sourcePath}/${sample.rgbPath}').exists(),
        isTrue,
      );
    }
  });

  test('Continue capture works again after a failed Finish', () async {
    final (capture, disk) = await onFullDisk();
    final first = await capture.finish();
    expect(await capture.continueCapture(first), isTrue);
    capture.resume();
    await pushOrbit(capture, count: 4, from: 26);
    disk.failures = 2;
    for (var attempt = 0; attempt < 2; attempt++) {
      await expectLater(capture.finish(), throwsA(isA<FileSystemException>()));
      expect(await capture.continueCapture(first), isTrue);
      expectResumable(capture);
    }
    expect((await capture.finish()).sampleCount, 30);
  });

  /// A saved record, continued with four more views and not finished.
  Future<(SpatialCaptureProvider, _FullDisk, SpatialLibraryRecord)>
      continued() async {
    final (capture, disk) = await onFullDisk();
    final made = await capture.finish();
    await disk.save(made.copyWith(nodeCaptureId: 'node-1'));
    final record = (await disk.get(made.localSpatialId))!;
    expect(await capture.continueCapture(record), isTrue);
    capture.resume();
    await pushOrbit(capture, count: 4, from: 26);
    return (capture, disk, record);
  }

  Future<void> expectFolded(SpatialLibraryRecord before) async {
    final after = (await store.get(before.localSpatialId))!;
    expect(after.sampleCount, 30);
    expect(after.sourceBytes, greaterThan(before.sourceBytes));
    expect(after.nodeCaptureId, isNull);
    expect(after.ownerAccountId, 'account-a');
  }

  test('views added before an account change reach the record', () async {
    final (capture, _, record) = await continued();
    signInSpatialAccount('account-b', 'wallet-b');
    await capture.saved;
    await expectFolded(record);
  });

  test('views added before continuing another record reach the record',
      () async {
    final (capture, _, record) = await continued();
    final other = SpatialCaptureProvider(
      policy: eagerPolicy,
      storageRoot: captures,
      libraryStore: store,
    );
    recorders.add(other);
    await other.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-a',
    );
    await pushOrbit(other, count: 26);
    final second = await other.finish();

    expect(await capture.continueCapture(second), isTrue);
    await expectFolded(record);
  });

  test('a record that is another account\'s by then is left as it was',
      () async {
    final (capture, disk, record) = await continued();
    await disk.save(record.copyWith(ownerAccountId: 'account-b'));
    signInSpatialAccount('account-b', 'wallet-b');
    await capture.saved;
    expect((await store.get(record.localSpatialId))!.sampleCount, 26);
  });

  test('a record that could not be written then is caught up later', () async {
    final (capture, disk, record) = await continued();
    disk.failures = 1;
    signInSpatialAccount('account-b', 'wallet-b');
    await capture.saved;
    expect((await store.get(record.localSpatialId))!.sampleCount, 26);

    signInSpatialAccount('account-a', 'wallet-a');
    expect(await capture.continueCapture(record), isTrue);
    expect(capture.frameCount, 30);
    expect((await capture.finish()).sampleCount, 30);
  });

  test('a continuation whose Finish fails after a switch still reaches it',
      () async {
    final (capture, disk, record) = await continued();
    disk
      ..failures = 1
      ..onFailure = () => signInSpatialAccount('account-b', 'wallet-b');
    await expectLater(capture.finish(), throwsA(isA<FileSystemException>()));
    await capture.saved;
    await expectFolded(record);
    // The session was emptied by then; its coverage was read before.
    final after = (await store.get(record.localSpatialId))!;
    expect(after.coverageMetadata['viewpointCount'], greaterThan(0));
  });

  test('the start-up read says it is loading, also on Retry', () async {
    final gated = _FailingPass(libraryRoot)..gate = Completer<void>();
    signInSpatialAccount('account-a', 'wallet-a');
    final library = SpatialLibraryProvider(
      store: gated,
      legacyCaptureRoot: captures,
    );
    libraries.add(library);
    final first = library.initialize();
    expect(library.loading, isTrue);
    gated.gate!.complete();
    await first;
    expect(library.loading, isFalse);
    expect(library.error, isNotNull);

    gated
      ..fail = false
      ..gate = Completer<void>();
    final again = library.reload();
    expect(library.loading, isTrue);
    expect(library.error, isNull);
    gated.gate!.complete();
    await again;
    expect(library.loading, isFalse);
  });

  test('the start-up read waits for the account, and runs once', () async {
    await seed('mine', owner: 'wallet-a');
    final counted = _FailingPass(libraryRoot)..fail = false;
    final library = SpatialLibraryProvider(
      store: counted,
      legacyCaptureRoot: captures,
    );
    libraries.add(library);
    final commit = BackendApiService()
        .setAuthToken(spatialSessionToken('account-a', wallet: 'wallet-a'))
        .then((_) {}, onError: (_) {});
    // The sign-in names its account once earlier cleanup is out of the way.
    for (var i = 0;
        i < 100 && !BackendApiService().hasPendingAccountSwitch;
        i++) {
      await Future<void>.value();
    }
    expect(BackendApiService().hasPendingAccountSwitch, isTrue);
    await library.initialize();
    expect(counted.passes, 0);
    await commit;

    signInSpatialAccount('account-a', 'wallet-a');
    await library.initialize();
    await library.initialize();
    for (var i = 0; i < 100 && library.records.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(counted.passes, 1);
    expect(ids(library.records), <String>{'mine'});
  });
}

class _FullDisk extends SpatialLibraryStore {
  _FullDisk(Directory root) : super(root: root);

  int failures = 0;
  void Function()? onFailure;

  void _write() {
    if (failures <= 0) return;
    failures--;
    onFailure?.call();
    throw const FileSystemException('disk full');
  }

  @override
  Future<SpatialLibraryRecord> reconcileCaptureSource(
    String localSpatialId, {
    required int sampleCount,
    required int sourceBytes,
    required bool hasDepth,
    required Map<String, dynamic> coverageMetadata,
    required Map<String, dynamic> qualityMetadata,
  }) async {
    _write();
    return super.reconcileCaptureSource(
      localSpatialId,
      sampleCount: sampleCount,
      sourceBytes: sourceBytes,
      hasDepth: hasDepth,
      coverageMetadata: coverageMetadata,
      qualityMetadata: qualityMetadata,
    );
  }

  @override
  Future<SpatialLibraryRecord> promoteCapture(
    SpatialCaptureStore capture, {
    Map<String, dynamic> coverageMetadata = const <String, dynamic>{},
    Map<String, dynamic> qualityMetadata = const <String, dynamic>{},
    String? artworkTitleSnapshot,
    String? artistNameSnapshot,
    String? markerLabelSnapshot,
    int revision = 1,
    String? parentLocalSpatialId,
    int? parentPublicVersion,
  }) async {
    if (failures > 0) {
      // The disk fills after the source is copied, at the record itself.
      final failing = SpatialLibraryStore(
        root: await root(),
        beforeRecordCommit: (_) async => _write(),
      );
      return failing.promoteCapture(capture);
    }
    return super.promoteCapture(capture, coverageMetadata: coverageMetadata);
  }

  @override
  Future<SpatialLibraryRecord> applyContinuedCapture(
    String localSpatialId, {
    required int sampleCount,
    required int sourceBytes,
    required bool hasDepth,
    Map<String, dynamic> coverageMetadata = const <String, dynamic>{},
    Map<String, dynamic> qualityMetadata = const <String, dynamic>{},
  }) async {
    _write();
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

class _FailingPass extends SpatialLibraryStore {
  _FailingPass(Directory root) : super(root: root);

  bool fail = true;
  int passes = 0;
  Completer<void>? gate;

  @override
  Future<List<SpatialLibraryRecord>> recoverInterruptedProcessing() async {
    passes++;
    await gate?.future;
    if (fail) throw const FormatException('broken legacy capture');
    return super.recoverInterruptedProcessing();
  }
}

class _Signer extends WalletProvider {
  _Signer(this.address) : super(deferInit: true);

  final String address;
  bool signing = false;

  void sign(bool value) {
    signing = value;
    notifyListeners();
  }

  @override
  String? get currentWalletAddress => address;

  @override
  bool get hasSigner => signing;
}

/// A paired node with no provider to offer, counting how often it is asked.
class _CountingNode extends KubusNodeProvider {
  _CountingNode() : super(service: KubusNodeService(isWeb: false));

  int searches = 0;

  @override
  bool get isPaired => true;

  @override
  Future<List<KubusComputeCandidate>> loadComputeCandidates({
    required int inputBytes,
    int minimumVramBytes = 0,
  }) async {
    searches++;
    return const <KubusComputeCandidate>[];
  }
}
