import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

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

  WalkViewportRequest get request => widget.request;

  @override
  void initState() {
    super.initState();
    request.commands.send = _send;
    unawaited(_openPage());
  }

  @override
  void didUpdateWidget(covariant _NativeWalkViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.request;
    request.commands.send = _send;
    if (before.load != request.load) {
      if (request.keepView && _pageReady) {
        unawaited(_load(request));
      } else {
        unawaited(_openPage());
      }
    }
    if (before.look != request.look && _pageReady) {
      unawaited(_controller?.setBackgroundColor(request.look.ground));
      _send(<String, Object?>{
        'type': 'theme',
        'ground': WalkLook.hex(request.look.ground),
        'ink': WalkLook.hex(request.look.ink),
      });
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
      final service = wanted.nodeService;
      if (service == null) throw StateError('No content route is available.');
      final candidates = await service.resolveContentCandidates(
        'ipfs://${wanted.variant.cid}',
        localPath: wanted.variant.localPath,
      );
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
      if (!mounted || wanted.load != request.load) return proxy.close();
      _proxy = proxy;
      final plan = SpatialWebDelivery.plan(wanted.content, wanted.variant);
      final transform =
          await SpatialWebDelivery.resolveTransform(wanted.content, plan);
      if (!mounted || !identical(proxy, _proxy)) return;
      final args = <Object?>[
        proxy.uri.toString(),
        transform,
        plan.fileType,
        request.look.options(keepView: wanted.keepView),
      ].map(jsonEncode).join(', ');
      await _controller?.runJavaScript('window.loadSpatial($args)');
    } catch (_) {
      if (mounted && wanted.load == request.load) request.onError(wanted.load);
    }
  }

  void _send(Map<String, Object?> command) {
    if (!_pageReady) return;
    unawaited(_controller
        ?.runJavaScript('window.kubusSpatialCommand(${jsonEncode(command)})'));
  }

  @override
  void dispose() {
    request.commands.send = null;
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
