import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/config.dart';
import '../models/community_group.dart';
import '../models/community_subject.dart';
import '../models/achievements.dart' as achievements_model;
import '../models/profile_identity_data.dart';
import '../models/saved_item.dart';
import '../providers/saved_items_provider.dart';
import '../models/promotion.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/content_report_service.dart';
import '../utils/wallet_utils.dart';
import 'community_post_media.dart';

// Enhanced community interaction models
class CommunityPost {
  final String id;
  final ProfileIdentityData authorIdentityData;
  final String content;
  final String? imageUrl;
  final List<String> mediaUrls;
  final DateTime timestamp;
  final List<String> tags;
  final List<String> mentions;
  final String category;
  final CommunityLocation? location;
  final CommunityGroupReference? group;
  final String? groupId;
  final CommunityArtworkReference? artwork;
  final String? subjectType;
  final String? subjectId;
  final List<CommunitySubjectRef> subjects;
  final double? distanceKm;
  final String? postType; // 'post', 'repost', 'shared_post'
  final String? originalPostId; // If this is a repost
  final CommunityPost? originalPost; // Nested original post for reposts
  int likeCount;
  int commentCount;
  int shareCount;
  int viewCount;
  bool isLiked;
  bool isBookmarked;
  bool isFollowing;
  List<Comment> comments;
  final bool authorIsArtist;
  final bool authorIsInstitution;
  final PromotionMetadata promotion;
  final CommunityFeedPinMetadata feedPin;
  final double? hybridScore;
  final achievements_model.AchievementEventResult? achievementResult;

  CommunityPost({
    required this.id,
    ProfileIdentityData? authorIdentityData,
    String? authorId,
    String? authorWallet,
    String? authorName,
    String? authorAvatar,
    String? authorUsername,
    required this.content,
    this.imageUrl,
    this.mediaUrls = const [],
    required this.timestamp,
    this.tags = const [],
    this.mentions = const [],
    this.category = 'post',
    this.location,
    this.group,
    this.groupId,
    this.artwork,
    this.subjectType,
    this.subjectId,
    this.subjects = const <CommunitySubjectRef>[],
    this.distanceKm,
    this.postType,
    this.originalPostId,
    this.originalPost,
    this.likeCount = 0,
    this.commentCount = 0,
    this.shareCount = 0,
    this.viewCount = 0,
    this.isLiked = false,
    this.isBookmarked = false,
    this.isFollowing = false,
    this.comments = const [],
    this.authorIsArtist = false,
    this.authorIsInstitution = false,
    this.promotion = PromotionMetadata.none,
    this.feedPin = CommunityFeedPinMetadata.none,
    this.hybridScore,
    this.achievementResult,
  }) : authorIdentityData = (authorIdentityData ??
                _legacyAuthorIdentity(
                  authorId: authorId,
                  authorWallet: authorWallet,
                  authorName: authorName,
                  authorAvatar: authorAvatar,
                  authorUsername: authorUsername,
                ))
            // The post's role flags state the author's roles beside whatever
            // the author object stated; the shared avatar badge reads them
            // from here. Flags only add marks, they never remove one.
            .copyWith(
          isArtist: authorIsArtist || (authorIdentityData?.isArtist ?? false),
          isInstitution: authorIsInstitution ||
              (authorIdentityData?.isInstitution ?? false),
        );

  String get authorId =>
      authorIdentityData.userId ?? authorIdentityData.walletSeed;

  /// The author's wallet, or null. An account UUID is never a wallet.
  String? get authorWallet => communityAuthorWalletOf(authorIdentityData);

  /// The author's account id, or null. Only a canonical account UUID counts.
  String? get authorUserId => communityAuthorUserIdOf(authorIdentityData);

  String get authorName => authorIdentityData.label;

  String? get authorAvatar => authorIdentityData.avatarUrl;

  String? get authorUsername => authorIdentityData.username;

