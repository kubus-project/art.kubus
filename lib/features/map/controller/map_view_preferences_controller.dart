import 'package:flutter/foundation.dart';

import '../map_view_mode_prefs.dart';

@immutable
class MapViewPreferences {
  const MapViewPreferences({required this.isometricViewEnabled});

  final bool isometricViewEnabled;

  MapViewPreferences copyWith({bool? isometricViewEnabled}) {
    return MapViewPreferences(
      isometricViewEnabled: isometricViewEnabled ?? this.isometricViewEnabled,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is MapViewPreferences &&
        other.isometricViewEnabled == isometricViewEnabled;
  }

  @override
  int get hashCode => isometricViewEnabled.hashCode;
}

/// A style refresh must preserve the visitor's choice on this page.
/// Never read or write the legacy cross-page flat-view preference.
class MapViewPreferencesController extends ChangeNotifier {
  MapViewPreferences _value = MapViewPreferences(
    isometricViewEnabled: MapViewModePrefs.enabled,
  );
  bool _hasLoaded = false;

  MapViewPreferences get value => _value;
  bool get hasLoaded => _hasLoaded;

  Future<MapViewPreferences> load() async {
    _hasLoaded = true;
    return _value;
  }

  Future<void> setIsometric(bool enabled) async {
    _setValue(_value.copyWith(
        isometricViewEnabled: enabled && MapViewModePrefs.enabled));
  }

  Future<void> setIsometricEnabled(bool enabled) async {
    await setIsometric(enabled);
  }

  void _setValue(MapViewPreferences next) {
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }
}
