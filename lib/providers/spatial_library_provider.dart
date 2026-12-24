import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../models/kubus_node_models.dart';
import '../models/spatial_capture_target.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/kubus_node_service.dart';
import '../services/node/node_transfer_cancellation.dart';
import '../services/spatial_capture_store.dart';
import '../services/spatial_library_store.dart';
import '../services/spatial_node_upload.dart';
import '../services/spatial_result_importer.dart';
import '../services/spatial_web_delivery.dart';
import '../utils/wallet_utils.dart';
import 'kubus_node_provider.dart';
import 'profile_provider.dart';
import 'wallet_provider.dart';

/// How the user's own paired Node can be reached right now.
enum SpatialOwnNodeReachability {
  /// No Node is paired to this device.
  unpaired,

  /// Reachable on the local network.
  localNetwork,

  /// Reachable over remote HTTPS. Still the user's own Node.
  remote,
}

abstract class SpatialPublicationClient {
  Future<Map<String, dynamic>> publish({
    required Map<String, dynamic> spatial,
    required String artworkId,
    String? markerId,
  });
}

class BackendSpatialPublicationClient implements SpatialPublicationClient {
  BackendSpatialPublicationClient({BackendApiService? api})
      : _api = api ?? BackendApiService();

  final BackendApiService _api;

  @override
  Future<Map<String, dynamic>> publish({
    required Map<String, dynamic> spatial,
    required String artworkId,
    String? markerId,
  }) =>
      _api.publishExistingSpatialCid(
        spatial: spatial,
        artworkId: artworkId,
        markerId: markerId,
      );
}

/// App-wide controller for private captures, processing and publication.
///
/// Capture completion itself never depends on this provider or on a Node. The
/// provider starts from already-durable records and can resume them after an
/// app restart.
///
/// The phone can hold the recordings of several accounts. [records] and every
/// call that reads or changes one record answer for the signed-in account only.
/// Nothing of the others is removed; they are back when their account is.
class SpatialLibraryProvider extends ChangeNotifier {
  SpatialLibraryProvider({
    SpatialLibraryStore? store,
    SpatialPublicationClient? publicationClient,
    Directory? legacyCaptureRoot,
    Duration pollInterval = const Duration(seconds: 2),
    Duration providerSearchInterval = const Duration(seconds: 30),
  })  : store = store ?? SpatialLibraryStore(),
        _publicationClient =
            publicationClient ?? BackendSpatialPublicationClient(),
        _legacyCaptureRoot = legacyCaptureRoot,
        _pollInterval = pollInterval,
        _providerSearchInterval = providerSearchInterval {
    _importer = SpatialResultImporter(store: this.store);
    AccountIdentity.addListener(_accountChanged);
    AccountIdentity.addSessionStartListener(_accountChanged);
  }

  final SpatialLibraryStore store;
  final SpatialPublicationClient _publicationClient;
  final Directory? _legacyCaptureRoot;
  final Duration _pollInterval;
  final Duration _providerSearchInterval;
  late final SpatialResultImporter _importer;
  KubusNodeProvider? _node;
  List<SpatialLibraryRecord> _records = const <SpatialLibraryRecord>[];
  bool _initialized = false;
  bool _loading = false;
  String? _error;

  /// Records whose persisted network request is currently being driven, so a
  /// resume sweep and a user tap cannot start two searches for one capture.
  final Set<String> _drivingNetworkRequests = <String>{};

  /// How long an unmatched network request stays open before it expires.
  static const Duration networkRequestLifetime = Duration(hours: 24);

  List<SpatialLibraryRecord> get records =>
      List.unmodifiable(_records.where(_owns));

  /// True when nobody is signed in and this phone holds recordings.
  bool get signInToSee => _viewer().account.isEmpty && _records.isNotEmpty;

  /// True when the signed-in account does not see everything this phone holds.
  bool get hidesOthers =>
      _viewer().account.isNotEmpty && _records.any((record) => !_owns(record));

  /// The ids and wallets an older recording of this account may be filed under.
  Set<String> get ownerAliases {
    final viewer = _viewer();
    return <String>{
      ...viewer.aliases,
      if (viewer.signer != null) viewer.signer!,
    };
  }

  /// The current account and its ownership names, captured for a lookup and
  /// the continuation that follows it.
  SpatialLibraryOwnership get ownership {
    final viewer = _viewer();
    return SpatialLibraryOwnership(
      account: viewer.account,
      aliases: Set<String>.unmodifiable(viewer.aliases),
      signer: viewer.signer,
    );
  }

  /// [recordFor] read from disk, for a caller that cannot wait for the list.
  Future<SpatialLibraryRecord?> ownedRecord(
    String localSpatialId, {
    SpatialLibraryOwnership? ownership,
  }) async {
    final owner = ownership ?? this.ownership;
    if (owner.account.isEmpty || this.ownership.account != owner.account) {
      return null;
    }
    final record = await store.get(localSpatialId);
    final current = this.ownership;
    return record != null &&
            current.account == owner.account &&
            owner.owns(record) &&
            current.owns(record)
        ? record
        : null;
  }

  /// True while another account is signing in: nobody's records are shown.
  bool get sessionChanging => BackendApiService().hasPendingAccountSwitch;
  bool get loading => _loading;
  String? get error => _error;

  /// One record by id, without a linear scan at every call site.
  SpatialLibraryRecord? recordFor(String localSpatialId) {
    for (final record in _records) {
      if (record.localSpatialId != localSpatialId) continue;
      return _owns(record) ? record : null;
    }
    return null;
  }

  /// The records captured for one artwork, newest first.
  ///
  /// Resolved from each record's own `artworkId`, never from a shared
  /// selection, so one artwork's drafts cannot appear under another.
  List<SpatialLibraryRecord> recordsForArtwork(String artworkId) {
    final id = artworkId.trim();
    if (id.isEmpty) return const <SpatialLibraryRecord>[];
    return records
        .where((record) => record.artworkId == id)
        .toList(growable: false);
  }

  /// Every local record in one capture lineage, oldest revision first.
  List<SpatialLibraryRecord> lineageOf(SpatialLibraryRecord record) {
    var root = record;
    // Walk to the oldest ancestor still on the device.
    final guard = <String>{root.localSpatialId};
    while (root.parentLocalSpatialId != null) {
      final parent = recordFor(root.parentLocalSpatialId!);
      if (parent == null || !guard.add(parent.localSpatialId)) break;
      root = parent;
    }
    final lineage = <SpatialLibraryRecord>[root];
    var changed = true;
    while (changed) {
      changed = false;
      for (final candidate in records) {
        if (lineage
            .any((item) => item.localSpatialId == candidate.localSpatialId)) {
          continue;
        }
        final parentId = candidate.parentLocalSpatialId;
        if (parentId == null) continue;
        if (!lineage.any((item) => item.localSpatialId == parentId)) continue;
        lineage.add(candidate);
        changed = true;
      }
    }
    lineage.sort((a, b) => a.revision.compareTo(b.revision));
    return List<SpatialLibraryRecord>.unmodifiable(lineage);
  }

