import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/kubus_node_models.dart';
import 'ar_splat_placement.dart';
import 'spatial_web_delivery.dart';

/// Writes one response directly to a cache file, keeping only the current
/// network chunk in memory. Cancellation removes the partial file.
class ArSplatCacheWriter {
  ArSplatCacheWriter({this.maxBytes = ArSplatPlacementRules.maxBytes});

  final int maxBytes;
  StreamIterator<List<int>>? _iterator;
  bool _cancelled = false;

  Future<File> write(
    Stream<List<int>> bytes,
    File destination, {
    required int? declaredBytes,
  }) async {
    if (declaredBytes != null && declaredBytes > maxBytes) {
      throw const ArSplatLoadLimitException();
    }
    if (_cancelled) throw const ArSplatLoadCancelled();
    final partial = File('${destination.path}.part');
    await partial.parent.create(recursive: true);
    final sink = partial.openWrite(mode: FileMode.writeOnly);
    var received = 0;
    var sinkClosed = false;
    final iterator = StreamIterator<List<int>>(bytes);
    _iterator = iterator;
    try {
      // A cancellation that came while the folder was being made found no
      // iterator to end; a silent stream would then be waited for for ever.
      while (!_cancelled && await iterator.moveNext()) {
        if (_cancelled) throw const ArSplatLoadCancelled();
        final chunk = iterator.current;
        received += chunk.length;
        if (received > maxBytes) throw const ArSplatLoadLimitException();
        sink.add(chunk);
      }
      if (_cancelled) throw const ArSplatLoadCancelled();
      if (declaredBytes != null && received != declaredBytes) {
        throw const FileSystemException('The scan download was incomplete.');
      }
      await sink.flush();
      await sink.close();
      sinkClosed = true;
      return await partial.rename(destination.path);
    } catch (_) {
      try {
        await iterator.cancel();
      } catch (_) {
        // The stream may already have completed while cancellation arrived.
      }
      if (!sinkClosed) {
        try {
          await sink.close();
        } catch (_) {
          // Keep the original write failure while cleaning the partial file.
        }
      }
      if (await partial.exists()) await partial.delete();
      if (await destination.exists()) await destination.delete();
      rethrow;
    } finally {
      if (identical(_iterator, iterator)) _iterator = null;
    }
  }

  Future<void> cancel() async {
    _cancelled = true;
    try {
      await _iterator?.cancel();
    } catch (_) {
      // The write loop may have cancelled the same iterator already.
    }
  }
}

/// Downloads only through the public spatial delivery gate, then streams the
/// selected variant into the app cache for the AR plugin.
class ArSplatCacheLoader {
  ArSplatCacheLoader({
    Future<Directory> Function()? cacheDirectory,
    http.Client Function()? clientFactory,
    String? backendBase,
  })  : _cacheDirectory = cacheDirectory ?? getTemporaryDirectory,
        _clientFactory = clientFactory ?? http.Client.new,
        _backendBase = backendBase;

  final Future<Directory> Function() _cacheDirectory;
  final http.Client Function() _clientFactory;
  final String? _backendBase;
  final Set<http.Client> _clients = <http.Client>{};
  final Set<ArSplatCacheWriter> _writers = <ArSplatCacheWriter>{};
  final Set<File> _files = <File>{};
  final Map<String, Future<File>> _inFlight = <String, Future<File>>{};
  Future<void> _downloadQueue = Future<void>.value();

  /// Ends the downloads of the present choice; replaced by [cancelPending].
  Completer<void> _ended = Completer<void>();
  bool _swept = false;
  bool _disposed = false;

  /// The longest one download may take from asking to the last byte. The
  /// limit between two pieces of it is [SpatialWebDelivery.loadTimeout].
  static const Duration _longestDownload = Duration(minutes: 10);

  Future<String> download(SpatialVariant variant) async =>
      (await _downloadWithDeduplication(variant)).path;

  /// Ends the download that runs and those that wait behind it, because
  /// nobody wants them any more. The next [download] starts at once.
  void cancelPending() {
    final ended = _ended;
    _ended = Completer<void>();
    if (!ended.isCompleted) ended.complete();
    _inFlight.clear();
    for (final writer in _writers.toList(growable: false)) {
      unawaited(writer.cancel());
    }
    for (final client in _clients.toList(growable: false)) {
      client.close();
    }
  }

