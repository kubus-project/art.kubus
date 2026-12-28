import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../../../services/anonymous_fetch_client.dart';
import '../../../services/spatial_web_delivery.dart';
import 'walk_viewport.dart';

bool get walkViewportSupported => true;

Widget buildWalkViewport(WalkViewportRequest request) =>
    _WebWalkViewport(request);

const String _viewType = 'kubus-walk-viewer';
final Map<int, web.HTMLIFrameElement> _frames = <int, web.HTMLIFrameElement>{};
int _sequence = 0;
bool _registered = false;

void _register() {
  if (_registered) return;
  _registered = true;
  ui_web.platformViewRegistry.registerViewFactory(
    _viewType,
    (int viewId, {Object? params}) =>
        _frames[params as int] ?? web.HTMLIFrameElement(),
  );
}

/// The bundled viewer in a same-origin iframe, under the same rules as the
/// inline viewer (`spatial_viewer_web.dart`): the host downloads the bytes
/// anonymously from the backend's gated route and hands the page a `blob:` URL.
/// The page is named `?a=<n>` and only messages echoing the current number are
/// heard.
class _WebWalkViewport extends StatefulWidget {
  const _WebWalkViewport(this.request);
  final WalkViewportRequest request;

  @override
  State<_WebWalkViewport> createState() => _WebWalkViewportState();
}

class _WebWalkViewportState extends State<_WebWalkViewport> {
  final int _key = _sequence++;
  late final web.HTMLIFrameElement _frame;
  late final JSFunction _listener;
  web.AbortController? _download;
  web.AbortController? _manifest;
  String? _objectUrl;
  Map<String, Object?>? _pending;
  bool _pageReady = false;
  int _page = 0;

  WalkViewportRequest get request => widget.request;

  @override
  void initState() {
    super.initState();
    _register();
    _frame = web.HTMLIFrameElement()
      ..setAttribute('sandbox', 'allow-scripts allow-same-origin')
      ..setAttribute('referrerpolicy', 'no-referrer')
      ..setAttribute('allow', '')
      ..style.border = '0'
      // The app's page paints every platform view host dark (web/index.html).
      // As an inline frame it leaves a line box of that colour showing under
      // the picture; as a block it leaves none.
      ..style.display = 'block'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.opacity = '0'
      ..style.pointerEvents = 'none';
    _frames[_key] = _frame;
    _listener = ((web.MessageEvent event) => _onMessage(event)).toJS;
    web.window.addEventListener('message', _listener);
    request.commands.send = _send;
    request.commands.cancel = _cancel;
    _openPage();
    unawaited(_fetch(request));
  }

  @override
  void didUpdateWidget(covariant _WebWalkViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.request;
    request.commands.send = _send;
    request.commands.cancel = _cancel;
    _frame.title = request.look.title;
    if (before.load != request.load) {
      _release();
      if (!request.keepView || !_pageReady) _openPage();
      unawaited(_fetch(request));
    }
    if (before.look != request.look && _pageReady) {
      _send(request.look.themeCommand);
    }
    if (before.visible != request.visible) _show(request.visible);
  }

  /// The 240 ms cross-fade from the picture to the scan.
  void _show(bool visible) {
    _frame.style.transition =
        request.look.reducedMotion ? 'none' : 'opacity 240ms ease-in-out';
    _frame.style.opacity = visible ? '1' : '0';
    if (visible && request.interactive && request.mayTakeFocus) {
      _frame.focus();
      _send(<String, Object?>{'type': 'activate'});
    }
  }

  void _openPage() {
    _pageReady = false;
    _page++;
    _show(false);
    final asset =
        ui_web.assetManager.getAssetUrl('assets/spatial_viewer/index.html');
    _frame.src = Uri.base
        .resolve(asset)
        .replace(queryParameters: <String, String>{'a': '$_page'}).toString();
  }

