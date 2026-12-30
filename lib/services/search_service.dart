import 'package:flutter/widgets.dart' show IconData, immutable;
import 'package:latlong2/latlong.dart';

import '../community/community_interactions.dart';
import '../community/community_post_media.dart';
import '../config/config.dart';
import '../models/artwork.dart';
import '../models/institution.dart';
import '../utils/artwork_media_resolver.dart';
import '../utils/programme_schedule.dart';
import '../utils/search_suggestions.dart';
import '../utils/wallet_utils.dart';
import '../widgets/search/kubus_search_config.dart';
import '../widgets/search/kubus_search_result.dart';
import 'backend_api_service.dart';

class SearchScreenRecord {
  const SearchScreenRecord({
    required this.key,
    required this.label,
    required this.icon,
  });

  final String key;
  final String label;
  final IconData icon;
}

@immutable
class SearchContextSnapshot {
  const SearchContextSnapshot({
    this.artworks = const <Artwork>[],
    this.communityPosts = const <CommunityPost>[],
    this.institutions = const <Institution>[],
    this.events = const <Event>[],
    this.screenRecords = const <SearchScreenRecord>[],
  });

  final List<Artwork> artworks;
  final List<CommunityPost> communityPosts;
  final List<Institution> institutions;
  final List<Event> events;
  final List<SearchScreenRecord> screenRecords;
}

/// The request failed. Matching local records can still be shown while it is
/// retried.
class MapSearchFailure implements Exception {
  const MapSearchFailure(this.localResults);
  final List<KubusSearchResult> localResults;
}

class SearchService {
  SearchService({BackendApiService? backendApi})
      : _backendApi = backendApi ?? BackendApiService();

  final BackendApiService _backendApi;

  Future<List<KubusSearchResult>> fetchResults({
    required SearchContextSnapshot snapshot,
    required String query,
    required KubusSearchConfig config,
  }) async {
    final trimmed = query.trim();
    if (trimmed.length < config.minChars) return const <KubusSearchResult>[];

    final remoteTasks = <Future<List<KubusSearchResult>>>[
      _fetchBackendSuggestions(trimmed, config),
    ];
    if (config.scope == KubusSearchScope.community &&
        config.effectiveKinds.contains(KubusSearchResultKind.post)) {
      remoteTasks.add(_fetchCommunityPostResults(trimmed, config.limit));
    }

    final merged = <KubusSearchResult>[];
    var failed = false;
    // Each remote read fails alone: what the others found is still shown.
    for (final part in await Future.wait(remoteTasks.map((task) async {
      try {
        return await task;
      } catch (_) {
        failed = true;
        return const <KubusSearchResult>[];
      }
    }))) {
      merged.addAll(part);
    }
    merged.addAll(_localFallback(trimmed, snapshot, config));
    final results = _dedupeAndRank(merged, query: trimmed, config: config)
        .take(config.limit)
        .toList(growable: false);
    if (failed) throw MapSearchFailure(results);
    return results;
  }

  Future<List<KubusSearchResult>> _fetchBackendSuggestions(
    String query,
    KubusSearchConfig config,
  ) async {
    final raw = await _backendApi.getSearchSuggestions(
      query: query,
      limit: config.limit,
      throwOnFailure: true,
      includeCollections:
          config.effectiveKinds.contains(KubusSearchResultKind.collection),
    );
    final normalized = _backendApi.normalizeSearchSuggestions(raw);
    return normalized
        .map(KubusSearchResult.tryFromMap)
        .whereType<KubusSearchResult>()
        .where((result) => _includeResult(result, config))
        .toList(growable: false);
  }

  Future<List<KubusSearchResult>> _fetchCommunityPostResults(
    String query,
    int limit,
  ) async {
    final response = await _backendApi.search(
      query: query,
      type: 'posts',
      limit: limit,
      page: 1,
    );
    final rows = _extractSearchResults(response, 'posts');
    return rows
        .map(_communityPostResultFromMap)
        .whereType<KubusSearchResult>()
        .toList(growable: false);
  }

