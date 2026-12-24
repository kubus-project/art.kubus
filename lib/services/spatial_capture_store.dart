import 'backend_api_service.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../config/config.dart';

/// On-disk record of one accepted capture sample.
///
/// Holds paths and sizes only. The encoded bytes live on disk and are never
/// retained in Dart memory once written.
@immutable
class SpatialSampleRecord {
  const SpatialSampleRecord({
    required this.index,
    required this.rgbPath,
    required this.bytes,
    this.depthPath,
    this.confidencePath,
    this.metadata = const <String, dynamic>{},
  });

  final int index;
  final String rgbPath;
  final String? depthPath;
  final String? confidencePath;

  /// Total bytes this sample contributed to the capture.
  final int bytes;

  /// Pose, intrinsics and timestamps — small scalars only.
  final Map<String, dynamic> metadata;

  bool get hasDepth => depthPath != null;

  Map<String, dynamic> toJson() => <String, dynamic>{
        ...metadata,
        'rgbPath': rgbPath,
        if (depthPath != null) 'depthPath': depthPath,
        if (confidencePath != null) 'depthConfidencePath': confidencePath,
      };

  /// Index-line form. Carries the fields recovery needs and nothing else.
  Map<String, dynamic> toIndexEntry() => <String, dynamic>{
        'index': index,
        'rgbPath': rgbPath,
        if (depthPath != null) 'depthPath': depthPath,
        if (confidencePath != null) 'confidencePath': confidencePath,
        'bytes': bytes,
        'metadata': metadata,
      };

  static SpatialSampleRecord? tryFromIndexEntry(Map<String, dynamic> json) {
    final rgbPath = json['rgbPath'];
    final index = json['index'];
    if (rgbPath is! String || rgbPath.isEmpty || index is! int) return null;
    return SpatialSampleRecord(
      index: index,
      rgbPath: rgbPath,
      depthPath: json['depthPath'] as String?,
      confidencePath: json['confidencePath'] as String?,
      bytes: json['bytes'] is int ? json['bytes'] as int : 0,
      metadata: json['metadata'] is Map
          ? Map<String, dynamic>.from(json['metadata'] as Map)
          : const <String, dynamic>{},
    );
  }
}

/// Lifecycle of a capture directory, as recorded in its manifest.
///
/// Written from the moment a capture begins, so a process killed mid-capture
/// still leaves a directory recovery can classify.
enum SpatialCaptureDirectoryState {
  /// Samples are still being written.
  capturing,

  /// Sampling finished locally; the capture has not reached a node.
  captured,

  /// Delivered to a paired node.
  transferred,
}

/// A capture directory left behind by an interrupted session.
@immutable
class InterruptedSpatialCapture {
  const InterruptedSpatialCapture({
    required this.captureId,
    required this.directory,
    required this.startedAt,
    required this.sampleCount,
    this.picturesReadable = true,
    required this.transferred,
    required this.state,
    this.artworkId,
    this.markerId,
    this.capturedBy,
    this.byteSize = 0,
    this.draftId,
    this.ownerAccountId,
  });

  final String captureId;
  final Directory directory;
  final DateTime startedAt;
  final int sampleCount;
  final bool picturesReadable;

  /// Whether the capture already reached the node. An untransferred capture is
  /// preserved for retry rather than discarded.
  final bool transferred;

  final SpatialCaptureDirectoryState state;
  final String? artworkId;
  final String? markerId;
  final String? capturedBy;
  final int byteSize;

  /// The signed-in account that started the recording. Null for earlier builds.
  final String? ownerAccountId;

  /// Node-side draft the last transfer attempt opened, if any. Lets an
  /// interrupted upload resume instead of restarting.
  final String? draftId;

  /// Whether this directory holds user work worth offering back.
  bool get hasRecoverableWork =>
      picturesReadable && !transferred && sampleCount > 0;

  /// Whether sampling was still in progress when the process went away.
  bool get wasCapturing => state == SpatialCaptureDirectoryState.capturing;
}

/// Incremental, app-private, disk-backed storage for one spatial capture.
///
/// Replaces holding every encoded frame in a `List<Map<String, dynamic>>`:
/// capture payload is spooled to disk as it is produced, so memory stays flat
/// regardless of how long a capture runs.
///
/// Metadata is written when the capture opens and the sample index is appended
/// per sample, so a crash mid-capture leaves a directory that recovery can
/// find. Writing the manifest only at finish meant an interrupted capture was
/// invisible to `findInterrupted` and its frames were unreachable.
class SpatialCaptureStore {
  SpatialCaptureStore._(
    this.captureId,
    this.directory, {
    required String artworkId,
    required DateTime startedAt,
    String? markerId,
    String? capturedBy,
  })  : _artworkId = artworkId,
        _startedAt = startedAt,
        _markerId = markerId,
        _capturedBy = capturedBy;

  static const String rootFolderName = 'capture-temp';
  static const String _manifestFile = 'metadata.json';
  static const String _framesFile = 'frames.json';
  static const String _indexFile = 'frames.jsonl';

  /// Stops a sample write before its data or index is committed in race tests.
  @visibleForTesting
  static Future<void> Function(
    String captureId,
    Map<String, dynamic> metadata,
  )? beforeSampleWriteForTesting;

  /// Stops a newly created store's atomic write for recovery race tests.
  @visibleForTesting
  static Future<void> Function(String captureId, String relativePath)?
      beforeAnyAtomicRenameForTesting;

