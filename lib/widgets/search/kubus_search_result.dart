import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../l10n/app_localizations.dart';
import '../../community/community_post_media.dart';
import '../../models/event.dart' show EventScheduleTime;
import '../../models/profile_identity_data.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/kubus_date_format.dart';

enum KubusSearchResultKind {
  artwork,
  collection,
  profile,
  institution,
  event,
  exhibition,
  marker,
  post,
  screen,
}

@immutable
class KubusSearchResult {
  const KubusSearchResult({
    required this.label,
    required this.kind,
    this.detail,
    this.id,
    this.position,
    this.iconOverride,
    this.data = const <String, dynamic>{},
  });

  final String label;
  final KubusSearchResultKind kind;
  final String? detail;
  final String? id;
  final LatLng? position;
  final IconData? iconOverride;
  final Map<String, dynamic> data;

  String displayLabel(AppLocalizations l10n) =>
      kind == KubusSearchResultKind.post && data['emptyPostTitle'] == true
          ? l10n.commonPost
          : label;

  /// An event's day and place: "Jan 30, 2027 · Klimt-Villa".
  String eventDetailText(AppLocalizations l10n) {
    final start = EventScheduleTime.wall(data['startsAt'],
        timeZone: data['timeZone']?.toString());
    return <String>[
      if (start != null)
        KubusDateFormat.range(start, null, locale: l10n.localeName)!,
      if ((detail ?? '').trim().isNotEmpty) detail!.trim(),
    ].join(' · ');
  }

  String? dataString(Iterable<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value == null || value is Map) continue;
      if (value is Iterable) {
        for (final item in value) {
          if (item == null || item is Map || item is Iterable) continue;
          final nestedText = item.toString().trim();
          if (nestedText.isNotEmpty) return nestedText;
        }
        continue;
      }
      final text = value.toString().trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  String? get walletSeed =>
      dataString(const <String>[
        'wallet',
        'walletAddress',
        'wallet_address',
        'authorWallet',
        'author_wallet',
        'creatorWallet',
        'creator_wallet',
      ]) ??
      (kind == KubusSearchResultKind.profile ? id : null);

  String? get markerId =>
      dataString(const <String>[
        'markerId',
        'marker_id',
      ]) ??
      (kind == KubusSearchResultKind.marker ? id : null);

  String? get artworkId =>
      dataString(const <String>[
        'artworkId',
        'artwork_id',
        'linkedArtworkId',
        'linked_artwork_id',
      ]) ??
      (kind == KubusSearchResultKind.artwork ? id : null);

  String? get collectionId =>
      kind == KubusSearchResultKind.collection ? id : null;

