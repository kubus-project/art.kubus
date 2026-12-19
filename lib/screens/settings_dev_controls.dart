import 'package:flutter/foundation.dart';

/// Whether Settings shows its developer-only controls ("Reset permission
/// flags", "Skip onboarding", "Platform features").
///
/// The test override can only hide the controls: visibility is
/// `kDebugMode && (debugOverride ?? true)`. Release and profile builds cannot
/// show them, and debug tests can set the override to false to check that
/// layout.
class SettingsDevControls {
  const SettingsDevControls._();

  @visibleForTesting
  static bool? debugOverride;

  static bool get visible => kDebugMode && (debugOverride ?? true);
}