  List<KubusSearchResult> _localFallback(
    String query,
    SearchContextSnapshot snapshot,
    KubusSearchConfig config,
  ) {
    final normalized = query.toLowerCase();
    final results = <KubusSearchResult>[];
    final kinds = config.effectiveKinds;

    if (kinds.contains(KubusSearchResultKind.artwork)) {
      results.addAll(_localArtworkResults(normalized, snapshot.artworks));
    }
    if (kinds.contains(KubusSearchResultKind.institution)) {
      results.addAll(
        _localInstitutionResults(normalized, snapshot.institutions),
      );
    }
    if (kinds.contains(KubusSearchResultKind.event)) {
      results.addAll(_localEventResults(normalized, snapshot.events));
    }
    if (kinds.contains(KubusSearchResultKind.screen)) {
      results.addAll(_localScreenResults(normalized, snapshot.screenRecords));
    }
    if (kinds.contains(KubusSearchResultKind.profile) &&
        (config.scope == KubusSearchScope.community ||
            config.scope == KubusSearchScope.home)) {
      results.addAll(_localProfileResults(normalized, snapshot.communityPosts));
    }
    if (kinds.contains(KubusSearchResultKind.post) &&
        config.scope == KubusSearchScope.community) {
      results.addAll(_localPostResults(normalized, snapshot.communityPosts));
    }

    return results.where((result) => _includeResult(result, config)).toList();
  }

  List<KubusSearchResult> _localArtworkResults(
    String query,
    List<Artwork> artworks,
  ) {
    return artworks
        .where(
          (artwork) =>
              artwork.title.toLowerCase().contains(query) ||
              artwork.artist.toLowerCase().contains(query) ||
              artwork.category.toLowerCase().contains(query),
        )
        .map(
          (artwork) => KubusSearchResult(
            label: artwork.title,
            kind: KubusSearchResultKind.artwork,
            detail: !WalletUtils.looksLikeWallet(artwork.artist)
                ? artwork.artist
                : null,
            id: artwork.id,
            position: artwork.hasValidLocation ? artwork.position : null,
            data: <String, dynamic>{
              'artist': artwork.artist,
              'category': artwork.category,
              'artworkId': artwork.id,
              'subjectType': 'artwork',
              'subjectId': artwork.id,
              'walletAddress': artwork.walletAddress,
              'imageUrl': ArtworkMediaResolver.resolveCover(artwork: artwork),
            },
          ),
        )
        .toList(growable: false);
  }

  List<KubusSearchResult> _localInstitutionResults(
    String query,
    List<Institution> institutions,
  ) {
    return institutions
        .where(
          (institution) => (institution.name.toLowerCase().contains(query) ||
              institution.description.toLowerCase().contains(query) ||
              institution.address.toLowerCase().contains(query)),
        )
        .map(
          (institution) => KubusSearchResult(
            label: institution.name,
            kind: KubusSearchResultKind.institution,
            detail: institution.address.isNotEmpty
                ? institution.address
                : (institution.type.isNotEmpty ? institution.type : null),
            id: institution.id,
            position: LatLng(institution.latitude, institution.longitude),
            data: <String, dynamic>{
              'type': institution.type,
              'address': institution.address,
              'subjectType': 'institution',
              'subjectId': institution.id,
              if (institution.avatarUrl != null)
                'avatarUrl': institution.avatarUrl,
              if (institution.thumbnailRef != null)
                'imageUrl': institution.thumbnailRef,
            },
          ),
        )
        .toList(growable: false);
  }

  /// A tour given every week is one result: its next date, or its last one
  /// when all are over.
  static List<Event> _nextOfEach(Iterable<Event> events) {
    final now = DateTime.now();
    bool isOver(Event event) {
      final schedule = event.schedule;
      return schedule == null
          ? !event.endDate.isAfter(now)
          : ProgrammeScheduleProjection.eventHasEnded(schedule, now: now);
    }

    final kept = <(String, String), Event>{};
    for (final event in events) {
      final key = (
        event.title.trim().toLowerCase(),
        event.location.trim().toLowerCase(),
      );
      kept.update(
        key,
        (held) {
          if (held.startKnown != event.startKnown) {
            return held.startKnown ? held : event;
          }
          final heldIsOver = isOver(held);
          if (heldIsOver != isOver(event)) {
            return heldIsOver ? event : held;
          }
          return event.startDate.isBefore(held.startDate) == heldIsOver
              ? held
              : event;
        },
        ifAbsent: () => event,
      );
    }
    return kept.values.toList(growable: false);
  }

