import 'package:flutter/foundation.dart';

import '../features/map/controller/map_target_coordinator.dart';
import '../features/map/navigation/walking_navigation_models.dart';

/// An explicit in-app choice supersedes any earlier undelivered choice.
/// Canonical links below keep their separate acknowledgement queue.
@immutable
class MapShellRequest {
  const MapShellRequest(this.target, {this.walking, this.autoFollow = false});

  final MapTargetIntent target;
  final WalkingNavigationIntent? walking;
  final bool autoFollow;
}

typedef MapDeepLinkIntent = MapTargetIntent;

@immutable
class MapDeepLinkClaim {
  const MapDeepLinkClaim({
    required this.token,
    required this.intent,
  });

  final int token;
  final MapDeepLinkIntent intent;
}

/// Queues map targets for an already-mounted map and retains each target until
/// the map explicitly acknowledges a terminal result.
class MapDeepLinkProvider extends ChangeNotifier {
  MapShellRequest? _shellRequest;

  void showOnMap(MapShellRequest request) {
    _shellRequest = request;
    notifyListeners();
  }

  MapShellRequest? takeShellRequest() {
    final request = _shellRequest;
    _shellRequest = null;
    return request;
  }

  final List<MapDeepLinkIntent> _pendingQueue = <MapDeepLinkIntent>[];
  MapDeepLinkClaim? _activeClaim;
  int _nextToken = 0;

  MapDeepLinkIntent? get pending =>
      _pendingQueue.isEmpty ? null : _pendingQueue.first;

  /// Queues the marker that carries exactly this id.
  void openMarker({required String markerId}) {
    final next = MapDeepLinkIntent(exactMarkerId: markerId, minZoom: 16);
    if (!next.hasIdentity) return;

    final tailIsClaimed = _activeClaim != null && _pendingQueue.length == 1;
    if (_pendingQueue.isNotEmpty &&
        !tailIsClaimed &&
        _pendingQueue.last.identityKey == next.identityKey) {
      _pendingQueue[_pendingQueue.length - 1] = next;
    } else {
      _pendingQueue.add(next);
    }
    notifyListeners();
  }

  /// Claims the oldest target without removing it. Repeated calls return the
  /// same claim until [acknowledge] or [release] is called.
  MapDeepLinkClaim? claimPending() {
    if (_activeClaim != null) return _activeClaim;
    if (_pendingQueue.isEmpty) return null;
    final claim = MapDeepLinkClaim(
      token: ++_nextToken,
      intent: _pendingQueue.first,
    );
    _activeClaim = claim;
    return claim;
  }

  bool acknowledge(int token) {
    final claim = _activeClaim;
    if (claim == null || claim.token != token) return false;
    if (_pendingQueue.isNotEmpty &&
        identical(_pendingQueue.first, claim.intent)) {
      _pendingQueue.removeAt(0);
    }
    _activeClaim = null;
    notifyListeners();
    return true;
  }

  bool release(int token) {
    final claim = _activeClaim;
    if (claim == null || claim.token != token) return false;
    _activeClaim = null;
    notifyListeners();
    return true;
  }

  int get pendingCount => _pendingQueue.length;
}