  Future<File> _downloadWithDeduplication(SpatialVariant variant) async {
    if (_disposed) throw const ArSplatLoadCancelled();
    final pending = _inFlight[variant.cid];
    if (pending != null) return pending;
    final ended = _ended;
    final future = _downloadQueue.then((_) => _download(variant, ended));
    _downloadQueue = future.then<void>((_) {}, onError: (Object _) {});
    _inFlight[variant.cid] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[variant.cid], future)) {
        _inFlight.remove(variant.cid);
      }
    }
  }

  Future<File> _download(SpatialVariant variant, Completer<void> ended) async {
    if (_disposed || ended.isCompleted) throw const ArSplatLoadCancelled();
    final format = ArSplatPlacementRules.formatOf(variant);
    if (format == null) throw const FormatException('Unsupported scan format.');
    if (variant.sizeBytes > ArSplatPlacementRules.maxBytes) {
      throw const ArSplatLoadLimitException();
    }
    final urls = SpatialWebDelivery.candidateUrls(
      variant.cid,
      backendBase: _backendBase,
    );
    if (urls.isEmpty) {
      throw const SocketException('No scan route is available.');
    }

    final directory = await _cacheDirectory();
    final cache = Directory(p.join(directory.path, 'ar-splats'));
    await cache.create(recursive: true);
    await _sweepUnownedFiles(cache);
    if (_disposed || ended.isCompleted) throw const ArSplatLoadCancelled();

    // SceneView eagerly decodes the complete cloud into memory before the
    // native add returns. The previous completed file is no longer needed by
    // that node when the preview asks for a different variant.
    await _removeOwnedFiles();
    Object? lastError;
    for (final url in urls) {
      if (_disposed || ended.isCompleted) throw const ArSplatLoadCancelled();
      final destination = File(
        p.join(
          cache.path,
          'scan-${DateTime.now().microsecondsSinceEpoch}.$format',
        ),
      );
      final writer = ArSplatCacheWriter();
      _writers.add(writer);
      _files.add(destination);
      http.Client? client;
      // A server that sends a little at a time never trips the limit between
      // two pieces, so the whole download has its own.
      var tooLong = false;
      final wholeDownload = Timer(
        SpatialWebDelivery.loadTimeoutOverride ?? _longestDownload,
        () {
          tooLong = true;
          unawaited(writer.cancel());
        },
      );
      try {
        client = _clientFactory();
        _clients.add(client);
        final request = http.Request('GET', Uri.parse(url));
        final response = await _unlessEnded(
          client.send(request).timeout(SpatialWebDelivery.loadTimeout(variant)),
          ended,
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          lastError =
              HttpException('Scan route returned ${response.statusCode}.');
          continue;
        }
        final contentLength = response.contentLength;
        if (contentLength != null &&
            contentLength > ArSplatPlacementRules.maxBytes) {
          throw const ArSplatLoadLimitException();
        }
        final downloaded = await writer.write(
          response.stream.timeout(SpatialWebDelivery.loadTimeout(variant)),
          destination,
          declaredBytes: contentLength != null && contentLength >= 0
              ? contentLength
              : null,
        );
        return downloaded;
      } catch (error) {
        lastError = error;
        if (tooLong) throw TimeoutException('The scan took too long to load.');
        if (error is ArSplatLoadLimitException ||
            error is ArSplatLoadCancelled ||
            ended.isCompleted ||
            _disposed) {
          rethrow;
        }
        if (await destination.exists()) await destination.delete();
      } finally {
        wholeDownload.cancel();
        _writers.remove(writer);
        if (client != null) {
          _clients.remove(client);
          client.close();
        }
      }
    }
    throw StateError('The scan could not be downloaded: $lastError');
  }

  /// [work], or the cancellation as soon as [ended] is complete: a request
  /// that has not been answered yet cannot be ended by its client everywhere.
  static Future<T> _unlessEnded<T>(Future<T> work, Completer<void> ended) {
    final result = Completer<T>();
    work.then(
      (value) {
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        if (!result.isCompleted) result.completeError(error, stack);
      },
    );
    ended.future.then((_) {
      if (!result.isCompleted) {
        result.completeError(const ArSplatLoadCancelled());
      }
    });
    return result.future;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (!_ended.isCompleted) _ended.complete();
    for (final client in _clients.toList(growable: false)) {
      client.close();
    }
    _clients.clear();
    await Future.wait(_writers.map((writer) => writer.cancel()));
    _writers.clear();
    for (final file in _files.toList(growable: false)) {
      try {
        final partial = File('${file.path}.part');
        if (await partial.exists()) await partial.delete();
        if (await file.exists()) await file.delete();
      } on FileSystemException {
        // Cache cleanup cannot keep the camera route or its caller alive.
      }
    }
    _inFlight.clear();
    _files.clear();
  }

  Future<void> _sweepUnownedFiles(Directory directory) async {
    if (_swept) return;
    _swept = true;
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File || !_isGeneratedFile(p.basename(entity.path))) {
        continue;
      }
      if (_files.any((file) => file.path == entity.path)) continue;
      await entity.delete();
    }
  }

  Future<void> _removeOwnedFiles() async {
    for (final file in _files.toList(growable: false)) {
      final partial = File('${file.path}.part');
      if (await partial.exists()) await partial.delete();
      if (await file.exists()) await file.delete();
    }
    _files.clear();
  }

  bool _isGeneratedFile(String name) =>
      RegExp(r'^scan-\d+\.(splat|spz|ply)(\.part)?$').hasMatch(name);
}
