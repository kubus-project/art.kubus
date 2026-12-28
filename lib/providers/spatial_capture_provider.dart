import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/kubus_node_models.dart';
import '../models/spatial_capture_target.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/kubus_node_service.dart';
import '../services/spatial_capture_policy.dart';
import '../services/spatial_capture_store.dart';
import '../services/spatial_library_store.dart';
import '../services/spatial_node_upload.dart';
import '../utils/wallet_utils.dart';
import 'kubus_node_provider.dart';
import '../config/config.dart';

// The transfer progress model lives with the transfer itself; re-exported so
// screens that watch this provider do not need a second import.
export '../services/spatial_node_upload.dart'
    show SpatialTransferPhase, SpatialTransferProgress;

enum SpatialCaptureState {
  idle,
  capturing,

  /// Sampling is suspended but the capture is intact and resumable. Reached by
  /// leaving the capture mode, losing tracking, backgrounding the app, or
  /// hitting a capture limit.
  paused,
  transferring,
  awaitingProcessingChoice,
  queued,
  processing,
  verifying,
  reviewReady,
  complete,
  error,
}

/// Why a capture is currently paused, so the UI can give truthful guidance.
enum SpatialCapturePauseReason {
  user,
  modeChanged,
  trackingLost,
  appBackgrounded,
  limitReached,
}

/// The one way on that a paused capture offers.
enum SpatialPausedAction { resume, finish, startNew, discardAndRestart }

/// What became of the record a held continuation adds to.
enum SpatialLostRecord {
  /// It is there, or nothing is being continued.
  none,

  /// The record is gone, its pictures are not: they can be saved as new.
  picturesKept,

  /// The pictures are gone too.
  picturesGone,
}

/// The held recording cannot be ended now, because it is being saved.
class SpatialCaptureStillSavingException implements Exception {
  const SpatialCaptureStillSavingException();
}

/// The record that was being continued is no longer there.
class SpatialRecordGoneException implements Exception {
  const SpatialRecordGoneException();
}

/// What the capture surface should be telling the user, as structured state.
///
/// The provider deliberately returns a case rather than a sentence: user-facing
/// copy is localized in the widget layer, so capture guidance exists in every
/// supported language instead of only English.
enum SpatialCaptureGuidance {
  /// Nothing is being captured yet.
  idle,

  /// Paused because AR lost track of the space.
  trackingLost,

  /// Paused at a capture ceiling.
  limitReached,

  /// Paused for a reason the user can simply undo.
  paused,

  /// Capturing, with too little coverage to be useful yet.
  coverageLow,
  coverageFair,
  coverageGood,

  /// Enough coverage and diversity to finish.
  coverageReady,

  /// Finish could not save. The recording is still held.
  finishFailed,
}

/// A capture cannot be finished because it does not yet cover enough of the
/// subject. Typed so the UI shows coverage guidance rather than an error.
class SpatialCaptureNotReadyException implements Exception {
  const SpatialCaptureNotReadyException();

  @override
  String toString() => 'SpatialCaptureNotReadyException';
}

class SpatialCaptureProvider extends ChangeNotifier {
  SpatialCaptureProvider({
    SpatialCapturePolicy policy = const SpatialCapturePolicy(),
    Directory? storageRoot,
    SpatialLibraryStore? libraryStore,
    Future<void> Function()? onLibraryChanged,
    @visibleForTesting DateTime Function()? clock,
  })  : _policy = policy,
        _clock = clock ?? DateTime.now,
        _storageRoot = storageRoot,
        _libraryStore = libraryStore ??
            SpatialLibraryStore(
              root: storageRoot == null
                  ? null
                  : Directory('${storageRoot.path}_spatial-library'),
            ),
        _onLibraryChanged = onLibraryChanged,
        _gate = SpatialSamplingGate(policy: policy) {
    _coverage = SpatialCoverageAccumulator(policy: policy);
    AccountIdentity.addListener(_accountChanged);
    AccountIdentity.addSessionStartListener(_accountChanged);
  }

  final SpatialCapturePolicy _policy;
  final DateTime Function() _clock;
  final Directory? _storageRoot;
  SpatialLibraryStore _libraryStore;
  Future<void> Function()? _onLibraryChanged;
  final SpatialSamplingGate _gate;
  late final SpatialCoverageAccumulator _coverage;

  SpatialCaptureState _state = SpatialCaptureState.idle;
  SpatialCaptureStore? _store;
  SpatialPose? _lastAcceptedPose;
  DateTime? _lastAcceptedAt;
  bool _requestInFlight = false;
  SpatialSampleOutcome? _lastOutcome;
  SpatialCapturePauseReason? _pauseReason;
  int _skippedSamples = 0;
  SpatialTransferProgress _transfer = const SpatialTransferProgress();

  SpatialCaptureTarget? _target;

  /// The library record this capture is extending, when the session was opened
  /// from "Continue capture" rather than from a fresh start.
  String? _continuingLocalSpatialId;

  String? _capturedBy;
  String? _captureId;
  String? _jobId;
  String? _error;
  String? _spatialId;
  Map<String, dynamic>? _remoteResult;
  String? _remoteJobState;
  String? _localJobState;
  double? _localJobProgress = 0;
  int _operationGeneration = 0;
  bool _beginning = false;

  /// The time limit counts the recording of the current sitting only: the time
  /// already recorded in it, and since when it is recording again. Resuming or
  /// continuing a capture starts a new sitting; a pause inside one costs
  /// nothing. The view and byte limits bound the whole capture.
  Duration _recorded = Duration.zero;
  DateTime? _recordingSince;

  /// Whether the session in memory was taken up from disk.
  bool _resumed = false;

  Duration get _sittingTime {
    final since = _recordingSince;
    return since == null
        ? _recorded
        : _recorded + _clock().toUtc().difference(since);
  }

  void _newSitting() {
    _recorded = Duration.zero;
    _recordingSince = null;
  }

  SpatialCaptureState get state => _state;

  /// The account the session in memory belongs to: empty when nobody was signed
  /// in, null when there is no session.
  String? _heldAccount;

  /// The session being finished, which [finish] saves itself.
  SpatialCaptureStore? _finishingStore;

  /// The library record a Finish is extending, even after an account switch
  /// clears the live continuation from the session.
  String? _finishingLocalSpatialId;

  /// Pictures of a lost record on their way to their own folder.
  Future<void>? _detaching;

  Future<Object?> _sampleWrite = Future<Object?>.value();

  /// Completes when every capture let go of has been saved for its owner.
  Future<void> _saved = Future<void>.value();

  @visibleForTesting
  Future<void> get saved => _saved;

  /// Where each offered capture was offered, for captures that name no account.
  final Map<String, String> _offeredTo = <String, String>{};

  /// The signed-in account, empty for a guest, and null while another account
  /// is signing in.
  static String? _viewer() {
    final api = BackendApiService();
    return api.hasPendingAccountSwitch ? null : api.authAccountKey;
  }

