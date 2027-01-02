import 'dart:async';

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
  MapViewPreferencesController({
    bool Function()? ownerActive,
    bool Function()? walking,
    ValueChanged<bool>? repaint,
    Future<void> Function(bool enabled)? applyCamera,
  })  : _ownerActive = ownerActive ?? _alwaysActive,
        _walking = walking ?? _notWalking,
        _repaint = repaint ?? _ignoreRepaint,
        _applyCamera = applyCamera ?? _ignoreCamera;

  static bool _alwaysActive() => true;
  static bool _notWalking() => false;
  static void _ignoreRepaint(bool enabled) {}
  static Future<void> _ignoreCamera(bool enabled) async {}

  final bool Function() _ownerActive;
  final bool Function() _walking;
  final ValueChanged<bool> _repaint;
  final Future<void> Function(bool enabled) _applyCamera;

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

  Future<MapViewPreferences> restore() async {
    final preferences = await load();
    if (_ownerActive()) {
      _repaint(_walking() ? true : preferences.isometricViewEnabled);
    }
    return preferences;
  }

  Future<void> setIsometricViewEnabled(bool enabled) async {
    if (!_ownerActive()) return;
    _repaint(enabled);
    try {
      await setIsometric(enabled);
    } catch (_) {
      // Best-effort preference update.
    }
    unawaited(_applyCamera(enabled));
  }

  Future<void> setIsometric(bool enabled) async {
    _setValue(_value.copyWith(
        isometricViewEnabled: enabled && MapViewModePrefs.enabled));
  }

  void _setValue(MapViewPreferences next) {
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }
}
