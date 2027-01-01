import 'package:art_kubus/utils/plain_credit.dart';
import 'package:latlong2/latlong.dart';

import 'marker_vocabulary.g.dart';
import 'programme_flags.dart';
import 'public_work_media.g.dart';
import 'promotion.dart';
import '../providers/storage_provider.dart';
import '../utils/artwork_media_resolver.dart';
import '../utils/media_url_resolver.dart';

/// High-level category for an art marker shown on the map
enum ArtMarkerType {
  artwork,
  streetArt,
  institution,
  event,
  exhibition,
  residency,
  drop,
  experience,
  other,
}

/// Signal tier helps the UI decide how vivid the cube should render
enum ArtMarkerSignal {
  subtle,
  active,
  featured,
  legendary,
}

/// Art marker that links physical locations to digital/AR content
class ArtMarker {
  final String id;
  final String name;
  final String description;
  final LatLng position;
  final String? artworkId; // Reference to Artwork when applicable
  final ArtMarkerType type;
  final String category;

  // AR Content references
  final String? modelCID; // IPFS CID for 3D model (if using IPFS)
  final String? modelURL; // HTTP URL for 3D model (if using HTTP)
  final StorageProvider storageProvider;

  // AR Configuration
  final double scale; // Model scale (1.0 = original size)
  final Map<String, double> rotation; // {x, y, z} rotation in degrees
  final bool enableAnimation;
  final String? animationName;
  final bool enablePhysics;
  final bool enableInteraction; // Allow user to manipulate object

  // Metadata
  final Map<String, dynamic>? metadata;
  final List<ExhibitionSummaryDto> exhibitionSummaries;
  final List<String> tags;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String createdBy;
  final String? ownerWalletAddress;
  final int viewCount;
  final int interactionCount;

  // Discovery settings
  final double activationRadius; // Meters from marker to activate AR
  final bool requiresProximity; // Must be near to activate
  final bool isPublic; // Visible to all users
  final bool isActive; // Published/active (draft markers are inactive)
  final PromotionMetadata promotion;

  /// What the map has attached to this institution marker from the venue's
  /// published programme. Deliberately not part of [toMap] or [fromMap] and not
  /// derived from [metadata]: it is set only by the map's own decorator, so a
  /// marker payload cannot claim a programme for itself.
  final ProgrammeFlags programmeFlags;

  const ArtMarker({
    required this.id,
    required this.name,
    required this.description,
    required this.position,
    required this.type,
    this.artworkId,
    this.category = 'General',
    this.modelCID,
    this.modelURL,
    this.storageProvider = StorageProvider.hybrid,
    this.scale = 1.0,
    this.rotation = const {'x': 0, 'y': 0, 'z': 0},
    this.enableAnimation = false,
    this.animationName,
    this.enablePhysics = false,
    this.enableInteraction = true,
    this.metadata,
    this.exhibitionSummaries = const <ExhibitionSummaryDto>[],
    this.tags = const [],
    required this.createdAt,
    this.updatedAt,
    required this.createdBy,
    this.ownerWalletAddress,
    this.viewCount = 0,
    this.interactionCount = 0,
    this.activationRadius = 50.0,
    this.requiresProximity = true,
    this.isPublic = true,
    this.isActive = true,
    this.promotion = PromotionMetadata.none,
    this.programmeFlags = ProgrammeFlags.none,
  });

  /// Convenience getter for map visuals
  ArtMarkerSignal get signalTier {
    final explicitTier = metadata?["signalTier"];
    if (explicitTier is String) {
      final normalized = explicitTier.toLowerCase();
      if (normalized == 'legendary') return ArtMarkerSignal.legendary;
      if (normalized == 'featured') return ArtMarkerSignal.featured;
      if (normalized == 'active') return ArtMarkerSignal.active;
      if (normalized == 'subtle') return ArtMarkerSignal.subtle;
    }

    final score = _popularityScore;
    if (score >= 75) return ArtMarkerSignal.legendary;
    if (score >= 45) return ArtMarkerSignal.featured;
    if (score >= 20) return ArtMarkerSignal.active;
    return ArtMarkerSignal.subtle;
  }

  double get _popularityScore {
    final metaScoreRaw = metadata?["popularityScore"];
    if (metaScoreRaw is num) return metaScoreRaw.toDouble();
    final views = viewCount.toDouble();
    final interactions = interactionCount.toDouble();
    final boost =
        metadata?["boost"] is num ? (metadata?["boost"] as num).toDouble() : 0;
    return (views * 0.35) + (interactions * 0.65) + boost;
  }