  bool _disposed = false;

  ProfileProvider? _profile;
  String _profileAliases = '';

  /// The held profile names the account's profile id and wallet, which records
  /// of earlier builds were filed under.
  void bindProfile(ProfileProvider profile) {
    if (identical(_profile, profile)) return;
    _profile?.removeListener(_profileChanged);
    _profile = profile..addListener(_profileChanged);
  }

  WalletProvider? _wallet;

  /// The wallet whose key is on this phone also names older recordings.
  void bindSigner(WalletProvider wallet) {
    if (identical(_wallet, wallet)) return;
    _wallet?.removeListener(_profileChanged);
    _wallet = wallet..addListener(_profileChanged);
  }

  void _profileChanged() {
    final aliases = ownerAliases.join('|');
    if (aliases == _profileAliases) return;
    _profileAliases = aliases;
    notifyListeners();
    if (_initialized) unawaited(_catchUpAndRead());
  }

  void _accountChanged() {
    notifyListeners();
    // A request left waiting for this account goes on now.
    if (_initialized) {
      unawaited(_catchUpAndRead());
      unawaited(resumeNetworkRequests());
    } else if (_initializeAsked) {
      unawaited(initialize());
    }
  }

  /// Who is looking: the signed-in account, and the ids and wallets that older
  /// records may name it by. Signed out, and while another account is signing
  /// in, it is nobody.
  ({String account, Set<String> aliases, String? signer}) _viewer() {
    final api = BackendApiService();
    final account = api.hasPendingAccountSwitch ? '' : api.authAccountKey;
    if (account.isEmpty) {
      return (account: '', aliases: const <String>{}, signer: null);
    }
    final profile = _profile?.currentUser;
    final wallet = _wallet;
    // A remembered address is not a key: only a connected signer counts.
    final signer = wallet != null && wallet.hasSigner
        ? (wallet.currentWalletAddress ?? '').trim()
        : '';
    return (
      account: account,
      aliases: <String>{
        for (final value in <String?>[
          account,
          api.authWalletAddress,
          profile?.id,
          profile?.accountId,
          profile?.walletAddress,
        ])
          if ((value ?? '').trim().isNotEmpty) value!.trim(),
      },
      signer: signer.isEmpty ? null : signer,
    );
  }

  bool _owns(SpatialLibraryRecord record) => ownership.owns(record);

  static bool _namesAccount(String? owner, Set<String> aliases) =>
      owner == null || aliases.any((alias) => WalletUtils.equals(alias, owner));

  /// The stored record, refused to anyone it does not belong to.
  Future<SpatialLibraryRecord> _owned(String localSpatialId) async {
    final record = await store.get(localSpatialId);
    if (record == null || !_owns(record)) throw StateError('record_missing');
    return record;
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_accountChanged);
    AccountIdentity.removeSessionStartListener(_accountChanged);
    _profile?.removeListener(_profileChanged);
    _wallet?.removeListener(_profileChanged);
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  void bindNode(KubusNodeProvider node) {
    if (identical(_node, node)) return;
    _node = node;
  }

  bool _initializeAsked = false;

  /// Runs the start-up pass and reads the list, once. While another account is
  /// signing in it waits, and runs when that account is in.
  Future<void> initialize() async {
    _initializeAsked = true;
    if (_initialized || sessionChanging) return;
    _initialized = true;
    _startReading();
    await _prepare();
    await _readRecords();
    // A request the user made before closing the app is still their request.
    await resumeNetworkRequests();
  }

  /// Why the start-up pass over earlier captures failed, if it did. With nothing
  /// to list, that is a failed read, not an empty library.
  String? _prepareError;

  Future<void>? _preparing;

  Future<void> _prepare() => _preparing ??= () async {
        try {
          final legacyRoot =
              _legacyCaptureRoot ?? await SpatialCaptureStore.defaultRoot();
          await store.migrateLegacy(legacyRoot);
          await store.recoverInterruptedProcessing();
          await _catchUpSources();
          _prepareError = null;
        } catch (error) {
          _prepareError = error.toString();
        } finally {
          _preparing = null;
        }
      }();

  /// A continuation cut off before Finish left its views in the record's
  /// source while the record still counts the earlier ones, so processing
  /// would work from an outdated copy. The files on disk decide which indexed
  /// views remain before the record is brought up to date. True when a record
  /// changed.
  Future<bool> _catchUpSources() async {
    var changed = false;
    for (final record in await store.list()) {
      if (!_owns(record) || !record.rawPresent || record.sourcePath.isEmpty) {
        continue;
      }
      try {
        if (store.heldCaptureIds.contains(record.localSpatialId)) continue;
        final source =
            await SpatialCaptureStore.open(Directory(record.sourcePath));
        if (source == null) continue;
        await source.retainExistingSamples();
        if (source.sampleCount == record.sampleCount &&
            source.bytesWritten == record.sourceBytes &&
            source.depthObserved == record.hasDepth) {
          continue;
        }
        final quality = <String, dynamic>{
          'acceptedSamples': source.sampleCount,
          'depthAvailable': source.depthObserved,
        };
        if (source.sampleCount == 0) {
          // No picture is left: nothing to go on with or to process.
          await store.reconcileCaptureSource(
            record.localSpatialId,
            sampleCount: 0,
            sourceBytes: source.bytesWritten,
            hasDepth: false,
            coverageMetadata: const <String, dynamic>{},
            qualityMetadata: quality,
          );
        } else {
          await store.applyContinuedCapture(
            record.localSpatialId,
            sampleCount: source.sampleCount,
            sourceBytes: source.bytesWritten,
            hasDepth: source.depthObserved,
            qualityMetadata: quality,
          );
        }
        changed = true;
      } catch (error) {
        if (kDebugMode) {
          AppConfig.debugPrint('SpatialLibraryProvider: catch-up: $error');
        }
      }
    }
    return changed;
  }

  /// The same for an account that came in after the start-up pass.
  Future<void> _catchUpAndRead() async {
    try {
      await _preparing;
      if (!_disposed && await _catchUpSources()) await _readRecords();
    } catch (error) {
      if (kDebugMode) {
        AppConfig.debugPrint('SpatialLibraryProvider: catch-up: $error');
      }
    }
  }

  /// Reads the list again. A start-up pass that failed and left nothing to show
  /// is run again first; with records listed, work may be running on them and
  /// the pass would mark it as interrupted.
  Future<void> reload() async {
    _startReading();
    if (_prepareError != null && _records.isEmpty) {
      await _prepare();
    } else {
      // A start-up pass still running has not finished moving records in.
      await _preparing;
    }
    await _readRecords();
  }

  void _startReading() {
    _loading = true;
    _error = null;
    notifyListeners();
  }

