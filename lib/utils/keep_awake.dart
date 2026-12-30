import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the display on while a page works with the camera.
///
/// The pages that ask for it have no camera in a browser, so a browser is never
/// asked. A system may refuse; the page works without it, so a refusal is not
/// an error.
abstract final class KeepAwake {
  static void start() => _set(true);

  static void stop() => _set(false);

  static void _set(bool on) {
    if (kIsWeb) return;
    WakelockPlus.toggle(enable: on).ignore();
  }
}
