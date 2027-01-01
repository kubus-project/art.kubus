import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'arcore_controller.dart';
import 'ar_models.dart';

typedef ArCoreViewCreatedCallback = void Function(ArCoreController controller);
typedef ArCoreViewFailedCallback = void Function(
  ArCoreInitializationException error,
);

class ArCoreView extends StatefulWidget {
  const ArCoreView({
    super.key,
    required this.onArCoreViewCreated,
    this.onArCoreViewFailed,
    this.enableTapRecognizer = false,
    this.enablePlaneRenderer = true,
    this.enableUpdateListener = false,
    this.debug = false,
  });

  final ArCoreViewCreatedCallback onArCoreViewCreated;
  final ArCoreViewFailedCallback? onArCoreViewFailed;
  final bool enableTapRecognizer;
  final bool enablePlaneRenderer;
  final bool enableUpdateListener;
  final bool debug;

  @override
  State<ArCoreView> createState() => _ArCoreViewState();
}

class _ArCoreViewState extends State<ArCoreView> {
  ArCoreController? _controller;
  int _generation = 0;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return AndroidView(
      viewType: 'kubus_ar_android',
      creationParams: <String, Object>{'debug': widget.debug},
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: _onPlatformViewCreated,
    );
  }

  Future<void> _onPlatformViewCreated(int id) async {
    final generation = ++_generation;
    final controller = ArCoreController(
      id: id,
      enableTapRecognizer: widget.enableTapRecognizer,
      enablePlaneRenderer: widget.enablePlaneRenderer,
      enableUpdateListener: widget.enableUpdateListener,
      debug: widget.debug,
    );
    _controller = controller;
    try {
      await controller.initialize();
    } on ArCoreInitializationException catch (error) {
      await controller.dispose();
      if (_controller == controller) _controller = null;
      if (mounted && generation == _generation) {
        widget.onArCoreViewFailed?.call(error);
      }
      return;
    }
    if (!mounted || generation != _generation) {
      await controller.dispose();
      if (_controller == controller) _controller = null;
      return;
    }
    widget.onArCoreViewCreated(controller);
  }

  @override
  void dispose() {
    _generation++;
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }
}
