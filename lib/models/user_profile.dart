import '../config/config.dart';
import '../utils/avatar_media.dart';
import 'promotion.dart';

class UserProfile {
  final String id;
  final String? userId;
  final String walletAddress;
  final String? publicActorId;
  final String username;
  final String displayName;
  final String bio;
  final String avatar;
  final String? coverImage;
  final Map<String, String> social;
  final bool isArtist;
  final bool isInstitution;
  final ArtistInfo? artistInfo;
  final ProfilePreferences? preferences;
  final UserStats? stats;
  final PromotionMetadata promotion;
  final DateTime createdAt;
  final DateTime updatedAt;

  UserProfile({
    required this.id,
    this.userId,
    required this.walletAddress,
    this.publicActorId,
    required this.username,
    required this.displayName,
    required this.bio,
    required this.avatar,
    this.coverImage,
    this.social = const {},
    this.isArtist = false,
    this.isInstitution = false,
    this.artistInfo,
    this.preferences,
    this.stats,
    this.promotion = PromotionMetadata.none,
    required this.createdAt,
    required this.updatedAt,
  });

  /// The account this profile belongs to: [userId], the account id the
  /// backend defines, or null when the profile row carries none (a legacy
  /// wallet profile, a local placeholder). [id] is never an account id: for
  /// such rows it is the profile row's own id, which no session token names.
  /// The one definition every identity decision reads.
  String? get accountId {
    final value = (userId ?? '').trim();
    return value.isEmpty ? null : value;
  }

  /// Identifier that public profile reads may send to the API. A provisional
  /// local ID cannot name a public profile row.
  String get publicProfileLookupId {
    final profileId = id.trim();
    if (profileId.isNotEmpty && !profileId.startsWith('profile_')) {
      return profileId;
    }
    return accountId ?? walletAddress.trim();
  }