  CommunityPost copyWith({
    String? content,
    int? likeCount,
    int? shareCount,
    bool? isLiked,
    bool? isBookmarked,
    bool? isFollowing,
    List<Comment>? comments,
    int? commentCount,
    ProfileIdentityData? authorIdentityData,
    List<String>? mediaUrls,
    List<String>? tags,
    List<String>? mentions,
    String? category,
    CommunityLocation? location,
    CommunityGroupReference? group,
    String? groupId,
    CommunityArtworkReference? artwork,
    String? subjectType,
    String? subjectId,
    List<CommunitySubjectRef>? subjects,
    double? distanceKm,
    String? imageUrl,
    PromotionMetadata? promotion,
    CommunityFeedPinMetadata? feedPin,
    achievements_model.AchievementEventResult? achievementResult,
  }) {
    return CommunityPost(
      id: id,
      authorIdentityData: authorIdentityData ?? this.authorIdentityData,
      content: content ?? this.content,
      imageUrl: imageUrl ?? this.imageUrl,
      mediaUrls: mediaUrls ?? this.mediaUrls,
      timestamp: timestamp,
      tags: tags ?? this.tags,
      mentions: mentions ?? this.mentions,
      category: category ?? this.category,
      location: location ?? this.location,
      group: group ?? this.group,
      groupId: groupId ?? this.groupId,
      artwork: artwork ?? this.artwork,
      subjectType: subjectType ?? this.subjectType,
      subjectId: subjectId ?? this.subjectId,
      subjects: subjects ?? this.subjects,
      distanceKm: distanceKm ?? this.distanceKm,
      postType: postType,
      originalPostId: originalPostId,
      originalPost: originalPost,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      shareCount: shareCount ?? this.shareCount,
      viewCount: viewCount,
      isLiked: isLiked ?? this.isLiked,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      isFollowing: isFollowing ?? this.isFollowing,
      comments: comments ?? this.comments,
      authorIsArtist: authorIsArtist,
      authorIsInstitution: authorIsInstitution,
      promotion: promotion ?? this.promotion,
      feedPin: feedPin ?? this.feedPin,
      hybridScore: hybridScore,
      achievementResult: achievementResult ?? this.achievementResult,
    );
  }
}

// Normalize truthy/falsey backend flags for community-related payloads.
bool communityBool(dynamic value) {
  if (value == null) return false;
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    return normalized == 'true' ||
        normalized == '1' ||
        normalized == 'yes' ||
        normalized == 'approved';
  }
  return false;
}

class Comment {
  final String id;
  final ProfileIdentityData authorIdentityData;
  final String? parentCommentId;
  final String? originalContent;
  final DateTime? editedAt;
  String content; // Made mutable for editing
  final DateTime timestamp;
  int likeCount;
  bool isLiked;
  List<Comment> replies;

  bool get isEdited => editedAt != null;

  Comment({
    required this.id,
    ProfileIdentityData? authorIdentityData,
    String? authorId,
    String? authorName,
    String? authorAvatar,
    String? authorUsername,
    String? authorWallet,
    this.parentCommentId,
    this.originalContent,
    this.editedAt,
    required this.content,
    required this.timestamp,
    this.likeCount = 0,
    this.isLiked = false,
    List<Comment>? replies,
  })  : authorIdentityData = authorIdentityData ??
            _legacyAuthorIdentity(
              authorId: authorId,
              authorWallet: authorWallet,
              authorName: authorName,
              authorAvatar: authorAvatar,
              authorUsername: authorUsername,
            ),
        replies = replies ?? <Comment>[];

  String get authorName => authorIdentityData.label;

  /// The author's wallet, or null. An account UUID is never a wallet.
  String? get authorWallet => communityAuthorWalletOf(authorIdentityData);

  /// The author's account id, or null. Only a canonical account UUID counts.
  String? get authorUserId => communityAuthorUserIdOf(authorIdentityData);

  Comment copyWith({
    int? likeCount,
    bool? isLiked,
    String? content,
    String? originalContent,
    DateTime? editedAt,
    List<Comment>? replies,
    ProfileIdentityData? authorIdentityData,
  }) {
    return Comment(
      id: id,
      authorIdentityData: authorIdentityData ?? this.authorIdentityData,
      parentCommentId: parentCommentId,
      originalContent: originalContent ?? this.originalContent,
      editedAt: editedAt ?? this.editedAt,
      content: content ?? this.content,
      timestamp: timestamp,
      likeCount: likeCount ?? this.likeCount,
      isLiked: isLiked ?? this.isLiked,
      replies: replies ?? List<Comment>.from(this.replies),
    );
  }
}

