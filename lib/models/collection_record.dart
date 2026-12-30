import 'artwork.dart';

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  final raw = value.toString();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

bool _parseBool(dynamic value, bool fallback) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
      return true;
    }
    if (normalized == 'false' || normalized == '0' || normalized == 'no') {
      return false;
    }
  }
  return fallback;
}

int _parseInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

String _stringOrEmpty(dynamic value) => value?.toString() ?? '';

class CollectionArtworkRecord {
  final String id;
  final String title;
  final String? description;
  final String? imageUrl;
  final String? imageCid;
  final String? artistName;
  final ArtworkAuthorProfile? authorProfile;
  final List<String> tags;
  final DateTime? addedAt;
  final String? notes;

  const CollectionArtworkRecord({
    required this.id,
    required this.title,
    this.description,
    this.imageUrl,
    this.imageCid,
    this.artistName,
    this.authorProfile,
    this.tags = const <String>[],
    this.addedAt,
    this.notes,
  });

  factory CollectionArtworkRecord.fromMap(Map<String, dynamic> map) {
    final tagsRaw = map['tags'];
    final tags = tagsRaw is List
        ? tagsRaw.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    String? nonEmptyString(dynamic value) {
      if (value == null) return null;
      final s = value.toString().trim();
      return s.isEmpty ? null : s;
    }

    String? pickFrom(Map<String, dynamic> source, List<String> keys) {
      for (final key in keys) {
        final v = nonEmptyString(source[key]);
        if (v != null) return v;
      }
      return null;
    }

    Map<String, dynamic>? nestedArtwork;
    final rawArtwork =
        map['artwork'] ?? map['artworkPreview'] ?? map['artwork_preview'];
    if (rawArtwork is Map<String, dynamic>) {
      nestedArtwork = rawArtwork;
    } else if (rawArtwork is Map) {
      nestedArtwork = Map<String, dynamic>.from(rawArtwork);
    }

    final imageUrlKeys = <String>[
      'imageUrl',
      'image_url',
      'coverImage',
      'cover_image',
      'coverImageUrl',
      'cover_image_url',
      'coverUrl',
      'cover_url',
      'thumbnailUrl',
      'thumbnail_url',
      'previewUrl',
      'preview_url',
      'mediaUrl',
      'media_url',
      'image',
      'url',
    ];

    final imageCidKeys = <String>[
      'imageCid',
      'image_cid',
      'imageCID',
      'cid',
    ];

    final resolvedImageUrl = pickFrom(map, imageUrlKeys) ??
        (nestedArtwork != null ? pickFrom(nestedArtwork, imageUrlKeys) : null);
    final resolvedImageCid = pickFrom(map, imageCidKeys) ??
        (nestedArtwork != null ? pickFrom(nestedArtwork, imageCidKeys) : null);
    return CollectionArtworkRecord(
      id: _stringOrEmpty(map['id'] ?? map['artworkId'] ?? map['artwork_id']),
      title: _stringOrEmpty(map['title'] ?? map['name']),
      description: map['description']?.toString(),
      imageUrl: resolvedImageUrl,
      imageCid: resolvedImageCid,
      artistName: pickFrom(map, ['artistName', 'artist_name']) ??
          (nestedArtwork == null
              ? null
              : pickFrom(nestedArtwork, ['artistName', 'artist_name'])),
      authorProfile: ArtworkAuthorProfile.tryParse(map['authorProfile'] ??
          map['author_profile'] ??
          nestedArtwork?['authorProfile'] ??
          nestedArtwork?['author_profile']),
      tags: tags,
      addedAt: _parseDateTime(map['addedAt'] ?? map['added_at']),
      notes: map['notes']?.toString(),
    );
  }
}

class CollectionRecord {
  final String id;
  final String walletAddress;

  /// Who made the collection, as their public profile names them. An account
  /// without a wallet has only this.
  final String? ownerName;
  final String? ownerUsername;
  final String name;
  final String? description;
  final bool isPublic;
  final int artworkCount;
  final String? thumbnailUrl;
  final List<CollectionArtworkRecord> artworks;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const CollectionRecord({
    required this.id,
    required this.walletAddress,
    this.ownerName,
    this.ownerUsername,
    required this.name,
    this.description,
    required this.isPublic,
    required this.artworkCount,
    this.thumbnailUrl,
    this.artworks = const <CollectionArtworkRecord>[],
    this.createdAt,
    this.updatedAt,
  });

  factory CollectionRecord.fromMap(Map<String, dynamic> map) {
    final rawArtworks = map['artworks'] ?? map['items'] ?? const <dynamic>[];
    final artworks = rawArtworks is List
        ? rawArtworks
            .whereType<dynamic>()
            .map((e) => e is Map<String, dynamic>
                ? e
                : Map<String, dynamic>.from(e as Map))
            .map(CollectionArtworkRecord.fromMap)
            .toList()
        : const <CollectionArtworkRecord>[];

    final rawOwner = map['owner'];
    final owner = rawOwner is Map ? rawOwner : const <String, dynamic>{};
    String? ownerText(String key) {
      final text = _stringOrEmpty(owner[key]).trim();
      return text.isEmpty ? null : text;
    }

    return CollectionRecord(
      id: _stringOrEmpty(map['id']),
      walletAddress:
          _stringOrEmpty(map['walletAddress'] ?? map['wallet_address']),
      ownerName: ownerText('displayName'),
      ownerUsername: ownerText('username'),
      name: _stringOrEmpty(map['name'] ?? map['title']),
      description: map['description']?.toString(),
      isPublic: _parseBool(map['isPublic'] ?? map['is_public'], true),
      artworkCount: _parseInt(
          map['artworkCount'] ?? map['artwork_count'], artworks.length),
      thumbnailUrl: (map['thumbnailUrl'] ??
              map['thumbnail_url'] ??
              map['coverImage'] ??
              map['cover_image'] ??
              map['coverImageUrl'] ??
              map['cover_image_url'] ??
              map['coverUrl'] ??
              map['cover_url'])
          ?.toString(),
      artworks: artworks,
      createdAt: _parseDateTime(map['createdAt'] ?? map['created_at']),
      updatedAt: _parseDateTime(map['updatedAt'] ?? map['updated_at']),
    );
  }

  CollectionRecord copyWith({
    String? name,
    String? description,
    bool? isPublic,
    int? artworkCount,
    String? thumbnailUrl,
    List<CollectionArtworkRecord>? artworks,
    DateTime? updatedAt,
  }) {
    return CollectionRecord(
      id: id,
      walletAddress: walletAddress,
      ownerName: ownerName,
      ownerUsername: ownerUsername,
      name: name ?? this.name,
      description: description ?? this.description,
      isPublic: isPublic ?? this.isPublic,
      artworkCount: artworkCount ?? this.artworkCount,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      artworks: artworks ?? this.artworks,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