  /// Get the appropriate content URL based on storage provider
  String? getContentURL() {
    if (storageProvider == StorageProvider.http) {
      return MediaUrlResolver.resolve(modelURL);
    }

    if (modelCID != null && modelCID!.isNotEmpty) {
      return MediaUrlResolver.resolve('ipfs://${modelCID!}');
    }

    return MediaUrlResolver.resolve(modelURL);
  }

  /// Get fallback URL if primary fails
  String? getFallbackURL() {
    if (storageProvider == StorageProvider.hybrid &&
        modelCID != null &&
        modelURL != null &&
        modelURL!.isNotEmpty) {
      return MediaUrlResolver.resolve(modelURL);
    }

    return null;
  }

  /// Whether the marker has a meaningful coordinate (filters out null-island defaults).
  bool get hasValidPosition {
    final nearNullIsland =
        position.latitude.abs() < 0.0001 && position.longitude.abs() < 0.0001;
    return !nearNullIsland;
  }

  /// Check if marker is active at given position
  bool isActiveAt(LatLng currentPosition) {
    if (!requiresProximity) return true;

    const distance = Distance();
    final distanceMeters = distance.as(
      LengthUnit.Meter,
      currentPosition,
      position,
    );

    return distanceMeters <= activationRadius;
  }

  /// Get distance from current position (in meters)
  double getDistanceFrom(LatLng currentPosition) {
    const distance = Distance();
    return distance.as(LengthUnit.Meter, currentPosition, position);
  }

