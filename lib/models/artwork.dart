import 'package:art_kubus/utils/plain_credit.dart';
import 'package:latlong2/latlong.dart';

import '../utils/map_coordinate_rules.dart';
import 'promotion.dart';

enum ArtworkStatus { undiscovered, discovered, favorite }

enum ArtworkPoapMode { none, existingPoap, kubusPoap }

extension ArtworkPoapModeApi on ArtworkPoapMode {
  String get apiValue {
    switch (this) {
      case ArtworkPoapMode.none:
        return 'NONE';
      case ArtworkPoapMode.existingPoap:
        return 'EXISTING_POAP';
      case ArtworkPoapMode.kubusPoap:
        return 'KUBUS_POAP';
    }
  }

  static ArtworkPoapMode fromApiValue(String? value) {
    final normalized = (value ?? '').trim().toUpperCase();
    switch (normalized) {
      case 'KUBUS_POAP':
        return ArtworkPoapMode.kubusPoap;
      case 'EXISTING_POAP':
        return ArtworkPoapMode.existingPoap;
      case 'NONE':
      case '':
      default:
        return ArtworkPoapMode.none;
    }
  }
}

enum ArtworkArStatus { none, draft, ready, error }

extension ArtworkArStatusApi on ArtworkArStatus {
  String get apiValue {
    switch (this) {
      case ArtworkArStatus.none:
        return 'NONE';
      case ArtworkArStatus.draft:
        return 'DRAFT';
      case ArtworkArStatus.ready:
        return 'READY';
      case ArtworkArStatus.error:
        return 'ERROR';
    }
  }

  static ArtworkArStatus fromApiValue(String? value) {
    final normalized = (value ?? '').trim().toUpperCase();
    switch (normalized) {
      case 'READY':
        return ArtworkArStatus.ready;
      case 'DRAFT':
        return ArtworkArStatus.draft;
      case 'ERROR':
        return ArtworkArStatus.error;
      case 'NONE':
      case '':
      default:
        return ArtworkArStatus.none;
    }
  }
}

/// The public profile an artwork is explicitly attributed to as its author.
///
/// This is neither the uploader (`creator_id`) nor the free-text artist name:
/// the backend only emits it when an explicit, non-rejected author attribution
/// exists for an active, public profile. It is never derived from a wallet.
class ArtworkAuthorProfile {
  const ArtworkAuthorProfile({
    required this.profileId,
    required this.username,
    required this.displayName,
  });

  final String profileId;
  final String username;
  final String displayName;

