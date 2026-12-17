import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../features/map/navigation/walking_navigation_models.dart';

class WalkingLocationFix {
  const WalkingLocationFix({
    required this.position,
    required this.accuracyMeters,
    required this.timestamp,
  });

  final LatLng position;
  final double accuracyMeters;
  final DateTime timestamp;
}

class WalkingLocationAccessResult {
  const WalkingLocationAccessResult(this.status, {this.fix});

  final WalkingLocationAccessStatus status;
  final WalkingLocationFix? fix;

  bool get isAvailable =>
      status == WalkingLocationAccessStatus.available && fix != null;
}

abstract class WalkingLocationApi {
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  });

  Stream<WalkingLocationFix> liveFixes();

  Future<bool> openAppSettings();

  Future<bool> openLocationSettings();
}

/// The single location-permission source of truth for walking navigation.
///
/// Cached coordinates deliberately do not enter this API. Callers may retain
/// them for passive map positioning, but every route starts from a live fix.
class GeolocatorWalkingLocationService implements WalkingLocationApi {
  GeolocatorWalkingLocationService({
    this.fixTimeout = const Duration(seconds: 12),
    this.permissionPromptTimeout = const Duration(seconds: 30),
    bool? isWeb,
    Future<bool> Function()? serviceEnabled,
    Future<LocationPermission> Function()? checkPermission,
    Future<LocationPermission> Function()? requestPermission,
    Future<WalkingLocationFix> Function()? liveFixLoader,
    Stream<WalkingLocationFix> Function()? liveFixStream,
    Future<bool> Function()? appSettingsOpener,
    Future<bool> Function()? locationSettingsOpener,
  })  : _isWeb = isWeb ?? kIsWeb,
        _serviceEnabled = serviceEnabled,
        _checkPermission = checkPermission,
        _requestPermission = requestPermission,
        _liveFixLoader = liveFixLoader,
        _liveFixStream = liveFixStream,
        _appSettingsOpener = appSettingsOpener,
        _locationSettingsOpener = locationSettingsOpener;

  /// Shared permission ownership across Map, AR and Community. Passive reads
  /// never join an explicit request, so a refresh cannot initiate a prompt.
  static final shared = GeolocatorWalkingLocationService();
  Future<WalkingLocationAccessResult>? _explicitRequest;
  Future<WalkingLocationAccessResult>? _passiveRequest;

  final Duration fixTimeout;