  /// Convert to Map for storage/API
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'latitude': position.latitude,
      'longitude': position.longitude,
      'artworkId': artworkId,
      'markerType': type.name,
      'type': type.name,
      'modelCID': modelCID,
      'modelURL': modelURL,
      'storageProvider': storageProvider.name,
      'scale': scale,
      'rotation': rotation,
      'enableAnimation': enableAnimation,
      'animationName': animationName,
      'enablePhysics': enablePhysics,
      'enableInteraction': enableInteraction,
      'metadata': metadata,
      'exhibitionSummaries':
          exhibitionSummaries.map((e) => e.toJson()).toList(growable: false),
      'tags': tags,
      'category': category,
      'createdAt': createdAt.toIso8601String(),
      if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
      'createdBy': createdBy,
      if (ownerWalletAddress != null && ownerWalletAddress!.trim().isNotEmpty)
        'ownerWalletAddress': ownerWalletAddress,
      'viewCount': viewCount,
      'interactionCount': interactionCount,
      'activationRadius': activationRadius,
      'requiresProximity': requiresProximity,
      'isPublic': isPublic,
      'isActive': isActive,
      'promotion': promotion.toJson(),
    };
  }

  /// Create from Map (from storage/API)
  factory ArtMarker.fromMap(Map<String, dynamic> map) {
    final metadata = _normalizeMetadata(
      map['metadata'],
      topLevel: map,
    );
    final exhibitionSummaries = _parseExhibitionSummaries(map, metadata);
    final markerType = parseMarkerType(
      map['markerType'] ?? map['type'] ?? map['category'],
      metadata,
      exhibitionSummaries,
    );
    final updatedAtRaw = map['updatedAt'] ?? map['updated_at'];
    final updatedAt = DateTime.tryParse(updatedAtRaw?.toString() ?? '');
    final rotation = _normalizeRotation(map['rotation']);
    final ownerWalletAddress = _ownerWalletAddressFromMap(map, metadata);
    return ArtMarker(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      position: LatLng(
        _parseDouble(map['latitude'] ?? map['lat'], 0),
        _parseDouble(map['longitude'] ?? map['lng'], 0),
      ),
      artworkId: map['artworkId']?.toString(),
      type: markerType,
      category: map['category']?.toString() ?? 'General',
      modelCID: map['modelCID']?.toString(),
      modelURL: map['modelURL']?.toString(),
      storageProvider: StorageProvider.values.firstWhere(
        (e) => e.name == map['storageProvider'],
        orElse: () => StorageProvider.hybrid,
      ),
      scale: _parseDouble(map['scale'], 1.0),
      rotation: rotation,
      enableAnimation: _parseBool(map['enableAnimation'], false),
      animationName: map['animationName']?.toString(),
      enablePhysics: _parseBool(map['enablePhysics'], false),
      enableInteraction: _parseBool(map['enableInteraction'], true),
      metadata: metadata,
      exhibitionSummaries: exhibitionSummaries,
      tags: List<String>.from(map['tags'] ?? const []),
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: updatedAt,
      createdBy: map['createdBy']?.toString() ??
          map['created_by']?.toString() ??
          ownerWalletAddress ??
          'system',
      ownerWalletAddress: ownerWalletAddress,
      viewCount: _parseInt(map['viewCount'], 0),
      interactionCount: _parseInt(map['interactionCount'], 0),
      activationRadius: _parseDouble(map['activationRadius'], 50.0),
      requiresProximity: _parseBool(map['requiresProximity'], true),
      isPublic: _parseBool(map['isPublic'], true),
      isActive: _parseBool(map['isActive'] ?? map['is_active'], true),
      promotion: PromotionMetadata.readFrom(
        map,
        fallbackMaps: <Map<String, dynamic>?>[metadata],
      ),
    );
  }

  /// Create a copy with updated fields
  ArtMarker copyWith({
    String? id,
    String? name,
    String? description,
    LatLng? position,
    String? artworkId,
    ArtMarkerType? type,
    String? category,
    String? modelCID,
    String? modelURL,
    StorageProvider? storageProvider,
    double? scale,
    Map<String, double>? rotation,
    bool? enableAnimation,
    String? animationName,
    bool? enablePhysics,
    bool? enableInteraction,
    Map<String, dynamic>? metadata,
    List<ExhibitionSummaryDto>? exhibitionSummaries,
    List<String>? tags,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? createdBy,
    String? ownerWalletAddress,
    int? viewCount,
    int? interactionCount,
    double? activationRadius,
    bool? requiresProximity,
    bool? isPublic,
    bool? isActive,
    PromotionMetadata? promotion,
    ProgrammeFlags? programmeFlags,
  }) {
    return ArtMarker(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      position: position ?? this.position,
      artworkId: artworkId ?? this.artworkId,
      type: type ?? this.type,
      category: category ?? this.category,
      modelCID: modelCID ?? this.modelCID,
      modelURL: modelURL ?? this.modelURL,
      storageProvider: storageProvider ?? this.storageProvider,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      enableAnimation: enableAnimation ?? this.enableAnimation,
      animationName: animationName ?? this.animationName,
      enablePhysics: enablePhysics ?? this.enablePhysics,
      enableInteraction: enableInteraction ?? this.enableInteraction,
      metadata: metadata ?? this.metadata,
      exhibitionSummaries: exhibitionSummaries ?? this.exhibitionSummaries,
      tags: tags ?? this.tags,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      createdBy: createdBy ?? this.createdBy,
      ownerWalletAddress: ownerWalletAddress ?? this.ownerWalletAddress,
      viewCount: viewCount ?? this.viewCount,
      interactionCount: interactionCount ?? this.interactionCount,
      activationRadius: activationRadius ?? this.activationRadius,
      requiresProximity: requiresProximity ?? this.requiresProximity,
      isPublic: isPublic ?? this.isPublic,
      isActive: isActive ?? this.isActive,
      promotion: promotion ?? this.promotion,
      programmeFlags: programmeFlags ?? this.programmeFlags,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ArtMarker && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'ArtMarker(id: $id, type: ${type.name}, name: $name)';
  }

  static bool isGenericPublicArt(String? text) =>
      switch (text?.trim().toLowerCase()) {
        'public_art' || 'public-art' || 'public art' || 'publicart' => true,
        _ => false,
      };

  static ArtMarkerType parseMarkerType(
    dynamic raw, [
    Map<String, dynamic>? metadata,
    List<ExhibitionSummaryDto>? exhibitionSummaries,
  ]) {
    return _parseMarkerType(
      raw,
      metadata,
      exhibitionSummaries:
          exhibitionSummaries ?? const <ExhibitionSummaryDto>[],
    );
  }

  static ArtMarkerType _parseMarkerType(
    dynamic raw,
    Map<String, dynamic>? metadata, {
    List<ExhibitionSummaryDto> exhibitionSummaries =
        const <ExhibitionSummaryDto>[],
  }) {
    final metaType = _readSubjectField(metadata, const <String>[
      'subjectType',
      'subject_type',
    ]);
    final metaCategory = _readSubjectField(metadata, const <String>[
      'subjectCategory',
      'subject_category',
    ]);
    final metaLabel = _readSubjectField(metadata, const <String>[
      'subjectLabel',
      'subject_label',
    ]);

    // An explicit subject declaration describes the linked entity; the
    // transport `markerType`/`type` may only be the storage kind
    // (`geolocation`, `qr`, ...) or a stale/looser label. When a marker says
    // `subjectType: exhibition` while the transport says `event`, the subject
    // is authoritative — otherwise the quick card, the hydration coordinator
    // and the More info route disagree about which entity the marker links to.
    final declaredSubjectType = (metaType ?? '').trim().toLowerCase();
    if (declaredSubjectType.isNotEmpty) {
      final subjectKind = _markerTypeFromToken(declaredSubjectType);
      if (subjectKind != null) return subjectKind;
    }

    String normalized = raw?.toString().trim().toLowerCase() ?? '';
    if ((normalized.isEmpty || normalized == 'geolocation') &&
        metaType != null) {
      normalized = metaType.trim().toLowerCase();
    }
    if (metaCategory != null && normalized.isEmpty) {
      normalized = metaCategory.trim().toLowerCase();
    }
    if (metaLabel != null && normalized.isEmpty) {
      normalized = metaLabel.trim().toLowerCase();
    }

    final metadataTypeText = <String>[
      if (metaType != null) metaType,
      if (metaCategory != null) metaCategory,
      if (metaLabel != null) metaLabel,
    ].join(' ').trim().toLowerCase();
    if (_matchesExhibitionType(metadataTypeText)) {
      return ArtMarkerType.exhibition;
    }

    if (normalized.isEmpty && exhibitionSummaries.isNotEmpty) {
      return ArtMarkerType.exhibition;
    }

    if (normalized.contains('institution') ||
        normalized.contains('museum') ||
        normalized.contains('gallery')) {
      return ArtMarkerType.institution;
    }
    if (isGenericPublicArt(normalized)) return ArtMarkerType.artwork;
    if (normalized.contains('streetart') ||
        normalized.contains('street_art') ||
        normalized.contains('street-art') ||
        normalized.contains('street art')) {
      return ArtMarkerType.streetArt;
    }
    if (_matchesExhibitionType(normalized)) {
      return ArtMarkerType.exhibition;
    }
    if (normalized.contains('event')) {
      return ArtMarkerType.event;
    }
    if (normalized.contains('residency') ||
        normalized.contains('group') ||
        normalized.contains('dao')) {
      return ArtMarkerType.residency;
    }
    if (normalized.contains('drop') || normalized.contains('airdrop')) {
      return ArtMarkerType.drop;
    }
    // `type` in API payloads may be the DB transport type (`geolocation`, `qr`, ...)
    // while semantic marker kind is carried by `markerType` / metadata subject fields.
    // Keep AR/XR detection token-based so values like `artwork` don't get misread
    // as AR experiences just because they contain the substring "ar".
    if (normalized.contains('experience') ||
        _containsTypeToken(normalized, 'ar') ||
        _containsTypeToken(normalized, 'xr')) {
      return ArtMarkerType.experience;
    }
    if (normalized.contains('artwork') ||
        normalized.contains('art') ||
        normalized.isEmpty) {
      return ArtMarkerType.artwork;
    }
    return ArtMarkerType.other;
  }

  /// Maps an explicit subject-type declaration onto a marker kind.
  ///
  /// Returns `null` for transport-only values (`geolocation`, `qr`, ...) so the
  /// caller falls back to the looser `markerType`/`category` heuristics.
  static ArtMarkerType? _markerTypeFromToken(String value) {
    final normalized = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return null;
    if (normalized.contains('institution') ||
        normalized.contains('museum') ||
        normalized.contains('gallery')) {
      return ArtMarkerType.institution;
    }
    if (isGenericPublicArt(normalized)) return ArtMarkerType.artwork;
    if (normalized.contains('streetart') ||
        normalized.contains('street_art') ||
        normalized.contains('street-art') ||
        normalized.contains('street art')) {
      return ArtMarkerType.streetArt;
    }
    if (_matchesExhibitionType(normalized)) return ArtMarkerType.exhibition;
    if (normalized.contains('event')) return ArtMarkerType.event;
    if (normalized.contains('residency') ||
        normalized.contains('group') ||
        normalized.contains('dao')) {
      return ArtMarkerType.residency;
    }
    if (normalized.contains('drop') || normalized.contains('airdrop')) {
      return ArtMarkerType.drop;
    }
    if (normalized.contains('experience') ||
        _containsTypeToken(normalized, 'ar') ||
        _containsTypeToken(normalized, 'xr')) {
      return ArtMarkerType.experience;
    }
    if (normalized.contains('artwork')) return ArtMarkerType.artwork;
    if (normalized.contains('misc') || normalized.contains('other')) {
      return ArtMarkerType.other;
    }
    return null;
  }

  static bool _matchesExhibitionType(String value) {
    if (value.isEmpty) return false;
    final normalized = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized.contains('exhibition') ||
        normalized.contains('exhibitions') ||
        normalized.contains('razstava') ||
        normalized.contains('razstave') ||
        _containsTypeToken(normalized, 'show') ||
        normalized.contains('art show');
  }

  static double _parseDouble(dynamic value, double fallback) {
    if (value is num) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      if (parsed != null) return parsed;
    }
    return fallback;
  }

  static int _parseInt(dynamic value, int fallback) {
    if (value is num) return value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null) return parsed;
      final parsedDouble = double.tryParse(value);
      if (parsedDouble != null) return parsedDouble.toInt();
    }
    return fallback;
  }

  static bool _parseBool(dynamic value, bool fallback) {
    if (value is bool) return value;
    if (value is String) {
      final normalized = value.toLowerCase();
      if (normalized == 'true') return true;
      if (normalized == 'false') return false;
    }
    return fallback;
  }

  static Map<String, double> _normalizeRotation(dynamic raw) {
    if (raw is Map) {
      return {
        'x': _parseDouble(raw['x'], 0),
        'y': _parseDouble(raw['y'], 0),
        'z': _parseDouble(raw['z'], 0),
      };
    }
    return const {'x': 0, 'y': 0, 'z': 0};
  }

  /// Canonical linked-subject metadata keys, in camel/snake pairs.
  ///
  /// Transports disagree about where these live: `/api/art-markers` nests them
  /// under `metadata`, OrbitDB documents and some seed/import payloads put them
  /// at the top level, and older payloads nest them one level deeper under
  /// `metadata.metadata` / `metadata.meta`. Normalizing all three shapes into
  /// one place at parse time is what keeps every consumer (quick card, linked
  /// subject hydration, More info routing) reading the same identity.
  static const List<List<String>> _subjectFieldAliases = <List<String>>[
    <String>['subjectType', 'subject_type'],
    <String>['subjectId', 'subject_id'],
    <String>['subjectTitle', 'subject_title'],
    <String>['subjectSubtitle', 'subject_subtitle'],
    <String>['subjectCategory', 'subject_category'],
    <String>['subjectLabel', 'subject_label'],
    <String>['exhibitionId', 'exhibition_id'],
    <String>['exhibitionTitle', 'exhibition_title'],
    <String>['eventId', 'event_id'],
    <String>['eventTitle', 'event_title'],
  ];

  static Map<String, dynamic>? _normalizeMetadata(
    dynamic raw, {
    Map<String, dynamic>? topLevel,
  }) {
    Map<String, dynamic>? metadata;
    if (raw is Map<String, dynamic>) {
      metadata = Map<String, dynamic>.from(raw);
    } else if (raw is Map) {
      metadata = raw.map((key, value) => MapEntry(key.toString(), value));
    }

    if (topLevel == null) return metadata;

    // Promote top-level subject declarations so `subjectType`/`subjectId`/... are
    // readable through the marker getters regardless of transport shape. Nested
    // values already win via [_metadataString]; an existing metadata entry is
    // never overwritten.
    for (final aliases in _subjectFieldAliases) {
      final promoted = _firstStringFromMap(topLevel, aliases);
      if (promoted == null) continue;
      final existing = _readSubjectField(metadata, aliases);
      if (existing != null) continue;
      metadata ??= <String, dynamic>{};
      metadata[aliases.first] = promoted;
    }

    return metadata;
  }

  /// Reads one subject field from [map], falling back to a single nested
  /// `metadata`/`meta` map.
  static String? _readSubjectField(
    Map<String, dynamic>? map,
    List<String> keys,
  ) {
    if (map == null) return null;
    final direct = _firstStringFromMap(map, keys);
    if (direct != null) return direct;
    final nested = map['metadata'] ?? map['meta'];
    if (nested is Map) {
      return _firstStringFromMap(
        nested.map((key, value) => MapEntry(key.toString(), value)),
        keys,
      );
    }
    return null;
  }

  static String? _firstStringFromMap(
    Map<String, dynamic>? map,
    List<String> keys,
  ) {
    if (map == null) return null;
    for (final key in keys) {
      final raw = map[key];
      final value = raw?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  static String? _ownerWalletAddressFromMap(
    Map<String, dynamic> map,
    Map<String, dynamic>? metadata,
  ) {
    return _firstStringFromMap(map, const <String>[
          'ownerWalletAddress',
          'owner_wallet_address',
          'ownerWallet',
          'owner_wallet',
        ]) ??
        _firstStringFromMap(metadata, const <String>[
          'ownerWalletAddress',
          'owner_wallet_address',
          'ownerWallet',
          'owner_wallet',
        ]);
  }

  ExhibitionSummaryDto? get primaryExhibitionSummary {
    if (exhibitionSummaries.isEmpty) return null;
    return exhibitionSummaries.first;
  }

  static bool _containsTypeToken(String value, String token) {
    if (value.isEmpty || token.isEmpty) return false;
    final pattern = RegExp('(^|[^a-z0-9])$token([^a-z0-9]|\$)');
    return pattern.hasMatch(value);
  }

  String? _metadataString(List<String> keys) {
    String? readFromMap(Map<String, dynamic>? map) {
      if (map == null) return null;
      for (final key in keys) {
        final raw = map[key];
        if (raw == null) continue;
        final value = raw.toString().trim();
        if (value.isNotEmpty) return value;
      }
      return null;
    }

    final direct = readFromMap(metadata);
    if (direct != null) return direct;

    final nested = metadata?['metadata'] ?? metadata?['meta'];
    if (nested is Map) {
      return readFromMap(Map<String, dynamic>.from(nested));
    }
    return null;
  }

  /// Read-only correction for legacy imports. A specific published category,
  /// a review hold or a different identity always wins over the snapshot.
  String? get publicWorkMedium => classifyPublicWorkMedium(
        type: type,
        category: category,
        subjectCategory: subjectCategory,
        metadata: metadata,
      );

  /// Transport type is still used for claims and permissions. Every visual
  /// layer, including the filter and the small overview diamond, uses this.
  ArtMarkerType get displayType => switch (publicWorkMedium) {
        'sculpture' || 'painting' => ArtMarkerType.artwork,
        'mural' => ArtMarkerType.streetArt,
        _ => switch (workKind) {
            // Public art without a known medium is drawn as an artwork, so its
            // card, filter and group say the same.
            'artwork' => ArtMarkerType.artwork,
            'streetArt' => ArtMarkerType.streetArt,
            _ => type,
          },
      };

  /// What a work is, read from its typed fields in this order; never from a
  /// title, biography or photo. Other records answer with their own type.
  String get workKind {
    if (type != ArtMarkerType.artwork && type != ArtMarkerType.streetArt) {
      return type.name;
    }
    final source = metadata?['sourceCategory'] ?? metadata?['source_category'];
    final medium = workMediumOf([subjectCategory ?? '']) ??
        workMediumOf([if (source is String) source]) ??
        workMediumOf([category]) ??
        workMediumOf(tags);
    if (medium == null &&
        source is String &&
        const {'street art', 'streetart'}.contains(normalWorkWord(source))) {
      return ArtMarkerType.streetArt.name;
    }
    if (medium == null &&
        [
          subjectCategory,
          if (source is String) source,
          category,
          ...tags,
        ].any(isGenericPublicArt)) {
      return ArtMarkerType.artwork.name;
    }
    return medium == null || medium.isEmpty ? type.name : medium;
  }

  static final _notWord = RegExp(r'[^a-z0-9]+');
  static final _accents = RegExp(r'[\u0300-\u036f]');

  static String normalWorkWord(String value) => value
      .toLowerCase()
      .replaceAll(_accents, '')
      .replaceAll('š', 's')
      .replaceAll('č', 'c')
      .replaceAll('ž', 'z')
      .replaceAll(_notWord, ' ')
      .trim();

  /// The one medium these words name, an empty text when they disagree, null
  /// when none of them is a medium.
  static String? workMediumOf(Iterable<String> values) {
    final hits = values
        .map((value) => markerWorkKinds[normalWorkWord(value)])
        .whereType<String>()
        .toSet();
    if (hits.isEmpty) return null;
    return hits.length == 1 ? hits.single : '';
  }

  static bool isSculptureCategory(String? value) =>
      markerWorkKinds[value?.trim().toLowerCase()] == 'sculpture';

  static bool hasPublicWorkReview(Map<String, dynamic>? metadata) =>
      metadata?['mediumClassification'] != null ||
      metadata?['curatorialRelevance'] != null;

  /// Applies the existing conservative imported-medium classifier to an
  /// artwork record as well as a map marker. Authored categories and review
  /// metadata remain authoritative; callers should not infer from names.
  static String? classifyPublicWorkMedium({
    required ArtMarkerType type,
    required String category,
    String? subjectCategory,
    Map<String, dynamic>? metadata,
  }) {
    if (type != ArtMarkerType.streetArt && type != ArtMarkerType.artwork) {
      return null;
    }
    final m = metadata;
    if (m == null) return null;
    final sourceCategory = m['sourceCategory']?.toString();
    bool generic(String? s) =>
        isGenericPublicArt(s) ||
        const {
          '',
          'artwork',
          'general',
          'street art',
          'streetart',
          'street_art',
        }.contains(s?.trim().toLowerCase() ?? '');
    final id = m['sourceId'];
    // OSM and Wikidata also publish explicit media. Keep these out of the
    // generic lookup, and never override a conflicting or reviewed category.
    if (isSculptureCategory(sourceCategory) &&
        (generic(category) || isSculptureCategory(category)) &&
        (generic(subjectCategory) || isSculptureCategory(subjectCategory)) &&
        !hasPublicWorkReview(m) &&
        (m['ingestionRunId']?.toString().trim() ?? '').isNotEmpty &&
        id is String &&
        id.trim().isNotEmpty &&
        const {'openstreetmap', 'wikidata'}
            .contains(m['source']?.toString().toLowerCase())) {
      return 'sculpture';
    }
    if (!isGenericPublicArt(sourceCategory) ||
        !generic(category) ||
        !generic(subjectCategory)) {
      return null;
    }
    if (m['source']?.toString().toLowerCase() != 'wikidata' ||
        id is! String ||
        !id.startsWith('Q') ||
        m['wikidataId'] != id ||
        m['sourceUrl'] != 'https://www.wikidata.org/wiki/$id' ||
        (m['ingestionRunId']?.toString().trim() ?? '').isEmpty ||
        hasPublicWorkReview(m)) {
      return 'public_art';
    }
    final q = int.tryParse(id.substring(1));
    if (q != null && id == 'Q$q') {
      for (final entry in publicWorkMedia.entries) {
        if (entry.value.contains(q)) return entry.key;
      }
    }
    return 'public_art';
  }

  String? get subjectType {
    final value = _metadataString(const ['subjectType', 'subject_type']);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  String? get subjectId {
    final value = _metadataString(const ['subjectId', 'subject_id']);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  String? get subjectTitle {
    final value = _metadataString(const ['subjectTitle', 'subject_title']);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  /// First safe raw cover reference in the shared artwork/marker cover chain
  /// (see `ArtworkMediaResolver.resolveCover`), nested `metadata`/`meta` bags
  /// included. An unsafe entry is skipped so the next one can still show.
  /// Callers resolve it for display.
  String? get coverImageUrl => MediaUrlResolver.firstSafeRef(
        ArtworkMediaResolver.coverRefsFromMetadata(metadata),
      );

  /// Artwork artist attribution (e.g. muralist, sculptor, architect).
  String? get artistName =>
      _metadataString(const ['artistName', 'artist_name', 'artist']);

  /// Photographer / author of the displayed image.
  String? get imageAuthor =>
      plainCredit(_metadataString(const ['imageAuthor', 'image_author']));

  /// Licence of the displayed image (e.g. "CC BY-SA 4.0").
  String? get imageLicense =>
      _metadataString(const ['imageLicense', 'image_license']);

  /// Display-ready attribution line for the displayed image.
  String? get imageAttribution => plainCredit(_metadataString(const [
        'imageAttribution',
        'image_attribution',
        'coverImageAttribution',
        'cover_image_attribution',
      ]));

  /// Source page of the displayed image (e.g. Wikimedia Commons file page).
  String? get imageSourceUrl =>
      _metadataString(const ['imageSourceUrl', 'image_source_url']);

  /// Data-source attribution (e.g. "© OpenStreetMap contributors").
  String? get sourceAttribution => plainCredit(
      _metadataString(const ['sourceAttribution', 'source_attribution']));

  /// Optional secondary line supplied by the marker payload.
  String? get subjectSubtitle =>
      _metadataString(const ['subjectSubtitle', 'subject_subtitle']);

  /// Category/type label for the linked subject (event type, exhibition kind).
  String? get subjectCategory => _metadataString(const [
        'subjectCategory',
        'subject_category',
        'subjectLabel',
        'subject_label',
      ]);

  /// Human-readable venue/place for the marker or its linked subject.
  String? get locationName => _metadataString(const [
        'locationName',
        'location_name',
        'venueName',
        'venue_name',
        'venue',
        'address',
        'city',
      ]);

  /// Start of the linked subject's schedule, when the marker carries one.
  DateTime? get subjectStartsAt => _metadataDate(const [
        'startsAt',
        'starts_at',
        'startDate',
        'start_date',
        'eventStartsAt',
        'event_starts_at',
      ]);

  /// End of the linked subject's schedule, when the marker carries one.
  DateTime? get subjectEndsAt => _metadataDate(const [
        'endsAt',
        'ends_at',
        'endDate',
        'end_date',
        'eventEndsAt',
        'event_ends_at',
      ]);

  DateTime? _metadataDate(List<String> keys) {
    final raw = _metadataString(keys);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  bool get isCommunityMarker {
    dynamic readRaw(Map<String, dynamic>? map) {
      if (map == null) return null;
      if (map.containsKey('isCommunity')) return map['isCommunity'];
      if (map.containsKey('is_community')) return map['is_community'];
      if (map.containsKey('community')) return map['community'];
      return null;
    }

    bool parse(dynamic raw) {
      if (raw is bool) return raw;
      if (raw is num) return raw != 0;
      if (raw is String) {
        final normalized = raw.trim().toLowerCase();
        return normalized == 'true' ||
            normalized == '1' ||
            normalized == 'yes' ||
            normalized == 'community';
      }
      return false;
    }

    final directRaw = readRaw(metadata);
    if (directRaw != null) return parse(directRaw);

    final nested = metadata?['metadata'] ?? metadata?['meta'];
    if (nested is Map) {
      final nestedRaw = readRaw(Map<String, dynamic>.from(nested));
      if (nestedRaw != null) return parse(nestedRaw);
    }

    return false;
  }

  ExhibitionSummaryDto? get resolvedExhibitionSummary {
    final primary = primaryExhibitionSummary;
    if (primary != null && primary.id.trim().isNotEmpty) return primary;

    final subjectTypeValue = subjectType?.toLowerCase();
    final explicitExhibitionId =
        _metadataString(const ['exhibitionId', 'exhibition_id']);
    final allowFallback = subjectTypeValue == null || subjectTypeValue.isEmpty;
    final isExhibition =
        (subjectTypeValue != null && subjectTypeValue.contains('exhibition')) ||
            (allowFallback &&
                explicitExhibitionId != null &&
                explicitExhibitionId.isNotEmpty);
    if (!isExhibition) return null;

    final resolvedId =
        (subjectTypeValue != null && subjectTypeValue.contains('exhibition'))
            ? (subjectId ?? explicitExhibitionId)
            : explicitExhibitionId;
    if (resolvedId == null || resolvedId.isEmpty) return null;

    final title = subjectTitle ??
        _metadataString(const ['exhibitionTitle', 'exhibition_title']);
    return ExhibitionSummaryDto(
      id: resolvedId,
      title: (title != null && title.isNotEmpty) ? title : null,
    );
  }

  bool get isExhibitionSubject {
    final normalized = subjectType?.toLowerCase();
    return normalized != null && normalized.contains('exhibition');
  }

  /// True when the marker explicitly declares an event (and not an exhibition)
  /// as its linked subject.
  bool get isEventSubject {
    final normalized = subjectType?.toLowerCase();
    if (normalized == null) return false;
    if (normalized.contains('exhibition')) return false;
    return normalized.contains('event');
  }

  bool get isExhibitionMarker {
    if (isExhibitionSubject) return true;
    // A declared event subject must never be treated as an exhibition, even
    // when the transport `markerType` says otherwise.
    if (isEventSubject) return false;
    if (type == ArtMarkerType.exhibition) return true;
    final resolved = resolvedExhibitionSummary;
    if (resolved == null || resolved.id.trim().isEmpty) return false;
    return artworkId == null || artworkId!.isEmpty;
  }

  bool get isPromoted => promotion.isPromoted;
}

/// Lightweight summary for exhibition linkage on markers.
///
/// This is intentionally small to avoid coupling map marker payloads to the
/// full Exhibition model.
class ExhibitionSummaryDto {
  final String id;
  final String? title;

  const ExhibitionSummaryDto({
    required this.id,
    this.title,
  });

  factory ExhibitionSummaryDto.fromJson(Map<String, dynamic> json) {
    return ExhibitionSummaryDto(
      id: (json['id'] ?? json['exhibitionId'] ?? json['exhibition_id'] ?? '')
          .toString(),
      title: (json['title'] ?? json['name'] ?? json['label'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (title != null) 'title': title,
    };
  }
}

List<ExhibitionSummaryDto> _parseExhibitionSummaries(
  Map<String, dynamic> map,
  Map<String, dynamic>? normalizedMetadata,
) {
  dynamic raw = map['exhibitionSummaries'] ?? map['exhibition_summaries'];

  if (raw == null && normalizedMetadata != null) {
    raw = normalizedMetadata['exhibitionSummaries'] ??
        normalizedMetadata['exhibition_summaries'] ??
        normalizedMetadata['exhibitions'];
  }

  if (raw is List) {
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .map(ExhibitionSummaryDto.fromJson)
        .where((e) => e.id.trim().isNotEmpty)
        .toList(growable: false);
  }

  // Support single-object shape.
  if (raw is Map) {
    final dto = ExhibitionSummaryDto.fromJson(Map<String, dynamic>.from(raw));
    if (dto.id.trim().isEmpty) return const <ExhibitionSummaryDto>[];
    return <ExhibitionSummaryDto>[dto];
  }

  final subjectType = (normalizedMetadata?['subjectType'] ??
          normalizedMetadata?['subject_type'] ??
          map['subjectType'] ??
          map['subject_type'])
      ?.toString()
      .toLowerCase();
  if (subjectType != null && subjectType.contains('exhibition')) {
    final subjectId = (normalizedMetadata?['subjectId'] ??
            normalizedMetadata?['subject_id'] ??
            map['subjectId'] ??
            map['subject_id'])
        ?.toString()
        .trim();
    if (subjectId != null && subjectId.isNotEmpty) {
      final subjectTitle = (normalizedMetadata?['subjectTitle'] ??
              normalizedMetadata?['subject_title'] ??
              map['subjectTitle'] ??
              map['subject_title'])
          ?.toString()
          .trim();
      return <ExhibitionSummaryDto>[
        ExhibitionSummaryDto(
          id: subjectId,
          title: subjectTitle != null && subjectTitle.isNotEmpty
              ? subjectTitle
              : null,
        ),
      ];
    }
  }

  return const <ExhibitionSummaryDto>[];
}