  List<KubusSearchResult> _localEventResults(
    String query,
    List<Event> events,
  ) {
    return _nextOfEach(events.where(
      (event) =>
          event.title.toLowerCase().contains(query) ||
          event.description.toLowerCase().contains(query) ||
          event.location.toLowerCase().contains(query),
    ))
        .map(
          (event) => KubusSearchResult(
            label: event.title,
            kind: KubusSearchResultKind.event,
            detail: event.location.isNotEmpty ? event.location : null,
            id: event.id,
            position: event.latitude != null && event.longitude != null
                ? LatLng(event.latitude!, event.longitude!)
                : null,
            data: <String, dynamic>{
              'type': event.type.name,
              'location': event.location,
              if (event.startKnown)
                'startsAt': event.schedule?.startsAtRaw ??
                    event.startDate.toIso8601String(),
              if (event.schedule?.timeZone != null)
                'timeZone': event.schedule!.timeZone,
              'subjectType': 'event',
              'subjectId': event.id,
              if (event.heroImageRef != null) 'imageUrl': event.heroImageRef,
            },
          ),
        )
        .toList(growable: false);
  }

  List<KubusSearchResult> _localScreenResults(
    String query,
    List<SearchScreenRecord> screenRecords,
  ) {
    return screenRecords
        .where((screen) => screen.label.toLowerCase().contains(query))
        .map(
          (screen) => KubusSearchResult(
            label: screen.label,
            kind: KubusSearchResultKind.screen,
            id: screen.key,
            iconOverride: screen.icon,
            data: <String, dynamic>{'screenKey': screen.key},
          ),
        )
        .toList(growable: false);
  }

  List<KubusSearchResult> _localProfileResults(
    String query,
    List<CommunityPost> communityPosts,
  ) {
    final results = <KubusSearchResult>[];
    final seen = <String>{};
    for (final post in communityPosts) {
      final authorName = post.authorName.trim();
      final authorUsername = post.authorUsername?.trim();
      final authorWallet = WalletUtils.canonical(post.authorWallet);
      final matches = authorName.toLowerCase().contains(query) ||
          (authorUsername?.toLowerCase().contains(query) ?? false) ||
          authorWallet.contains(query);
      if (!matches) continue;

      final id = post.authorId.trim().isNotEmpty
          ? post.authorId.trim()
          : (authorWallet.isNotEmpty ? authorWallet : null);
      if (id == null || id.isEmpty || !seen.add(id)) continue;

      final detail = (authorUsername != null && authorUsername.isNotEmpty)
          ? '@${authorUsername.startsWith('@') ? authorUsername.substring(1) : authorUsername}'
          : (AppConfig.web3Enabled && authorWallet.isNotEmpty
              ? maskWallet(authorWallet)
              : null);

      results.add(
        KubusSearchResult(
          label: authorName.isNotEmpty ? authorName : 'Unknown artist',
          kind: KubusSearchResultKind.profile,
          detail: detail,
          id: id,
          data: <String, dynamic>{
            'authorWallet': authorWallet,
            'authorUsername': authorUsername,
            'wallet': authorWallet,
            if (post.authorIdentityData.isArtist) 'isArtist': true,
            if (post.authorIdentityData.isInstitution) 'isInstitution': true,
            if (post.authorIdentityData.isVerified) 'isVerified': true,
            if (post.authorAvatar != null &&
                post.authorAvatar!.trim().isNotEmpty)
              'avatarUrl': post.authorAvatar!.trim(),
          },
        ),
      );
    }
    return results;
  }

  List<KubusSearchResult> _localPostResults(
    String query,
    List<CommunityPost> posts,
  ) {
    final normalizedTagQuery =
        query.startsWith('#') ? query.substring(1) : query;
    return posts
        .where(
          (post) =>
              post.content.toLowerCase().contains(query) ||
              post.tags.any(
                (tag) => tag.toLowerCase().contains(normalizedTagQuery),
              ) ||
              post.authorName.toLowerCase().contains(query),
        )
        .map((post) => _communityPostResultFromPost(post))
        .whereType<KubusSearchResult>()
        .toList(growable: false);
  }

  bool _includeResult(KubusSearchResult result, KubusSearchConfig config) {
    if (result.label.trim().isEmpty) return false;
    if (!config.effectiveKinds.contains(result.kind)) return false;
    final resolvedId = (result.id ?? '').trim();
    switch (config.scope) {
      case KubusSearchScope.home:
        switch (result.kind) {
          case KubusSearchResultKind.artwork:
          case KubusSearchResultKind.collection:
          case KubusSearchResultKind.profile:
            return resolvedId.isNotEmpty;
          case KubusSearchResultKind.institution:
            return result.position != null;
          case KubusSearchResultKind.event:
          case KubusSearchResultKind.exhibition:
          case KubusSearchResultKind.marker:
            return result.position != null;
          case KubusSearchResultKind.post:
          case KubusSearchResultKind.screen:
            return resolvedId.isNotEmpty;
        }
      case KubusSearchScope.community:
        switch (result.kind) {
          case KubusSearchResultKind.institution:
            return result.position != null;
          case KubusSearchResultKind.event:
          case KubusSearchResultKind.exhibition:
          case KubusSearchResultKind.marker:
            return result.position != null;
          case KubusSearchResultKind.artwork:
          case KubusSearchResultKind.collection:
          case KubusSearchResultKind.profile:
          case KubusSearchResultKind.post:
          case KubusSearchResultKind.screen:
            return resolvedId.isNotEmpty;
        }
      case KubusSearchScope.map:
        if (result.kind == KubusSearchResultKind.artwork ||
            result.kind == KubusSearchResultKind.collection ||
            result.kind == KubusSearchResultKind.profile) {
          return resolvedId.isNotEmpty;
        }
        return result.position != null || resolvedId.isNotEmpty;
    }
  }

