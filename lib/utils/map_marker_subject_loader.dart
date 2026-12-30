import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../models/artwork.dart';
import '../models/dao.dart';
import '../models/event.dart';
import '../models/institution.dart';
import '../models/map_marker_subject.dart';
import '../models/exhibition.dart';
import '../providers/events_provider.dart';
import '../providers/exhibitions_provider.dart';
import '../providers/artwork_provider.dart';
import '../providers/dao_provider.dart';
import '../providers/institution_provider.dart';
import '../providers/wallet_provider.dart';
import '../config/config.dart';
import 'wallet_utils.dart';

/// The institutions offered as map marker subjects: the real, backend-listed
/// institutions. (No wallet-derived pseudo-institution exists any more.)
@visibleForTesting
List<Institution> markerSubjectInstitutions(List<Institution> institutions) {
  return List<Institution>.unmodifiable(institutions);
}

/// A marker is public, and the providers also hold the drafts their owner has
/// opened: a draft is never offered as its subject.
@visibleForTesting
List<Exhibition> markerSubjectExhibitions(List<Exhibition> exhibitions) => [
      for (final exhibition in exhibitions)
        if (!_isDraft(exhibition.status)) exhibition,
    ];

@visibleForTesting
List<KubusEvent> markerSubjectEvents(List<KubusEvent> events) => [
      for (final event in events)
        if (!_isDraft(event.status)) event,
    ];

bool _isDraft(String? status) => status?.trim().toLowerCase() == 'draft';

class MarkerSubjectData {
  final List<Artwork> artworks;
  final List<Exhibition> exhibitions;
  final List<Institution> institutions;
  final List<KubusEvent> events;
  final List<Delegate> delegates;
  final bool wasRefreshed;

  /// The kinds whose last read failed: their empty list is no answer.
  final Set<MarkerSubjectType> failed;

  const MarkerSubjectData({
    required this.artworks,
    required this.exhibitions,
    required this.institutions,
    required this.events,
    required this.delegates,
    this.wasRefreshed = false,
    this.failed = const <MarkerSubjectType>{},
  });

  bool get hasOwnedArtworks => artworks.isNotEmpty;
}

/// Centralized loader for marker subject inputs used by both mobile and desktop map screens.
class MarkerSubjectLoader {
  final BuildContext context;

  const MarkerSubjectLoader(this.context);

  MarkerSubjectData snapshot() {
    final artworkProvider = context.read<ArtworkProvider>();
    final institutionProvider = context.read<InstitutionProvider>();
    final eventsProvider = _tryReadEventsProvider();
    final daoProvider = context.read<DAOProvider?>();
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final walletProvider = context.read<WalletProvider>();
    final wallet = walletProvider.currentWalletAddress;

    return MarkerSubjectData(
      artworks: _filterOwnedArtworks(artworkProvider.artworks, wallet),
      exhibitions: AppConfig.isFeatureEnabled('exhibitions')
          ? markerSubjectExhibitions(exhibitionsProvider.exhibitions)
          : const <Exhibition>[],
      institutions: markerSubjectInstitutions(institutionProvider.institutions),
      events:
          markerSubjectEvents(eventsProvider?.events ?? const <KubusEvent>[]),
      delegates:
          List<Delegate>.from(daoProvider?.delegates ?? const <Delegate>[]),
      failed: _failedKinds(),
    );
  }

  Set<MarkerSubjectType> _failedKinds() => <MarkerSubjectType>{
        if (context.read<ArtworkProvider>().walletArtworksReadFailed(
              context.read<WalletProvider>().currentWalletAddress,
            ))
          MarkerSubjectType.artwork,
        if (context.read<InstitutionProvider>().institutionsReadFailed)
          MarkerSubjectType.institution,
        if (_tryReadEventsProvider()?.error != null) MarkerSubjectType.event,
        if (AppConfig.isFeatureEnabled('exhibitions') &&
            context.read<ExhibitionsProvider>().error != null)
          MarkerSubjectType.exhibition,
        if (context.read<DAOProvider?>()?.readFailed(DaoList.delegates) ??
            false)
          MarkerSubjectType.group,
      };