/// The wallet of a post or comment author, or null. A walletless author's
/// walletSeed falls back to the account UUID, which is never a wallet.
String? communityAuthorWalletOf(ProfileIdentityData identity) {
  final seed = identity.walletSeed.trim();
  if (seed.isEmpty || seed == identity.label) return null;
  if (WalletUtils.isAccountUuid(seed)) return null;
  return seed;
}

/// The account id of a post or comment author, or null. Only a canonical
/// account UUID counts: a wallet-only payload copies the wallet into userId.
String? communityAuthorUserIdOf(ProfileIdentityData identity) {
  final id = (identity.userId ?? '').trim();
  return WalletUtils.isAccountUuid(id) ? id : null;
}

ProfileIdentityData _legacyAuthorIdentity({
  String? authorId,
  String? authorWallet,
  String? authorName,
  String? authorAvatar,
  String? authorUsername,
}) {
  return ProfileIdentityData.fromIdentityPayload(
    {
      'author': {
        'id': authorId,
        'walletAddress': authorWallet,
        'displayName': authorName,
        'username': authorUsername,
        'avatarUrl': authorAvatar,
      },
    },
    fallbackLabel: 'Unknown author',
  );
}

ProfileIdentityData communityRepostIdentityDataFromPayload(
  Map<String, dynamic>? user, {
  required String fallbackLabel,
}) {
  String? pickUserId() {
    if (user == null) return null;
    for (final key in const ['userId', 'user_id', 'id']) {
      final value = user[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  return ProfileIdentityData.fromIdentityPayload(
    {
      'author': {
        if (user != null) ...user,
        'userId': pickUserId(),
      },
    },
    fallbackLabel: fallbackLabel,
  );
}

class CommunityLikeUser {
  final String userId;
  final String? walletAddress;
  final String displayName;
  final String? username;
  final String? avatarUrl;
  final DateTime? likedAt;

  const CommunityLikeUser({
    required this.userId,
    required this.displayName,
    this.walletAddress,
    this.username,
    this.avatarUrl,
    this.likedAt,
    this.roles = ProfileIdentityRoles.none,
  });

  /// What the likes payload states about this account; empty when it is silent.
  final ProfileIdentityRoles roles;

  ProfileIdentityData get profileIdentityData {
    final normalizedUserId =
        userId.trim().toLowerCase() == 'unknown' ? null : userId.trim();
    return ProfileIdentityData.fromValues(
      fallbackLabel: 'Unknown user',
      displayName: displayName,
      username: username,
      userId: normalizedUserId,
      wallet: walletAddress ?? normalizedUserId,
      avatarUrl: avatarUrl,
      roles: roles,
    );
  }
}

class CommunityEntityInteractionState {
  final String id;
  final bool isLiked;
  final int? likeCount;
  final int? commentCount;
  final bool? isBookmarked;

  const CommunityEntityInteractionState({
    required this.id,
    required this.isLiked,
    this.likeCount,
    this.commentCount,
    this.isBookmarked,
  });

  factory CommunityEntityInteractionState.fromJson(
    Map<String, dynamic> json,
  ) {
    int? intValue(dynamic raw) {
      if (raw == null) return null;
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return int.tryParse(raw.toString());
    }

    final id = (json['id'] ?? json['targetId'] ?? json['target_id'] ?? '')
        .toString()
        .trim();
    return CommunityEntityInteractionState(
      id: id,
      isLiked: communityBool(
        json['isLiked'] ??
            json['is_liked'] ??
            json['isLikedByCurrentUser'] ??
            json['is_liked_by_current_user'],
      ),
      likeCount: intValue(
        json['likesCount'] ??
            json['likes_count'] ??
            json['likeCount'] ??
            json['likes'],
      ),
      commentCount: intValue(
        json['commentsCount'] ??
            json['comments_count'] ??
            json['commentCount'] ??
            json['comments'],
      ),
      isBookmarked: json.containsKey('isBookmarked') ||
              json.containsKey('is_bookmarked') ||
              json.containsKey('isSaved') ||
              json.containsKey('is_saved')
          ? communityBool(
              json['isBookmarked'] ??
                  json['is_bookmarked'] ??
                  json['isSaved'] ??
                  json['is_saved'],
            )
          : null,
    );
  }
}

class CommunityInteractionStateBatch {
  final Map<String, CommunityEntityInteractionState> posts;
  final Map<String, CommunityEntityInteractionState> comments;
  final Map<String, CommunityEntityInteractionState> artworks;

  const CommunityInteractionStateBatch({
    this.posts = const {},
    this.comments = const {},
    this.artworks = const {},
  });

  factory CommunityInteractionStateBatch.fromJson(Map<String, dynamic> json) {
    Map<String, CommunityEntityInteractionState> parseStates(dynamic raw) {
      if (raw is Map) {
        final out = <String, CommunityEntityInteractionState>{};
        raw.forEach((key, value) {
          if (value is Map) {
            final state = CommunityEntityInteractionState.fromJson({
              'id': key.toString(),
              ...Map<String, dynamic>.from(value),
            });
            if (state.id.isNotEmpty) out[state.id] = state;
          }
        });
        return out;
      }
      if (raw is List) {
        final out = <String, CommunityEntityInteractionState>{};
        for (final entry in raw) {
          if (entry is! Map) continue;
          final state = CommunityEntityInteractionState.fromJson(
            Map<String, dynamic>.from(entry),
          );
          if (state.id.isNotEmpty) out[state.id] = state;
        }
        return out;
      }
      return const <String, CommunityEntityInteractionState>{};
    }

    return CommunityInteractionStateBatch(
      posts: parseStates(json['posts']),
      comments: parseStates(json['comments']),
      artworks: parseStates(json['artworks']),
    );
  }
}

class CommunityLocation {
  final String? name;
  final double? lat;
  final double? lng;

  const CommunityLocation({
    this.name,
    this.lat,
    this.lng,
  });
}

class CommunityArtworkReference {
  final String id;
  final String title;
  final String? imageUrl;

  const CommunityArtworkReference({
    required this.id,
    required this.title,
    this.imageUrl,
  });
}

// Community interaction service
class CommunityService {
  /// Profile posts filtered by the backend account ID. Check returned authors
  /// as well because older servers ignored the account filter.
  static Future<List<CommunityPost>> loadAccountPosts(String accountId) async {
    final id = accountId.trim();
    if (id.isEmpty) return const <CommunityPost>[];
    final posts = await BackendApiService().getCommunityPosts(
      page: 1,
      limit: 50,
      authorUserId: id,
    );
    return posts
        .where((post) =>
            post.authorUserId?.trim().toLowerCase() == id.toLowerCase())
        .toList(growable: false);
  }

  // Like/Unlike comment
  // NOTE: UI should do optimistic toggle BEFORE calling this. This function persists and syncs.

  // Add comment to post (with backend sync)

  // Load saved interactions
  static Future<void> loadSavedInteractions(List<CommunityPost> posts,
      {SavedItemsProvider? savedItemsProvider,
      bool Function()? isCurrentAccount}) async {
    if (kDebugMode) {
      debugPrint(
          'CommunityService: saved interactions fetch count=${posts.length}');
    }
    if (isCurrentAccount?.call() == false) return;
    if (savedItemsProvider != null && posts.isNotEmpty) {
      await savedItemsProvider.reconcileVisibleItems(
        posts
            .map(
              (post) => SavedItemRecord(
                type: SavedItemType.communityPost,
                id: post.id,
                savedAt: savedItemsProvider.getPostSavedAt(post.id) ??
                    DateTime.now(),
                title: post.content.trim().isEmpty
                    ? post.authorName
                    : (post.content.trim().length <= 120
                        ? post.content.trim()
                        : '${post.content.trim().substring(0, 117).trimRight()}...'),
                subtitle: post.authorName,
                imageUrl: communityPostPreviewImageUrl(post),
                authorId: post.authorWallet ?? post.authorId,
                authorName: post.authorName,
                metadata: <String, dynamic>{
                  if (post.category.trim().isNotEmpty)
                    'category': post.category.trim(),
                  if (post.tags.isNotEmpty) 'tags': post.tags,
                  if (post.mentions.isNotEmpty) 'mentions': post.mentions,
                  if (post.subjects.isNotEmpty)
                    'subjects': post.subjects
                        .map((subject) => subject.toJson())
                        .toList(),
                  if (post.groupId != null && post.groupId!.trim().isNotEmpty)
                    'groupId': post.groupId!.trim(),
                },
              ),
            )
            .toList(growable: false),
      );
    }

    if (isCurrentAccount?.call() == false) return;
    for (final post in posts) {
      if (savedItemsProvider != null) {
        post.isBookmarked = savedItemsProvider.isPostSaved(post.id);
      }
    }
  }

  // Note: Mock post generator removed. Use BackendApiService.getCommunityPosts instead.

  // Report anything the server takes a report about (community moderation).
  // A person is named by wallet or account id, everything else by its id.
  static Future<void> reportContent({
    required String targetType,
    required String targetId,
    required ContentReportDraft draft,
    String? detailsFallback,
  }) async {
    if (!AppConfig.enableReporting) return;
    if (targetId.trim().isEmpty) throw StateError('Nothing to report');

    final isUser = targetType == 'user';
    final explanation = (draft.details ?? '').trim();
    final fallback = (detailsFallback ?? '').trim();

    await BackendApiService().submitReport(
      targetType: targetType,
      targetId: isUser ? null : targetId,
      targetTextId: isUser ? WalletUtils.canonical(targetId) : null,
      reason: draft.category.wire,
      reasonCode: draft.category.wire,
      details: explanation.isNotEmpty
          ? explanation
          : (fallback.isEmpty ? null : fallback),
      goodFaithStatement: draft.goodFaithStatement,
      contactEmail: draft.contactEmail,
    );
    if (targetType != 'post') return;

    // Optional local record for client-side dedupe/UX, kept per account. A
    // guest has no stored record.
    try {
      await AccountIdentity.adoptLegacyRecords(AccountIdentity.accountKey);
      final key = AccountIdentity.scopedKey(AccountIdentity.reportedPostsKey);
      if (key != null) {
        final prefs = await SharedPreferences.getInstance();
        final reports = prefs.getStringList(key) ?? [];
        final reportData =
            '$targetId|${draft.category.wire}|${DateTime.now().millisecondsSinceEpoch}';
        if (!reports.contains(reportData)) {
          reports.add(reportData);
          await prefs.setStringList(key, reports);
        }
      }
    } catch (_) {
      // The server report already succeeded; this only stores local dedupe state.
    }

    if (AppConfig.enableDebugPrints) {
      debugPrint('Post $targetId reported for: ${draft.category.wire}');
    }
  }

  // Bookmark/Unbookmark post

  // Track post views

  // Get bookmarked posts

  // Share post functionality (enhanced with backend sync)

  // Delete comment

  // Edit comment

  // Get post analytics

  // Search posts by content or tags

  // Filter posts by tag

  // Get trending tags

  static String _resolveWalletIdentifier(SharedPreferences prefs) {
    if (!AppConfig.web3Enabled) {
      final account = AccountIdentity.accountKey.trim();
      return WalletUtils.isAccountUuid(account)
          ? account.toLowerCase()
          : 'guest';
    }
    // A walletless account is scoped by its own account id. The preferences
    // below are device-wide: they can name another account, or a wallet left
    // from an earlier sign-in, so they never decide a session with an id.
    // Storage scope key for the likes record, not an identity source.
    final account = AccountIdentity.accountKey.trim();
    if (WalletUtils.isAccountUuid(account)) return account.toLowerCase();
    final raw = prefs.getString('wallet_address') ??
        prefs.getString('walletAddress') ??
        prefs.getString('wallet');
    if (raw == null || raw.isEmpty) {
      return 'guest';
    }
    return raw.toLowerCase();
  }

  @visibleForTesting
  static String walletScopedLikesIdentifierForTesting(
    SharedPreferences prefs,
  ) =>
      _resolveWalletIdentifier(prefs);
}