  List<KubusSearchResult> _dedupeAndRank(
    List<KubusSearchResult> results, {
    required String query,
    required KubusSearchConfig config,
  }) {
    final deduped = <String, KubusSearchResult>{};
    for (final result in results) {
      deduped.putIfAbsent(result.stableKey, () => result);
    }

    final sorted = deduped.values.toList(growable: false);
    sorted.sort((left, right) {
      final leftRank = _matchRank(left, query);
      final rightRank = _matchRank(right, query);
      if (leftRank != rightRank) return leftRank.compareTo(rightRank);

      final leftPriority = _kindPriority(left.kind, config.scope);
      final rightPriority = _kindPriority(right.kind, config.scope);
      if (leftPriority != rightPriority) {
        return leftPriority.compareTo(rightPriority);
      }

      return left.label.toLowerCase().compareTo(right.label.toLowerCase());
    });
    return sorted;
  }

  int _matchRank(KubusSearchResult result, String query) {
    final normalized = query.toLowerCase();
    final label = result.label.toLowerCase();
    final detail = (result.detail ?? '').toLowerCase();

    if (label == normalized) return 0;
    if (label.startsWith(normalized)) return 1;
    if (label.contains(normalized)) return 2;
    if (detail == normalized) return 3;
    if (detail.startsWith(normalized)) return 4;
    if (detail.contains(normalized)) return 5;
    return 6;
  }

  int _kindPriority(KubusSearchResultKind kind, KubusSearchScope scope) {
    final order = switch (scope) {
      KubusSearchScope.home => const [
          KubusSearchResultKind.artwork,
          KubusSearchResultKind.collection,
          KubusSearchResultKind.profile,
          KubusSearchResultKind.institution,
          KubusSearchResultKind.event,
          KubusSearchResultKind.exhibition,
          KubusSearchResultKind.marker,
          KubusSearchResultKind.post,
          KubusSearchResultKind.screen,
        ],
      KubusSearchScope.community => const [
          KubusSearchResultKind.profile,
          KubusSearchResultKind.post,
          KubusSearchResultKind.artwork,
          KubusSearchResultKind.collection,
          KubusSearchResultKind.institution,
          KubusSearchResultKind.screen,
          KubusSearchResultKind.event,
          KubusSearchResultKind.exhibition,
          KubusSearchResultKind.marker,
        ],
      KubusSearchScope.map => const [
          KubusSearchResultKind.artwork,
          KubusSearchResultKind.collection,
          KubusSearchResultKind.profile,
          KubusSearchResultKind.institution,
          KubusSearchResultKind.event,
          KubusSearchResultKind.exhibition,
          KubusSearchResultKind.marker,
          KubusSearchResultKind.post,
          KubusSearchResultKind.screen,
        ],
    };
    final index = order.indexOf(kind);
    return index == -1 ? order.length : index;
  }

  List<Map<String, dynamic>> _extractSearchResults(
    Map<String, dynamic> response,
    String type,
  ) {
    final rows = <Map<String, dynamic>>[];

    void addEntries(dynamic items) {
      if (items is! List) return;
      for (final item in items) {
        if (item is Map<String, dynamic>) {
          rows.add(item);
        } else if (item is Map) {
          rows.add(Map<String, dynamic>.from(item));
        }
      }
    }

    final results = response['results'];
    if (results is Map<String, dynamic>) {
      addEntries(results[type]);
      addEntries(results['results']);
    } else {
      addEntries(results);
    }

    final data = response['data'];
    if (data is Map<String, dynamic>) {
      addEntries(data[type]);
      addEntries(data['results']);
    } else {
      addEntries(data);
    }

    return rows;
  }