  Future<void> _fetch(WalkViewportRequest wanted) async {
    final plan = SpatialWebDelivery.plan(wanted.content, wanted.variant);
    final source = wanted.source;
    final private = source?.url(wanted.variant);
    final urls = source == null
        ? plan.urls
        : <String>[
            if (private != null && WalkSource.isSafe(private)) private,
          ];
    if (urls.isEmpty) return wanted.onError(wanted.load);
    final abort = web.AbortController();
    _download = abort;
    final Future<Map<String, dynamic>?> transform;
    if (source != null) {
      transform = Future.value(SpatialWebDelivery.transformFromManifest(
          <String, dynamic>{'transform': source.transform}));
    } else {
      // Its own controller: closing the manifest client aborts its controller,
      // which must not cancel the download.
      final manifest = web.AbortController();
      _manifest = manifest;
      final manifestClient = AnonymousFetchClient(abort: manifest);
      transform = SpatialWebDelivery.fetchTransform(
        plan.manifestUrl,
        client: manifestClient,
      ).whenComplete(manifestClient.close);
    }
    final url = await _objectUrlFor(urls, abort, wanted);
    final placement = await transform;
    if (!mounted || abort.signal.aborted || wanted.load != request.load) {
      if (url != null) web.URL.revokeObjectURL(url);
      return;
    }
    if (url == null) return request.onError(wanted.load);
    _objectUrl = url;
    _pending = <String, Object?>{
      'type': 'load',
      'label': request.look.title,
      'urls': <String>[url],
      if (plan.fileType != null) 'fileType': plan.fileType,
      if (placement != null) 'transform': placement,
      'walk': request.look.options(keepView: wanted.keepView),
    };
    _sendPending();
  }

  /// Reads the first route that answers, counting bytes as they arrive.
  Future<String?> _objectUrlFor(
    List<String> urls,
    web.AbortController abort,
    WalkViewportRequest wanted,
  ) async {
    for (final url in urls) {
      try {
        final response = await web.window
            .fetch(
              url.toJS,
              web.RequestInit(
                method: 'GET',
                credentials: 'omit',
                referrerPolicy: 'no-referrer',
                signal: abort.signal,
                headers: <String, String>{...?wanted.source?.headers()}.jsify()!
                    as web.HeadersInit,
              ),
            )
            .toDart;
        final body = response.body;
        if (!response.ok || body == null) continue;
        final declared =
            int.tryParse(response.headers.get('content-length') ?? '') ?? 0;
        final total = declared > 0 ? declared : wanted.variant.sizeBytes;
        final reader = body.getReader() as web.ReadableStreamDefaultReader;
        final parts = <JSAny>[];
        var loaded = 0;
        while (true) {
          final chunk = await reader.read().toDart;
          if (abort.signal.aborted) return null;
          if (chunk.done) break;
          final bytes = chunk.value! as JSUint8Array;
          parts.add(bytes);
          loaded += bytes.toDart.length;
          if (mounted) request.onProgress(wanted.load, loaded, total);
        }
        return web.URL.createObjectURL(web.Blob(parts.toJS));
      } catch (_) {
        if (abort.signal.aborted) return null;
      }
    }
    return null;
  }

  void _sendPending() {
    final command = _pending;
    if (command == null || !_pageReady) return;
    _pending = null;
    _send(command);
  }

  void _send(Map<String, Object?> command) => _frame.contentWindow?.postMessage(
        <String, Object?>{'kubusSpatialViewerCommand': command}.jsify(),
        web.window.location.origin.toJS,
      );

  void _onMessage(web.MessageEvent event) {
    if (!mounted || event.origin != web.window.location.origin) return;
    if (event.source == null || event.source != _frame.contentWindow) return;
    final data = event.data.dartify();
    if (data is! Map || '${data['attempt']}' != '$_page') return;
    final message = data['kubusSpatialViewer'];
    if (message is! String) return;
    if (message == 'viewer-ready') {
      _pageReady = true;
      _sendPending();
    } else if (message == 'ready') {
      _revoke();
      request.onReady(request.load);
    } else if (message == 'escape') {
      request.onEscape();
    } else if (message == 'moved') {
      request.onMoved();
    } else if (message == 'error:context-lost' &&
        request.onContextLost != null) {
      request.onContextLost!(request.load);
    } else if (message.startsWith('error:')) {
      request.onError(request.load);
    }
  }

  void _revoke() {
    final url = _objectUrl;
    _objectUrl = null;
    if (url != null) web.URL.revokeObjectURL(url);
  }

  void _cancel() {
    _release();
    _send(<String, Object?>{'type': 'cancel'});
  }

  void _release() {
    _download?.abort();
    _download = null;
    _manifest?.abort();
    _manifest = null;
    _pending = null;
    _revoke();
  }

  /// Frees everything: the download, the object URL, the page's renderer and
  /// WebGL context (the page also does this on `pagehide`) and the iframe.
  @override
  void dispose() {
    _release();
    request.commands.send = null;
    request.commands.cancel = null;
    web.window.removeEventListener('message', _listener);
    _send(<String, Object?>{'type': 'dispose'});
    _frames.remove(_key);
    _frame.src = 'about:blank';
    _frame.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _frame.style.pointerEvents =
        request.visible && request.interactive ? 'auto' : 'none';
    return HtmlElementView(viewType: _viewType, creationParams: _key);
  }
}
