import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'kubus_node_service.dart';

/// A loopback-only bridge between the authenticated Dart HTTP client and the
/// bundled spatial WebView. The local node credential is never placed in a URL
/// or exposed to the renderer.
class SpatialContentProxy {
  SpatialContentProxy._(
    this._server,
    this._candidates,
    this._pathToken,
    this._onProgress,
  );

  /// Bytes handed to the renderer so far, of [total] (-1 when undeclared).
  final void Function(int loaded, int total)? _onProgress;

  final HttpServer _server;
  final List<KubusContentCandidate> _candidates;
  final String _pathToken;
  StreamSubscription<HttpRequest>? _subscription;

  Uri get uri => Uri.parse(
        'http://127.0.0.1:${_server.port}/$_pathToken/spatial',
      );

  static Future<SpatialContentProxy> start(
    List<KubusContentCandidate> candidates, {
    void Function(int loaded, int total)? onProgress,
  }) async {
    if (candidates.isEmpty) {
      throw ArgumentError.value(candidates, 'candidates', 'must not be empty');
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final token = List<int>.generate(24, (_) => Random.secure().nextInt(256))
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    final proxy = SpatialContentProxy._(server, candidates, token, onProgress);
    proxy._subscription = server.listen(proxy._handle);
    return proxy;
  }

  Future<void> _handle(HttpRequest request) async {
    if (request.method != 'GET' ||
        request.uri.path != '/$_pathToken/spatial' ||
        request.connectionInfo?.remoteAddress.isLoopback != true) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    for (final candidate in _candidates) {
      if (candidate.uri.scheme == 'file') {
        if (await _serveLocalFile(request, File.fromUri(candidate.uri))) {
          return;
        }
        continue;
      }
      final client = HttpClient();
      try {
        final upstream = await client.getUrl(candidate.uri);
        candidate.headers.forEach(upstream.headers.set);
        final range = request.headers.value(HttpHeaders.rangeHeader);
        if (range != null) {
          upstream.headers.set(HttpHeaders.rangeHeader, range);
        }
        final response = await upstream.close();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.drain<void>();
          continue;
        }
        request.response.statusCode = response.statusCode;
        request.response.headers.contentType =
            response.headers.contentType ?? ContentType.binary;
        final contentRange =
            response.headers.value(HttpHeaders.contentRangeHeader);
        if (contentRange != null) {
          request.response.headers
              .set(HttpHeaders.contentRangeHeader, contentRange);
        }
        request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        final length = response.contentLength;
        if (length >= 0) {
          request.response.contentLength = length;
        }
        await _counted(response, length).pipe(request.response);
        return;
      } catch (_) {
        continue;
      } finally {
        client.close(force: true);
      }
    }
    request.response.statusCode = HttpStatus.badGateway;
    await request.response.close();
  }

  Future<bool> _serveLocalFile(HttpRequest request, File file) async {
    if (!await file.exists()) return false;
    final total = await file.length();
    var start = 0;
    var end = total - 1;
    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range != null) {
      final match = RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(range.trim());
      if (match == null) return false;
      start = int.parse(match.group(1)!);
      if ((match.group(2) ?? '').isNotEmpty) {
        end = int.parse(match.group(2)!);
      }
      if (start < 0 || start >= total || end < start) return false;
      if (end >= total) end = total - 1;
      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/$total',
      );
    } else {
      request.response.statusCode = HttpStatus.ok;
    }
    request.response.headers.contentType = ContentType.binary;
    request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    request.response.contentLength = end - start + 1;
    await _counted(file.openRead(start, end + 1), end - start + 1)
        .pipe(request.response);
    return true;
  }

  Stream<List<int>> _counted(Stream<List<int>> bytes, int total) {
    final report = _onProgress;
    if (report == null) return bytes;
    var loaded = 0;
    return bytes.map((chunk) {
      report(loaded += chunk.length, total);
      return chunk;
    });
  }

  Future<void> close() async {
    await _subscription?.cancel();
    await _server.close(force: true);
  }
}
