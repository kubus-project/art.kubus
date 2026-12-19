import 'package:flutter/foundation.dart';

/// Whether Settings shows its developer-only controls ("Reset permission
/// flags", "Skip onboarding", "Platform features").
///
/// The test override can only hide the controls. Release and profile builds
/// cannot show them, and debug tests can set the override to false to check
/// that layout.
class SettingsDevControls {
  const SettingsDevControls._();

  @visibleForTesting
  static bool? debugOverride;

  @visibleForTesting
  static bool visibleFor({required bool debugMode, bool? override}) =>
      debugMode && (override ?? true);

  static bool get visible =>
      visibleFor(debugMode: kDebugMode, override: debugOverride);
}