  /// Number of artworks in a collection result, when the source reports it.
  int? get collectionArtworkCount {
    final raw = data['artworkCount'] ?? data['artwork_count'];
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '');
  }

  String? get subjectId =>
      dataString(const <String>[
        'subjectId',
        'subject_id',
      ]) ??
      switch (kind) {
        KubusSearchResultKind.institution => id,
        KubusSearchResultKind.event => id,
        KubusSearchResultKind.exhibition => id,
        KubusSearchResultKind.artwork => artworkId,
        _ => null,
      };

  String? get subjectType =>
      dataString(const <String>[
        'subjectType',
        'subject_type',
      ]) ??
      switch (kind) {
        KubusSearchResultKind.artwork => 'artwork',
        KubusSearchResultKind.institution => 'institution',
        KubusSearchResultKind.event => 'event',
        KubusSearchResultKind.exhibition => 'exhibition',
        _ => null,
      };

  /// Roles the result's payload states for the account behind its avatar: a
  /// profile result states its own, a post result states its author's through
  /// author-prefixed flags. Silent payloads yield no marks.
  ProfileIdentityRoles get authorRoles => switch (kind) {
        KubusSearchResultKind.profile =>
          ProfileIdentityRoles.fromAuthorPayload(data, envelope: data),
        KubusSearchResultKind.post => ProfileIdentityRoles.fromAuthorPayload(
            // The nested author object, when the payload carries one, states
            // its roles; the envelope keeps the author-prefixed flags.
            data['author'] is Map
                ? Map<String, dynamic>.from(data['author'] as Map)
                : const <String, dynamic>{},
            envelope: data,
          ),
        _ => ProfileIdentityRoles.none,
      };

  String? get avatarUrl =>
      dataString(const <String>[
        'avatarUrl',
        'avatar_url',
        'avatar',
        'profileImageUrl',
        'profile_image_url',
        'profileImage',
        'profile_image',
        'authorAvatar',
        'author_avatar',
      ]) ??
      _authorString(const <String>[
        'avatarUrl',
        'avatar_url',
        'profileImageUrl',
        'profile_image_url',
        'profileImage',
        'profile_image',
      ]);

  String? get authorName =>
      _authorString(const <String>[
        'displayName',
        'display_name',
        'name',
        'username',
      ]) ??
      dataString(const <String>['authorName', 'author_name']);

  String? get authorUserId =>
      _authorString(const <String>[
        'userId',
        'user_id',
        'profileId',
        'profile_id',
        'id',
      ]) ??
      dataString(const <String>[
        'authorUserId',
        'author_user_id',
        'authorId',
        'author_id',
      ]);

  String? _authorString(Iterable<String> keys) {
    final author = data['author'];
    if (author is! Map) return null;
    for (final key in keys) {
      final value = author[key];
      if (value == null || value is Map || value is Iterable) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  bool get hasPostVideo {
    if (kind != KubusSearchResultKind.post) return false;
    return _postMediaReferences().any(communityMediaUrlIsVideo);
  }

  List<String> _postMediaReferences() {
    final references = <String>[];
    const keys = <String>[
      'imageUrl',
      'image_url',
      'image',
      'mediaUrl',
      'media_url',
      'videoUrl',
      'video_url',
      'mediaUrls',
      'media_urls',
      'imageUrls',
      'image_urls',
      'images',
      'coverImageUrl',
      'cover_image_url',
      'coverUrl',
      'cover_url',
      'thumbnailUrl',
      'thumbnail_url',
      'thumbnail',
      'previewUrl',
      'preview_url',
      'preview',
      'hero',
      'banner',
      'artworkImage',
      'artwork_image',
      'artworkImageUrl',
      'artwork_image_url',
    ];
    for (final key in keys) {
      final value = data[key];
      if (value is String) {
        if (value.trim().isNotEmpty) references.add(value.trim());
      } else if (value is Iterable) {
        for (final item in value) {
          if (item is String && item.trim().isNotEmpty) {
            references.add(item.trim());
          }
        }
      }
    }
    return references;
  }

  String? get previewImageUrl {
    if (kind == KubusSearchResultKind.post) {
      final ownStill = communityMediaPreviewStill(_postMediaReferences());
      if (ownStill != null) return ownStill;
      final artwork = data['artwork'];
      if (artwork is Map) {
        return communityMediaPreviewStill(<String?>[
          artwork['imageUrl']?.toString(),
          artwork['image_url']?.toString(),
        ]);
      }
      return null;
    }
    return dataString(const <String>[
      'imageUrl',
      'image_url',
      'image',
      'coverImageUrl',
      'cover_image_url',
      'coverImage',
      'cover_image',
      'coverUrl',
      'cover_url',
      'thumbnailUrl',
      'thumbnail_url',
      'thumbnail',
      'previewUrl',
      'preview_url',
      'preview',
      'hero',
      'banner',
      'mediaUrl',
      'media_url',
      'artworkImage',
      'artwork_image',
      'artworkImageUrl',
      'artwork_image_url',
      'imageUrls',
      'image_urls',
      'images',
      'coverImages',
      'cover_images',
    ]);
  }

  String get stableKey {
    final lat = position?.latitude.toStringAsFixed(5) ?? '';
    final lng = position?.longitude.toStringAsFixed(5) ?? '';
    return [
      kind.name,
      (id ?? '').trim().toLowerCase(),
      label.trim().toLowerCase(),
      lat,
      lng,
    ].join('|');
  }

  IconData get icon {
    if (iconOverride != null) return iconOverride!;
    switch (kind) {
      case KubusSearchResultKind.artwork:
        return Icons.auto_awesome;
      case KubusSearchResultKind.collection:
        return Icons.collections_bookmark_outlined;
      case KubusSearchResultKind.profile:
        return Icons.account_circle_outlined;
      case KubusSearchResultKind.institution:
        return Icons.museum_outlined;
      case KubusSearchResultKind.event:
        return Icons.event_available;
      case KubusSearchResultKind.exhibition:
        return AppColorUtils.exhibitionIcon;
      case KubusSearchResultKind.marker:
        return Icons.location_on_outlined;
      case KubusSearchResultKind.post:
        return Icons.article_outlined;
      case KubusSearchResultKind.screen:
        return Icons.open_in_new;
    }
  }

  String subtitleText(AppLocalizations l10n) {
    final kindLabel = switch (kind) {
      KubusSearchResultKind.artwork => l10n.commonArtwork,
      KubusSearchResultKind.collection => l10n.commonCollection,
      KubusSearchResultKind.profile => l10n.navigationScreenProfile,
      KubusSearchResultKind.institution => l10n.commonInstitution,
      KubusSearchResultKind.event => l10n.mapMarkerSubjectTypeEvent,
      KubusSearchResultKind.exhibition => l10n.commonExhibition,
      KubusSearchResultKind.marker => l10n.mapMarkerLayerOther,
      KubusSearchResultKind.post => l10n.commonPost,
      KubusSearchResultKind.screen => l10n.communitySearchTypeScreens,
    };
    final resolvedDetail = detail?.trim() ?? '';
    // An artwork's detail is its recorded artist; without one it is
    // unattributed, never the uploader.
    if (resolvedDetail.isEmpty && kind == KubusSearchResultKind.artwork) {
      return '$kindLabel • ${l10n.commonUnknownArtist}';
    }
    if (resolvedDetail.isEmpty) return kindLabel;
    return '$kindLabel \u2022 $resolvedDetail';
  }

  /// Like [KubusSearchResult.fromMap], but returns null for a payload that
  /// names a result type this client does not know. Such a result must not be
  /// guessed into another kind: a collection read as an artwork would open the
  /// wrong record.
  static KubusSearchResult? tryFromMap(Map<String, dynamic> map) {
    final rawKind = (map['type'] ?? map['kind'])?.toString().trim() ?? '';
    if (rawKind.isNotEmpty && KubusSearchResultKindX.fromRaw(rawKind) == null) {
      return null;
    }
    return KubusSearchResult.fromMap(map);
  }

  factory KubusSearchResult.fromMap(Map<String, dynamic> map) {
    final lat = map['lat'] ?? map['latitude'];
    final lng = map['lng'] ?? map['longitude'];
    LatLng? position;
    if (lat is num && lng is num) {
      position = LatLng(lat.toDouble(), lng.toDouble());
    }

    final rawKind = (map['type'] ?? map['kind'])?.toString();
    final kind = KubusSearchResultKindX.fromRaw(rawKind) ??
        KubusSearchResultKind.artwork;

    final label = (map['label'] ??
            map['text'] ??
            map['displayName'] ??
            map['display_name'] ??
            map['title'] ??
            map['name'] ??
            '')
        .toString()
        .trim();

    final detail = (map['detail'] ??
            map['subtitle'] ??
            map['secondaryText'] ??
            map['secondary_text'])
        ?.toString()
        .trim();

    final id = (map['id'] ??
            map['wallet'] ??
            map['walletAddress'] ??
            map['wallet_address'])
        ?.toString()
        .trim();

    return KubusSearchResult(
      label: label,
      kind: kind,
      detail: (detail?.isEmpty ?? true) ? null : detail,
      id: (id?.isEmpty ?? true) ? null : id,
      position: position,
      data: Map<String, dynamic>.from(map),
    );
  }
}

extension KubusSearchResultKindX on KubusSearchResultKind {
  String get wireName {
    switch (this) {
      case KubusSearchResultKind.artwork:
        return 'artwork';
      case KubusSearchResultKind.collection:
        return 'collection';
      case KubusSearchResultKind.profile:
        return 'profile';
      case KubusSearchResultKind.institution:
        return 'institution';
      case KubusSearchResultKind.event:
        return 'event';
      case KubusSearchResultKind.exhibition:
        return 'exhibition';
      case KubusSearchResultKind.marker:
        return 'marker';
      case KubusSearchResultKind.post:
        return 'post';
      case KubusSearchResultKind.screen:
        return 'screen';
    }
  }

  static KubusSearchResultKind? fromRaw(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'artwork':
        return KubusSearchResultKind.artwork;
      case 'collection':
      case 'collections':
        return KubusSearchResultKind.collection;
      case 'profile':
      case 'user':
        return KubusSearchResultKind.profile;
      case 'institution':
        return KubusSearchResultKind.institution;
      case 'event':
        return KubusSearchResultKind.event;
      case 'exhibition':
      case 'exhibitions':
      case 'show':
      case 'art show':
      case 'razstava':
      case 'razstave':
        return KubusSearchResultKind.exhibition;
      case 'marker':
        return KubusSearchResultKind.marker;
      case 'post':
      case 'community':
        return KubusSearchResultKind.post;
      case 'screen':
        return KubusSearchResultKind.screen;
      default:
        return null;
    }
  }
}