  /// Tolerant parse: anything that is not a map with a usable profile id and
  /// at least one visible name yields null (no link, text-only byline).
  static ArtworkAuthorProfile? tryParse(Object? raw) {
    if (raw is! Map) return null;
    String read(List<String> keys) {
      for (final key in keys) {
        final value = raw[key];
        if (value == null || value is Map || value is List) continue;
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
      return '';
    }

    final profileId = read(const ['profileId', 'profile_id', 'id']);
    final username = read(const ['username']);
    final displayName = read(const ['displayName', 'display_name']);
    if (profileId.isEmpty) return null;
    if (username.isEmpty && displayName.isEmpty) return null;
    return ArtworkAuthorProfile(
      profileId: profileId,
      username: username,
      displayName: displayName,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'profileId': profileId,
        'username': username,
        'displayName': displayName,
      };

  ArtworkAuthorProfile copyWith({
    String? profileId,
    String? username,
    String? displayName,
  }) {
    return ArtworkAuthorProfile(
      profileId: profileId ?? this.profileId,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ArtworkAuthorProfile &&
      other.profileId == profileId &&
      other.username == username &&
      other.displayName == displayName;

  @override
  int get hashCode => Object.hash(profileId, username, displayName);
}

/// Authenticated, request-time routes for artwork bytes that are not public.
/// These values are never serialized to local artwork storage.
class ArtworkMediaPreviewDescriptor {
  const ArtworkMediaPreviewDescriptor({
    required this.auth,
    required this.cover,
    required this.gallery,
    required this.poap,
  });

  final String auth;
  final String? cover;
  final List<String?> gallery;
  final String? poap;

  String? pathFor(String slot) {
    switch (slot) {
      case 'cover':
        return cover;
      case 'poap':
        return poap;
      default:
        final match = RegExp(r'^gallery-(\d{1,2})$').firstMatch(slot);
        if (match == null) return null;
        final index = int.tryParse(match.group(1) ?? '');
        if (index == null || index >= gallery.length) return null;
        return gallery[index];
    }
  }

  static ArtworkMediaPreviewDescriptor? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final galleryRaw = raw['gallery'];
    final gallery = galleryRaw is List
        ? galleryRaw
            .map(
              (value) => value is String && value.trim().isNotEmpty
                  ? value.trim()
                  : null,
            )
            .toList(growable: false)
        : const <String?>[];
    String? readPath(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    return ArtworkMediaPreviewDescriptor(
      auth: raw['auth']?.toString() ?? '',
      cover: readPath(raw['cover']),
      gallery: gallery,
      poap: readPath(raw['poap']),
    );
  }
}

class Artwork {
  /// Newest first, works with an unknown date last. Equal dates go by id, so
  /// that a list keeps its order when it is read again.
  static int compareNewestFirst(Artwork a, Artwork b) {
    if (a.hasCreatedAt != b.hasCreatedAt) return a.hasCreatedAt ? -1 : 1;
    final byDate = a.hasCreatedAt ? b.createdAt.compareTo(a.createdAt) : 0;
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  }

  final String id;
  final String? walletAddress;
  final String title;
  final String artist;

  /// Explicit attributed author profile, when the backend provides one.
  final ArtworkAuthorProfile? authorProfile;
  final String description;
  final String? imageUrl;
  final List<String> galleryUrls;
  final List<Map<String, dynamic>> galleryMeta;
  final LatLng position;
  final ArtworkStatus status;
  final bool isPublic;
  final bool isActive;
  final String? editorialState;

  /// Runtime-only permission from a current-media response. It is excluded
  /// from snapshots because a hold or restriction can change between reads.
  final bool? currentPublicMediaAllowed;

  /// Runtime-only ownership answer from the signed-in current-media response.
  /// It is never stored in a public artwork row or snapshot.
  final bool? viewerIsOwner;
  final bool isForSale;
  final double? price;
  final String? currency;
  final bool isNft;
  final String? nftMintAddress;
  final String? nftMetadataUri;
  final bool arEnabled;
  final int spatialCaptureCount;

  /// Legacy API transport value retained for compatibility only.
  ///
  /// This is not a cultural-entity price, bounty, or contribution score and
  /// must not be shown in ordinary artwork or map presentation.
  @Deprecated('Legacy artwork transport field; do not present as a reward.')
  final int rewards;

  /// Older sorting callers require a non-null date. Detail uses only a supplied date.
  final bool hasCreatedAt;
  final DateTime createdAt;
  final DateTime? updatedAt;
  DateTime? get mediaVersionDate =>
      updatedAt ?? (hasCreatedAt ? createdAt : null);

  /// The year of the work, only where the record states one; [createdAt] is
  /// the day the record was added.
  String? get recordedYear {
    for (final key in const ['year', 'creationYear', 'creation_year']) {
      final value = metadata?[key]?.toString().trim() ?? '';
      if (RegExp(r'^\d{4}$').hasMatch(value)) return value;
    }
    return null;
  }

  final DateTime? discoveredAt;
  final String? discoveryUserId;

  // AR-specific fields
  final String? arMarkerId; // Reference to ArtMarker
  final String? arConfigId; // Reference to AR config (printable marker / setup)
  final ArtworkArStatus arStatus;
  final String? model3DCID; // IPFS CID for 3D model
  final String? model3DURL; // HTTP URL for 3D model
  final double? arScale; // Scale for AR display
  final Map<String, double>? arRotation; // AR rotation {x, y, z}
  final bool? arEnableAnimation;
  final String? arAnimationName;

  // POAP (attendance) configuration
  final ArtworkPoapMode poapMode;
  final bool poapEnabled;
  final String? poapEventId;
  final String? poapClaimUrl;
  final DateTime? poapValidFrom;
  final DateTime? poapValidTo;
  final int? poapRewardAmount;
  final String? poapTitle;
  final String? poapDescription;
  final String? poapImageUrl;

  // Social metrics
  final int? reportedLikesCount;
  int get likesCount => reportedLikesCount ?? 0;
  final int? reportedCommentsCount;
  int get commentsCount => reportedCommentsCount ?? 0;
  final int? reportedViewsCount;
  int get viewsCount => reportedViewsCount ?? 0;
  final int? reportedDiscoveryCount;
  int get discoveryCount => reportedDiscoveryCount ?? 0;
  final bool isLikedByCurrentUser;
  final bool isFavoriteByCurrentUser;

  // Additional metadata
  final List<String> tags;
  final String category;
  final double? averageRating;
  final int? reportedRatingsCount;
  int get ratingsCount => reportedRatingsCount ?? 0;
  final Map<String, dynamic>? metadata;
  final ArtworkMediaPreviewDescriptor? mediaPreview;
  final bool mediaPreviewProvided;
  final PromotionMetadata promotion;

  String? _metaString(String key) {
    final raw = metadata?[key];
    if (raw == null) return null;
    final value = raw.toString().trim();
    return value.isEmpty ? null : value;
  }

  /// Photographer / author of the displayed image (attribution).
  String? get imageAuthor => plainCredit(_metaString('imageAuthor'));

  /// Licence of the displayed image (e.g. "CC BY-SA 4.0").
  String? get imageLicense => _metaString('imageLicense');

  /// Display-ready attribution line for the displayed image.
  String? get imageAttribution => plainCredit(_metaString('imageAttribution'));

  /// Source page of the displayed image (e.g. Wikimedia Commons file page).
  String? get imageSourceUrl => _metaString('imageSourceUrl');

  const Artwork({
    required this.id,
    this.walletAddress,
    required this.title,
    required this.artist,
    this.authorProfile,
    required this.description,
    this.imageUrl,
    this.galleryUrls = const [],
    this.galleryMeta = const [],
    required this.position,
    this.status = ArtworkStatus.undiscovered,
    this.isPublic = true,
    this.isActive = true,
    this.editorialState,
    this.currentPublicMediaAllowed,
    this.viewerIsOwner,
    this.isForSale = false,
    this.price,
    this.currency,
    this.isNft = false,
    this.nftMintAddress,
    this.nftMetadataUri,
    this.arEnabled = false,
    this.spatialCaptureCount = 0,
    required this.rewards,
    required this.createdAt,
    this.hasCreatedAt = true,
    this.updatedAt,
    this.discoveredAt,
    this.discoveryUserId,
    this.arMarkerId,
    this.arConfigId,
    this.arStatus = ArtworkArStatus.none,
    this.model3DCID,
    this.model3DURL,
    this.arScale,
    this.arRotation,
    this.arEnableAnimation,
    this.arAnimationName,
    this.poapMode = ArtworkPoapMode.none,
    this.poapEnabled = false,
    this.poapEventId,
    this.poapClaimUrl,
    this.poapValidFrom,
    this.poapValidTo,
    this.poapRewardAmount,
    this.poapTitle,
    this.poapDescription,
    this.poapImageUrl,
    int? likesCount,
    int? commentsCount,
    int? viewsCount,
    int? discoveryCount,
    this.isLikedByCurrentUser = false,
    this.isFavoriteByCurrentUser = false,
    this.tags = const [],
    this.category = 'General',
    this.averageRating,
    int? ratingsCount,
    this.metadata,
    this.mediaPreview,
    this.mediaPreviewProvided = false,
    this.promotion = PromotionMetadata.none,
  })  : reportedLikesCount = likesCount,
        reportedViewsCount = viewsCount,
        reportedCommentsCount = commentsCount,
        reportedRatingsCount = ratingsCount,
        reportedDiscoveryCount = discoveryCount;

  /// Get distance from current position (in meters)
  double getDistanceFrom(LatLng currentPosition) {
    const distance = Distance();
    return distance.as(LengthUnit.Meter, currentPosition, position);
  }

  /// Check if artwork is nearby (within specified meters)
  bool isNearby(LatLng currentPosition, {double maxDistanceMeters = 50}) {
    return getDistanceFrom(currentPosition) <= maxDistanceMeters;
  }

  /// Whether the artwork has a meaningful location: finite, in range, and not
  /// the null-island default. The rule is shared with every navigation surface.
  bool get hasValidLocation => isValidMapCoordinate(position);

  /// Check if artwork is discovered
  bool get isDiscovered => status != ArtworkStatus.undiscovered;

  /// Check if artwork is favorite
  bool get isFavorite => status == ArtworkStatus.favorite;

  /// Whether URL-based public media is allowed by the known publication state.
  /// Missing state remains compatible with public-list documents; an unknown
  /// explicit state fails closed so a new moderation state cannot expose bytes.
  bool get canUsePublicMedia {
    if (currentPublicMediaAllowed == false) return false;
    if (!isPublic || !isActive) return false;
    final state = editorialState?.trim().toLowerCase();
    if (state == null || state.isEmpty) return true;
    return const {'unreviewed', 'needs_review', 'approved'}.contains(state);
  }

  /// Backward-compatible legacy alias. Do not use in presentation.
  @Deprecated('Legacy artwork reward alias; do not present as artwork value.')
  int get actualRewards => rewards;

  /// Convert to Map for storage/API
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'walletAddress': walletAddress,
      'title': title,
      'artist': artist,
      if (authorProfile != null) 'authorProfile': authorProfile!.toMap(),
      'description': description,
      'imageUrl': imageUrl,
      'galleryUrls': galleryUrls,
      'galleryMeta': galleryMeta,
      'latitude': position.latitude,
      'longitude': position.longitude,
      'status': status.name,
      'isPublic': isPublic,
      'isActive': isActive,
      if (editorialState != null) 'editorialState': editorialState,
      'isForSale': isForSale,
      'price': price,
      'currency': currency,
      'isNft': isNft,
      'nftMintAddress': nftMintAddress,
      'nftMetadataUri': nftMetadataUri,
      'arEnabled': arEnabled,
      'spatialCaptureCount': spatialCaptureCount,
      'rewards': rewards,
      if (hasCreatedAt) 'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'discoveredAt': discoveredAt?.toIso8601String(),
      'discoveryUserId': discoveryUserId,
      'arMarkerId': arMarkerId,
      'arConfigId': arConfigId,
      'arStatus': arStatus.apiValue,
      'model3DCID': model3DCID,
      'model3DURL': model3DURL,
      'arScale': arScale,
      'arRotation': arRotation,
      'arEnableAnimation': arEnableAnimation,
      'arAnimationName': arAnimationName,
      'poapMode': poapMode.apiValue,
      'poapEnabled': poapEnabled,
      'poapEventId': poapEventId,
      'poapClaimUrl': poapClaimUrl,
      'poapValidFrom': poapValidFrom?.toIso8601String(),
      'poapValidTo': poapValidTo?.toIso8601String(),
      'poapRewardAmount': poapRewardAmount,
      'poapTitle': poapTitle,
      'poapDescription': poapDescription,
      'poapImageUrl': poapImageUrl,
      if (reportedLikesCount != null) 'likesCount': reportedLikesCount,
      if (reportedCommentsCount != null) 'commentsCount': reportedCommentsCount,
      if (reportedViewsCount != null) 'viewsCount': reportedViewsCount,
      if (reportedDiscoveryCount != null)
        'discoveryCount': reportedDiscoveryCount,
      'isLikedByCurrentUser': isLikedByCurrentUser,
      'isFavoriteByCurrentUser': isFavoriteByCurrentUser,
      'tags': tags,
      'category': category,
      'averageRating': averageRating,
      if (reportedRatingsCount != null) 'ratingsCount': reportedRatingsCount,
      'metadata': metadata,
      'promotion': promotion.toJson(),
    };
  }

  /// Create from Map (from storage/API)
  factory Artwork.fromMap(Map<String, dynamic> map) {
    final nft = map['nft'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(map['nft'] as Map<String, dynamic>)
        : (map['nft'] is Map
            ? Map<String, dynamic>.from(map['nft'] as Map)
            : null);
    final date = DateTime.tryParse(map['createdAt']?.toString() ?? '');
    return Artwork(
      id: map['id'] ?? '',
      walletAddress:
          map['walletAddress']?.toString() ?? map['wallet_address']?.toString(),
      title: map['title'] ?? '',
      artist: map['artist'] ?? '',
      authorProfile: ArtworkAuthorProfile.tryParse(map['authorProfile']),
      description: map['description'] ?? '',
      imageUrl: map['imageUrl'],
      position: LatLng(
        map['latitude']?.toDouble() ?? 0.0,
        map['longitude']?.toDouble() ?? 0.0,
      ),
      status: ArtworkStatus.values.firstWhere(
        (e) => e.name == map['status'],
        orElse: () => ArtworkStatus.undiscovered,
      ),
      isPublic: map['isPublic'] ?? map['is_public'] ?? true,
      isActive: map['isActive'] ?? map['is_active'] ?? true,
      editorialState: map['editorialState']?.toString() ??
          map['editorial_state']?.toString(),
      isForSale: map['isForSale'] ?? map['is_for_sale'] ?? false,
      price: map['price'] is num
          ? (map['price'] as num).toDouble()
          : double.tryParse('${map['price'] ?? ''}'),
      currency: map['currency']?.toString(),
      isNft: map['isNft'] == true || map['is_nft'] == true || nft != null,
      nftMintAddress: map['nftMintAddress']?.toString() ??
          map['nft_mint_address']?.toString() ??
          nft?['mintAddress']?.toString() ??
          nft?['mint_address']?.toString(),
      nftMetadataUri: map['nftMetadataUri']?.toString() ??
          map['nft_metadata_uri']?.toString() ??
          nft?['metadataUri']?.toString() ??
          nft?['metadata_uri']?.toString() ??
          nft?['uri']?.toString(),
      arEnabled: map['arEnabled'] ?? false,
      spatialCaptureCount: int.tryParse(
            (map['spatialCaptureCount'] ?? map['spatial_capture_count'] ?? 0)
                .toString(),
          ) ??
          0,
      rewards: map['rewards']?.toInt() ?? 0,
      createdAt: date ?? DateTime.now(),
      hasCreatedAt: date != null,
      updatedAt:
          map['updatedAt'] != null ? DateTime.tryParse(map['updatedAt']) : null,
      discoveredAt: map['discoveredAt'] != null
          ? DateTime.tryParse(map['discoveredAt'])
          : null,
      discoveryUserId: map['discoveryUserId'],
      arMarkerId: map['arMarkerId'],
      arConfigId: map['arConfigId'],
      arStatus: ArtworkArStatusApi.fromApiValue(map['arStatus']?.toString()),
      model3DCID: map['model3DCID'],
      model3DURL: map['model3DURL'],
      arScale: map['arScale']?.toDouble(),
      arRotation: map['arRotation'] != null
          ? Map<String, double>.from(map['arRotation'])
          : null,
      arEnableAnimation: map['arEnableAnimation'],
      arAnimationName: map['arAnimationName'],
      galleryUrls: List<String>.from(map['galleryUrls'] ?? []),
      galleryMeta: map['galleryMeta'] is List
          ? (map['galleryMeta'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const [],
      poapMode: ArtworkPoapModeApi.fromApiValue(map['poapMode']?.toString()),
      poapEnabled: map['poapEnabled'] == true,
      poapEventId: map['poapEventId']?.toString(),
      poapClaimUrl: map['poapClaimUrl']?.toString(),
      poapValidFrom: map['poapValidFrom'] != null
          ? DateTime.tryParse(map['poapValidFrom'].toString())
          : null,
      poapValidTo: map['poapValidTo'] != null
          ? DateTime.tryParse(map['poapValidTo'].toString())
          : null,
      poapRewardAmount: map['poapRewardAmount'] is num
          ? (map['poapRewardAmount'] as num).toInt()
          : int.tryParse(map['poapRewardAmount']?.toString() ?? ''),
      poapTitle: map['poapTitle']?.toString(),
      poapDescription: map['poapDescription']?.toString(),
      poapImageUrl: map['poapImageUrl']?.toString(),
      likesCount: map['likesCount']?.toInt(),
      commentsCount: map['commentsCount']?.toInt(),
      viewsCount: map['viewsCount']?.toInt(),
      discoveryCount: map['discoveryCount']?.toInt(),
      isLikedByCurrentUser: map['isLikedByCurrentUser'] ?? false,
      isFavoriteByCurrentUser: map['isFavoriteByCurrentUser'] ?? false,
      tags: List<String>.from(map['tags'] ?? []),
      category: map['category'] ?? 'General',
      averageRating: map['averageRating']?.toDouble(),
      ratingsCount: map['ratingsCount']?.toInt(),
      metadata: map['metadata'],
      promotion: PromotionMetadata.readFrom(
        map,
        fallbackMaps: <Map<String, dynamic>?>[
          map['metadata'] is Map<String, dynamic>
              ? map['metadata'] as Map<String, dynamic>
              : (map['metadata'] is Map
                  ? Map<String, dynamic>.from(map['metadata'] as Map)
                  : null),
        ],
      ),
    );
  }

  /// Create a copy with updated fields
  Artwork copyWith({
    String? id,
    String? walletAddress,
    String? title,
    String? artist,
    ArtworkAuthorProfile? authorProfile,
    String? description,
    String? imageUrl,
    List<String>? galleryUrls,
    List<Map<String, dynamic>>? galleryMeta,
    LatLng? position,
    ArtworkStatus? status,
    bool? isPublic,
    bool? isActive,
    String? editorialState,
    bool? currentPublicMediaAllowed,
    bool? viewerIsOwner,
    bool? isForSale,
    double? price,
    String? currency,
    bool? isNft,
    String? nftMintAddress,
    String? nftMetadataUri,
    bool? arEnabled,
    int? spatialCaptureCount,
    int? rewards,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? discoveredAt,
    String? discoveryUserId,
    String? arMarkerId,
    String? arConfigId,
    ArtworkArStatus? arStatus,
    String? model3DCID,
    String? model3DURL,
    double? arScale,
    Map<String, double>? arRotation,
    bool? arEnableAnimation,
    String? arAnimationName,
    ArtworkPoapMode? poapMode,
    bool? poapEnabled,
    String? poapEventId,
    String? poapClaimUrl,
    DateTime? poapValidFrom,
    DateTime? poapValidTo,
    int? poapRewardAmount,
    String? poapTitle,
    String? poapDescription,
    String? poapImageUrl,
    int? likesCount,
    int? commentsCount,
    int? viewsCount,
    int? discoveryCount,
    bool? isLikedByCurrentUser,
    bool? isFavoriteByCurrentUser,
    List<String>? tags,
    String? category,
    double? averageRating,
    int? ratingsCount,
    Map<String, dynamic>? metadata,
    ArtworkMediaPreviewDescriptor? mediaPreview,
    bool? mediaPreviewProvided,
    PromotionMetadata? promotion,
    // `copyWith` keeps the old value for a null argument; these flags are the
    // explicit clear flags are the only way to clear nullable fields.
    bool clearPrice = false,
    bool clearArScale = false,
    bool clearImageUrl = false,
    bool clearModel3DURL = false,
    bool clearPoapImageUrl = false,
    bool clearMediaPreview = false,
    bool clearViewerIsOwner = false,
    bool clearDiscoveredAt = false,
    bool clearDiscoveryUserId = false,
    bool clearAuthorProfile = false,
  }) {
    // An explicit descriptor-presence value wins over clearing the value.
    // Account-switch tombstones clear the descriptor but set this to true so
    // private-preview code cannot fetch another session's detail as fallback.
    final resolvedMediaPreviewProvided = mediaPreviewProvided ??
        (clearMediaPreview ? false : this.mediaPreviewProvided);

    return Artwork(
      id: id ?? this.id,
      walletAddress: walletAddress ?? this.walletAddress,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      authorProfile:
          clearAuthorProfile ? null : (authorProfile ?? this.authorProfile),
      description: description ?? this.description,
      imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
      galleryUrls: galleryUrls ?? this.galleryUrls,
      galleryMeta: galleryMeta ?? this.galleryMeta,
      position: position ?? this.position,
      status: status ?? this.status,
      isPublic: isPublic ?? this.isPublic,
      isActive: isActive ?? this.isActive,
      editorialState: editorialState ?? this.editorialState,
      currentPublicMediaAllowed:
          currentPublicMediaAllowed ?? this.currentPublicMediaAllowed,
      viewerIsOwner:
          clearViewerIsOwner ? null : (viewerIsOwner ?? this.viewerIsOwner),
      isForSale: isForSale ?? this.isForSale,
      price: clearPrice ? null : (price ?? this.price),
      currency: currency ?? this.currency,
      isNft: isNft ?? this.isNft,
      nftMintAddress: nftMintAddress ?? this.nftMintAddress,
      nftMetadataUri: nftMetadataUri ?? this.nftMetadataUri,
      arEnabled: arEnabled ?? this.arEnabled,
      spatialCaptureCount: spatialCaptureCount ?? this.spatialCaptureCount,
      rewards: rewards ?? this.rewards,
      createdAt: createdAt ?? this.createdAt,
      hasCreatedAt: createdAt != null || hasCreatedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      discoveredAt:
          clearDiscoveredAt ? null : (discoveredAt ?? this.discoveredAt),
      discoveryUserId: clearDiscoveryUserId
          ? null
          : (discoveryUserId ?? this.discoveryUserId),
      arMarkerId: arMarkerId ?? this.arMarkerId,
      arConfigId: arConfigId ?? this.arConfigId,
      arStatus: arStatus ?? this.arStatus,
      model3DCID: model3DCID ?? this.model3DCID,
      model3DURL: clearModel3DURL ? null : (model3DURL ?? this.model3DURL),
      arScale: clearArScale ? null : (arScale ?? this.arScale),
      arRotation: arRotation ?? this.arRotation,
      arEnableAnimation: arEnableAnimation ?? this.arEnableAnimation,
      arAnimationName: arAnimationName ?? this.arAnimationName,
      poapMode: poapMode ?? this.poapMode,
      poapEnabled: poapEnabled ?? this.poapEnabled,
      poapEventId: poapEventId ?? this.poapEventId,
      poapClaimUrl: poapClaimUrl ?? this.poapClaimUrl,
      poapValidFrom: poapValidFrom ?? this.poapValidFrom,
      poapValidTo: poapValidTo ?? this.poapValidTo,
      poapRewardAmount: poapRewardAmount ?? this.poapRewardAmount,
      poapTitle: poapTitle ?? this.poapTitle,
      poapDescription: poapDescription ?? this.poapDescription,
      poapImageUrl:
          clearPoapImageUrl ? null : (poapImageUrl ?? this.poapImageUrl),
      likesCount: likesCount ?? reportedLikesCount,
      commentsCount: commentsCount ?? reportedCommentsCount,
      viewsCount: viewsCount ?? reportedViewsCount,
      discoveryCount: discoveryCount ?? reportedDiscoveryCount,
      isLikedByCurrentUser: isLikedByCurrentUser ?? this.isLikedByCurrentUser,
      isFavoriteByCurrentUser:
          isFavoriteByCurrentUser ?? this.isFavoriteByCurrentUser,
      tags: tags ?? this.tags,
      category: category ?? this.category,
      averageRating: averageRating ?? this.averageRating,
      ratingsCount: ratingsCount ?? reportedRatingsCount,
      metadata: metadata ?? this.metadata,
      mediaPreview:
          clearMediaPreview ? null : (mediaPreview ?? this.mediaPreview),
      mediaPreviewProvided: resolvedMediaPreviewProvided,
      promotion: promotion ?? this.promotion,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Artwork && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Artwork(id: $id, title: $title, artist: $artist)';
  }
}
