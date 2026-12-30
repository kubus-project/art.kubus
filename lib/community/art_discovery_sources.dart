import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/map/navigation/walking_navigation_models.dart';
import '../features/map/session/kubus_map_session_memory.dart';
import '../features/map/shared/map_recenter_feedback.dart';
import '../models/exhibition.dart';
import '../providers/artwork_provider.dart';
import '../providers/community_art_discovery_provider.dart';
import '../providers/saved_items_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/backend_api_service.dart';
import '../services/user_service.dart';
import '../services/walking_location_service.dart';
import '../utils/wallet_utils.dart';
import 'art_discovery.dart';

const String _savedLatKey = 'art_discovery_last_lat';
const String _savedLngKey = 'art_discovery_last_lng';

/// Wires [CommunityArtDiscoveryProvider] to the live app: the public
/// community and artwork APIs, the visitor's own follows and saves, the map's
/// current area and (only when already allowed, or when asked for) the device.
///
/// Everything it reads from the widget tree is captured here, before the first
/// await, so the returned callbacks never touch a [BuildContext] later.
ArtDiscoverySources buildLiveArtDiscoverySources(
  BuildContext context, {
  void Function(WalkingLocationAccessStatus status)? locationRefused,
}) {
  final api = BackendApiService();
  final artworks = context.read<ArtworkProvider>();
  final saved = context.read<SavedItemsProvider>();
  final wallet = context.read<WalletProvider>();
  KubusMapSessionMemory? mapMemory;
  try {
    mapMemory = context.read<KubusMapSessionMemory>();
  } catch (_) {
    mapMemory = null;
  }

  return ArtDiscoverySources(
    artFeed: (lat, lng, radiusKm, {int limit = 30}) => api.getCommunityArtFeed(
      latitude: lat,
      longitude: lng,
      radiusKm: radiusKm,
      limit: limit,
      includeGeneral: true,
    ),
    publicPosts: ({int limit = 30}) => api.getCommunityPosts(
      page: 1,
      limit: limit,
      surface: 'discover',
      sort: 'recent',
    ),
    artworks: () async {
      if (artworks.artworks.isEmpty) {
        await artworks.loadArtworks();
      }
      return artworks.artworks;
    },
    exhibitions: (location, radiusKm) async {
      final List<Exhibition> list = await api.listExhibitions(
        lat: location?.latitude,
        lng: location?.longitude,
        radiusKm: location == null ? null : radiusKm,
        limit: 20,
      );
      return list;
    },
    signals: () async {
      // A wallet is signing state: the follow cache is keyed by the device
      // wallet, so ranking reads it from the wallet provider.
      final walletAddress = wallet.currentWalletAddress;
      final followed = <String>{};
      if (walletAddress != null && walletAddress.trim().isNotEmpty) {
        try {
          // The shared follow graph: backend list, else the per-wallet cache,
          // so a transient outage does not silently change the ranking.
          final known = await UserService.getKnownFollowingUsers(
            walletAddress: walletAddress,
          );
          for (final raw in known ?? const <String>[]) {
            final key = WalletUtils.canonical(raw);
            if (key.isNotEmpty) followed.add(key);
          }
        } catch (_) {
          // Follows are a personalisation signal, never a requirement.
        }
      }
      return ArtDiscoverySignals(
        followedWallets: followed,
        savedArtworkIds: saved.savedArtworkIds,
        savedPostIds: saved.savedPostIds,
        savedExhibitionIds: saved.savedExhibitionIds,
      );
    },
    selectedArea: () => null,
    mapCenter: () {
      final camera = mapMemory?.camera;
      if (camera == null || camera.zoom < minimumMeaningfulMapZoom) return null;
      return ArtDiscoveryLocation(
        latitude: camera.center.latitude,
        longitude: camera.center.longitude,
        source: ArtDiscoveryLocationSource.mapCenter,
      );
    },
    deviceLocation: ({required bool prompt}) =>
        _deviceLocation(prompt: prompt, refused: locationRefused),
    savedLocation: _savedLocation,
    saveLocation: _saveLocation,
  );
}

/// Reads the Art tab, on phones and wide windows alike. A location that was
/// asked for and not given never empties the tab; the reason is said, as on
/// the map.
Future<void> refreshArtDiscovery(
  BuildContext context, {
  bool force = false,
  bool promptForLocation = false,
}) async {
  final discovery = context.read<CommunityArtDiscoveryProvider>();
  if (!force && (discovery.loaded || discovery.loading)) return;
  WalkingLocationAccessStatus? refused;
  await discovery.refresh(
    buildLiveArtDiscoverySources(
      context,
      locationRefused: (status) => refused = status,
    ),
    promptForLocation: promptForLocation,
  );
  final status = refused;
  if (!promptForLocation || status == null || !context.mounted) return;
  MapRecenterFeedback.showUnavailable(
    context,
    status: status,
    api: GeolocatorWalkingLocationService.shared,
    onRetry: () {
      if (!context.mounted) return;
      unawaited(refreshArtDiscovery(
        context,
        force: true,
        promptForLocation: true,
      ));
    },
    forMap: false,
  );
}

Future<ArtDiscoveryLocation?> _deviceLocation({
  required bool prompt,
  void Function(WalkingLocationAccessStatus status)? refused,
}) async {
  try {
    final result = await GeolocatorWalkingLocationService.shared
        .acquireLiveFix(requestPermission: prompt);
    if (!result.isAvailable) {
      refused?.call(result.status);
      return null;
    }
    final position = result.fix!.position;
    return ArtDiscoveryLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      source: ArtDiscoveryLocationSource.device,
    );
  } catch (_) {
    refused?.call(WalkingLocationAccessStatus.liveLocationUnavailable);
    return null;
  }
}

Future<ArtDiscoveryLocation?> _savedLocation() async {
  final prefs = await SharedPreferences.getInstance();
  final lat = prefs.getDouble(_savedLatKey);
  final lng = prefs.getDouble(_savedLngKey);
  if (lat == null || lng == null) return null;
  return ArtDiscoveryLocation(
    latitude: lat,
    longitude: lng,
    source: ArtDiscoveryLocationSource.saved,
  );
}

Future<void> _saveLocation(ArtDiscoveryLocation location) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setDouble(_savedLatKey, location.latitude);
  await prefs.setDouble(_savedLngKey, location.longitude);
}