  /// How long an explicit permission request may stay unanswered.
  ///
  /// Firefox never answers the permission request when the person dismisses the
  /// prompt ("Not now" or closing it): neither the success nor the error
  /// callback runs. An unbounded wait left the session on "Requesting location
  /// access" forever, and because explicit requests are shared, every later
  /// "Allow location" tap joined the same dead request. A dismissed or ignored
  /// prompt is reported as "location not allowed" so the person can try again.
  final Duration permissionPromptTimeout;
  final bool _isWeb;
  final Future<bool> Function()? _serviceEnabled;
  final Future<LocationPermission> Function()? _checkPermission;
  final Future<LocationPermission> Function()? _requestPermission;
  final Future<WalkingLocationFix> Function()? _liveFixLoader;
  final Stream<WalkingLocationFix> Function()? _liveFixStream;
  final Future<bool> Function()? _appSettingsOpener;
  final Future<bool> Function()? _locationSettingsOpener;

  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) {
    final pending = requestPermission ? _explicitRequest : _passiveRequest;
    if (pending != null) return pending;
    final request = _acquireLiveFix(requestPermission: requestPermission);
    if (requestPermission) {
      _explicitRequest = request;
    } else {
      _passiveRequest = request;
    }
    return request.whenComplete(() {
      if (requestPermission) {
        _explicitRequest = null;
      } else {
        _passiveRequest = null;
      }
    });
  }

  /// Home can use the browser's recent map position after a fresh permission
  /// check. Asking for a new GPS sample can stall when the map just stopped
  /// its location stream. Navigation and explicit requests stay live-only.
  Future<WalkingLocationAccessResult> nearbyPosition() {
    if (!_isWeb || _passiveRequest != null) {
      return acquireLiveFix(requestPermission: false);
    }
    return _acquireLiveFix(requestPermission: false, recentWebFix: true);
  }

  Future<WalkingLocationAccessResult> _acquireLiveFix({
    required bool requestPermission,
    bool recentWebFix = false,
  }) async {
    try {
      if (!await (_serviceEnabled ?? Geolocator.isLocationServiceEnabled)()) {
        return const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.serviceDisabled,
        );
      }

      var permission = await (_checkPermission ?? Geolocator.checkPermission)();
      // A browser without the Permissions API cannot say whether it would
      // prompt, so it is treated like "not yet asked": reading a fix there
      // would itself raise the prompt.
      final undetermined = permission == LocationPermission.unableToDetermine;
      if ((permission == LocationPermission.denied || undetermined) &&
          !requestPermission) {
        return const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionNotRequested,
        );
      }
      if ((permission == LocationPermission.denied || undetermined) &&
          requestPermission) {
        try {
          final pending =
              (_requestPermission ?? Geolocator.requestPermission)();
          permission = await (_isWeb
              ? pending.timeout(permissionPromptTimeout)
              : pending);
        } on TimeoutException {
          return const WalkingLocationAccessResult(
            WalkingLocationAccessStatus.permissionDenied,
          );
        }
        if (_isWeb && permission == LocationPermission.deniedForever) {
          // The browser plugin reports EVERY failure of its permission probe
          // (a timeout, an unavailable position, a dismissed prompt) as
          // "denied forever". Ask the Permissions API what the browser really
          // decided before telling the person their access is blocked.
          permission = await _recheckWebPermission();
        }
      }
      if (permission == LocationPermission.deniedForever) {
        return const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionDeniedPermanently,
        );
      }
      if (permission == LocationPermission.denied) {
        return const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionDenied,
        );
      }

      final fix = await (_liveFixLoader?.call() ??
              _loadGeolocatorFix(recentWebFix: recentWebFix))
          .timeout(
        fixTimeout,
      );
      return WalkingLocationAccessResult(
        WalkingLocationAccessStatus.available,
        fix: fix,
      );
    } on TimeoutException {
      return const WalkingLocationAccessResult(
        WalkingLocationAccessStatus.timedOut,
      );
    } on PermissionDeniedException {
      // Raised by the platform while the fix is read, after the permission
      // check passed: the person (or the browser) refused in the meantime.
      return WalkingLocationAccessResult(
        _isWeb
            ? WalkingLocationAccessStatus.permissionDeniedPermanently
            : WalkingLocationAccessStatus.permissionDenied,
      );
    } on LocationServiceDisabledException {
      return const WalkingLocationAccessResult(
        WalkingLocationAccessStatus.serviceDisabled,
      );
    } catch (_) {
      return const WalkingLocationAccessResult(
        WalkingLocationAccessStatus.liveLocationUnavailable,
      );
    }
  }

  Future<LocationPermission> _recheckWebPermission() async {
    try {
      final checked = await (_checkPermission ?? Geolocator.checkPermission)();
      // `denied` here means the Permissions API still says "prompt": the
      // prompt was dismissed, so the person may be asked again. An
      // unsupported Permissions API cannot confirm a grant or a block.
      return checked == LocationPermission.unableToDetermine
          ? LocationPermission.denied
          : checked;
    } catch (_) {
      return LocationPermission.denied;
    }
  }

  @override
  Stream<WalkingLocationFix> liveFixes() =>
      (_liveFixStream ?? _geolocatorFixStream)();

  @override
  Future<bool> openAppSettings() =>
      (_appSettingsOpener ?? Geolocator.openAppSettings)();

  @override
  Future<bool> openLocationSettings() =>
      (_locationSettingsOpener ?? Geolocator.openLocationSettings)();

  static Future<WalkingLocationFix> _loadGeolocatorFix({
    required bool recentWebFix,
  }) async =>
      _toFix(
        await Geolocator.getCurrentPosition(
          locationSettings: recentWebFix
              ? WebSettings(
                  accuracy: LocationAccuracy.bestForNavigation,
                  maximumAge: const Duration(minutes: 1),
                )
              : const LocationSettings(
                  accuracy: LocationAccuracy.bestForNavigation,
                ),
        ),
      );

  static Stream<WalkingLocationFix> _geolocatorFixStream() =>
      Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 3,
        ),
      ).map(_toFix);

  static WalkingLocationFix _toFix(Position position) => WalkingLocationFix(
        position: LatLng(position.latitude, position.longitude),
        accuracyMeters: position.accuracy,
        timestamp: position.timestamp,
      );
}