  SpatialLibraryOwnership _currentOwnership() {
    final account = _viewer() ?? '';
    if (account.isEmpty) {
      return const SpatialLibraryOwnership(account: '');
    }
    final wallet = BackendApiService().authWalletAddress.trim();
    return SpatialLibraryOwnership(
      account: account,
      aliases: <String>{account, if (wallet.isNotEmpty) wallet},
    );
  }

  void _accountChanged() {
    final account = _viewer();
    // A session begun before anyone signed in is the first account's to come.
    if (_heldAccount == '' && (account ?? '').isNotEmpty) {
      _heldAccount = account;
    }
    _releaseIfForeign();
  }

  /// Lets go of a session that is not the current account's, deleting nothing.
  /// What was recorded is saved first, and its owner is offered it again.
  void _releaseIfForeign() {
    final held = _heldAccount;
    if (held == null || held.isEmpty || held == _viewer()) return;
    final store = _store;
    if (store != null && !identical(store, _finishingStore)) {
      _saveLater(store, held);
    }
    _store = null;
    _operationGeneration++;
    _heldAccount = null;
    _continuingLocalSpatialId = null;
    _target = null;
    _capturedBy = null;
    _captureId = null;
    _jobId = null;
    _spatialId = null;
    _remoteResult = null;
    _remoteJobState = null;
    _localJobState = null;
    _localJobProgress = 0;
    _lastOutcome = null;
    _skippedSamples = 0;
    _resetSampling();
    notifyListeners();
  }

  /// Queues the save of a session that is being let go of. Everything the save
  /// needs is read now, before the session is emptied.
  void _saveLater(SpatialCaptureStore store, String? account) {
    _saved = _save(
      _saved,
      store,
      _sampleWrite,
      _coverageDocument(),
      _continuingLocalSpatialId,
      account,
    );
  }

  Future<void> _save(
    Future<void> previous,
    SpatialCaptureStore store,
    Future<Object?> sampleWrite,
    Map<String, dynamic> coverage,
    String? continuing,
    String? account,
  ) async {
    await previous;
    try {
      await sampleWrite;
      if (await store.directory.exists()) {
        await store.writeManifest(extra: coverage);
        if (continuing != null) {
          await _addToRecord(continuing, store, account);
        }
      }
    } catch (error) {
      // The sample index is already on disk and is what recovery reads.
      if (kDebugMode) {
        AppConfig.debugPrint('SpatialCaptureProvider: save failed: $error');
      }
    } finally {
      _libraryStore.heldCaptureIds.remove(store.captureId);
    }
  }

  /// Views added by a continuation that was not finished belong to its record
  /// too, and to nobody else's.
  Future<void> _addToRecord(
    String localSpatialId,
    SpatialCaptureStore store,
    String? account,
  ) async {
    final record = await _libraryStore.get(localSpatialId);
    if (record == null) return;
    final owner = record.ownerAccountId;
    if (owner != null && owner != account) return;
    await _reconcileRecordSource(localSpatialId, store);
  }

  static Map<String, dynamic> _qualityDocument(SpatialCaptureStore store) =>
      <String, dynamic>{
        'acceptedSamples': store.sampleCount,
        'depthAvailable': store.depthObserved,
      };

  Map<String, dynamic> _coverageDocument([
    SpatialCoverageAccumulator? source,
  ]) {
    final coverage = source ?? _coverage;
    return <String, dynamic>{
      'viewpointCount': coverage.viewpointCount,
      'baselineMeters': coverage.baselineMeters,
      'progress': coverage.progress,
      'grade': coverage.grade.name,
    };
  }

  Future<SpatialLibraryRecord?> _reconcileRecordSource(
    String localSpatialId,
    SpatialCaptureStore store,
  ) async {
    // A picture written just before a kill is not in the index yet: the next
    // view would take its number and overwrite it.
    await store.recoverPictures();
    final coverage = SpatialCoverageAccumulator(policy: _policy);
    for (final sample in store.samples) {
      final pose = SpatialPose.tryFromFramePayload(sample.metadata);
      if (pose != null) coverage.addAccepted(pose);
    }
    final record = await _libraryStore.reconcileCaptureSource(
      localSpatialId,
      sampleCount: store.sampleCount,
      sourceBytes: store.bytesWritten,
      hasDepth: store.depthObserved,
      coverageMetadata: _coverageDocument(coverage),
      qualityMetadata: _qualityDocument(store),
    );
    await _onLibraryChanged?.call();
    return record;
  }

  void _resetSampling() {
    _coverage.reset();
    _newSitting();
    _resumed = false;
    _lastAcceptedPose = null;
    _lastAcceptedAt = null;
    _requestInFlight = false;
    _pauseReason = null;
    _error = null;
    _transfer = const SpatialTransferProgress();
    _state = SpatialCaptureState.idle;
  }

  bool _holds(String directory) {
    final held = _store;
    return held != null && p.equals(held.directory.path, directory);
  }

  /// The session still held is gone on with, in a new sitting. It comes back
  /// paused: whoever asked has no sampler running for it yet, and gets Resume.
  void _goOn() {
    final timedOut = _state == SpatialCaptureState.paused &&
        _pauseReason == SpatialCapturePauseReason.limitReached &&
        _sittingTime >= _policy.maxCaptureDuration;
    pause(SpatialCapturePauseReason.user);
    _newSitting();
    if (_state != SpatialCaptureState.error && !timedOut) return;
    _state = SpatialCaptureState.paused;
    _pauseReason = SpatialCapturePauseReason.user;
    _error = null;
    _transfer = const SpatialTransferProgress();
    notifyListeners();
  }

