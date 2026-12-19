import 'package:flutter/foundation.dart';

/// Whether Settings shows its developer-only controls ("Reset permission
/// flags", "Skip onboarding", "Platform features").
///
/// Phone and desktop Settings both read this one value. It is [kDebugMode]
/// unless a test overrides it, so release and profile builds never show them.
class SettingsDevControls {
  const SettingsDevControls._();

  @visibleForTesting
  static bool? debugOverride;

  static bool get visible => debugOverride ?? kDebugMode;
}
