import 'achievement_progress.dart';
import 'achievements.dart' as backend_achievements;
import 'profile_identity_data.dart' show ProfileIdentityRoles;
import '../utils/wallet_utils.dart';

class User {
  final String id;

  /// Canonical account UUID returned by the backend. Nullable for legacy
  /// wallet-only profiles; it must never be synthesized from a profile UUID.
  final String? userId;

  /// Canonical `profiles.id` returned by the public profile endpoint.
  final String? profileId;

  String get stableProfileKey {
    final profile = profileId?.trim() ?? '';
    return profile.isNotEmpty ? profile : id.trim();
  }

  /// Real linked wallet, kept separate from [id] for walletless accounts.
  final String? walletAddress;

  /// The account's public `allowMessages` preference. Messaging additionally
  /// needs [walletAddress] to address a conversation: see [supportsMessaging].
  final bool allowsMessages;

  /// Whether this record actually carried the messaging preference.
  final bool allowsMessagesSpecified;
  final String name;
  final String username;
  final String bio;
  final String? profileImageUrl;
  final String? coverImageUrl;

  /// Artist profile: field(s) of work (aka specialty/categories).
  ///
  /// Kept as plain strings (no UI concern).
  final List<String> fieldOfWork;

  /// Artist profile: years active (0 when unset).
  final int yearsActive;
  final int followersCount;
  final int followingCount;
  final int postsCount;
  final bool isFollowing;
  final bool isVerified;
  final bool isArtist;
  final bool isInstitution;

  /// Whether each role value was stated by a source (true, or an explicit
  /// false). An unstated value, from a partial conversation or search payload
  /// or a synthetic fallback record, must not revoke a role already known from
  /// a fuller source. A true value is always a statement, see [roleStatements].
  final bool isArtistSpecified;
  final bool isInstitutionSpecified;
  final bool isVerifiedSpecified;
  final bool showAchievements;
  final String joinedDate;
  final List<AchievementProgress> achievementProgress;
  final List<backend_achievements.AchievementDefinition> achievementDefinitions;

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  /// The wallet a conversation is addressed to: the explicit [walletAddress],
  /// else a legacy wallet-keyed [id] (username routes, caches and profile
  /// packages build users that carry the wallet only in [id]). An account or
  /// profile UUID is never a wallet, even though it is long and alphanumeric.
  String? get messagingWallet {
    final explicit = walletAddress?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final legacy = id.trim();
    if (legacy.isEmpty || _uuidPattern.hasMatch(legacy)) return null;
    return WalletUtils.looksLikeWallet(legacy) ? legacy : null;
  }

  /// The identifier a conversation is addressed to: the wallet when the account
  /// has one, else the account UUID of a walletless account. Null when neither
  /// exists. The profile [id] is never used.
  String? get messageTargetId {
    final wallet = messagingWallet;
    if (wallet != null) return wallet;
    final account = userId?.trim();
    if (account != null && WalletUtils.isAccountUuid(account)) return account;
    return null;
  }

  /// A conversation can be opened when messages are allowed and the account can
  /// be addressed ([messageTargetId]): a wallet, or an account UUID.
  bool get supportsMessaging => allowsMessages && messageTargetId != null;

  /// The identity a follow (live or replayed after sign-in) must target: the
  /// account UUID when known, else the wallet. Null when neither is known.
  String? get followTargetId {
    final account = userId?.trim();
    if (account != null && _uuidPattern.hasMatch(account)) return account;
    return messagingWallet;
  }

  const User({
    required this.id,
    this.userId,
    this.profileId,
    this.walletAddress,
    this.allowsMessages = true,
    this.allowsMessagesSpecified = false,
    required this.name,
    required this.username,
    required this.bio,
    this.profileImageUrl,
    this.coverImageUrl,
    this.fieldOfWork = const <String>[],
    this.yearsActive = 0,
    required this.followersCount,
    required this.followingCount,
    required this.postsCount,
    required this.isFollowing,
    required this.isVerified,
    this.isArtist = false,
    this.isInstitution = false,
    this.isArtistSpecified = false,
    this.isInstitutionSpecified = false,
    this.isVerifiedSpecified = false,
    this.showAchievements = true,
    required this.joinedDate,
    this.achievementProgress = const [],
    this.achievementDefinitions = const [],
  });

  /// The artist / institution / verified statements this record carries. A
  /// true value always counts as stated. Merge sources with
  /// [ProfileIdentityRoles.merge]: a stated value replaces the cached one and
  /// an unstated value keeps it.
  ProfileIdentityRoles get roleStatements => ProfileIdentityRoles(
        isArtist: isArtist,
        isInstitution: isInstitution,
        isVerified: isVerified,
        isArtistSpecified: isArtistSpecified || isArtist,
        isInstitutionSpecified: isInstitutionSpecified || isInstitution,
        isVerifiedSpecified: isVerifiedSpecified || isVerified,
      );

  User copyWith({
    String? id,
    String? userId,
    String? profileId,
    String? walletAddress,
    bool? allowsMessages,
    bool? allowsMessagesSpecified,
    String? name,
    String? username,
    String? bio,
    String? profileImageUrl,
    String? coverImageUrl,
    bool clearProfileImageUrl = false,
    bool clearCoverImageUrl = false,
    List<String>? fieldOfWork,
    int? yearsActive,
    int? followersCount,
    int? followingCount,
    int? postsCount,
    bool? isFollowing,
    bool? isVerified,
    bool? isArtist,
    bool? isInstitution,
    bool? isArtistSpecified,
    bool? isInstitutionSpecified,
    bool? isVerifiedSpecified,
    bool? showAchievements,
    String? joinedDate,
    List<AchievementProgress>? achievementProgress,
    List<backend_achievements.AchievementDefinition>? achievementDefinitions,
  }) {
    return User(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      profileId: profileId ?? this.profileId,
      walletAddress: walletAddress ?? this.walletAddress,
      allowsMessages: allowsMessages ?? this.allowsMessages,
      allowsMessagesSpecified: allowsMessagesSpecified ??
          (allowsMessages != null || this.allowsMessagesSpecified),
      name: name ?? this.name,
      username: username ?? this.username,
      bio: bio ?? this.bio,
      profileImageUrl:
          clearProfileImageUrl ? null : profileImageUrl ?? this.profileImageUrl,
      coverImageUrl:
          clearCoverImageUrl ? null : coverImageUrl ?? this.coverImageUrl,
      fieldOfWork: fieldOfWork ?? this.fieldOfWork,
      yearsActive: yearsActive ?? this.yearsActive,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
      postsCount: postsCount ?? this.postsCount,
      isFollowing: isFollowing ?? this.isFollowing,
      isVerified: isVerified ?? this.isVerified,
      isArtist: isArtist ?? this.isArtist,
      isInstitution: isInstitution ?? this.isInstitution,
      isArtistSpecified:
          isArtistSpecified ?? (isArtist != null || this.isArtistSpecified),
      isInstitutionSpecified: isInstitutionSpecified ??
          (isInstitution != null || this.isInstitutionSpecified),
      isVerifiedSpecified: isVerifiedSpecified ??
          (isVerified != null || this.isVerifiedSpecified),
      showAchievements: showAchievements ?? this.showAchievements,
      joinedDate: joinedDate ?? this.joinedDate,
      achievementProgress: achievementProgress ?? this.achievementProgress,
      achievementDefinitions:
          achievementDefinitions ?? this.achievementDefinitions,
    );
  }
}