  void _hold(SpatialCaptureStore store, String account) {
    _store = store;
    _heldAccount = account;
    _libraryStore.heldCaptureIds.add(store.captureId);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_accountChanged);
    AccountIdentity.removeSessionStartListener(_accountChanged);
    final store = _store;
    if (store != null) _libraryStore.heldCaptureIds.remove(store.captureId);
    super.dispose();
  }

  void bindLibraryStore(
    SpatialLibraryStore store, {
    Future<void> Function()? onChanged,
  }) {
    _libraryStore = store;
    _onLibraryChanged = onChanged;
  }

  SpatialCapturePolicy get policy => _policy;
  SpatialCapturePauseReason? get pauseReason => _pauseReason;

  /// True for a capture that was recorded earlier and taken up again.
  bool get isResumed => _resumed;

  /// Whether the capture can take no more views at all. The time limit is not
  /// one of these: going on starts a new sitting.
  bool get _outOfRoom =>
      frameCount >= _policy.maxAcceptedSamples ||
      estimatedInputBytes >= _policy.maxCaptureBytes;

  /// Never a way on that only throws away an earlier recording: a resumed
  /// capture that is full and too thin stays, and a new one starts.
  SpatialPausedAction get pausedAction {
    if (_pauseReason != SpatialCapturePauseReason.limitReached) {
      return SpatialPausedAction.resume;
    }
    if (canFinish) return SpatialPausedAction.finish;
    if (!_outOfRoom) return SpatialPausedAction.resume;
    return _resumed
        ? SpatialPausedAction.startNew
        : SpatialPausedAction.discardAndRestart;
  }

  /// Whether a Finish failed to save and the recording is still held. It can be
  /// finished again, or resumed.
  bool get finishFailed =>
      _state == SpatialCaptureState.error && _store != null;

  /// Whether a held capture can still take views.
  bool get canRecordMore => !_outOfRoom;

  /// Samples durably written to disk.
  int get frameCount => _store?.sampleCount ?? 0;

  /// Bytes committed to disk. Not a RAM figure: payload is spooled out as it
  /// is produced.
  int get estimatedInputBytes => _store?.bytesWritten ?? 0;

  /// Viewpoint-diversity progress, not a frame-count ratio.
  double get coverage => _coverage.progress;
  SpatialCoverageGrade get coverageGrade => _coverage.grade;
  int get viewpointCount => _coverage.viewpointCount;
  double get baselineMeters => _coverage.baselineMeters;

  /// Measured progress of the streaming transfer to the paired node.
  SpatialTransferProgress get transfer => _transfer;

  /// Samples the policy declined, for diagnostics.
  int get skippedSamples => _skippedSamples;
  SpatialSampleOutcome? get lastSampleOutcome => _lastOutcome;

  bool get depthObserved => _store?.depthObserved ?? false;
  bool get isCapturing => _state == SpatialCaptureState.capturing;
  bool get isPaused => _state == SpatialCaptureState.paused;

  /// Who the capture belongs to, used to scope restart recovery to the
  /// signed-in account.
  String? get capturedBy => _capturedBy;

  /// Whether the capture has enough volume *and* viewpoint diversity to make a
  /// usable reconstruction.
  bool get canFinish =>
      (_state == SpatialCaptureState.capturing ||
          _state == SpatialCaptureState.paused ||
          finishFailed) &&
      _coverage.isReadyToFinish;

  String? get captureId => _captureId;
  String? get jobId => _jobId;
  String? get error => _error;
  String? get spatialId => _spatialId;

  /// The artwork and marker this capture is filed under.
  ///
  /// Owned by the capture for its whole life. It is set once, from an explicit
  /// user choice, and never re-derived from a provider — so reordering the
  /// artwork list, uploading a new artwork, or changing the selection on
  /// another screen cannot move a capture onto different work.
  SpatialCaptureTarget? get target => _target;

  String? get artworkId => _target?.artworkId;
  String? get markerId => _target?.markerId;

  /// Non-null while this session is adding samples to an existing record.
  String? get continuingLocalSpatialId => _continuingLocalSpatialId;
  bool get isContinuingExistingCapture => _continuingLocalSpatialId != null;
  Map<String, dynamic>? get remoteResult => _remoteResult;
  String? get remoteJobState => _remoteJobState;
  String? get localJobState => _localJobState;
  double? get localJobProgress => _localJobProgress;
  @visibleForTesting
  int get operationGeneration => _operationGeneration;

  /// Structured guidance for the current capture state.
  ///
  /// Returns a case, not a sentence. The AR screen maps it through
  /// [AppLocalizations], so every guidance path exists in EN and SL.
  SpatialCaptureGuidance get guidance {
    if (finishFailed) return SpatialCaptureGuidance.finishFailed;
    if (_state == SpatialCaptureState.paused) {
      switch (_pauseReason) {
        case SpatialCapturePauseReason.trackingLost:
          return SpatialCaptureGuidance.trackingLost;
        case SpatialCapturePauseReason.limitReached:
          return canFinish || _outOfRoom
              ? SpatialCaptureGuidance.limitReached
              : SpatialCaptureGuidance.paused;
        case SpatialCapturePauseReason.modeChanged:
        case SpatialCapturePauseReason.appBackgrounded:
        case SpatialCapturePauseReason.user:
        case null:
          return SpatialCaptureGuidance.paused;
      }
    }
    if (_state != SpatialCaptureState.capturing) {
      return SpatialCaptureGuidance.idle;
    }
    switch (_coverage.grade) {
      case SpatialCoverageGrade.low:
        return SpatialCaptureGuidance.coverageLow;
      case SpatialCoverageGrade.fair:
        return SpatialCaptureGuidance.coverageFair;
      case SpatialCoverageGrade.good:
        return SpatialCaptureGuidance.coverageGood;
      case SpatialCoverageGrade.ready:
        return SpatialCaptureGuidance.coverageReady;
    }
  }

  /// Starts a capture, opening its on-disk directory.
  ///
  /// [target] is required and has no default. There is deliberately no
  /// "current artwork" fallback: a capture with no explicitly chosen artwork
  /// must not start at all, because filing it under a guess is silent
  /// misattribution the user only discovers once the raw source is gone.
  Future<void> begin({
    required SpatialCaptureTarget target,
    String? capturedBy,
  }) async {
    if (_beginning) return;
    _beginning = true;
    String? pendingCaptureId;
    try {
      _releaseIfForeign();
      final account = _viewer();
      if (account == null) return;
      _operationGeneration++;
      await _releaseStore();
      if (_viewer() != account) return;
      _heldAccount = null;
      _continuingLocalSpatialId = null;
      _target = null;
      _coverage.reset();
      final startedAt = _clock().toUtc();
      final captureId = 'capture-${startedAt.microsecondsSinceEpoch}';
      // Recovery must not inspect or clean this directory while create writes
      // its first manifest. A second Start while it is under way does nothing.
      _libraryStore.heldCaptureIds.add(captureId);
      pendingCaptureId = captureId;
      final store = await SpatialCaptureStore.create(
        captureId: captureId,
        artworkId: target.artworkId,
        markerId: target.markerId,
        capturedBy: capturedBy,
        startedAt: startedAt,
        root: _storageRoot,
      );
      if (_viewer() != account) return;
      _hold(store, account);
      pendingCaptureId = null;
      _newSitting();
      _recordingSince = startedAt;
      _resumed = false;
      _target = target;
      _continuingLocalSpatialId = null;
      _capturedBy = capturedBy;
      _lastAcceptedPose = null;
      _lastAcceptedAt = null;
      _requestInFlight = false;
      _lastOutcome = null;
      _pauseReason = null;
      _skippedSamples = 0;
      _captureId = null;
      _jobId = null;
      _error = null;
      _spatialId = null;
      _remoteResult = null;
      _remoteJobState = null;
      _localJobState = null;
      _localJobProgress = 0;
      _state = SpatialCaptureState.capturing;
      notifyListeners();
    } finally {
      if (pendingCaptureId != null) {
        _libraryStore.heldCaptureIds.remove(pendingCaptureId);
      }
      _beginning = false;
    }
  }

  /// Capture directories left behind by an interrupted session.
  ///
  /// Captures with an account owner are offered only to that account. A named
  /// wallet is offered only to that wallet or its account, while a capture
  /// that names neither can be recovered by any signed-in account.
  ///
  /// A capture that names the signed-in account is that account's, whichever
  /// wallet it was filed under. [capturedBy] and [alsoCapturedBy] are the
  /// signed-in account's known ownership identifiers.
  Future<List<InterruptedSpatialCapture>> findRecoverable({
    required String capturedBy,
    Set<String> alsoCapturedBy = const <String>{},
  }) async {
    final ids = <String>[capturedBy, ...alsoCapturedBy]
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    final account = _viewer();
    if (account == null) return const <InterruptedSpatialCapture>[];
    await _saved;
    final captures = await SpatialCaptureStore.findInterrupted(
      root: _storageRoot,
      heldCaptureIds: _libraryStore.heldCaptureIds,
    );
    if (_viewer() != account) return const <InterruptedSpatialCapture>[];
    // A folder whose views are all in a record is left over from a Finish.
    final saved = <String>{};
    for (final capture in captures) {
      if (!capture.picturesReadable) continue;
      final record = await _libraryStore.get(capture.captureId);
      if (record != null &&
          SpatialLibraryStore.holdsAll(
            record,
            capture.startedAt,
            capture.sampleCount,
          ) &&
          await _libraryStore.holdsPicturesOf(record, capture.directory)) {
        saved.add(capture.captureId);
      }
    }
    if (_viewer() != account) return const <InterruptedSpatialCapture>[];
    final found = captures.where((capture) {
      if (capture.transferred ||
          saved.contains(capture.captureId) ||
          (capture.picturesReadable && !capture.hasRecoverableWork)) {
        return false;
      }
      final owner = capture.ownerAccountId;
      if (owner != null) return owner == account;

      final wallet = capture.capturedBy?.trim();
      // Nobody's: any signed-in account may go on with it, a guest may not.
      if (wallet == null || wallet.isEmpty) return account.isNotEmpty;
      return ids.any((id) => WalletUtils.equals(id, wallet));
    }).toList(growable: false);
    for (final capture in found) {
      _offeredTo[capture.directory.path] = account;
    }
    return found;
  }

  /// Whether an offered capture is still the current account's to act on. The
  /// account can change while the offer is on screen.
  bool _mayTouch(InterruptedSpatialCapture capture) {
    final account = _viewer();
    if (account == null) return false;
    final owner =
        capture.ownerAccountId ?? _offeredTo[capture.directory.path] ?? account;
    return owner == account;
  }

  /// Adopts an interrupted capture so the user can keep working on it.
  ///
  /// The capture returns as `paused`, never as `capturing`: sampling only
  /// restarts once the screen has AR tracking again.
  Future<bool> resumeInterrupted(InterruptedSpatialCapture capture) async {
    _releaseIfForeign();
    if (!_mayTouch(capture)) return false;
    final account = _viewer()!;
    // The one still held is simply gone on with: releasing it to open its own
    // folder again would only reread what is here.
    if (_holds(capture.directory.path)) {
      _goOn();
      return true;
    }
    await _saved;
    final SpatialCaptureStore? store;
    try {
      store = await SpatialCaptureStore.open(capture.directory);
      await store?.recoverPictures();
    } on FileSystemException {
      // Pictures that cannot be looked at now stay for another try.
      return false;
    }
    if (store == null || store.sampleCount == 0) return false;
    if (_viewer() != account) return false;

    _operationGeneration++;
    await _releaseStore();
    if (_viewer() != account) return false;
    _continuingLocalSpatialId = null;
    _hold(store, account);
    _coverage.reset();
    // Rebuild coverage from the poses already on disk, so a resumed capture
    // reports the diversity it actually has rather than starting from zero.
    for (final sample in store.samples) {
      final pose = SpatialPose.tryFromFramePayload(sample.metadata);
      if (pose != null) _coverage.addAccepted(pose);
    }
    // The target comes back from the capture's own manifest, never from a
    // provider: a resumed capture keeps the artwork it was started for.
    _target = SpatialCaptureTarget(
      artworkId: store.artworkId,
      markerId: store.markerId,
    );
    _continuingLocalSpatialId = null;
    _capturedBy = store.capturedBy;
    _newSitting();
    _resumed = true;
    _lastAcceptedPose = null;
    _lastAcceptedAt = null;
    _requestInFlight = false;
    _lastOutcome = null;
    _skippedSamples = 0;
    _captureId = null;
    _jobId = null;
    _error = null;
    _spatialId = null;
    _remoteResult = null;
    _remoteJobState = null;
    _localJobState = null;
    _localJobProgress = 0;
    _transfer = const SpatialTransferProgress();
    _state = SpatialCaptureState.paused;
    _pauseReason = SpatialCapturePauseReason.user;
    notifyListeners();
    return true;
  }

  /// Reopens an existing library record's raw source so more samples can be
  /// added to it.
  ///
  /// This is not a new capture. The record keeps its identity, its artwork and
  /// marker association, and everything already on disk — coverage included,
  /// rebuilt from the stored poses rather than reset to zero. Finishing folds
  /// the extra samples back into the same record instead of creating a second,
  /// disconnected one.
  ///
  /// Returns false when the raw source is gone or unreadable, so the caller can
  /// say so instead of silently starting from scratch.
  Future<bool> continueCapture(
    SpatialLibraryRecord record, {
    SpatialLibraryOwnership? ownership,
  }) async {
    if (!record.rawPresent || record.sourcePath.isEmpty) return false;
    _releaseIfForeign();
    final account = _viewer();
    final owner = ownership ?? _currentOwnership();
    if (account == null || account != owner.account || !owner.owns(record)) {
      return false;
    }
    if (_holds(record.sourcePath)) {
      _goOn();
      return true;
    }
    await _saved;
    final SpatialCaptureStore? store;
    try {
      store = await SpatialCaptureStore.open(Directory(record.sourcePath));
    } on FileSystemException {
      return false;
    }
    if (store == null ||
        !owner.ownsCapture(
          ownerAccountId: store.ownerAccountId,
          ownerId: store.capturedBy,
        )) {
      return false;
    }
    if (_viewer() != account) return false;
    final SpatialLibraryRecord? reconciled;
    try {
      reconciled = await _reconcileRecordSource(record.localSpatialId, store);
    } on FileSystemException {
      // Pictures that cannot be looked at now stay for another try.
      return false;
    }
    if (_viewer() != account || reconciled == null || store.sampleCount == 0) {
      return false;
    }

    _operationGeneration++;
    await _releaseStore();
    if (_viewer() != account) return false;
    _hold(store, account);
    _coverage.reset();
    for (final sample in store.samples) {
      final pose = SpatialPose.tryFromFramePayload(sample.metadata);
      if (pose != null) _coverage.addAccepted(pose);
    }
    // The record is the authority for the association, not the app's current
    // selection and not the on-disk manifest, which may predate an edit.
    _target = SpatialCaptureTarget(
      artworkId: record.artworkId,
      markerId: record.markerId,
      artworkTitleSnapshot: record.artworkTitleSnapshot,
      artistNameSnapshot: record.artistNameSnapshot,
      markerLabelSnapshot: record.markerLabelSnapshot,
    );
    _continuingLocalSpatialId = record.localSpatialId;
    _capturedBy = record.ownerId ?? store.capturedBy;
    _newSitting();
    _resumed = true;
    _lastAcceptedPose = null;
    _lastAcceptedAt = null;
    _requestInFlight = false;
    _lastOutcome = null;
    _skippedSamples = 0;
    _captureId = null;
    _jobId = null;
    _error = null;
    _spatialId = null;
    _remoteResult = null;
    _remoteJobState = null;
    _localJobState = null;
    _localJobProgress = 0;
    _transfer = const SpatialTransferProgress();
    // Paused, not capturing: sampling only restarts once AR has tracking.
    _state = SpatialCaptureState.paused;
    _pauseReason = SpatialCapturePauseReason.user;
    notifyListeners();
    return true;
  }

  /// Whether a continuation of [localSpatialId] is held.
  bool holdsRecord(String localSpatialId) =>
      (_store != null && _continuingLocalSpatialId == localSpatialId) ||
      _finishingLocalSpatialId == localSpatialId;

  /// Ends the continuation of [localSpatialId] so that the record or its raw
  /// pictures can be deleted: once this returns, nothing more is written to
  /// them. Throws [SpatialCaptureStillSavingException] while Finish is saving
  /// that recording.
  Future<void> endContinuation(String localSpatialId) async {
    _releaseIfForeign();
    if (_finishingLocalSpatialId == localSpatialId) {
      throw const SpatialCaptureStillSavingException();
    }
    if (holdsRecord(localSpatialId)) {
      final write = _sampleWrite;
      // A continuation deletes nothing when it is discarded.
      await discard();
      await write;
    }
    // A recording just let go of may still be writing.
    await _saved;
  }

  /// Looks whether the record being continued is still there. When it is not,
  /// the held session stops being a continuation, so no Finish is left that
  /// cannot succeed. Each loss is reported once.
  Future<SpatialLostRecord> checkContinuedRecord() async {
    _releaseIfForeign();
    final store = _store;
    final id = _continuingLocalSpatialId;
    if (store == null || id == null || identical(store, _finishingStore)) {
      return SpatialLostRecord.none;
    }
    final generation = _operationGeneration;
    bool moved() =>
        generation != _operationGeneration ||
        _continuingLocalSpatialId != id ||
        identical(store, _finishingStore);
    await _sampleWrite;
    final SpatialLostRecord lost;
    try {
      lost = await _lostRecord(id, store);
    } on FileSystemException {
      // Not known now: looked at again at the next check.
      return SpatialLostRecord.none;
    }
    if (moved() || lost == SpatialLostRecord.none) {
      return SpatialLostRecord.none;
    }
    if (lost == SpatialLostRecord.picturesGone) {
      _operationGeneration++;
      _libraryStore.heldCaptureIds.remove(store.captureId);
      _store = null;
      _heldAccount = null;
      _continuingLocalSpatialId = null;
      _skippedSamples = 0;
      _resetSampling();
      notifyListeners();
      return lost;
    }
    // The pictures become an ordinary unfinished capture, under a name of its
    // own: the one they carry can be another record's.
    pause(SpatialCapturePauseReason.user);
    _continuingLocalSpatialId = null;
    final moving = _detach(store);
    _detaching = moving;
    await moving;
    _detaching = null;
    if (generation != _operationGeneration) return SpatialLostRecord.none;
    _state = SpatialCaptureState.paused;
    _pauseReason = SpatialCapturePauseReason.user;
    _error = null;
    notifyListeners();
    return lost;
  }

  Future<SpatialLostRecord> _lostRecord(
    String localSpatialId,
    SpatialCaptureStore store,
  ) async {
    await _sampleWrite;
    final record = await _libraryStore.get(localSpatialId);
    if (record == null || !record.rawPresent) {
      await store.retainExistingSamples();
      _coverage.reset();
      for (final sample in store.samples) {
        final pose = SpatialPose.tryFromFramePayload(sample.metadata);
        if (pose != null) _coverage.addAccepted(pose);
      }
      _lastAcceptedPose = null;
      _lastAcceptedAt = null;
      return store.sampleCount == 0
          ? SpatialLostRecord.picturesGone
          : SpatialLostRecord.picturesKept;
    }
    await _reconcileRecordSource(localSpatialId, store);
    _coverage.reset();
    for (final sample in store.samples) {
      final pose = SpatialPose.tryFromFramePayload(sample.metadata);
      if (pose != null) _coverage.addAccepted(pose);
    }
    _lastAcceptedPose = null;
    _lastAcceptedAt = null;
    return store.sampleCount == 0
        ? SpatialLostRecord.picturesGone
        : SpatialLostRecord.none;
  }

  Future<void> _detach(SpatialCaptureStore store) async {
    final oldCaptureId = store.captureId;
    try {
      final moved = await store.moveTo(
        _storageRoot ?? await SpatialCaptureStore.defaultRoot(),
        'capture-${_clock().toUtc().microsecondsSinceEpoch}',
      );
      if (!identical(_store, store)) return;
      _libraryStore.heldCaptureIds.remove(oldCaptureId);
      if (moved != null) {
        _store = moved;
        _libraryStore.heldCaptureIds.add(moved.captureId);
      } else {
        _libraryStore.heldCaptureIds.add(store.captureId);
      }
    } catch (error) {
      if (identical(_store, store) && store.captureId != oldCaptureId) {
        _libraryStore.heldCaptureIds.remove(oldCaptureId);
        _libraryStore.heldCaptureIds.add(store.captureId);
      }
      // If the rename already landed, the store keeps that new path for Finish.
      if (kDebugMode) {
        AppConfig.debugPrint('SpatialCaptureProvider: move failed: $error');
      }
    }
  }

  /// Deletes an interrupted capture the user chose not to keep.
  Future<void> discardInterrupted(InterruptedSpatialCapture capture) async {
    _releaseIfForeign();
    if (!_mayTouch(capture)) return;
    if (_store?.directory.path == capture.directory.path) {
      await discard();
      return;
    }
    try {
      await capture.directory.delete(recursive: true);
    } catch (error) {
      if (kDebugMode) {
        AppConfig.debugPrint('SpatialCaptureProvider: discard failed: $error');
      }
    }
  }

  /// Whether the sampler should ask the platform for another frame right now.
  ///
  /// Cheap and synchronous, so the sampling loop can consult it every tick
  /// without touching the camera.
  SpatialSampleOutcome evaluateCandidate({
    required bool isTracking,
    SpatialPose? candidatePose,
  }) {
    return _gate.evaluate(
      isCapturing: _state == SpatialCaptureState.capturing,
      isTracking: isTracking,
      hasRequestInFlight: _requestInFlight,
      progress: _progressSnapshot(),
      candidatePose: candidatePose,
    );
  }

  SpatialCaptureProgress _progressSnapshot() {
    final lastAt = _lastAcceptedAt;
    final now = _clock().toUtc();
    return SpatialCaptureProgress(
      acceptedSamples: frameCount,
      captureBytes: estimatedInputBytes,
      elapsed: _sittingTime,
      pendingWrites: _store?.pendingWrites ?? 0,
      sinceLastAccepted: lastAt == null ? null : now.difference(lastAt),
      lastAcceptedPose: _lastAcceptedPose,
    );
  }

  /// Marks a platform capture request as in flight so the gate does not start
  /// a second one.
  void markRequestInFlight() => _requestInFlight = true;
  void clearRequestInFlight() => _requestInFlight = false;

  /// Offers a captured frame to the policy, writing it to disk if accepted.
  ///
  /// Returns the outcome so the caller can surface guidance and diagnostics.
  /// Never throws for an ordinary skip; a skipped frame is normal operation.
  Future<SpatialSampleOutcome> offerFrame(
    Map<String, dynamic> frame, {
    required bool isTracking,
  }) async {
    final rgb = frame['rgb'];
    if (rgb is! Uint8List) {
      throw const FormatException('A tracked RGB frame is required.');
    }
    final pose = SpatialPose.tryFromFramePayload(frame);
    // The in-flight guard exists to stop a *second* platform request starting
    // while one is outstanding. This frame is already in hand, so applying the
    // guard here would reject the very sample it was protecting.
    final outcome = _gate.evaluate(
      isCapturing: _state == SpatialCaptureState.capturing,
      isTracking: isTracking,
      hasRequestInFlight: false,
      progress: _progressSnapshot(),
      candidatePose: pose,
    );
    _lastOutcome = outcome;

    if (outcome != SpatialSampleOutcome.accepted) {
      _skippedSamples++;
      // A capture that hit a ceiling stops sampling but keeps everything it
      // already recorded, so the user can still finish.
      if (outcome.isLimit && _state == SpatialCaptureState.capturing) {
        pause(SpatialCapturePauseReason.limitReached);
      } else {
        notifyListeners();
      }
      return outcome;
    }

    final store = _store;
    if (store == null) return SpatialSampleOutcome.captureInactive;

    final metadata = Map<String, dynamic>.from(frame)
      ..remove('rgb')
      ..remove('depth')
      ..remove('depthConfidence');

    final generation = _operationGeneration;
    final write = store.writeSample(
      rgb: rgb,
      depth: frame['depth'] as Uint8List?,
      confidence: frame['depthConfidence'] as Uint8List?,
      metadata: metadata,
    );
    _sampleWrite = write.then<Object?>((value) => value, onError: (_) => null);
    await write;
    // The session was closed while the sample was being written.
    if (generation != _operationGeneration) return outcome;

    if (pose != null) {
      _coverage.addAccepted(pose);
      _lastAcceptedPose = pose;
    }
    _lastAcceptedAt = _clock().toUtc();
    notifyListeners();
    return outcome;
  }

  /// Suspends sampling without destroying the capture.
  ///
  /// Leaving the capture mode, losing tracking, or backgrounding the app must
  /// never strand the provider in `capturing` with no sampler running.
  ///
  /// A pause for lost tracking ends by itself when tracking returns, so leaving,
  /// another mode or the background turns it into an ordinary pause.
  void pause(SpatialCapturePauseReason reason) {
    if (_state == SpatialCaptureState.paused &&
        _pauseReason == SpatialCapturePauseReason.trackingLost &&
        reason != SpatialCapturePauseReason.trackingLost) {
      _pauseReason = reason;
      notifyListeners();
      return;
    }
    if (_state != SpatialCaptureState.capturing) return;
    _recorded = _sittingTime;
    _recordingSince = null;
    _state = SpatialCaptureState.paused;
    _pauseReason = reason;
    _requestInFlight = false;
    notifyListeners();
  }

  /// Resumes a paused capture. Everything recorded so far is retained.
  void resume() {
    _releaseIfForeign();
    if (finishFailed) _goOn();
    if (_state != SpatialCaptureState.paused) return;
    // A sitting whose time ran out is over: going on starts the next one.
    if (_recorded >= _policy.maxCaptureDuration) _newSitting();
    _recordingSince = _clock().toUtc();
    _state = SpatialCaptureState.capturing;
    _pauseReason = null;
    _requestInFlight = false;
    // Force the next frame past the cadence gate so resuming feels immediate.
    _lastAcceptedAt = null;
    notifyListeners();
  }

  /// Lets go of the open capture store, saving it first. It deletes nothing:
  /// only [discard], the person's own choice, does that. An unfinished capture
  /// stays on disk and is offered again.
  Future<void> _releaseStore() async {
    _releaseIfForeign();
    final store = _store;
    if (store == null || identical(store, _finishingStore)) {
      _store = null;
      return;
    }
    _saveLater(store, _heldAccount);
    _store = null;
    await _saved;
  }

  /// Abandons the capture and deletes its files. Explicit user intent only.
  ///
  /// A session that was continuing an existing library record never deletes
  /// its source directory: that directory *is* the record's raw capture.
  Future<void> discard() async {
    _operationGeneration++;
    _releaseIfForeign();
    final store = _store;
    _store = null;
    if (store != null) {
      _libraryStore.heldCaptureIds.remove(store.captureId);
      if (_continuingLocalSpatialId == null) await store.discard();
    }
    _heldAccount = null;
    _continuingLocalSpatialId = null;
    _skippedSamples = 0;
    _resetSampling();
    notifyListeners();
  }

  /// Commits a finished capture to the phone's private Spatial Library.
  ///
  /// Upload and processing are separate resumable library actions. A Node is
  /// intentionally absent from this contract, so processor availability can
  /// never turn a successful capture into a failed capture.
  Future<SpatialLibraryRecord> finish() async {
    if (_detaching != null) await _detaching;
    _releaseIfForeign();
    final store = _store;
    if (store == null || !_coverage.isReadyToFinish) {
      throw const SpatialCaptureNotReadyException();
    }
    final generation = _operationGeneration;
    final continuing = _continuingLocalSpatialId;
    final account = _heldAccount;
    final target = _target;
    final sampleWrite = _sampleWrite;
    _finishingStore = store;
    _finishingLocalSpatialId = continuing;
    _state = SpatialCaptureState.transferring;
    _error = null;
    _transfer = const SpatialTransferProgress(
      phase: SpatialTransferPhase.preparing,
    );
    notifyListeners();
    // Everything the save needs is read now: an account change empties the
    // session while the files are being written.
    late final Map<String, dynamic> coverage;
    try {
      // Sampling is closed above. Wait for its last write, including a failed
      // write, before reading the durable frame list or deriving coverage.
      await sampleWrite;
      final coverageAccumulator = SpatialCoverageAccumulator(policy: _policy);
      for (final sample in store.samples) {
        final pose = SpatialPose.tryFromFramePayload(sample.metadata);
        if (pose != null) coverageAccumulator.addAccepted(pose);
      }
      coverage = _coverageDocument(coverageAccumulator);
      // Writing first would bring back folders that are gone.
      if (continuing != null &&
          await _lostRecord(continuing, store) != SpatialLostRecord.none) {
        throw const SpatialRecordGoneException();
      }
      final quality = _qualityDocument(store);
      await store.writeManifest(extra: coverage);
      final record = continuing == null
          ? await _libraryStore.promoteCapture(
              store,
              coverageMetadata: coverage,
              qualityMetadata: quality,
              artworkTitleSnapshot: target?.artworkTitleSnapshot,
              artistNameSnapshot: target?.artistNameSnapshot,
              markerLabelSnapshot: target?.markerLabelSnapshot,
            )
          // Extending an existing record updates it in place. Promoting again
          // would either return the untouched original or fork a second,
          // disconnected capture of the same work.
          : await _libraryStore.applyContinuedCapture(
              continuing,
              sampleCount: store.sampleCount,
              sourceBytes: store.bytesWritten,
              hasDepth: store.depthObserved,
              coverageMetadata: coverage,
              qualityMetadata: quality,
            );
      _libraryStore.heldCaptureIds.remove(store.captureId);
      await _onLibraryChanged?.call();
      if (generation != _operationGeneration) return record;
      _store = null;
      _continuingLocalSpatialId = null;
      _captureId = record.localSpatialId;
      _state = SpatialCaptureState.complete;
      _transfer = const SpatialTransferProgress();
      notifyListeners();
      return record;
    } catch (error) {
      // Promotion never deletes the original on failure.
      if (generation != _operationGeneration) {
        // The session was let go of while finishing, so it is saved as one.
        _saved = _save(
          _saved,
          store,
          sampleWrite,
          coverage,
          continuing,
          account,
        );
        rethrow;
      }
      _state = SpatialCaptureState.error;
      _error = _describe(error);
      _transfer = const SpatialTransferProgress();
      notifyListeners();
      rethrow;
    } finally {
      _finishingStore = null;
      _finishingLocalSpatialId = null;
    }
  }

  /// Resumes a transfer that failed, without recapturing anything.
  Future<void> retryTransfer(KubusNodeProvider node) async {
    _releaseIfForeign();
    if (_state != SpatialCaptureState.error) return;
    final store = _store;
    if (store == null) return;
    _state = SpatialCaptureState.transferring;
    _error = null;
    _transfer = const SpatialTransferProgress(
      phase: SpatialTransferPhase.preparing,
    );
    notifyListeners();
    final generation = _operationGeneration;
    try {
      await _streamToNode(node, store);
      if (generation != _operationGeneration) return;
      _state = SpatialCaptureState.awaitingProcessingChoice;
      notifyListeners();
    } catch (error) {
      if (generation != _operationGeneration) rethrow;
      _state = SpatialCaptureState.error;
      _error = _describe(error);
      _transfer = const SpatialTransferProgress();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _streamToNode(
    KubusNodeProvider node,
    SpatialCaptureStore store,
  ) async {
    // Persist the canonical frame index before anything leaves the device, so
    // an interrupted transfer still has a complete local record.
    await store.writeManifest(
      extra: <String, dynamic>{
        'viewpointCount': _coverage.viewpointCount,
        'baselineMeters': _coverage.baselineMeters,
      },
    );

    final generation = _operationGeneration;
    final record = await SpatialNodeUpload(
      service: node.service,
      source: store,
    ).run(
      localCaptureId: store.captureId,
      draftId: store.draftId,
      rememberDraftId: store.recordDraftId,
      draftMetadata: <String, dynamic>{
        'schema': 'kubus.capture/1',
        'artworkId': store.artworkId,
        if (store.markerId != null) 'markerId': store.markerId,
        'capturedAt': store.startedAt.toIso8601String(),
        'metadata': <String, dynamic>{
          'capturedBy': store.capturedBy,
          'frameCount': store.sampleCount,
          'depthAvailable': store.depthObserved,
          'viewpointCount': _coverage.viewpointCount,
          'baselineMeters': _coverage.baselineMeters,
          'source': 'art.kubus-mobile-tracking',
          'private': true,
          // Idempotency key. A commit whose response is lost is
          // indistinguishable from a failure here, so without this a retry
          // would upload a fresh draft and create a second durable capture.
          // The node returns the already-committed record instead.
          'localCaptureId': store.captureId,
        },
      },
      stillWanted: () => generation == _operationGeneration,
      onProgress: (progress) {
        if (generation != _operationGeneration) return;
        _transfer = progress;
        notifyListeners();
      },
    );
    if (generation != _operationGeneration) return;
    final captureId = record['id']?.toString();
    if (captureId == null || captureId.isEmpty) {
      throw const KubusNodeRequestException(
        statusCode: 200,
        code: 'capture_id_missing',
      );
    }
    _captureId = captureId;
    // Delivered: restart recovery stops offering it, and cleanup may reclaim
    // the directory.
    await store.markTransferred();
    _transfer = SpatialTransferProgress(
      phase: SpatialTransferPhase.complete,
      uploadedFiles: _transfer.totalFiles,
      totalFiles: _transfer.totalFiles,
      confirmedBytes: _transfer.totalBytes,
      totalBytes: _transfer.totalBytes,
      route: _transfer.route,
    );
  }

  /// Diagnostic text for logs and the debug surface. Never shown to the user:
  /// the UI maps [state] and the typed exception to localized copy.
  static String _describe(Object error) => error.toString();

  Future<void> processLocally(KubusNodeProvider node) async {
    if (_state != SpatialCaptureState.awaitingProcessingChoice ||
        (_captureId ?? '').isEmpty) {
      throw StateError('Transfer a spatial capture before processing it.');
    }
    if (node.snapshot?.capabilityAvailable('spatial.reconstruction') != true) {
      throw StateError('No compatible local GPU worker is available.');
    }
    _state = SpatialCaptureState.processing;
    _localJobState = 'queued';
    _localJobProgress = 0;
    final generation = _operationGeneration;
    _error = null;
    notifyListeners();
    try {
      final job = await node.startReconstruction(
        captureId: _captureId!,
        artworkId: _target!.artworkId,
        markerId: _target?.markerId,
      );
      if (generation != _operationGeneration) return;
      _jobId = job.id;
      await _observeJob(node, job.id, generation);
    } catch (error) {
      if (generation != _operationGeneration) return;
      _state = SpatialCaptureState.error;
      _error = error.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> processOnNetwork(
    KubusNodeProvider node,
    KubusComputeCandidate provider,
  ) async {
    if (_state != SpatialCaptureState.awaitingProcessingChoice ||
        (_captureId ?? '').isEmpty) {
      throw StateError('Transfer a spatial capture before processing it.');
    }
    _state = SpatialCaptureState.transferring;
    _remoteJobState = 'REQUESTED';
    final generation = _operationGeneration;
    _error = null;
    notifyListeners();
    try {
      final job = await node.startRemoteReconstruction(
        captureId: _captureId!,
        provider: provider,
        requirements: {
          'frameCount': frameCount,
          'inputBytes': estimatedInputBytes,
          'sourceMegapixels': _estimateSourceMegapixels(),
          'reconstructionTier': 'standard',
          'iterationTier': 'standard',
          'outputTier': 'mobile_archive',
        },
      );
      if (generation != _operationGeneration) {
        await node.cancelRemoteJob(job.id);
        return;
      }
      _jobId = job.id;
      await _observeRemoteJob(node, job.id, generation);
    } catch (error) {
      if (generation != _operationGeneration) return;
      _state = SpatialCaptureState.error;
      _error = error.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> approveRemoteResult(KubusNodeProvider node) async {
    if (_state != SpatialCaptureState.reviewReady || (_jobId ?? '').isEmpty) {
      throw StateError('No network result is ready for review.');
    }
    await node.acknowledgeRemoteResult(_jobId!, accepted: true);
    _state = SpatialCaptureState.complete;
    notifyListeners();
  }

  Future<void> rejectRemoteResult(
    KubusNodeProvider node, {
    String reason = 'requester_rejected_result',
  }) async {
    if ((_jobId ?? '').isEmpty) return;
    await node.acknowledgeRemoteResult(
      _jobId!,
      accepted: false,
      reason: reason,
    );
    _state = SpatialCaptureState.complete;
    notifyListeners();
  }

  double _estimateSourceMegapixels() {
    // Sample metadata carries the camera intrinsics the native capture
    // reported, so source resolution survives the move to disk-backed storage.
    final samples = _store?.samples ?? const <SpatialSampleRecord>[];
    final dimensions = samples.isEmpty
        ? null
        : (samples.first.metadata['intrinsics'] ??
            samples.first.metadata['imageSize']);
    if (dimensions is Map) {
      final width = double.tryParse((dimensions['width'] ?? 0).toString()) ?? 0;
      final height =
          double.tryParse((dimensions['height'] ?? 0).toString()) ?? 0;
      if (width > 0 && height > 0) {
        return width * height * samples.length / 1000000;
      }
    }
    return samples.length * 2;
  }

  Future<void> _observeRemoteJob(
    KubusNodeProvider node,
    String jobId,
    int generation,
  ) async {
    final deadline = DateTime.now().add(const Duration(hours: 2));
    while (DateTime.now().isBefore(deadline)) {
      if (generation != _operationGeneration || _jobId != jobId) return;
      final job = await node.refreshRemoteJob(jobId);
      if (generation != _operationGeneration || _jobId != jobId) return;
      _remoteJobState = job.state;
      switch (job.state) {
        case 'REQUESTED':
        case 'MATCHED':
        case 'ACCEPTED':
        case 'INPUT_READY':
          _state = SpatialCaptureState.queued;
          break;
        case 'RUNNING':
          _state = SpatialCaptureState.processing;
          break;
        case 'OUTPUT_READY':
        case 'VERIFYING':
        case 'VERIFIED':
        case 'COMPLETED':
          _state = SpatialCaptureState.verifying;
          _remoteJobState = 'RECEIVING';
          notifyListeners();
          final result = await node.retrieveRemoteResult(jobId);
          if (generation != _operationGeneration || _jobId != jobId) return;
          _remoteResult = result;
          _spatialId = (_remoteResult?['id'] ?? '').toString();
          _state = SpatialCaptureState.reviewReady;
          notifyListeners();
          return;
        case 'DECLINED':
        case 'EXPIRED':
        case 'FAILED':
        case 'CANCELLED':
        case 'DISPUTED':
          throw StateError(
            job.failure?['reason']?.toString() ??
                'Network processing ${job.state.toLowerCase()}.',
          );
      }
      notifyListeners();
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    throw TimeoutException('Network processing did not finish in 2 hours.');
  }

  Future<void> _observeJob(
    KubusNodeProvider node,
    String jobId,
    int generation,
  ) async {
    final deadline = DateTime.now().add(const Duration(minutes: 45));
    while (DateTime.now().isBefore(deadline)) {
      if (generation != _operationGeneration || _jobId != jobId) return;
      final job = await node.service.getJob(jobId);
      if (generation != _operationGeneration || _jobId != jobId) return;
      _localJobState = job.state;
      _localJobProgress = job.progress;
      switch (job.state) {
        case 'completed':
          _spatialId = (job.output?['id'] ?? '').toString();
          await node.refresh();
          if (generation != _operationGeneration || _jobId != jobId) return;
          _state = SpatialCaptureState.complete;
          notifyListeners();
          return;
        case 'failed':
        case 'cancelled':
          throw StateError(
            job.error?['message']?.toString() ??
                'Spatial processing ${job.state}.',
          );
      }
      notifyListeners();
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    throw TimeoutException('Spatial processing did not finish in 45 minutes.');
  }

  /// Clears the session. An unfinished capture is saved and stays on disk.
  Future<void> reset() async {
    _operationGeneration++;
    await _releaseStore();
    _continuingLocalSpatialId = null;
    _target = null;
    _coverage.reset();
    _lastAcceptedPose = null;
    _lastAcceptedAt = null;
    _requestInFlight = false;
    _pauseReason = null;
    _skippedSamples = 0;
    _state = SpatialCaptureState.idle;
    _error = null;
    _remoteResult = null;
    _spatialId = null;
    _remoteJobState = null;
    _localJobState = null;
    _localJobProgress = 0;
    _transfer = const SpatialTransferProgress();
    notifyListeners();
  }

  void prepareRetry() {
    if ((_captureId ?? '').isEmpty) return;
    _operationGeneration++;
    _jobId = null;
    _error = null;
    _remoteResult = null;
    _spatialId = null;
    _remoteJobState = null;
    _localJobState = null;
    _localJobProgress = 0;
    _state = SpatialCaptureState.awaitingProcessingChoice;
    notifyListeners();
  }
}