  /// How long a capture directory with no usable samples is kept before it is
  /// treated as debris. Long enough that a capture opened seconds ago is never
  /// swept out from under a live session.
  static const Duration emptyCaptureGrace = Duration(hours: 6);

  /// Enough missing paths for the user to act on, bounded so a badly damaged
  /// capture cannot produce an unbounded error.
  static const int _missingPathLimit = 50;

  String captureId;
  Directory directory;
  final String _artworkId;
  final DateTime _startedAt;
  final String? _markerId;
  final String? _capturedBy;

  final List<SpatialSampleRecord> _samples = <SpatialSampleRecord>[];
  int _bytesWritten = 0;
  int _pendingWrites = 0;
  bool _discarded = false;
  SpatialCaptureDirectoryState _state = SpatialCaptureDirectoryState.capturing;
  String? _draftId;

  /// Extra manifest fields supplied by the caller, retained so a later write
  /// (recording a draft id, marking the capture delivered) does not drop them.
  Map<String, dynamic> _manifestExtra = const <String, dynamic>{};

  /// Stops an atomic write after its temporary file is flushed. This models a
  /// process stopping before the rename in recovery tests.
  @visibleForTesting
  Future<void> Function(String relativePath)? beforeAtomicRenameForTesting;

  /// Serializes manifest and index writes so two concurrent updates cannot
  /// interleave a read-modify-write of the same file.
  Future<void> _metadataQueue = Future<void>.value();

  /// Samples durably written so far.
  int get sampleCount => _samples.length;

  /// Total bytes committed to disk.
  int get bytesWritten => _bytesWritten;

  /// Writes started but not yet flushed. The sampling policy uses this for
  /// backpressure instead of queueing frames in memory.
  int get pendingWrites => _pendingWrites;

  bool get isDiscarded => _discarded;

  SpatialCaptureDirectoryState get state => _state;

  String get artworkId => _artworkId;
  String? get markerId => _markerId;
  String? get capturedBy => _capturedBy;

  /// The signed-in account that started the recording. Null for recordings made
  /// by earlier builds.
  String? get ownerAccountId => _ownerAccountId;
  String? _ownerAccountId;

  static String? _ownerAccountOf(Object? metadata) {
    final value = metadata is Map
        ? (metadata['ownerAccountId']?.toString() ?? '').trim()
        : '';
    return value.isEmpty ? null : value;
  }

  DateTime get startedAt => _startedAt;

  /// Node-side draft id recorded for transfer resume, if one is open.
  String? get draftId => _draftId;

  /// Sample metadata only — never image bytes.
  List<SpatialSampleRecord> get samples => List.unmodifiable(_samples);

  bool get depthObserved => _samples.any((s) => s.hasDepth);

  /// Opens a fresh capture directory and records it immediately.
  ///
  /// [root] is injectable so tests run against a temporary directory without
  /// a platform channel.
  static Future<SpatialCaptureStore> create({
    required String captureId,
    required String artworkId,
    String? markerId,
    String? capturedBy,
    DateTime? startedAt,
    Directory? root,
  }) async {
    // Read before the first await: the account that starts a recording owns it,
    // whatever happens to the session while it runs. `capturedBy` can name the
    // wallet the phone holds, which need not be that account's.
    final ownerAccountId = BackendApiService().authAccountKey;
    final base = root ?? await defaultRoot();
    final dir = Directory(p.join(base.path, captureId));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await dir.create(recursive: true);
    final store = SpatialCaptureStore._(
      captureId,
      dir,
      artworkId: artworkId,
      markerId: markerId,
      capturedBy: capturedBy,
      startedAt: (startedAt ?? DateTime.now()).toUtc(),
    );
    store._ownerAccountId = ownerAccountId.isEmpty ? null : ownerAccountId;
    // Record the capture before the first sample. A process killed at any point
    // after this leaves a directory `findInterrupted` can classify.
    await store._persistManifest();
    return store;
  }

