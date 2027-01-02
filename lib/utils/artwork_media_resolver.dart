import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/artwork.dart';
import 'media_url_resolver.dart';
import '../widgets/disk_cached_artwork_image.dart';

/// Artwork and marker cover chain shared by every surface that shows a cover.
///
/// Order (first safe URL wins):
/// 1. `artwork.imageUrl` (the backend's `image_url`, already resolved at parse)
/// 2. cover-like metadata keys (see [coverMetadataKeys])
/// 3. image CID metadata keys (see [imageCidMetadataKeys]), resolved through the
///    configured IPFS gateways
/// 4. [fallbackUrl], then [additionalUrls]
///
/// Metadata keys are the only place legacy spellings are read: they sit at the
/// metadata boundary, and typed fields always take precedence over them.
class ArtworkMediaResolver {
  static String? detailCover(Artwork artwork) => resolveCover(
        artwork: artwork,
        additionalUrls: artwork.galleryUrls,
      );

  // Match the reader's URL normalization without stripping variant queries.
  static String? photoKey(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final url = MediaUrlResolver.resolveDisplayUrl(raw.trim());
    if (url == null || url.isEmpty) return null;
    return Uri.tryParse(url)?.normalizePath().toString();
  }

  static void prefetchAround(
    BuildContext context,
    List<String> urls,
    int index,
  ) {
    final normalized = urls
        .map((url) => url.trim())
        .where((url) => url.isNotEmpty)
        .toList(growable: false);
    if (normalized.isEmpty) return;
    final candidates = <int>{
      index.clamp(0, normalized.length - 1),
      (index - 1).clamp(0, normalized.length - 1),
      (index + 1).clamp(0, normalized.length - 1),
    };
    for (final candidate in candidates) {
      unawaited(
        prefetchDiskCachedArtworkImage(normalized[candidate]).catchError((_) {
          // The gallery loads a requested image on demand after a miss.
        }),
      );
    }
  }

  /// The stored details of the gallery photograph at [index]: the entry at the
  /// same place, else the entry of the same occurrence of its address.
  static Map<String, dynamic>? galleryMetaAt(Artwork artwork, int index) {
    if (index < 0 || index >= artwork.galleryUrls.length) return null;
    final key = photoKey(artwork.galleryUrls[index]);
    String? keyOf(Map<String, dynamic> entry) =>
        photoKey(entry['url']?.toString());
    if (index < artwork.galleryMeta.length) {
      final candidate = artwork.galleryMeta[index];
      final candidateKey = keyOf(candidate);
      if (candidateKey == null || candidateKey == key) return candidate;
    }
    if (key == null) return null;
    final occurrence = artwork.galleryUrls
        .take(index)
        .where((url) => photoKey(url) == key)
        .length;
    final matches = artwork.galleryMeta
        .where((entry) => keyOf(entry) == key)
        .toList(growable: false);
    return occurrence < matches.length ? matches[occurrence] : null;
  }

  static List<String> detailGallery(Artwork artwork) {
    final seen = {photoKey(detailCover(artwork))};
    return [
      for (final raw in artwork.galleryUrls)
        if (photoKey(raw) case final url? when seen.add(url)) url,
    ];
  }

  /// Metadata keys that can carry a cover, in preference order.
  static const List<String> coverMetadataKeys = <String>[
    'coverImageUrl',
    'cover_image_url',
    'coverUrl',
    'cover_url',
    'coverImage',
    'cover_image',
    'imageUrl',
    'image_url',
    'image',
    'thumbnailUrl',
    'thumbnail_url',
    'thumbnail',
    'preview',
    'previewUrl',
    'hero',
    'banner',
  ];

  /// Metadata keys that can carry an IPFS CID for the image.
  static const List<String> imageCidMetadataKeys = <String>[
    'imageCid',
    'image_cid',
    'imageCID',
  ];

  /// Resolve the primary cover for an artwork or marker.
  ///
  /// [maxWidth] asks the media resolver for a size-clamped URL (thumbnail
  /// rewriting and width query clamping). Cards and map thumbnails pass it so a
  /// marker never downloads archival media.
  static String? resolveCover({
    Artwork? artwork,
    Map<String, dynamic>? metadata,
    String? fallbackUrl,
    Iterable<String?> additionalUrls = const [],
    int? maxWidth,
  }) {
    return MediaUrlResolver.firstDisplayUrl(
      <String?>[
        artwork?.imageUrl,
        ...coverRefsFromMetadata(artwork?.metadata),
        ...coverRefsFromMetadata(metadata),
        fallbackUrl,
        ...additionalUrls,
      ],
      maxWidth: maxWidth,
    );
  }

  /// Raw cover references carried by a metadata bag, in chain order.
  ///
  /// The bag's own keys come first. Older and imported marker payloads nest the
  /// same keys one level down under `metadata` or `meta`; that nested bag is
  /// read after the outer one, so typed outer values still win.
  ///
  /// Only string values count: a nested object or list under a cover key is
  /// never stringified into a URL.
  static List<String> coverRefsFromMetadata(Map<String, dynamic>? meta) {
    if (meta == null || meta.isEmpty) return const <String>[];
    final refs = <String>[];
    _collectCoverRefs(meta, refs);
    final nested = meta['metadata'] ?? meta['meta'];
    if (nested is Map) {
      _collectCoverRefs(
        nested.map((key, value) => MapEntry(key.toString(), value)),
        refs,
      );
    }
    return refs;
  }

  static void _collectCoverRefs(Map<String, dynamic> meta, List<String> refs) {
    for (final key in <String>[...coverMetadataKeys, ...imageCidMetadataKeys]) {
      final value = meta[key];
      if (value is! String) continue;
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) refs.add(trimmed);
    }
  }
}
