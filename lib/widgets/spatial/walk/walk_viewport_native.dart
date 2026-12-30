import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../services/kubus_node_service.dart';
import '../../../services/spatial_content_proxy.dart';
import '../../../services/spatial_web_delivery.dart';
import 'walk_viewport.dart';

/// `webview_flutter` hosts a page on Android, iOS and macOS only.
bool get walkViewportSupported =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS;

Widget buildWalkViewport(WalkViewportRequest request) =>
    _NativeWalkViewport(request);

/// The bundled viewer in a WebView, fed through the same loopback proxy as the
/// native spatial viewer.
class _NativeWalkViewport extends StatefulWidget {
  const _NativeWalkViewport(this.request);
  final WalkViewportRequest request;

  @override
  State<_NativeWalkViewport> createState() => _NativeWalkViewportState();
}

class _NativeWalkViewportState extends State<_NativeWalkViewport> {
  WebViewController? _controller;
  SpatialContentProxy? _proxy;
  bool _pageReady = false;

  /// The load that was given up; nothing of it is used any more.
  int? _cancelled;

  WalkViewportRequest get request => widget.request;

  @override
  void initState() {
    super.initState();
    request.commands.send = _send;
    request.commands.cancel = _cancel;
    unawaited(_openPage());
  }

  @override
  void didUpdateWidget(covariant _NativeWalkViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.request;
    request.commands.send = _send;
    request.commands.cancel = _cancel;
    if (before.load != request.load) {
      if (request.keepView && _pageReady) {
        unawaited(_load(request));
      } else {
        unawaited(_openPage());
      }
    }
    if (before.look != request.look && _pageReady) {
      unawaited(_controller?.setBackgroundColor(request.look.ground));
      _send(request.look.themeCommand);
    }
  }

  Future<void> _openPage() async {
    _pageReady = false;
    try {
      late final WebViewController controller;
      controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(request.look.ground)
        ..addJavaScriptChannel(
          'SpatialViewer',
          onMessageReceived: (message) {
            if (!mounted || !identical(controller, _controller)) return;
            final text = message.message;
            if (text == 'viewer-ready') {
              _pageReady = true;
              unawaited(_load(request));
            } else if (text == 'ready') {
              request.onReady(request.load);
            } else if (text == 'moved') {
              request.onMoved();
            } else if (text == 'escape') {
              request.onEscape();
            } else if (text == 'error:context-lost' &&
                request.onContextLost != null) {
              request.onContextLost!(request.load);
            } else if (text.startsWith('error:')) {
              request.onError(request.load);
            }
          },
        );
      setState(() => _controller = controller);
      await controller.loadFlutterAsset('assets/spatial_viewer/index.html');
    } catch (_) {
      if (mounted) request.onError(request.load);
    }
  }

  Future<void> _load(WalkViewportRequest wanted) async {
    try {
      final source = wanted.source;
      final List<KubusContentCandidate> candidates;
      if (source != null) {
        final url = source.url(wanted.variant);
        if (url == null || !WalkSource.isSafe(url)) {
          throw StateError('No content route is available.');
        }
        candidates = <KubusContentCandidate>[
          KubusContentCandidate(
              uri: Uri.parse(url),
              source: 'backend',
              headers: source.headers()),
        ];
      } else {
        final service = wanted.nodeService;
        if (service == null) throw StateError('No content route is available.');
        candidates = await service.resolveContentCandidates(
          'ipfs://${wanted.variant.cid}',
          localPath: wanted.variant.localPath,
          allowPublic: !wanted.content.unpublished,
        );
      }
      await _proxy?.close();
      final proxy = await SpatialContentProxy.start(
        candidates,
        onProgress: (loaded, total) {
          if (mounted) {
            wanted.onProgress(wanted.load, loaded,
                total > 0 ? total : wanted.variant.sizeBytes);
          }
        },
      );
      if (!mounted ||
          wanted.load != request.load ||
          wanted.load == _cancelled) {
        return proxy.close();
      }
      _proxy = proxy;
      final plan = SpatialWebDelivery.plan(wanted.content, wanted.variant);
      final transform = source != null
          ? SpatialWebDelivery.transformFromManifest(
              <String, dynamic>{'transform': source.transform})
          : await SpatialWebDelivery.resolveTransform(wanted.content, plan);
      if (!mounted || !identical(proxy, _proxy)) return;
      final args = <Object?>[
        proxy.uri.toString(),
        transform,
        plan.fileType,
        request.look.options(keepView: wanted.keepView),
      ].map(jsonEncode).join(', ');
      await _controller?.runJavaScript('window.loadSpatial($args)');
    } catch (_) {
      if (mounted && wanted.load == request.load && wanted.load != _cancelled) {
        request.onError(wanted.load);
      }
    }
  }

  void _cancel() {
    _cancelled = request.load;
    unawaited(_proxy?.close());
    _proxy = null;
    _send(<String, Object?>{'type': 'cancel'});
  }

  void _send(Map<String, Object?> command) {
    if (!_pageReady) return;
    unawaited(_controller
        ?.runJavaScript('window.kubusSpatialCommand(${jsonEncode(command)})'));
  }

  @override
  void dispose() {
    request.commands.send = null;
    request.commands.cancel = null;
    _send(<String, Object?>{'type': 'dispose'});
    unawaited(_proxy?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.expand();
    return IgnorePointer(
      ignoring: !request.visible || !request.interactive,
      child: AnimatedOpacity(
        opacity: request.visible ? 1 : 0,
        duration: request.look.reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 240),
        child: WebViewWidget(
          controller: controller,
          // Drags on an active stage walk; they do not scroll the page.
          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
        ),
      ),
    );
  }
}