  /// Reopens an interrupted capture directory so it can be resumed or
  /// retransferred without losing what is already on disk.
  static Future<SpatialCaptureStore?> open(
    Directory directory, {
    Directory? root,
  }) async {
    final manifestFile = File(p.join(directory.path, _manifestFile));
    if (!await manifestFile.exists()) return null;
    String contents;
    try {
      contents = await manifestFile.readAsString();
    } catch (error) {
      if (kDebugMode) {
        AppConfig.debugPrint(
          'SpatialCaptureStore: unreadable manifest: $error',
        );
      }
      return null;
    }
    Map<String, dynamic>? manifest = _decodeManifest(contents);
    final salvaged = manifest == null;
    manifest ??= _recoverManifest(contents, directory);
    final metadata = manifest['metadata'];
    final store = SpatialCaptureStore._(
      manifest['captureId']?.toString() ?? p.basename(directory.path),
      directory,
      artworkId: manifest['artworkId']?.toString() ?? '',
      markerId: manifest['markerId']?.toString(),
      capturedBy: metadata is Map ? metadata['capturedBy']?.toString() : null,
      startedAt: DateTime.tryParse(
            manifest['capturedAt']?.toString() ?? '',
          )?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
    store._state = _stateFromManifest(manifest);
    store._draftId = manifest['draftId']?.toString();
    store._ownerAccountId = _ownerAccountOf(metadata);
    if (metadata is Map) {
      store._manifestExtra = Map<String, dynamic>.from(metadata)
        ..removeWhere((key, _) => <String>{
              'capturedBy',
              'ownerAccountId',
              'frameCount',
              'depthAvailable',
              'byteSize',
              'source',
              'private',
            }.contains(key));
    }
    await store._loadIndex();
    // Opening only reads. A picture the index names and the disk lacks stays
    // named, so a send can refuse the incomplete capture.
    if (salvaged) {
      await store.recoverPictures(rewrite: true);
      if (store.sampleCount == 0) return null;
    }
    return store;
  }

  /// For going on with an interrupted capture: keeps the views whose pictures
  /// are there, and recovers any complete picture written before the index
  /// entry. Opening an intact manifest does not scan the picture folder.
  Future<void> recoverPictures({bool rewrite = false}) async {
    await retainExistingSamples();
    final added = await _loadPicturesFromFolder();
    if (rewrite || added > 0) {
      await retainExistingSamples(rewrite: true);
    }
  }

  static Map<String, dynamic>? _decodeManifest(String contents) {
    try {
      final decoded = jsonDecode(contents);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  /// Reads complete scalar fields from an older, truncated manifest. It never
  /// fills in an association or owner that the file did not contain.
  static Map<String, dynamic> _recoverManifest(
    String contents,
    Directory directory,
  ) {
    final metadata = <String, dynamic>{};
    for (final key in <String>['capturedBy', 'ownerAccountId']) {
      final value = _partialString(contents, key);
      if (value != null && value.isNotEmpty) metadata[key] = value;
    }
    for (final key in <String>['frameCount', 'byteSize']) {
      final value = _partialInt(contents, key);
      if (value != null) metadata[key] = value;
    }
    final depthAvailable = _partialBool(contents, 'depthAvailable');
    if (depthAvailable != null) metadata['depthAvailable'] = depthAvailable;
    final markerId = _partialString(contents, 'markerId');
    final capturedAt = _partialString(contents, 'capturedAt');
    final draftId = _partialString(contents, 'draftId');

    return <String, dynamic>{
      'captureId':
          _partialString(contents, 'captureId') ?? p.basename(directory.path),
      'artworkId': _partialString(contents, 'artworkId') ?? '',
      if (markerId != null) 'markerId': markerId,
      if (capturedAt != null) 'capturedAt': capturedAt,
      'state': _partialString(contents, 'state') ?? 'capturing',
      'transferred': _partialBool(contents, 'transferred') ?? false,
      if (draftId != null) 'draftId': draftId,
      'metadata': metadata,
    };
  }

  static String? _partialString(String contents, String key) {
    final match = RegExp(
      '"${RegExp.escape(key)}"\\s*:\\s*("(?:\\\\.|[^"\\\\])*")',
    ).firstMatch(contents);
    if (match == null) return null;
    try {
      return jsonDecode(match.group(1)!) as String;
    } catch (_) {
      return null;
    }
  }

  static int? _partialInt(String contents, String key) {
    final match = RegExp(
      '"${RegExp.escape(key)}"\\s*:\\s*(\\d+)',
    ).firstMatch(contents);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static bool? _partialBool(String contents, String key) {
    final match = RegExp(
      '"${RegExp.escape(key)}"\\s*:\\s*(true|false)',
    ).firstMatch(contents);
    return match == null ? null : match.group(1) == 'true';
  }

  Future<int> _loadPicturesFromFolder() async {
    final rgb = Directory(p.join(directory.path, 'rgb'));
    final type = await FileSystemEntity.type(rgb.path);
    if (type == FileSystemEntityType.notFound) return 0;
    if (type != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Capture picture path is not a directory',
        rgb.path,
      );
    }
    final pictures = <File>[];
    await for (final entity in rgb.list(followLinks: false)) {
      if (!entity.path.toLowerCase().endsWith('.jpg')) continue;
      if (entity is! File) {
        throw FileSystemException(
          'Capture picture path is not a file',
          entity.path,
        );
      }
      pictures.add(entity);
    }
    pictures.sort((a, b) => a.path.compareTo(b.path));
    final indexedPaths =
        _samples.map((sample) => _samplePathKey(sample.rgbPath)).toSet();
    var added = 0;
    for (final picture in pictures) {
      final path = 'rgb/${p.basename(picture.path)}';
      if (!indexedPaths.add(_samplePathKey(path))) continue;
      final bytes = await _positiveFileSize(path);
      if (bytes == null) continue;
      final name = p.basenameWithoutExtension(picture.path);
      _samples.add(
        SpatialSampleRecord(
          index: int.tryParse(name) ?? _samples.length,
          rgbPath: path,
          bytes: bytes,
        ),
      );
      _bytesWritten += bytes;
      added++;
    }
    _samples.sort((a, b) {
      final byIndex = a.index.compareTo(b.index);
      return byIndex != 0 ? byIndex : a.rgbPath.compareTo(b.rgbPath);
    });
    return added;
  }

  /// App-private capture root. Not the shared media store: raw capture stays
  /// private to the app until the user explicitly publishes a processed
  /// variant.
  static Future<Directory> defaultRoot() async {
    final support = await getApplicationSupportDirectory();
    final root = Directory(p.join(support.path, rootFolderName));
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    return root;
  }

  /// Drops views whose picture file is gone and repairs the durable index.
  /// Optional depth data is retained only when its files are still present.
  /// When everything is there nothing is written, so a full disk does not stand
  /// in the way of going on; [rewrite] writes it anyway.
  Future<void> retainExistingSamples({bool rewrite = false}) async {
    await _metadataQueue;
    if (!await directory.exists()) {
      _samples.clear();
      _bytesWritten = 0;
      return;
    }
    final checked = List<SpatialSampleRecord>.of(_samples);
    // Looked at together: one after the other is slow with hundreds of views.
    final sizes = await Future.wait(<Future<List<int?>>>[
      for (final sample in checked)
        Future.wait(<Future<int?>>[
          _positiveFileSize(sample.rgbPath),
          _positiveFileSize(sample.depthPath),
          _positiveFileSize(sample.confidencePath),
        ]),
    ]);
    final retained = <SpatialSampleRecord>[];
    var bytesWritten = 0;
    var changed = rewrite;
    for (var i = 0; i < checked.length; i++) {
      final sample = checked[i];
      final rgbBytes = sizes[i][0];
      if (rgbBytes == null) {
        changed = true;
        continue;
      }
      final depthBytes = sizes[i][1];
      final depthPath = depthBytes == null ? null : sample.depthPath;
      final confidenceBytes = depthPath == null ? null : sizes[i][2];
      final confidencePath =
          confidenceBytes == null ? null : sample.confidencePath;
      final sampleBytes = rgbBytes + (depthBytes ?? 0) + (confidenceBytes ?? 0);
      changed = changed ||
          depthPath != sample.depthPath ||
          confidencePath != sample.confidencePath ||
          sampleBytes != sample.bytes;
      retained.add(
        SpatialSampleRecord(
          index: sample.index,
          rgbPath: sample.rgbPath,
          depthPath: depthPath,
          confidencePath: confidencePath,
          bytes: sampleBytes,
          metadata: sample.metadata,
        ),
      );
      bytesWritten += sampleBytes;
    }
    if (!changed) return;

    await _enqueueMetadata(() async {
      _samples
        ..clear()
        ..addAll(retained);
      _bytesWritten = bytesWritten;
      final index = retained
          .map((sample) => jsonEncode(sample.toIndexEntry()))
          .join('\n');
      await _writeAtomic(
        _indexFile,
        utf8.encode(retained.isEmpty ? '' : '$index\n'),
      );
      await _writeAtomic(_framesFile, utf8.encode(jsonEncode(framesDocument)));
      if (await File(p.join(directory.path, _manifestFile)).exists()) {
        await _writeManifestUnsafe();
      }
    });
  }

  /// The size of a file, or null when it is gone or empty. A file that is
  /// there but cannot be looked at is not gone: that error is passed on, so no
  /// index is rewritten without it.
  Future<int?> _positiveFileSize(String? relativePath) async {
    if (relativePath == null) return null;
    try {
      final file = File(p.join(directory.path, relativePath));
      final type = await FileSystemEntity.type(file.path);
      if (type == FileSystemEntityType.notFound) return null;
      if (type != FileSystemEntityType.file) {
        throw FileSystemException(
          'Capture picture path is not a file',
          file.path,
        );
      }
      final length = await file.length();
      return length > 0 ? length : null;
    } on PathNotFoundException {
      return null;
    }
  }

  /// Moves the capture to [root] under [newId]. It drops any node draft, which
  /// belonged to the old name.
  Future<SpatialCaptureStore?> moveTo(Directory root, String newId) async {
    await _metadataQueue;
    await root.create(recursive: true);
    final moved = await directory.rename(p.join(root.path, newId));
    // Keep this object usable if a later metadata read/write or reopen fails.
    // The provider still owns this exact instance until moveTo returns.
    directory = moved;
    captureId = newId;
    _draftId = null;
    // Rebuild from this open store. A stale or obstructed manifest path must
    // not prevent the readable sample index from being saved as a new capture.
    await _enqueueMetadata(_writeManifestUnsafe);
    return open(moved);
  }

  /// Writes one accepted sample to disk and appends it to the sample index.
  ///
  /// The caller's byte buffers are released as soon as this completes; nothing
  /// is cached in memory.
  Future<SpatialSampleRecord> writeSample({
    required Uint8List rgb,
    Uint8List? depth,
    Uint8List? confidence,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    if (_discarded) {
      throw StateError('Capture $captureId has been discarded.');
    }
    _pendingWrites++;
    try {
      await beforeSampleWriteForTesting?.call(captureId, metadata);
      final index = _samples.isEmpty ? 0 : _samples.last.index + 1;
      final stem = index.toString().padLeft(5, '0');

      final rgbPath = 'rgb/$stem.jpg';
      await _write(rgbPath, rgb);
      var bytes = rgb.length;

      String? depthPath;
      if (depth != null && depth.isNotEmpty) {
        depthPath = 'depth/$stem.bin';
        await _write(depthPath, depth);
        bytes += depth.length;
      }

      String? confidencePath;
      if (confidence != null && confidence.isNotEmpty) {
        confidencePath = 'confidence/$stem.bin';
        await _write(confidencePath, confidence);
        bytes += confidence.length;
      }

      final record = SpatialSampleRecord(
        index: index,
        rgbPath: rgbPath,
        depthPath: depthPath,
        confidencePath: confidencePath,
        bytes: bytes,
        metadata: metadata,
      );
      _samples.add(record);
      _bytesWritten += bytes;
      // Append-only: one crash-safe line per sample. A partially written
      // trailing line is discarded on read rather than corrupting the index.
      await _appendIndexEntry(record);
      return record;
    } finally {
      _pendingWrites--;
    }
  }

  Future<void> _write(String relativePath, Uint8List bytes) async {
    final file = File(p.join(directory.path, relativePath));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: false);
  }

  /// Finalizes the capture manifest and the readable frame index.
  ///
  /// The incremental index already survives a crash; this writes the canonical
  /// `frames.json` the transfer and the node consume.
  Future<void> writeManifest({
    bool transferred = false,
    Map<String, dynamic> extra = const <String, dynamic>{},
  }) async {
    if (_discarded) return;
    _state = transferred
        ? SpatialCaptureDirectoryState.transferred
        : SpatialCaptureDirectoryState.captured;
    if (extra.isNotEmpty) {
      _manifestExtra = <String, dynamic>{..._manifestExtra, ...extra};
    }
    await _enqueueMetadata(() async {
      await _writeAtomic(_framesFile, utf8.encode(jsonEncode(framesDocument)));
      await _writeManifestUnsafe();
    });
  }

  /// The canonical frame document, as uploaded to the node.
  Map<String, dynamic> get framesDocument => <String, dynamic>{
        'schema': 'kubus.capture.frames/1',
        'frames': _samples.map((s) => s.toJson()).toList(growable: false),
      };

  /// Records the node draft this capture is being streamed into, so an
  /// interrupted transfer can resume against the same draft.
  Future<void> recordDraftId(String? draftId) async {
    _draftId = draftId;
    await _enqueueMetadata(_writeManifestUnsafe);
  }

  /// Marks the capture as delivered so restart recovery stops offering it.
  Future<void> markTransferred() async {
    _state = SpatialCaptureDirectoryState.transferred;
    _draftId = null;
    await _enqueueMetadata(_writeManifestUnsafe);
  }

  /// Deletes the capture. Only ever called on explicit user intent or for a
  /// capture that has already been delivered.
  Future<void> discard() async {
    _discarded = true;
    _samples.clear();
    _bytesWritten = 0;
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (error) {
      if (kDebugMode) {
        AppConfig.debugPrint('SpatialCaptureStore: discard failed: $error');
      }
    }
  }

  /// Rebuilds `frames.json` from the durable sample index when it is absent
  /// or unreadable.
  ///
  /// `frames.jsonl` is appended as each sample lands, so it survives a crash;
  /// `frames.json` is only written when a capture is finished. A capture
  /// interrupted before that — or one written by a build that predates the
  /// canonical document — reopens with usable samples and no manifest, and the
  /// node rightly refuses it.
  ///
  /// Nothing is invented. The document is rebuilt from the same sample records
  /// the index already holds, so a capture whose index carries no samples stays
  /// unrepairable rather than gaining fabricated poses or intrinsics. Idempotent:
  /// a second pass over a repaired capture does nothing.
  Future<bool> ensureCanonicalFrames() async {
    if (_discarded) return false;
    if (await _canonicalFramesUsable()) return true;
    if (_samples.isEmpty) return false;
    await _enqueueMetadata(() async {
      await _writeAtomic(_framesFile, utf8.encode(jsonEncode(framesDocument)));
    });
    return _canonicalFramesUsable();
  }

  /// Whether `frames.json` exists, parses, and still describes this capture.
  ///
  /// Agreement with the sample index matters as much as the document being
  /// well-formed. A `frames.json` written before a continued capture added
  /// samples, or before a crash truncated the index, parses perfectly and
  /// names frames the capture no longer has — and the node then rejects the
  /// package with paths the repair cannot resend, which is a retry loop with
  /// no way out. A document that disagrees is rebuilt from the index, which
  /// is the durable record.
  Future<bool> _canonicalFramesUsable() async {
    final file = File(p.join(directory.path, _framesFile));
    if (!await file.exists()) return false;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return false;
      if (decoded['schema'] != 'kubus.capture.frames/1') return false;
      final frames = decoded['frames'];
      if (frames is! List || frames.isEmpty) return false;
      if (frames.length != _samples.length) return false;
      for (var index = 0; index < frames.length; index++) {
        final frame = frames[index];
        if (frame is! Map) return false;
        final sample = _samples[index];
        // Every path the Node will hold the package to, not only the image:
        // a stale document declaring a depth map the index does not have is
        // just as unsendable as one naming the wrong image.
        if (frame['rgbPath'] != sample.rgbPath) return false;
        if (frame['depthPath'] != sample.depthPath) return false;
        if (frame['depthConfidencePath'] != sample.confidencePath) {
          return false;
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Checks that every file the transfer will send is actually on disk.
  ///
  /// Called before a node draft is opened. A required file that is missing
  /// must never be skipped on the way past: the node would then store a
  /// package it cannot process, and the failure would surface as a raw
  /// filesystem error from a GPU worker minutes later.
  Future<List<SpatialCaptureUploadEntry>> validateTransferPackage() async {
    if (!await ensureCanonicalFrames()) {
      throw const SpatialSourceIncomplete(
        problem: SpatialSourceProblem.framesUnrepairable,
      );
    }
    final entries = uploadEntries;
    final missing = <String>[];
    var available = 0;
    for (final entry in entries) {
      final file = fileAt(entry.path);
      var present = false;
      try {
        present = await file.exists() && await file.length() > 0;
      } catch (_) {
        present = false;
      }
      if (present) {
        available++;
        continue;
      }
      // Bounded: `expectedFiles - availableFiles` still carries the true
      // total, so a badly damaged capture cannot produce an unbounded error.
      if (missing.length < _missingPathLimit) missing.add(entry.path);
    }
    if (available != entries.length) {
      throw SpatialSourceIncomplete(
        problem: SpatialSourceProblem.filesMissing,
        missingPaths: List.unmodifiable(missing),
        availableFiles: available,
        expectedFiles: entries.length,
      );
    }
    return entries;
  }

  /// Absolute path of a stored file, for streaming upload.
  File fileAt(String relativePath) =>
      File(p.join(directory.path, relativePath));

  /// Every stored file, in upload order, with the MIME type the node records.
  ///
  /// Paths only: the caller streams each file's bytes one at a time rather than
  /// assembling the capture in memory.
  List<SpatialCaptureUploadEntry> get uploadEntries {
    final entries = <SpatialCaptureUploadEntry>[];
    for (final sample in _samples) {
      entries.add(
        SpatialCaptureUploadEntry(path: sample.rgbPath, mimeType: 'image/jpeg'),
      );
      final depthPath = sample.depthPath;
      if (depthPath != null) {
        entries.add(
          SpatialCaptureUploadEntry(
            path: depthPath,
            mimeType: 'application/octet-stream',
          ),
        );
      }
      final confidencePath = sample.confidencePath;
      if (confidencePath != null) {
        entries.add(
          SpatialCaptureUploadEntry(
            path: confidencePath,
            mimeType: 'application/octet-stream',
          ),
        );
      }
    }
    entries.add(
      const SpatialCaptureUploadEntry(
        path: _framesFile,
        mimeType: 'application/json',
      ),
    );
    return entries;
  }

  Map<String, dynamic> _manifestDocument() => <String, dynamic>{
        'schema': 'kubus.capture/1',
        'captureId': captureId,
        'artworkId': _artworkId,
        if (_markerId != null) 'markerId': _markerId,
        'capturedAt': _startedAt.toUtc().toIso8601String(),
        'state': _state.name,
        'transferred': _state == SpatialCaptureDirectoryState.transferred,
        if (_draftId != null) 'draftId': _draftId,
        'metadata': <String, dynamic>{
          'capturedBy': _capturedBy,
          if (_ownerAccountId != null) 'ownerAccountId': _ownerAccountId,
          'frameCount': _samples.length,
          'depthAvailable': depthObserved,
          'byteSize': _bytesWritten,
          'source': 'art.kubus-mobile-tracking',
          'private': true,
          ..._manifestExtra,
        },
      };

  Future<void> _persistManifest() => _enqueueMetadata(_writeManifestUnsafe);

  Future<void> _writeManifestUnsafe() async {
    if (_discarded) return;
    await _writeAtomic(
      _manifestFile,
      utf8.encode(jsonEncode(_manifestDocument())),
    );
  }

  /// Runs [action] after any queued metadata write, so concurrent updates of
  /// the manifest cannot interleave and lose each other's fields.
  Future<void> _enqueueMetadata(Future<void> Function() action) {
    final next = _metadataQueue.then((_) => action());
    // Keep the chain alive if one write fails: a failed manifest update must
    // not poison every later one.
    _metadataQueue = next.catchError((Object error) {
      if (kDebugMode) {
        AppConfig.debugPrint(
          'SpatialCaptureStore: metadata write failed: $error',
        );
      }
    });
    return next;
  }

  /// Writes via a temporary file and an atomic rename.
  ///
  /// A crash partway through a direct overwrite would leave the only record of
  /// the capture truncated; the rename either lands whole or not at all.
  Future<void> _writeAtomic(String relativePath, List<int> bytes) async {
    final target = File(p.join(directory.path, relativePath));
    await target.parent.create(recursive: true);
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await SpatialCaptureStore.beforeAnyAtomicRenameForTesting?.call(
      captureId,
      relativePath,
    );
    await beforeAtomicRenameForTesting?.call(relativePath);
    final obstructingDirectory = Directory(target.path);
    if (await obstructingDirectory.exists()) {
      // Only an empty invalid path can be replaced. If it contains data,
      // Directory.delete throws and the complete temporary file stays intact.
      await obstructingDirectory.delete();
    }
    await temp.rename(target.path);
  }

  /// Removes a temporary manifest left by a process that stopped before its
  /// atomic rename. Startup recovery calls this before reading the directory.
  static Future<void> cleanStaleManifestTemp(Directory directory) async {
    final target = File(p.join(directory.path, _manifestFile));
    final temp = File(p.join(directory.path, '$_manifestFile.tmp'));
    try {
      if (!await temp.exists()) return;
      final temporaryManifest = _decodeManifest(await temp.readAsString());
      if (temporaryManifest == null) {
        if (await target.exists()) await temp.delete();
        return;
      }

      if (await target.exists()) {
        final currentManifest = _decodeManifest(await target.readAsString());
        if (currentManifest != null) {
          await temp.delete();
          return;
        }
        await target.delete();
      } else {
        final obstructingDirectory = Directory(target.path);
        if (await obstructingDirectory.exists()) {
          // Keep the complete temporary manifest if the invalid path contains
          // anything. A later write can retry without discarding either file.
          await obstructingDirectory.delete();
        }
      }
      await temp.rename(target.path);
    } on FileSystemException catch (error) {
      if (kDebugMode) {
        AppConfig.debugPrint(
          'SpatialCaptureStore: stale manifest cleanup failed: $error',
        );
      }
    }
  }

  Future<void> _appendIndexEntry(SpatialSampleRecord record) async {
    final file = File(p.join(directory.path, _indexFile));
    await file.parent.create(recursive: true);
    await file.writeAsString(
      '${jsonEncode(record.toIndexEntry())}\n',
      mode: FileMode.writeOnlyAppend,
      flush: true,
    );
  }

  Future<void> _loadIndex() async {
    final file = File(p.join(directory.path, _indexFile));
    final type = await FileSystemEntity.type(file.path);
    if (type == FileSystemEntityType.notFound) return;
    if (type != FileSystemEntityType.file) {
      throw FileSystemException('Sample index path is not a file', file.path);
    }
    final contents = await file.readAsString();
    for (final line in const LineSplitter().convert(contents)) {
      if (line.trim().isEmpty) continue;
      try {
        final decoded = jsonDecode(line);
        if (decoded is! Map<String, dynamic>) continue;
        final record = SpatialSampleRecord.tryFromIndexEntry(decoded);
        if (record == null) continue;
        _samples.add(record);
        _bytesWritten += record.bytes;
      } catch (_) {
        // A truncated trailing line is what a crash mid-append leaves behind.
        // Everything before it is still good.
      }
    }
  }

  static SpatialCaptureDirectoryState _stateFromManifest(
    Map<String, dynamic> manifest,
  ) {
    if (manifest['transferred'] == true) {
      return SpatialCaptureDirectoryState.transferred;
    }
    return switch (manifest['state']?.toString()) {
      'transferred' => SpatialCaptureDirectoryState.transferred,
      'captured' => SpatialCaptureDirectoryState.captured,
      _ => SpatialCaptureDirectoryState.capturing,
    };
  }

  /// Finds captures left behind by an interrupted session.
  ///
  /// A capture is discoverable from the moment it opens, not only once it has
  /// been finished, because the manifest is written up front. One a session
  /// still holds ([heldCaptureIds]) is found too, but its half-written files
  /// belong to that session and are left alone.
  static Future<List<InterruptedSpatialCapture>> findInterrupted({
    Directory? root,
    bool allAccounts = false,
    Set<String> heldCaptureIds = const <String>{},
  }) async {
    final base = root ?? await defaultRoot();
    if (!await base.exists()) return const <InterruptedSpatialCapture>[];

    final found = <InterruptedSpatialCapture>[];
    await for (final entity in base.list()) {
      if (entity is! Directory) continue;
      try {
        if (!heldCaptureIds.contains(p.basename(entity.path))) {
          await cleanStaleManifestTemp(entity);
        }
        final manifest = File(p.join(entity.path, _manifestFile));
        if (!await manifest.exists()) continue;
        final contents = await manifest.readAsString();
        final json =
            _decodeManifest(contents) ?? _recoverManifest(contents, entity);
        final metadata = json['metadata'];
        // Another account's unfinished recording is not offered to this one.
        final ownerAccountId = _ownerAccountOf(metadata);
        if (!allAccounts &&
            ownerAccountId != null &&
            ownerAccountId != BackendApiService().authAccountKey) {
          continue;
        }
        final state = _stateFromManifest(json);
        // The manifest count may be stale after a crash. Count each readable
        // picture represented by the index or still waiting in the folder.
        var pictures = 0;
        var picturesReadable = true;
        try {
          pictures = await _countRecoverablePictures(entity);
        } on FileSystemException catch (error) {
          picturesReadable = false;
          if (kDebugMode) {
            AppConfig.debugPrint(
              'SpatialCaptureStore: unreadable pictures: $error',
            );
          }
        }
        found.add(
          InterruptedSpatialCapture(
            captureId: json['captureId']?.toString() ?? p.basename(entity.path),
            directory: entity,
            startedAt: DateTime.tryParse(
                  json['capturedAt']?.toString() ?? '',
                )?.toUtc() ??
                DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            sampleCount: pictures,
            picturesReadable: picturesReadable,
            transferred: state == SpatialCaptureDirectoryState.transferred,
            state: state,
            artworkId: json['artworkId']?.toString(),
            markerId: json['markerId']?.toString(),
            capturedBy:
                metadata is Map ? metadata['capturedBy']?.toString() : null,
            byteSize: metadata is Map && metadata['byteSize'] is int
                ? metadata['byteSize'] as int
                : 0,
            draftId: json['draftId']?.toString(),
            ownerAccountId: ownerAccountId,
          ),
        );
      } catch (error) {
        if (kDebugMode) {
          AppConfig.debugPrint(
            'SpatialCaptureStore: unable to inspect capture folder: $error',
          );
        }
      }
    }
    found.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return found;
  }

  static Future<int> _countRecoverablePictures(Directory directory) async {
    final file = File(p.join(directory.path, _indexFile));
    final picturePaths = <String>{};
    if (await file.exists()) {
      String? contents;
      try {
        contents = await file.readAsString();
      } catch (_) {
        // A broken index does not erase pictures that are still in the folder.
      }
      if (contents != null) {
        for (final line in const LineSplitter().convert(contents)) {
          if (line.trim().isEmpty) continue;
          final Object? decoded;
          try {
            decoded = jsonDecode(line);
          } on FormatException {
            // A partial trailing line is not a sample.
            continue;
          }
          if (decoded is! Map || decoded['rgbPath'] is! String) continue;
          final path = decoded['rgbPath'] as String;
          if (await _pictureSize(directory, path) != null) {
            picturePaths.add(_samplePathKey(path));
          }
        }
      }
    }

    // Explicit recovery offers include pictures written just before a crash,
    // even when earlier samples already had index entries.
    final rgb = Directory(p.join(directory.path, 'rgb'));
    final rgbType = await FileSystemEntity.type(rgb.path);
    if (rgbType == FileSystemEntityType.notFound) return picturePaths.length;
    if (rgbType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Capture picture path is not a directory',
        rgb.path,
      );
    }
    await for (final entity in rgb.list(followLinks: false)) {
      if (!entity.path.toLowerCase().endsWith('.jpg')) continue;
      if (entity is! File) {
        throw FileSystemException(
          'Capture picture path is not a file',
          entity.path,
        );
      }
      final path = 'rgb/${p.basename(entity.path)}';
      if (await _pictureSize(directory, path) != null) {
        picturePaths.add(_samplePathKey(path));
      }
    }
    return picturePaths.length;
  }

  static String _samplePathKey(String path) => p.normalize(path).toLowerCase();

  static Future<int?> _pictureSize(
    Directory directory,
    String relativePath,
  ) async {
    final file = File(p.join(directory.path, relativePath));
    final type = await FileSystemEntity.type(file.path);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Capture picture path is not a file',
        file.path,
      );
    }
    final size = await file.length();
    return size > 0 ? size : null;
  }

  /// Reclaims capture directories that are safe to remove.
  ///
  /// The policy, stated once so implementation and comment cannot drift:
  ///
  /// - A capture that reached the node is deleted once [retention] has passed.
  ///   The node holds it; the local copy is a temporary staging artifact.
  /// - A capture that never reached the node and holds at least one sample is
  ///   **never** deleted here, at any age. It is unrecoverable user work, and
  ///   only an explicit discard removes it.
  /// - A directory with no usable samples is debris — an aborted open, or a
  ///   capture killed before its first frame — and is removed once
  ///   [emptyCaptureGrace] has passed so it cannot race a live session.
  /// - An untransferred directory whose pictures cannot be read is kept: a
  ///   failed read says nothing about what the directory holds.
  ///
  /// Returns the number of directories removed.
  static Future<int> cleanUp({
    Directory? root,
    Duration retention = const Duration(days: 7),
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now().toUtc();
    var removed = 0;
    for (final capture
        in await findInterrupted(root: root, allAccounts: true)) {
      final age = at.difference(capture.startedAt);
      final bool deletable;
      if (capture.transferred) {
        deletable = age > retention;
      } else if (capture.sampleCount > 0) {
        // Untransferred user work is never reclaimed by age.
        deletable = false;
      } else if (!capture.picturesReadable) {
        // A folder that could not be read is not known to be empty.
        deletable = false;
      } else {
        deletable = age > emptyCaptureGrace;
      }
      if (!deletable) continue;
      try {
        await capture.directory.delete(recursive: true);
        removed++;
      } catch (error) {
        if (kDebugMode) {
          AppConfig.debugPrint('SpatialCaptureStore: cleanup failed: $error');
        }
      }
    }
    return removed;
  }
}

/// Why a capture cannot be handed to a node.
///
/// The product has to tell these apart. A source package that is missing
/// files is not a transport failure and not a processing failure: retrying
/// the upload or the processor cannot invent the bytes, and saying otherwise
/// sends the user round a loop that can never succeed.
enum SpatialSourceProblem {
  /// Files the frame document references are gone from the capture directory.
  filesMissing,

  /// No canonical frame document, and too little durable metadata to rebuild
  /// one. Never repaired by fabricating poses.
  framesUnrepairable,
}

/// A capture that cannot be transferred, with what is needed to say why.
class SpatialSourceIncomplete implements Exception {
  const SpatialSourceIncomplete({
    required this.problem,
    this.missingPaths = const <String>[],
    this.availableFiles = 0,
    this.expectedFiles = 0,
  });

  final SpatialSourceProblem problem;

  /// Capture-relative paths, bounded so an error stays small.
  final List<String> missingPaths;
  final int availableFiles;
  final int expectedFiles;

  int get missingCount => expectedFiles - availableFiles;

  /// The code the library record stores and the UI maps to copy.
  String get code => switch (problem) {
        SpatialSourceProblem.filesMissing => 'source_incomplete',
        SpatialSourceProblem.framesUnrepairable => 'source_frames_unrepairable',
      };

  @override
  String toString() =>
      'SpatialSourceIncomplete($code, $availableFiles/$expectedFiles files)';
}

/// One file to stream to the node, identified by its path within the capture.
@immutable
class SpatialCaptureUploadEntry {
  const SpatialCaptureUploadEntry({required this.path, required this.mimeType});

  final String path;
  final String mimeType;

  @override
  bool operator ==(Object other) =>
      other is SpatialCaptureUploadEntry &&
      other.path == path &&
      other.mimeType == mimeType;

  @override
  int get hashCode => Object.hash(path, mimeType);
}