  Future<void> _readRecords() async {
    _startReading();
    try {
      _records = await store.list();
      if (_records.isEmpty) _error = _prepareError;
    } catch (error) {
      _error = error.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<SpatialLibraryRecord> processWithOwnNode(
    String localSpatialId,
  ) async {
    await _owned(localSpatialId);
    final node = _requireNode();
    try {
      var record = await _uploadToNode(localSpatialId, node);
      if (node.snapshot?.capabilityAvailable('spatial.reconstruction') !=
          true) {
        await node.refresh();
      }
      if (node.snapshot?.capabilityAvailable('spatial.reconstruction') !=
          true) {
        throw StateError('processor_unavailable');
      }
      await store.updateProcessing(
        localSpatialId,
        SpatialLibraryProcessingState.queued,
        target: 'ownNode',
      );
      // The session can have changed during the upload.
      if (!_owns(record)) throw const NodeTransferCancelledException();
      // Choosing the user's own Node retires any open network request: two
      // processors racing on one capture is never what the user asked for.
      await _retireNetworkRequest(localSpatialId);
      var job = await _startReconstruction(node, record);
      if (job == null) {
        // The node holds a replica it can no longer process. The raw capture
        // is still here, so the replica is replaced rather than the user
        // being told to reprocess something that cannot work. The node's
        // idempotency key maps the repaired upload onto the same logical
        // replica, so this cannot leave two.
        record = await _replaceNodeReplica(localSpatialId, node);
        // Straight through this time: a repaired package that is still
        // refused is a real disagreement, and must surface as one.
        job = await node.startReconstruction(
          captureId: record.nodeCaptureId!,
          artworkId: record.artworkId,
          markerId: record.markerId,
        );
      }
      await store.recordJob(
        localSpatialId,
        jobId: job.id,
        state: SpatialLibraryProcessingState.queued,
      );
      while (true) {
        // The result waits on the node until its account is back.
        if (!_owns(record) && !_disposed) {
          await Future<void>.delayed(_pollInterval);
          continue;
        }
        final current = await node.service.getJob(job.id);
        if (current.state == 'completed') {
          final spatialId = current.output?['id']?.toString() ?? '';
          if (spatialId.isEmpty) throw StateError('spatial_result_missing');
          record = await _importer.importFromNode(
            localSpatialId: localSpatialId,
            spatialId: spatialId,
            node: node.service,
          );
          await reload();
          return record;
        }
        if (current.state == 'failed' || current.state == 'cancelled') {
          throw _NodeJobFailed(
            current.error?['code']?.toString() ?? '',
            cancelled: current.state == 'cancelled',
          );
        }
        await store.updateProcessing(
          localSpatialId,
          current.state == 'queued'
              ? SpatialLibraryProcessingState.queued
              : SpatialLibraryProcessingState.processing,
          target: 'ownNode',
        );
        await Future<void>.delayed(_pollInterval);
      }
    } catch (error) {
      await _recordProcessingFailure(localSpatialId, error);
      rethrow;
    }
  }

  /// Processes on a provider the caller has already chosen, and waits.
  ///
  /// Built on the same persisted request as [requestNetworkProcessing] rather
  /// than beside it, so there is one network state machine: a caller that
  /// awaits and a caller that walks away see the same durable record.
  Future<SpatialLibraryRecord> processWithNetwork(
    String localSpatialId,
    KubusComputeCandidate provider,
  ) async {
    await _owned(localSpatialId);
    final now = DateTime.now().toUtc();
    final opened = SpatialNetworkRequest(
      state: SpatialNetworkRequestState.networkRequested,
      requestedAt: now,
      updatedAt: now,
      requestId: 'netreq-${now.microsecondsSinceEpoch}',
    );
    await store.recordNetworkRequest(
      localSpatialId,
      opened,
      processingState: SpatialLibraryProcessingState.waitingForProcessor,
    );
    if (!await _startRemoteJob(localSpatialId, opened, provider)) {
      throw StateError(
        (await store.get(localSpatialId))?.networkRequest?.failureCode ??
            'network_compute_failed',
      );
    }
    while (!_disposed) {
      if (await advanceNetworkRequest(localSpatialId)) break;
      await Future<void>.delayed(_pollInterval);
    }
    final settled = await store.get(localSpatialId);
    if (settled?.networkRequest?.state != SpatialNetworkRequestState.complete) {
      throw StateError(
        settled?.networkRequest?.failureCode ?? 'network_compute_failed',
      );
    }
    await reload();
    return settled!;
  }

  Future<List<KubusComputeCandidate>> loadNetworkCandidates(
    SpatialLibraryRecord record,
  ) =>
      _requireNode().loadComputeCandidates(inputBytes: record.sourceBytes);

  /// Whether the paired Node is reachable and, if so, how.
  ///
  /// "My Node over the LAN" and "my Node over HTTPS" are the same Node and the
  /// same trust relationship; only the route differs. Neither is the same as
  /// a third party's GPU, so the UI must never present them as one list of
  /// interchangeable processors.
  SpatialOwnNodeReachability get ownNodeReachability {
    final node = _node;
    if (node == null || !node.isPaired) {
      return SpatialOwnNodeReachability.unpaired;
    }
    return node.service.isEndpointOnLocalNetwork
        ? SpatialOwnNodeReachability.localNetwork
        : SpatialOwnNodeReachability.remote;
  }

  // ---------------------------------------------------------------------
  // Association and local metadata
  // ---------------------------------------------------------------------

  /// Repoints a record at a different artwork and/or marker.
  ///
  /// Refuses to touch a published record: its association is part of what the
  /// public archive claims. The caller branches a revision instead.
  Future<SpatialLibraryRecord> updateAssociation(
    String localSpatialId,
    SpatialCaptureTarget target,
  ) async {
    await _owned(localSpatialId);
    final record = await store.updateAssociation(
      localSpatialId,
      artworkId: target.artworkId,
      markerId: target.markerId,
      artworkTitleSnapshot: target.artworkTitleSnapshot,
      artistNameSnapshot: target.artistNameSnapshot,
      markerLabelSnapshot: target.markerLabelSnapshot,
    );
    await reload();
    return record;
  }

  /// Updates the user-authored name and note. Technical facts are not
  /// reachable from here.
  Future<SpatialLibraryRecord> updateMetadata(
    String localSpatialId, {
    String? displayName,
    String? note,
  }) async {
    await _owned(localSpatialId);
    final record = await store.updateLocalMetadata(
      localSpatialId,
      displayName: displayName,
      note: note,
    );
    await reload();
    return record;
  }

  /// Branches a new private draft from an existing record.
  ///
  /// The parent keeps everything it has, published archives included. The
  /// branch starts from a copy of the parent's raw source so the user extends
  /// the archive rather than restarting it.
  Future<SpatialLibraryRecord> createRevision(String localSpatialId) async {
    final parent = await _owned(localSpatialId);
    final viewer = _viewer();
    final record = await store.createRevision(
      localSpatialId,
      // A match through the phone's key alone does not claim the recording.
      ownerAccountId:
          _namesAccount(parent.ownerId, viewer.aliases) ? viewer.account : null,
      newLocalSpatialId:
          'capture-${DateTime.now().toUtc().microsecondsSinceEpoch}',
    );
    await reload();
    return record;
  }

  // ---------------------------------------------------------------------
  // Durable network compute requests
  // ---------------------------------------------------------------------

  /// Opens a durable request for network compute.
  ///
  /// Deliberately independent of whether a provider is discoverable right now:
  /// network compute is asynchronous, so "no provider answered in the last two
  /// seconds" is not a reason to withhold the option. The request is written to
  /// disk first and driven afterwards, so it survives the app being closed.
  Future<SpatialLibraryRecord> requestNetworkProcessing(
    String localSpatialId,
  ) async {
    final record = await openNetworkRequest(localSpatialId);
    unawaited(driveNetworkRequest(localSpatialId));
    return record;
  }

  /// Writes the request to disk without starting to drive it.
  ///
  /// Separated from [requestNetworkProcessing] because the durable record is
  /// the promise to the user; driving it is just how that promise gets kept.
  /// Splitting them also lets a caller step the state machine deterministically
  /// instead of racing a background loop.
  Future<SpatialLibraryRecord> openNetworkRequest(
    String localSpatialId,
  ) async {
    final current = await _owned(localSpatialId);
    if (!current.rawPresent) throw StateError('raw_source_required');
    // Network processing still uploads the raw capture through the user's
    // own paired Node (see SpatialProcessSheet's doc comment), so failing
    // fast and loud here beats persisting a request that can only fail once
    // driveNetworkRequest actually reaches _startRemoteJob's _requireNode().
    _requireNode();
    final now = DateTime.now().toUtc();
    final record = await store.recordNetworkRequest(
      localSpatialId,
      SpatialNetworkRequest(
        state: SpatialNetworkRequestState.networkRequested,
        requestedAt: now,
        updatedAt: now,
        requestId: 'netreq-${now.microsecondsSinceEpoch}',
      ),
      processingState: SpatialLibraryProcessingState.waitingForProcessor,
    );
    await reload();
    return record;
  }

  /// Withdraws an open request, telling the provider where the protocol
  /// supports it.
  Future<SpatialLibraryRecord> cancelNetworkRequest(
    String localSpatialId,
  ) async {
    final current = await _owned(localSpatialId);
    final request = current.networkRequest;
    if (request == null || !request.isCancellable) {
      throw StateError('request_not_cancellable');
    }
    final jobId = request.jobId;
    if (jobId != null && jobId.isNotEmpty) {
      try {
        await _requireNode().cancelRemoteJob(jobId);
      } catch (error) {
        // A provider we cannot reach cannot be told, but the user's intent is
        // still recorded locally rather than silently dropped.
        if (kDebugMode) {
          AppConfig.debugPrint(
            'SpatialLibrary: remote cancel not delivered: $error',
          );
        }
      }
    }
    final record = await store.recordNetworkRequest(
      localSpatialId,
      request.copyWith(
        state: SpatialNetworkRequestState.cancelled,
        updatedAt: DateTime.now().toUtc(),
      ),
      processingState: SpatialLibraryProcessingState.capturedPrivate,
    );
    await reload();
    return record;
  }

  /// Picks up every request left open by a previous run.
  ///
  /// Called during initialization so closing the app never loses a request:
  /// the capture still reads "Finding a processor" when the user comes back.
  Future<void> resumeNetworkRequests() async {
    for (final record in _records) {
      if (record.networkRequest?.isActive != true) continue;
      unawaited(driveNetworkRequest(record.localSpatialId));
    }
  }

  /// Longest gap between provider-discovery attempts.
  ///
  /// A request may stay open for a day. Asking every thirty seconds for that
  /// long is a radio wake-up roughly three thousand times for a question whose
  /// answer changes slowly, so unanswered searches back off.
  static const Duration maxProviderSearchInterval = Duration(minutes: 5);

  /// Drives one persisted request forward until it terminates.
  ///
  /// Guarded so a resume sweep and a user tap cannot search twice for one
  /// capture.
  Future<void> driveNetworkRequest(String localSpatialId) async {
    if (!_drivingNetworkRequests.add(localSpatialId)) return;
    try {
      var searchDelay = _providerSearchInterval;
      while (!_disposed) {
        if (await advanceNetworkRequest(localSpatialId)) return;
        final current = await store.get(localSpatialId);
        // A job in flight is polled steadily, and so is a request waiting for
        // its account to come back.
        final steady = current?.networkRequest?.jobId != null ||
            (current != null && !_owns(current));
        if (steady) {
          // A job in flight reports real progress, so it is polled steadily.
          searchDelay = _providerSearchInterval;
          await Future<void>.delayed(_pollInterval);
          continue;
        }
        await Future<void>.delayed(searchDelay);
        searchDelay = _nextSearchDelay(searchDelay);
      }
    } finally {
      _drivingNetworkRequests.remove(localSpatialId);
    }
  }

  Duration _nextSearchDelay(Duration current) {
    if (current <= Duration.zero) return current;
    final doubled = current * 2;
    return doubled > maxProviderSearchInterval
        ? maxProviderSearchInterval
        : doubled;
  }

  /// Advances a persisted request by exactly one step.
  ///
  /// Returns true when there is nothing left to do — the request settled, was
  /// cancelled, or the record is gone. Re-reads the record every time, so a
  /// cancel or a delete stops the loop rather than racing it.
  @visibleForTesting
  Future<bool> advanceNetworkRequest(String localSpatialId) async {
    final record = await store.get(localSpatialId);
    final request = record?.networkRequest;
    if (record == null || request == null || !request.isActive) return true;
    // Never under another session: the request stays open and untouched.
    if (!_owns(record)) return false;

    // A request nobody ever took is expired rather than left open forever.
    if (DateTime.now().toUtc().difference(request.requestedAt) >
            networkRequestLifetime &&
        request.jobId == null) {
      await _finishNetworkRequest(
        localSpatialId,
        request.copyWith(
          state: SpatialNetworkRequestState.expired,
          updatedAt: DateTime.now().toUtc(),
          failureCode: 'network_request_expired',
        ),
        SpatialLibraryProcessingState.failedRetryable,
      );
      return true;
    }

    final jobId = request.jobId;
    if (jobId != null && jobId.isNotEmpty) {
      return _pollRemoteJob(localSpatialId, record, request, jobId);
    }

    final provider = await _findProvider(localSpatialId, record, request);
    // No provider right now is not a failure: the request stays open.
    if (provider == null) return false;
    return !await _startRemoteJob(localSpatialId, request, provider);
  }

  /// Looks for a provider once. Null means "none right now", not "never".
  Future<KubusComputeCandidate?> _findProvider(
    String localSpatialId,
    SpatialLibraryRecord record,
    SpatialNetworkRequest request,
  ) async {
    if (request.state != SpatialNetworkRequestState.searchingProvider) {
      await store.recordNetworkRequest(
        localSpatialId,
        request.copyWith(
          state: SpatialNetworkRequestState.searchingProvider,
          updatedAt: DateTime.now().toUtc(),
        ),
        processingState: SpatialLibraryProcessingState.waitingForProcessor,
      );
      await reload();
    }
    if (!_owns(record)) return null;
    try {
      final candidates = await loadNetworkCandidates(record);
      return candidates.isEmpty ? null : candidates.first;
    } catch (error) {
      // An unreachable discovery service is a reason to try again later, not
      // a reason to drop the user's request.
      if (kDebugMode) {
        AppConfig.debugPrint(
          'SpatialLibrary: provider search deferred: $error',
        );
      }
      return null;
    }
  }

  /// Uploads the source and hands the job to [provider].
  ///
  /// Returns false when the loop should stop — a failure the user has to act
  /// on rather than something waiting will fix.
  Future<bool> _startRemoteJob(
    String localSpatialId,
    SpatialNetworkRequest request,
    KubusComputeCandidate provider,
  ) async {
    final offered = request.copyWith(
      state: SpatialNetworkRequestState.providerOffered,
      updatedAt: DateTime.now().toUtc(),
      providerNodeId: provider.nodeId,
      providerLabel: provider.label,
      providerTier: provider.worker['tier']?.toString(),
      queuedAhead: provider.jobsAhead,
      estimatedDurationSeconds:
          _protocolInt(provider.queue['estimatedWaitSeconds']),
      estimatedCostKub8: _protocolDouble(provider.worker['priceKub8']),
    );
    await store.recordNetworkRequest(
      localSpatialId,
      offered,
      processingState: SpatialLibraryProcessingState.waitingForProcessor,
    );
    await reload();
    try {
      final node = _requireNode();
      final record = await _uploadToNode(localSpatialId, node);
      if (!_owns(record)) throw const NodeTransferCancelledException();
      final job = await node.startRemoteReconstruction(
        captureId: record.nodeCaptureId!,
        provider: provider,
        requirements: <String, dynamic>{
          'frameCount': record.sampleCount,
          'inputBytes': record.sourceBytes,
          'reconstructionTier': 'standard',
          'iterationTier': 'standard',
          'outputTier': 'mobile_archive',
        },
      );
      await store.recordNetworkRequest(
        localSpatialId,
        offered.copyWith(
          state: SpatialNetworkRequestState.providerAccepted,
          updatedAt: DateTime.now().toUtc(),
          jobId: job.id,
        ),
        processingState: SpatialLibraryProcessingState.queued,
      );
      await reload();
      return true;
    } catch (error) {
      final current = await store.get(localSpatialId);
      if (current != null && !_owns(current)) {
        // Not a failure: the account left. The request goes on when it is back.
        await store.updateProcessing(
          localSpatialId,
          SpatialLibraryProcessingState.waitingForProcessor,
        );
        await reload();
        return true;
      }
      await _finishNetworkRequest(
        localSpatialId,
        offered.copyWith(
          state: SpatialNetworkRequestState.failed,
          updatedAt: DateTime.now().toUtc(),
          failureCode: _failureCodeFor(error),
        ),
        SpatialLibraryProcessingState.failedRetryable,
      );
      return false;
    }
  }

  /// Advances a running remote job by one poll. True means the loop is done.
  Future<bool> _pollRemoteJob(
    String localSpatialId,
    SpatialLibraryRecord record,
    SpatialNetworkRequest request,
    String jobId,
  ) async {
    final KubusRemoteComputeJob job;
    try {
      job = await _requireNode().refreshRemoteJob(jobId);
    } catch (error) {
      // A dropped connection is not a failed job. Leave the request open so
      // the next pass — or the next launch — picks it up again.
      if (kDebugMode) {
        AppConfig.debugPrint(
          'SpatialLibrary: remote job poll deferred: $error',
        );
      }
      return false;
    }
    if (!_owns(record)) return false;

    if (const <String>{
      'OUTPUT_READY',
      'VERIFYING',
      'VERIFIED',
      'COMPLETED',
    }.contains(job.state)) {
      await store.recordNetworkRequest(
        localSpatialId,
        request.copyWith(
          state: SpatialNetworkRequestState.downloading,
          updatedAt: DateTime.now().toUtc(),
        ),
        processingState: SpatialLibraryProcessingState.downloadingResult,
      );
      await reload();
      try {
        final node = _requireNode();
        final result = await node.retrieveRemoteResult(jobId);
        final spatialId = result['id']?.toString() ?? '';
        if (spatialId.isEmpty) throw StateError('spatial_result_missing');
        await _importer.importFromNode(
          localSpatialId: localSpatialId,
          spatialId: spatialId,
          node: node.service,
        );
        // Acknowledged by the account it was made for, or on a later pass.
        if (!_owns(record)) return false;
        await node.acknowledgeRemoteResult(jobId, accepted: true);
        await store.recordNetworkRequest(
          localSpatialId,
          request.copyWith(
            state: SpatialNetworkRequestState.complete,
            updatedAt: DateTime.now().toUtc(),
          ),
          processingState: SpatialLibraryProcessingState.readyPrivate,
        );
        await reload();
      } catch (error) {
        if (!_owns(record)) return false;
        await _finishNetworkRequest(
          localSpatialId,
          request.copyWith(
            state: SpatialNetworkRequestState.failed,
            updatedAt: DateTime.now().toUtc(),
            failureCode: _failureCodeFor(error),
          ),
          SpatialLibraryProcessingState.failedRetryable,
        );
      }
      return true;
    }

    if (const <String>{'DECLINED', 'EXPIRED'}.contains(job.state)) {
      await _finishNetworkRequest(
        localSpatialId,
        request.copyWith(
          state: job.state == 'EXPIRED'
              ? SpatialNetworkRequestState.expired
              : SpatialNetworkRequestState.failed,
          updatedAt: DateTime.now().toUtc(),
          failureCode: job.state == 'EXPIRED'
              ? 'network_request_expired'
              : 'provider_declined',
        ),
        SpatialLibraryProcessingState.failedRetryable,
      );
      return true;
    }

    if (const <String>{'FAILED', 'CANCELLED', 'DISPUTED'}.contains(job.state)) {
      await _finishNetworkRequest(
        localSpatialId,
        request.copyWith(
          state: job.state == 'CANCELLED'
              ? SpatialNetworkRequestState.cancelled
              : SpatialNetworkRequestState.failed,
          updatedAt: DateTime.now().toUtc(),
          failureCode:
              job.failure?['reason']?.toString() ?? 'network_compute_failed',
        ),
        job.state == 'CANCELLED'
            ? SpatialLibraryProcessingState.capturedPrivate
            : SpatialLibraryProcessingState.failedRetryable,
      );
      return true;
    }

    final next = job.state == 'RUNNING'
        ? SpatialNetworkRequestState.processing
        : SpatialNetworkRequestState.queued;
    if (next != request.state) {
      await store.recordNetworkRequest(
        localSpatialId,
        request.copyWith(state: next, updatedAt: DateTime.now().toUtc()),
        processingState: next == SpatialNetworkRequestState.processing
            ? SpatialLibraryProcessingState.processing
            : SpatialLibraryProcessingState.queued,
      );
      await reload();
    }
    return false;
  }

  Future<void> _finishNetworkRequest(
    String localSpatialId,
    SpatialNetworkRequest request,
    SpatialLibraryProcessingState processingState,
  ) async {
    await store.recordNetworkRequest(
      localSpatialId,
      request,
      processingState: processingState,
    );
    if (request.failureCode != null) {
      await store.recordFailure(localSpatialId, code: request.failureCode!);
    }
    await reload();
  }

  static int? _protocolInt(Object? value) =>
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');

  static double? _protocolDouble(Object? value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');

  static String _failureCodeFor(Object error) {
    if (error is KubusNodeIdentityException) return 'node_identity_mismatch';
    if (error is SpatialResultValidationException) return error.code;
    if (error is StateError) {
      final message = error.message;
      if (message.isNotEmpty) return message;
    }
    return 'network_compute_failed';
  }

  Future<SpatialContent> loadLocalContent(String localSpatialId) async {
    return _importer.loadLocalContent(await _owned(localSpatialId));
  }

  Future<SpatialLibraryRecord> publish(String localSpatialId) async {
    var record = await _owned(localSpatialId);
    if (!record.hasLocalResult) {
      throw StateError('ready_private_result_required');
    }
    if (record.resultStale) {
      // The scene on disk no longer describes the capture it came from.
      // Publishing it would archive a version of the artwork that never
      // existed as a single scan.
      throw StateError('result_stale_reprocess_required');
    }
    await store.recordPublication(
      localSpatialId,
      state: SpatialLibraryPublicationState.publishing,
    );
    try {
      final manifestFile = File(record.resultManifestPath!);
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is! Map<String, dynamic> ||
          record.resultManifestCid == null) {
        throw StateError('local_manifest_invalid');
      }
      // The backend reads the manifest bytes at `manifestCid`, normalises them
      // and requires them to match the submitted JSON, so the stored manifest
      // must already BE its public form: the app cannot repair it by sending a
      // different document for the same CID. A manifest in the Node's own form
      // (`transform.matrix`, `viewerDefaults.quality: archive`, floater crop,
      // processing.orientation, provenance) differs from its projection and is
      // refused here, before any request, until a projection step has stored
      // the public form and its CID (docs/SPATIAL_RUNTIME.md, Publication).
      final publicManifest = sanitizePublicationManifest(decoded);
      if (!_deepJsonEquals(publicManifest, decoded)) {
        throw StateError('local_manifest_not_public_safe');
      }
      final manifestSize = await manifestFile.length();
      // Checked last: the request is made under the session of this moment.
      if (!_owns(record)) throw StateError('record_missing');
      final result = await _publicationClient.publish(
        spatial: <String, dynamic>{
          'id': publicManifest['id'],
          'manifestCid': record.resultManifestCid,
          'manifestSizeBytes': manifestSize,
          'manifest': publicManifest,
        },
        artworkId: record.artworkId,
        markerId: record.markerId,
      );
      final publication = result['publication'] is Map
          ? Map<String, dynamic>.from(result['publication'] as Map)
          : result;
      final currentVersion = publication['currentVersion'] is Map
          ? Map<String, dynamic>.from(publication['currentVersion'] as Map)
          : <String, dynamic>{};
      final variants = <String, String>{};
      for (final item
          in currentVersion['cids'] as List<dynamic>? ?? const <dynamic>[]) {
        if (item is! Map) continue;
        final role =
            item['role']?.toString() ?? item['cidRole']?.toString() ?? '';
        final cid = item['cid']?.toString() ?? '';
        if (role.startsWith('spatial_') && cid.isNotEmpty) {
          variants[role] = cid;
        }
      }
      record = await store.recordPublication(
        localSpatialId,
        state: SpatialLibraryPublicationState.published,
        publicSpatialId:
            publication['id']?.toString() ?? publicManifest['id'].toString(),
        version: int.tryParse(
          (publication['latestVersion'] ?? currentVersion['version'] ?? 0)
              .toString(),
        ),
        canonicalManifestCid: publication['currentManifestCid']?.toString() ??
            currentVersion['manifestCid']?.toString(),
        canonicalRecordCid: publication['currentRecordCid']?.toString() ??
            currentVersion['recordCid']?.toString(),
        variantCids: variants.isEmpty
            ? Map<String, String>.from(record.variantCids)
            : variants,
        publishedAt: DateTime.tryParse(
          publication['lastPublishedAt']?.toString() ??
              currentVersion['publishedAt']?.toString() ??
              '',
        )?.toUtc(),
      );
      await reload();
      return record;
    } catch (error) {
      await store.recordPublication(
        localSpatialId,
        state: SpatialLibraryPublicationState.failed,
      );
      await store.recordFailure(localSpatialId, code: 'publication_failed');
      await reload();
      rethrow;
    }
  }

  @visibleForTesting
  static Map<String, dynamic> sanitizePublicationManifest(
    Map<String, dynamic> manifest,
  ) {
    final variants = (manifest['variants'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map(
          (item) => <String, dynamic>{
            for (final key in const <String>{
              'role',
              'cid',
              'sizeBytes',
              'mimeType',
              'format',
              'storageClass',
            })
              if (item.containsKey(key)) key: item[key],
          },
        )
        .toList(growable: false);
    final provenance = manifest['captureProvenance'] is Map
        ? Map<String, dynamic>.from(manifest['captureProvenance'] as Map)
        : <String, dynamic>{};
    final processing = manifest['processing'] is Map
        ? Map<String, dynamic>.from(manifest['processing'] as Map)
        : <String, dynamic>{};
    final reconstruction = processing['reconstruction'] is Map
        ? Map<String, dynamic>.from(processing['reconstruction'] as Map)
        : <String, dynamic>{};
    final transform = manifest['transform'] is Map
        ? Map<String, dynamic>.from(manifest['transform'] as Map)
        : <String, dynamic>{};
    // The public manifest contract carries position / rotation / scale only. A
    // Node placement `matrix` is split into those. The rule for WHEN a matrix
    // decides is the viewer's own (SpatialWebDelivery.transformFromManifest and
    // the page): a list with an absent or `column-major` order decides alone,
    // and one the viewer would refuse is dropped whole, never mixed with the
    // other fields. Anything else (a non-list `matrix`, an unknown order) is
    // not a matrix to them, so the position / rotation / scale fields apply.
    final matrix = transform['matrix'];
    final order = transform['matrixOrder'];
    final Map<String, dynamic> publicTransform;
    if (matrix is List && (order == null || order == 'column-major')) {
      publicTransform = SpatialWebDelivery.decomposePlacementMatrix(matrix) ??
          const <String, dynamic>{};
    } else {
      publicTransform = <String, dynamic>{
        for (final key in const <String>{'position', 'rotation', 'scale'})
          if (transform.containsKey(key)) key: transform[key],
      };
    }
    final viewerDefaults = manifest['viewerDefaults'] is Map
        ? Map<String, dynamic>.from(manifest['viewerDefaults'] as Map)
        : <String, dynamic>{};
    return <String, dynamic>{
      for (final key in const <String>{
        'schema',
        'type',
        'id',
        'artworkId',
        'markerId',
        'captureId',
        'capturedAt',
        'capturedBy',
        'createdAt',
      })
        if (manifest.containsKey(key)) key: manifest[key],
      if (provenance.isNotEmpty)
        'captureProvenance': <String, dynamic>{
          for (final key in const <String>{
            'source',
            'captureId',
            'remoteComputeJobId',
          })
            if (provenance.containsKey(key)) key: provenance[key],
        },
      if (publicTransform.isNotEmpty) 'transform': publicTransform,
      if (viewerDefaults.isNotEmpty)
        'viewerDefaults': <String, dynamic>{
          for (final key in const <String>{
            'quality',
            'background',
            'camera',
          })
            if (viewerDefaults.containsKey(key)) key: viewerDefaults[key],
        },
      if (processing.isNotEmpty)
        'processing': <String, dynamic>{
          for (final key in const <String>{'protocol', 'workerVersion'})
            if (processing.containsKey(key)) key: processing[key],
          if (reconstruction.isNotEmpty)
            'reconstruction': <String, dynamic>{
              for (final key in const <String>{
                'engine',
                'method',
                'iterations',
                'outputFormat',
              })
                if (reconstruction.containsKey(key)) key: reconstruction[key],
            },
        },
      'variants': variants,
    };
  }

  Future<SpatialLibraryRecord> deleteRaw(String id) async {
    await _owned(id);
    final record = await store.deleteRaw(id);
    await reload();
    return record;
  }

  Future<SpatialLibraryRecord> deleteProcessed(String id) async {
    await _owned(id);
    final record = await store.deleteProcessed(id);
    await reload();
    return record;
  }

  Future<void> deleteRecord(String id) async {
    await _owned(id);
    await store.deleteRecord(id);
    await reload();
  }

  /// Live transfer progress per record, for the screen that is watching.
  ///
  /// Held in memory and republished on every byte. The durable record is
  /// written far less often — see [_publishTransfer].
  final Map<String, SpatialTransferProgress> _transfers =
      <String, SpatialTransferProgress>{};

  /// Live progress for [localSpatialId], or null when nothing is in flight.
  SpatialTransferProgress? transferFor(String localSpatialId) {
    final hidden = _records.any(
      (record) => record.localSpatialId == localSpatialId && !_owns(record),
    );
    return hidden ? null : _transfers[localSpatialId];
  }

  /// Publishes progress to the UI, and persists only what is durable.
  ///
  /// Bytes in flight are a live reading: persisting them would let a restart
  /// resume against a file the node never confirmed and skip it. Only a
  /// completed file changes the stored record, which also keeps a transfer of
  /// thousands of frames from writing the library store on every chunk.
  void _publishTransfer(String localSpatialId, SpatialTransferProgress next) {
    final previous = _transfers[localSpatialId];
    _transfers[localSpatialId] = next;
    notifyListeners();
    // While preparing, the counts are this device's view before the Node has
    // been asked what it holds. Persisting them would record "0 of N" over a
    // draft that may hold most of the capture, and a failed lookup would
    // leave that on the record.
    if (next.phase == SpatialTransferPhase.preparing) return;
    // Nothing is known about the size of the work yet. Writing this frame
    // would overwrite a previous attempt's real counts with zeros, and a
    // resume would then report no progress against a draft that has plenty.
    if (next.totalFiles == 0) return;
    // A durable fact changed when a file completed, or when the size of the
    // work itself became known. Bytes in flight alone are not a fact.
    final unchanged = previous != null &&
        previous.uploadedFiles == next.uploadedFiles &&
        previous.totalFiles == next.totalFiles &&
        previous.totalBytes == next.totalBytes;
    if (unchanged) return;
    unawaited(
      () async {
        try {
          await store.recordNodeTransfer(
            localSpatialId,
            uploadedFiles: next.uploadedFiles,
            totalFiles: next.totalFiles,
            uploadedBytes: next.confirmedBytes,
            totalBytes: next.totalBytes,
          );
        } catch (error) {
          // Progress bookkeeping must never fail a transfer, and nothing
          // awaits this. The record can legitimately vanish mid-upload if the
          // user deletes it from another screen.
          if (kDebugMode) {
            AppConfig.debugPrint(
              'SpatialLibrary: progress not recorded: $error',
            );
          }
        }
      }(),
    );
  }

  Future<SpatialLibraryRecord> _uploadToNode(
    String localSpatialId,
    KubusNodeProvider node,
  ) async {
    try {
      return await _streamToNode(localSpatialId, node);
    } finally {
      // However this ended, the transfer is no longer in flight. A live
      // progress card left behind would sit above the failure it contradicts.
      if (_transfers.remove(localSpatialId) != null) notifyListeners();
    }
  }

  Future<SpatialLibraryRecord> _streamToNode(
    String localSpatialId,
    KubusNodeProvider node,
  ) async {
    var record = await store.get(localSpatialId);
    if (record == null || !record.rawPresent) {
      throw StateError('raw_source_required');
    }
    final source = await SpatialCaptureStore.open(Directory(record.sourcePath));
    if (source == null) throw StateError('raw_source_unreadable');
    final activeNodeId = node.service.nodeId;
    if (activeNodeId == null || activeNodeId.isEmpty) {
      throw StateError('node_identity_unavailable');
    }
    final sameNode = record.nodeId == activeNodeId;
    if ((record.nodeCaptureId ?? '').isNotEmpty && sameNode) return record;
    if (!sameNode &&
        ((record.nodeCaptureId ?? '').isNotEmpty ||
            (record.draftId ?? '').isNotEmpty)) {
      await source.recordDraftId(null);
      record = await store.recordNodeTransfer(
        localSpatialId,
        nodeId: activeNodeId,
        draftId: null,
        nodeCaptureId: null,
        uploadedFiles: 0,
        uploadedBytes: 0,
      );
    }
    await store.updateProcessing(
      localSpatialId,
      SpatialLibraryProcessingState.uploading,
      target: 'ownNode',
    );
    final committed = await SpatialNodeUpload(
      service: node.service,
      source: source,
    ).run(
      localCaptureId: record.localSpatialId,
      draftId: record.draftId ?? source.draftId,
      stillWanted: () => _owns(record!),
      // Recorded in both places: the capture directory survives an app
      // restart, the library record is what the Spatial screen reads.
      rememberDraftId: (draft) async {
        await source.recordDraftId(draft);
        await store.recordNodeTransfer(
          localSpatialId,
          nodeId: node.service.nodeId,
          draftId: draft,
        );
      },
      draftMetadata: <String, dynamic>{
        'schema': 'kubus.capture/1',
        'artworkId': record.artworkId,
        if (record.markerId != null) 'markerId': record.markerId,
        'capturedAt': record.capturedAt.toIso8601String(),
        'metadata': <String, dynamic>{
          'capturedBy': record.ownerId,
          'frameCount': record.sampleCount,
          'depthAvailable': record.hasDepth,
          'coverage': record.coverageMetadata,
          'quality': record.qualityMetadata,
          'source': 'art.kubus-mobile-tracking',
          'private': true,
          'localCaptureId': record.localSpatialId,
        },
      },
      onProgress: (progress) => _publishTransfer(localSpatialId, progress),
    );
    final nodeCaptureId = committed['id']?.toString() ?? '';
    if (nodeCaptureId.isEmpty) throw StateError('capture_id_missing');
    await source.markTransferred();
    record = await store.recordNodeTransfer(
      localSpatialId,
      nodeId: node.service.nodeId,
      draftId: null,
      nodeCaptureId: nodeCaptureId,
    );
    return record;
  }

  /// Queues a reconstruction, or null when the node's replica is unusable.
  ///
  /// The node refuses to start GPU work against a capture whose package is
  /// incomplete. That refusal is a repair instruction, not a dead end: unlike
  /// a processing failure, there is something the app can actually do.
  Future<KubusNodeJob?> _startReconstruction(
    KubusNodeProvider node,
    SpatialLibraryRecord record,
  ) async {
    try {
      return await node.startReconstruction(
        captureId: record.nodeCaptureId!,
        artworkId: record.artworkId,
        markerId: record.markerId,
      );
    } on KubusNodeRequestException catch (error) {
      if (!_nodeCaptureFailures.contains(error.code)) rethrow;
      return null;
    }
  }

  /// Re-uploads the capture, replacing the node's unusable copy.
  Future<SpatialLibraryRecord> _replaceNodeReplica(
    String localSpatialId,
    KubusNodeProvider node,
  ) async {
    final current = await store.get(localSpatialId);
    if (current == null || !current.rawPresent) {
      // Nothing on this device to repair from. Say so rather than looping.
      throw StateError('node_capture_incomplete');
    }
    // Clearing the pointer is what makes the upload happen again; the node
    // replaces the damaged replica under the same local capture id.
    await store.recordNodeTransfer(
      localSpatialId,
      nodeId: node.service.nodeId,
      nodeCaptureId: '',
      draftId: null,
      uploadedFiles: 0,
      uploadedBytes: 0,
    );
    return _uploadToNode(localSpatialId, node);
  }

  /// Cancels and clears an open network request, best effort.
  Future<void> _retireNetworkRequest(String localSpatialId) async {
    final record = await store.get(localSpatialId);
    final request = record?.networkRequest;
    if (request == null) return;
    if (request.isCancellable && (request.jobId ?? '').isNotEmpty) {
      try {
        await _requireNode().cancelRemoteJob(request.jobId!);
      } catch (error) {
        if (kDebugMode) {
          AppConfig.debugPrint(
            'SpatialLibrary: remote cancel not delivered: $error',
          );
        }
      }
    }
    await store.clearNetworkRequest(localSpatialId);
  }

  Future<void> _recordProcessingFailure(
    String localSpatialId,
    Object error,
  ) async {
    final code = _processingFailureCode(error);
    await store.recordFailure(
      localSpatialId,
      code: code,
      // `waitingForProcessor` means exactly one thing: the capture is fine
      // and a processor will pick it up when one is there. A capture the node
      // could not accept, or one this device cannot complete, is not waiting
      // for anything — presenting it that way hides the only action that can
      // actually fix it.
      waitingForProcessor: _awaitsProcessor(code),
    );
    await reload();
  }

  /// Keeps a failure's category rather than flattening it to "unavailable".
  ///
  /// The user's next step differs completely between a capture this device
  /// cannot complete, an upload that did not finish, a node that refused the
  /// package, and a processor that was not there.
  static String _processingFailureCode(Object error) {
    if (error is KubusNodeIdentityException) return 'node_identity_mismatch';
    if (error is _NodeJobFailed) return error.failureCode;
    if (error is SpatialResultValidationException) return error.code;
    if (error is SpatialSourceIncomplete) return error.code;
    if (error is KubusNodeRequestException) {
      if (_nodeCaptureFailures.contains(error.code)) return error.code;
      return 'node_unavailable';
    }
    if (error is KubusNodeUnsupportedException) return 'node_unavailable';
    if (error is SocketException ||
        error is TimeoutException ||
        error is NodeTransferCancelledException) {
      return 'upload_interrupted';
    }
    // A `StateError` carries a code only when this codebase put one there.
    // Anything else is free text from a library and must not be persisted as
    // a machine-readable code the UI then fails to recognize.
    if (error is StateError && _knownStateCodes.contains(error.message)) {
      return error.message;
    }
    return 'processor_unavailable';
  }

  /// Codes this codebase raises as `StateError` messages.
  static const Set<String> _knownStateCodes = <String>{
    'node_unavailable',
    'node_identity_unavailable',
    'processor_unavailable',
    'node_capture_incomplete',
    'raw_source_required',
    'raw_source_unreadable',
    'spatial_result_missing',
    'capture_id_missing',
  };

  static const Set<String> _nodeCaptureFailures = <String>{
    'capture_package_incomplete',
    'capture_frame_file_missing',
    'capture_frames_missing',
    'capture_frames_invalid',
    'capture_draft_not_found',
  };

  /// Whether a processor becoming available would resolve [code] on its own.
  static bool _awaitsProcessor(String code) => const <String>{
        'processor_unavailable',
        'node_unavailable',
        'upload_interrupted',
        'network_compute_failed',
      }.contains(code);

  KubusNodeProvider _requireNode() {
    final node = _node;
    if (node == null || !node.isPaired) throw StateError('node_unavailable');
    return node;
  }
}

bool _deepJsonEquals(Object? left, Object? right) {
  if (left is Map && right is Map) {
    if (left.length != right.length) return false;
    for (final key in left.keys) {
      if (!right.containsKey(key) || !_deepJsonEquals(left[key], right[key])) {
        return false;
      }
    }
    return true;
  }
  if (left is List && right is List) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (!_deepJsonEquals(left[index], right[index])) return false;
    }
    return true;
  }
  return left == right;
}

/// A reconstruction job the Node ran and that ended without a result.
///
/// Kept apart from transport and availability failures: the processor was
/// there and did the work, so presenting this as "waiting for a processor"
/// would promise the user something that is not going to happen by itself.
class _NodeJobFailed implements Exception {
  const _NodeJobFailed(this.code, {this.cancelled = false});

  /// The Node's own machine code, possibly empty.
  final String code;
  final bool cancelled;

  /// The code the library records for this failure.
  String get failureCode {
    // The package the job read turned out to be incomplete: finishing the
    // upload is the remedy, exactly as when the Node refuses it up front.
    if (SpatialLibraryProvider._nodeCaptureFailures.contains(code)) return code;
    // The worker was not there to run it, which a processor coming back does
    // resolve.
    if (code == 'worker_unavailable' || code == 'worker_unsupported') {
      return 'processor_unavailable';
    }
    return cancelled ? 'processing_interrupted' : 'processing_failed';
  }

  @override
  String toString() => '_NodeJobFailed($code)';
}
