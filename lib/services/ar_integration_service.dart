import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/art_marker.dart';
import './ar_manager.dart';
import './map_marker_service.dart';

/// Integration service orchestrating AR experiences and physical marker flows
class ARIntegrationService {
  static final ARIntegrationService _instance =
      ARIntegrationService._internal();
  factory ARIntegrationService() => _instance;
  ARIntegrationService._internal();

  final ARManager _arManager = ARManager();
  final MapMarkerService _mapMarkerService = MapMarkerService();
  final List<ArtMarker> _nearbyMarkers = [];
  DateTime? _lastMarkerRefresh;
  LatLng? _lastMarkerLocation;
  bool _isFetchingMarkers = false;
  static const Duration _markerRefreshInterval = Duration(seconds: 25);
  static const double _markerRefreshDistanceMeters = 40;
  final Distance _distanceCalculator = const Distance();

  // Callbacks for UI updates
  Function(ArtMarker)? onMarkerActivated;

  /// Initialize the integration service
  Future<void> initialize() async {
    await _arManager.initialize();
    debugPrint('ARIntegrationService: Initialized');
  }

  /// Update current location and check for nearby markers
  Future<void> updateLocation(LatLng location) async {
    if (_shouldRefreshMarkers(location)) {
      if (_isFetchingMarkers) return;
      _isFetchingMarkers = true;
      try {
        await _checkNearbyMarkers(location);
      } finally {
        _isFetchingMarkers = false;
      }
    }
  }

  bool _shouldRefreshMarkers(LatLng location) {
    if (_lastMarkerRefresh == null || _lastMarkerLocation == null) {
      return true;
    }

    final double movedMeters = _distanceCalculator.as(
      LengthUnit.Meter,
      _lastMarkerLocation!,
      location,
    );
    final bool movedEnough = movedMeters >= _markerRefreshDistanceMeters;
    final bool intervalElapsed =
        DateTime.now().difference(_lastMarkerRefresh!) >=
            _markerRefreshInterval;
    return movedEnough || intervalElapsed;
  }

  /// Check for nearby AR markers
  Future<void> _checkNearbyMarkers(LatLng location) async {
    try {
      _lastMarkerRefresh = DateTime.now();
      _lastMarkerLocation = location;
      // Fetch markers from backend
      final markers = await _mapMarkerService.loadMarkers(
        center: location,
        radiusKm: 1.0, // 1km radius
        limit: 80,
      );

      _nearbyMarkers.clear();
      _nearbyMarkers.addAll(markers);

      // Check which markers are currently active
      for (final marker in markers) {
        if (marker.isActiveAt(location)) {
          debugPrint('ARIntegrationService: Marker ${marker.name} is active');
          onMarkerActivated?.call(marker);
        }
      }
    } catch (e) {
      debugPrint('ARIntegrationService: Error checking markers: $e');
    }
  }

  // Marker creation/upload handled by MapMarkerService

  /// Dispose resources
  void dispose() {
    // Callers are `State.dispose()`, which cannot await. `ARManager.dispose()`
    // never throws, so dropping the future cannot produce an unobserved
    // rejection. Await `ARManager.dispose()` directly where the camera must be
    // confirmed released before another owner starts.
    unawaited(_arManager.dispose());
    _nearbyMarkers.clear();
    _lastMarkerRefresh = null;
    _lastMarkerLocation = null;
    debugPrint('ARIntegrationService: Disposed');
  }
}