  UserProfile copyWith({
    String? id,
    String? userId,
    String? walletAddress,
    String? publicActorId,
    String? username,
    String? displayName,
    String? bio,
    String? avatar,
    String? coverImage,
    Map<String, String>? social,
    bool? isArtist,
    bool? isInstitution,
    ArtistInfo? artistInfo,
    ProfilePreferences? preferences,
    UserStats? stats,
    PromotionMetadata? promotion,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      walletAddress: walletAddress ?? this.walletAddress,
      publicActorId: publicActorId ?? this.publicActorId,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      bio: bio ?? this.bio,
      avatar: avatar ?? this.avatar,
      coverImage: coverImage ?? this.coverImage,
      social: social ?? this.social,
      isArtist: isArtist ?? this.isArtist,
      isInstitution: isInstitution ?? this.isInstitution,
      artistInfo: artistInfo ?? this.artistInfo,
      preferences: preferences ?? this.preferences,
      stats: stats ?? this.stats,
      promotion: promotion ?? this.promotion,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // JSON serialization
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    // Helper to safely parse date fields that might be null or already Date objects
    DateTime parseDate(dynamic value) {
      if (value == null) return DateTime.now();
      if (value is DateTime) return value;
      try {
        return DateTime.parse(value.toString());
      } catch (_) {
        return DateTime.now();
      }
    }

    // Safely convert social map to Map<String, String>
    final rawSocial = json['social'];
    final Map<String, String> socialMap = {};
    if (rawSocial is Map) {
      rawSocial.forEach((k, v) {
        socialMap[k.toString()] = v == null ? '' : v.toString();
      });
    }

    final coverRaw = json['coverImage'] ??
        json['coverImageUrl'] ??
        json['cover_image_url'] ??
        json['cover_image'] ??
        json['coverUrl'] ??
        json['cover_url'];

    return UserProfile(
      id: (json['id'] ?? '').toString(),
      userId: (json['userId'] ?? json['user_id'])?.toString(),
      walletAddress:
          (json['walletAddress'] ?? json['wallet_address'] ?? '').toString(),
      publicActorId:
          (json['publicActorId'] ?? json['public_actor_id'])?.toString(),
      username: (json['username'] ?? '').toString(),
      displayName:
          (json['displayName'] ?? json['display_name'] ?? '').toString(),
      bio: (json['bio'] ?? '').toString(),
      avatar: AvatarMedia.generated(json)
          ? ''
          : (json['avatar'] ?? json['avatar_url'] ?? json['avatarUrl'] ?? '')
              .toString(),
      coverImage: coverRaw?.toString(),
      social: socialMap,
      isArtist: json['isArtist'] ?? json['is_artist'] ?? false,
      isInstitution: json['isInstitution'] ?? json['is_institution'] ?? false,
      artistInfo: json['artistInfo'] != null
          ? ArtistInfo.fromJson(json['artistInfo'])
          : null,
      preferences: json['preferences'] != null
          ? ProfilePreferences.fromJson(json['preferences'])
          : null,
      stats: json['stats'] != null ? UserStats.fromJson(json['stats']) : null,
      promotion: PromotionMetadata.readFrom(
        json,
        fallbackMaps: <Map<String, dynamic>?>[
          json['artistInfo'] is Map<String, dynamic>
              ? json['artistInfo'] as Map<String, dynamic>
              : (json['artistInfo'] is Map
                  ? Map<String, dynamic>.from(json['artistInfo'] as Map)
                  : null),
        ],
      ),
      createdAt: parseDate(json['createdAt'] ?? json['created_at']),
      updatedAt: parseDate(json['updatedAt'] ?? json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (userId != null) 'userId': userId,
      'walletAddress': walletAddress,
      if (publicActorId != null) 'publicActorId': publicActorId,
      'username': username,
      'displayName': displayName,
      'bio': bio,
      'avatar': avatar,
      'coverImage': coverImage,
      'social': social,
      'isArtist': isArtist,
      'isInstitution': isInstitution,
      'artistInfo': artistInfo?.toJson(),
      'preferences': preferences?.toJson(),
      'promotion': promotion.toJson(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
}

class ArtistInfo {
  final bool verified;
  final String? verificationNFT;
  final List<String> specialty;
  final int yearsActive;
  final bool featured;
  final int artworksCount;
  final int followersCount;

  ArtistInfo({
    this.verified = false,
    this.verificationNFT,
    this.specialty = const [],
    this.yearsActive = 0,
    this.featured = false,
    this.artworksCount = 0,
    this.followersCount = 0,
  });

  factory ArtistInfo.fromJson(Map<String, dynamic> json) {
    return ArtistInfo(
      verified: json['verified'] ?? false,
      verificationNFT: json['verificationNFT'] ?? json['verification_nft'],
      specialty: List<String>.from(json['specialty'] ?? []),
      yearsActive: json['yearsActive'] ?? json['years_active'] ?? 0,
      featured: json['featured'] ?? false,
      artworksCount: json['artworksCount'] ?? json['artworks_count'] ?? 0,
      followersCount: json['followersCount'] ?? json['followers_count'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'verified': verified,
      'verificationNFT': verificationNFT,
      'specialty': specialty,
      'yearsActive': yearsActive,
      'featured': featured,
      'artworksCount': artworksCount,
      'followersCount': followersCount,
    };
  }
}

class ProfilePreferences {
  final String privacy;
  final bool notifications;
  final NotificationPreferenceSettings notificationPreferences;
  final String theme;
  final bool showActivityStatus;
  final bool showAchievements;
  final bool shareLastVisitedLocation;
  final bool showCollection;
  final bool allowMessages;

  /// UX persona (onboarding). A hint for what to emphasize in the UI.
  ///
  /// Expected values: "lover", "creator", "institution".
  final String? persona;

  ProfilePreferences({
    this.privacy = 'public',
    this.notifications = true,
    this.notificationPreferences = const NotificationPreferenceSettings(),
    this.theme = 'auto',
    this.showActivityStatus = true,
    this.showAchievements = true,
    this.shareLastVisitedLocation = false,
    this.showCollection = true,
    this.allowMessages = true,
    this.persona,
  });

  /// Unknown or legacy audiences, including `friends`, stay private until a
  /// supported server audience is selected explicitly.
  bool get isPrivate => privacy.trim().toLowerCase() != 'public';

  ProfilePreferences copyWith({
    String? privacy,
    bool? notifications,
    NotificationPreferenceSettings? notificationPreferences,
    String? theme,
    bool? showActivityStatus,
    bool? showAchievements,
    bool? shareLastVisitedLocation,
    bool? showCollection,
    bool? allowMessages,
    String? persona,
  }) {
    return ProfilePreferences(
      privacy: privacy ?? this.privacy,
      notifications: notifications ?? this.notifications,
      notificationPreferences:
          notificationPreferences ?? this.notificationPreferences,
      theme: theme ?? this.theme,
      showActivityStatus: showActivityStatus ?? this.showActivityStatus,
      showAchievements: showAchievements ?? this.showAchievements,
      shareLastVisitedLocation:
          shareLastVisitedLocation ?? this.shareLastVisitedLocation,
      showCollection: showCollection ?? this.showCollection,
      allowMessages: allowMessages ?? this.allowMessages,
      persona: persona ?? this.persona,
    );
  }

  factory ProfilePreferences.fromJson(Map<String, dynamic> json) {
    final notifications = json['notifications'] ?? true;
    return ProfilePreferences(
      privacy: json['privacy'] ?? 'public',
      notifications: notifications,
      notificationPreferences: NotificationPreferenceSettings.fromJson(
        json['notificationPreferences'] ??
            json['notification_preferences'] ??
            const <String, dynamic>{},
        fallbackEnabled: notifications is bool ? notifications : true,
      ),
      theme: json['theme'] ?? 'auto',
      showActivityStatus:
          json['showActivityStatus'] ?? json['show_activity_status'] ?? true,
      showAchievements:
          json['showAchievements'] ?? json['show_achievements'] ?? true,
      shareLastVisitedLocation: json['shareLastVisitedLocation'] ??
          json['share_last_visited_location'] ??
          false,
      showCollection: json['showCollection'] ?? json['show_collection'] ?? true,
      allowMessages: json['allowMessages'] ?? json['allow_messages'] ?? true,
      persona: (json['persona'] ?? json['userPersona'] ?? json['user_persona'])
          ?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'privacy': privacy,
      'notifications': notifications,
      'notificationPreferences': notificationPreferences.toJson(),
      'theme': theme,
      'showActivityStatus': showActivityStatus,
      'showAchievements': showAchievements,
      'shareLastVisitedLocation': shareLastVisitedLocation,
      'showCollection': showCollection,
      'allowMessages': allowMessages,
      if (persona != null) 'persona': persona,
    };
  }
}

class NotificationPreferenceSettings {
  final bool enabled;
  final bool art;
  final bool community;
  final bool dao;
  final bool artistHub;
  final bool institutionHub;
  final bool account;
  final bool promotion;

  const NotificationPreferenceSettings({
    this.enabled = true,
    this.art = true,
    this.community = true,
    this.dao = true,
    this.artistHub = true,
    this.institutionHub = true,
    this.account = true,
    this.promotion = true,
  });

  NotificationPreferenceSettings copyWith({
    bool? enabled,
    bool? art,
    bool? community,
    bool? dao,
    bool? artistHub,
    bool? institutionHub,
    bool? account,
    bool? promotion,
  }) {
    return NotificationPreferenceSettings(
      enabled: enabled ?? this.enabled,
      art: art ?? this.art,
      community: community ?? this.community,
      dao: dao ?? this.dao,
      artistHub: artistHub ?? this.artistHub,
      institutionHub: institutionHub ?? this.institutionHub,
      account: account ?? this.account,
      promotion: promotion ?? this.promotion,
    );
  }

  factory NotificationPreferenceSettings.fromJson(
    Map<String, dynamic>? json, {
    bool fallbackEnabled = true,
  }) {
    if (json == null) {
      return NotificationPreferenceSettings(enabled: fallbackEnabled);
    }

    bool readBool(
      String key,
      bool fallback, [
      List<String> aliases = const [],
    ]) {
      final dynamic direct = json[key];
      if (direct is bool) return direct;
      for (final alias in aliases) {
        final dynamic value = json[alias];
        if (value is bool) return value;
      }
      return fallback;
    }

    return NotificationPreferenceSettings(
      enabled: readBool('enabled', fallbackEnabled),
      art: readBool('art', true, ['artNotifications', 'art_notifications']),
      community: readBool('community', true, [
        'communityNotifications',
        'community_notifications',
      ]),
      dao: readBool('dao', true, ['daoNotifications', 'dao_notifications']),
      artistHub: readBool('artistHub', true, [
        'artistHubNotifications',
        'artist_hub',
      ]),
      institutionHub: readBool('institutionHub', true, [
        'institutionHubNotifications',
        'institution_hub',
      ]),
      account: readBool('account', true, [
        'accountNotifications',
        'account_notifications',
      ]),
      promotion: readBool('promotion', true, [
        'promotionNotifications',
        'promotion_notifications',
      ]),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      'art': art,
      'community': community,
      'dao': dao,
      'artistHub': artistHub,
      'institutionHub': institutionHub,
      'account': account,
      'promotion': promotion,
    };
  }
}

class UserStats {
  final int artworksDiscovered;
  final int artworksCreated;
  final int nftsOwned;
  final double kub8Balance;
  final int achievementsUnlocked;
  final int followersCount;
  final int followingCount;

  UserStats({
    this.artworksDiscovered = 0,
    this.artworksCreated = 0,
    this.nftsOwned = 0,
    this.kub8Balance = 0.0,
    this.achievementsUnlocked = 0,
    this.followersCount = 0,
    this.followingCount = 0,
  });

  factory UserStats.fromJson(Map<String, dynamic> json) {
    return UserStats(
      artworksDiscovered:
          json['artworksDiscovered'] ?? json['artworks_discovered'] ?? 0,
      artworksCreated: json['artworksCreated'] ?? json['artworks_created'] ?? 0,
      nftsOwned: json['nftsOwned'] ?? json['nfts_owned'] ?? 0,
      kub8Balance:
          (json['kub8Balance'] ?? json['kub8_balance'] ?? 0.0).toDouble(),
      achievementsUnlocked:
          json['achievementsUnlocked'] ?? json['achievements_unlocked'] ?? 0,
      followersCount: json['followersCount'] ?? json['followers_count'] ?? 0,
      followingCount: json['followingCount'] ?? json['following_count'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'artworksDiscovered': artworksDiscovered,
      'artworksCreated': artworksCreated,
      'nftsOwned': nftsOwned,
      'kub8Balance': kub8Balance,
      'achievementsUnlocked': achievementsUnlocked,
      'followersCount': followersCount,
      'followingCount': followingCount,
    };
  }
}

// Extension on UserProfile for sample data
extension UserProfileSamples on UserProfile {
  static List<UserProfile> getSampleUsers() {
    final now = DateTime.now();
    return [
      UserProfile(
        id: 'sample1',
        walletAddress: '0xSample1',
        username: 'crypto_artist',
        displayName: 'Crypto Artist',
        bio: 'Digital artist exploring blockchain',
        avatar:
            '${_backendAvatarBase()}/crypto_artist?style=avataaars&format=png',
        isArtist: true,
        stats: UserStats(followersCount: 1234, followingCount: 567),
        createdAt: now,
        updatedAt: now,
      ),
      UserProfile(
        id: 'sample2',
        walletAddress: '0xSample2',
        username: 'archive_collector',
        displayName: 'Archive Collector',
        bio: 'Collecting and contextualizing digital art records',
        avatar:
            '${_backendAvatarBase()}/nft_collector?style=avataaars&format=png',
        stats: UserStats(followersCount: 890, followingCount: 432),
        createdAt: now,
        updatedAt: now,
      ),
      UserProfile(
        id: 'sample3',
        walletAddress: '0xSample3',
        username: 'ar_enthusiast',
        displayName: 'AR Enthusiast',
        bio: 'Love augmented reality art',
        avatar:
            '${_backendAvatarBase()}/ar_enthusiast?style=avataaars&format=png',
        stats: UserStats(followersCount: 456, followingCount: 789),
        createdAt: now,
        updatedAt: now,
      ),
    ];
  }
}

// Helper to compute backend avatar base URL without importing transport services.
String _backendAvatarBase() {
  return '${AppConfig.baseApiUrl.replaceAll(RegExp(r'/$'), '')}/api/avatar';
}
