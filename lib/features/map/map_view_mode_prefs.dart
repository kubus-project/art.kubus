import '../../config/config.dart';

/// Each map opens in the family view. Flattening it affects only that page.
class MapViewModePrefs {
  const MapViewModePrefs._();

  static bool get enabled => AppConfig.isFeatureEnabled('mapIsometricView');
  static double get initialPitch => enabled ? 54.736 : 0.0;
  static double get initialBearing => enabled ? 18.0 : 0.0;
}