  Future<MarkerSubjectData?> refresh({bool force = false}) async {
    final artworkProvider = context.read<ArtworkProvider>();
    final institutionProvider = context.read<InstitutionProvider>();
    final eventsProvider = _tryReadEventsProvider();
    final daoProvider = context.read<DAOProvider?>();
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final walletProvider = context.read<WalletProvider>();
    final wallet = walletProvider.currentWalletAddress;

    final shouldLoadArtworks = force || artworkProvider.artworks.isEmpty;
    final shouldLoadWalletArtworks = wallet != null && wallet.isNotEmpty;
    final shouldLoadInstitutions =
        force || institutionProvider.institutions.isEmpty;
    final shouldLoadEvents =
        eventsProvider != null && (force || !eventsProvider.initialized);
    final shouldLoadDelegates =
        daoProvider != null && (force || daoProvider.delegates.isEmpty);
    final exhibitionsEnabled = AppConfig.isFeatureEnabled('exhibitions');
    final shouldLoadExhibitions =
        exhibitionsEnabled && (force || !exhibitionsProvider.initialized);

    final fetches = <Future<void>>[];
    if (shouldLoadArtworks) {
      fetches.add(artworkProvider.loadArtworks(refresh: force));
    }
    if (shouldLoadWalletArtworks) {
      fetches.add(artworkProvider.loadArtworksForWallet(wallet, force: force));
    }
    if (shouldLoadInstitutions) {
      fetches.add(institutionProvider.refreshData());
    }
    if (shouldLoadEvents) {
      fetches.add(eventsProvider.initialize(refresh: true));
    }
    if (daoProvider != null && shouldLoadDelegates) {
      fetches.add(daoProvider.refreshData(force: true));
    }

    if (shouldLoadExhibitions) {
      fetches.add(exhibitionsProvider.initialize(refresh: true));
    }

    if (fetches.isEmpty) {
      return null;
    }

    try {
      await Future.wait(fetches);
      if (!context.mounted) return null;
      return MarkerSubjectData(
        artworks: _filterOwnedArtworks(artworkProvider.artworks, wallet),
        exhibitions: exhibitionsEnabled
            ? markerSubjectExhibitions(exhibitionsProvider.exhibitions)
            : const <Exhibition>[],
        institutions:
            markerSubjectInstitutions(institutionProvider.institutions),
        events:
            markerSubjectEvents(eventsProvider?.events ?? const <KubusEvent>[]),
        delegates:
            List<Delegate>.from(daoProvider?.delegates ?? const <Delegate>[]),
        wasRefreshed: true,
        failed: _failedKinds(),
      );
    } catch (e) {
      debugPrint('MarkerSubjectLoader.refresh error: $e');
      return null;
    }
  }

  EventsProvider? _tryReadEventsProvider() {
    try {
      return context.read<EventsProvider>();
    } catch (_) {
      return null;
    }
  }

  List<Artwork> _filterOwnedArtworks(
      List<Artwork> artworks, String? walletAddress) {
    final normalizedWallet = WalletUtils.canonical(walletAddress);
    if (normalizedWallet.isEmpty) return const <Artwork>[];

    return artworks.where((artwork) {
      final meta = artwork.metadata ?? <String, dynamic>{};
      final candidates = <String?>[
        meta['walletAddress']?.toString(),
        meta['wallet_address']?.toString(),
        meta['wallet']?.toString(),
        meta['ownerWallet']?.toString(),
        meta['creatorWallet']?.toString(),
        meta['createdBy']?.toString(),
        meta['created_by']?.toString(),
        artwork.discoveryUserId,
      ];

      for (final candidate in candidates) {
        if (candidate == null) continue;
        if (WalletUtils.equals(candidate, normalizedWallet)) {
          return true;
        }
      }
      final resolved = WalletUtils.resolveFromMap(meta);
      if (WalletUtils.equals(resolved, normalizedWallet)) {
        return true;
      }
      return false;
    }).toList();
  }
}
