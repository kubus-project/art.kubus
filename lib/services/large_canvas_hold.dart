import 'dart:async';

import 'package:flutter/foundation.dart';

/// Lets one large canvas at a time stay alive on a phone's browser. While a 3D
/// stage holds it, the map screen takes its own WebGL view down, and mounts it
/// again when the last holder lets go.
class LargeCanvasHold {
  const LargeCanvasHold._();

  static final ValueNotifier<int> holders = ValueNotifier<int>(0);

  static bool get held => holders.value > 0;

  /// A browser on a phone or tablet system (Android, iOS): the test the map
  /// view already makes before it keeps extra WebGL memory.
  static bool isMobileWeb({
    required bool isWeb,
    required TargetPlatform platform,
  }) =>
      isWeb &&
      (platform == TargetPlatform.android || platform == TargetPlatform.iOS);

  @visibleForTesting
  static bool? debugApplies;

  /// Whether a stage on this device has to take the canvas for itself.
  static bool get applies =>
      debugApplies ??
      isMobileWeb(isWeb: kIsWeb, platform: defaultTargetPlatform);

  static VoidCallback? _stage;

  /// One 3D stage at a time, on every device: [close] is called when a later
  /// stage opens. Returns the release of this stage's claim.
  static VoidCallback claimStage(VoidCallback close) {
    final earlier = _stage;
    _stage = close;
    if (earlier != null && earlier != close) scheduleMicrotask(earlier);
    return () {
      if (_stage == close) _stage = null;
    };
  }

  /// Takes a hold. The returned release counts once, however often it is
  /// called.
  static VoidCallback acquire() {
    holders.value++;
    var released = false;
    return () {
      if (released) return;
      released = true;
      holders.value--;
    };
  }
}