  KubusSearchResult? _communityPostResultFromMap(Map<String, dynamic> map) {
    final id = _stringValue(map, const ['id', 'postId', 'post_id']);
    if (id == null || id.isEmpty) return null;

    final content =
        _stringValue(map, const ['content', 'text', 'message']) ?? '';
    final trimmedContent = content.trim();
    final author = _stringValue(
          map,
          const ['authorName', 'author_name', 'author'],
        ) ??
        _stringValue(map['author'], const ['displayName', 'display_name']) ??
        _stringValue(map['author'], const ['username']) ??
        'Post';

    final label = trimmedContent.isEmpty ? 'Post' : trimmedContent;
    return KubusSearchResult(
      label: label,
      kind: KubusSearchResultKind.post,
      detail: author,
      id: id,
      data: <String, dynamic>{
        ...Map<String, dynamic>.from(map),
        'emptyPostTitle': trimmedContent.isEmpty,
        // A video-first post's still is its poster, never the clip itself.
        'imageUrl': communityMediaPreviewStill(<String?>[
              _stringValue(
                map,
                const ['imageUrl', 'image_url', 'coverUrl', 'cover_url'],
              ),
              if (map['mediaUrls'] is List)
                for (final item in map['mediaUrls'] as List) item?.toString(),
            ]) ??
            _stringValue(map['artwork'], const ['imageUrl', 'image_url']),
        if ((_stringValue(
                  map,
                  const [
                    'authorAvatar',
                    'author_avatar',
                    'avatarUrl',
                    'avatar_url'
                  ],
                ) ??
                _stringValue(
                  map['author'],
                  const ['avatarUrl', 'avatar_url', 'profileImageUrl'],
                ) ??
                '')
            .isNotEmpty)
          'avatarUrl': _stringValue(
                map,
                const [
                  'authorAvatar',
                  'author_avatar',
                  'avatarUrl',
                  'avatar_url'
                ],
              ) ??
              _stringValue(
                map['author'],
                const ['avatarUrl', 'avatar_url', 'profileImageUrl'],
              ),
        if ((_stringValue(
                  map,
                  const [
                    'authorWallet',
                    'author_wallet',
                    'wallet',
                    'walletAddress'
                  ],
                ) ??
                _stringValue(
                    map['author'], const ['wallet', 'walletAddress']) ??
                '')
            .isNotEmpty)
          'wallet': _stringValue(
                map,
                const [
                  'authorWallet',
                  'author_wallet',
                  'wallet',
                  'walletAddress'
                ],
              ) ??
              _stringValue(map['author'], const ['wallet', 'walletAddress']),
        if (map['mediaUrls'] is List &&
            (map['mediaUrls'] as List)
                .map((item) => item?.toString().trim() ?? '')
                .any((item) => item.isNotEmpty))
          'imageUrls': (map['mediaUrls'] as List)
              .map((item) => item?.toString().trim() ?? '')
              .where((item) => item.isNotEmpty)
              .toList(growable: false),
      },
    );
  }

  KubusSearchResult? _communityPostResultFromPost(CommunityPost post) {
    final id = post.id.trim();
    if (id.isEmpty) return null;
    final emptyPostTitle = post.content.trim().isEmpty;
    final label = emptyPostTitle ? 'Post' : post.content.trim();
    return KubusSearchResult(
      label: label,
      kind: KubusSearchResultKind.post,
      detail: post.authorName.trim().isEmpty ? null : post.authorName.trim(),
      id: id,
      data: <String, dynamic>{
        'postId': id,
        'authorName': post.authorName,
        'emptyPostTitle': emptyPostTitle,
        // A video-first post's still is its poster, never the clip itself.
        if (communityPostPreviewImageUrl(post) case final still?)
          'imageUrl': still,
        if (post.authorAvatar != null && post.authorAvatar!.trim().isNotEmpty)
          'avatarUrl': post.authorAvatar!.trim(),
        if ((post.authorWallet ?? '').trim().isNotEmpty)
          'wallet': post.authorWallet!.trim(),
        if (post.authorIdentityData.isArtist) 'authorIsArtist': true,
        if (post.authorIdentityData.isInstitution) 'authorIsInstitution': true,
        if (post.authorIdentityData.isVerified) 'authorIsVerified': true,
        if (post.mediaUrls.isNotEmpty) 'imageUrls': post.mediaUrls,
      },
    );
  }

  String? _stringValue(dynamic source, List<String> keys) {
    if (source is! Map) return null;
    for (final key in keys) {
      final value = source[key];
      if (value == null || value is Map || value is Iterable) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }
}
