/// Activity categories supported by the unified recent activity feed.
enum ActivityCategory {
  like,
  comment,
  discovery,
  reward,
  follow,
  share,
  mention,
  nft,
  ar,
  save,
  achievement,
  system,
}

ActivityCategory activityCategoryFromString(String? raw) {
  switch ((raw ?? '').toLowerCase()) {
    case 'like':
      return ActivityCategory.like;
    case 'comment':
      return ActivityCategory.comment;
    case 'discovery':
    case 'artwork_discovery':
    case 'art_discovered':
      return ActivityCategory.discovery;
    case 'reward':
    case 'token':
    case 'kub8':
    case 'airdrop':
      return ActivityCategory.reward;
    case 'follow':
    case 'follower':
    case 'followed':
      return ActivityCategory.follow;
    case 'share':
    case 'post':
    case 'post_create':
    case 'post_created':
    case 'repost':
      return ActivityCategory.share;
    case 'mention':
      return ActivityCategory.mention;
    case 'nft':
    case 'nft_minting':
    case 'mint':
      return ActivityCategory.nft;
    case 'ar':
    case 'ar_event':
    case 'ar_proximity':
    case 'ar_experience':
      return ActivityCategory.ar;
    case 'save':
    case 'saved':
    case 'bookmark':
    case 'bookmarked':
      return ActivityCategory.save;
    case 'achievement':
    case 'achievement_unlocked':
    case 'badge':
      return ActivityCategory.achievement;
    default:
      return ActivityCategory.system;
  }
}

/// Immutable data model for items shown in the recent activity feed.
class RecentActivity {
  final String id;
  final ActivityCategory category;
  final String title;
  final String description;
  final DateTime timestamp;
  final bool isRead;
  final String? actorName;
  final String? actorAvatar;
  final String? actionUrl;
  final Map<String, dynamic> metadata;

  const RecentActivity({
    required this.id,
    required this.category,
    required this.title,
    required this.description,
    required this.timestamp,
    required this.isRead,
    this.actorName,
    this.actorAvatar,
    this.actionUrl,
    Map<String, dynamic>? metadata,
  }) : metadata = metadata ?? const <String, dynamic>{};

  /// Returns true when this activity item represents the current user's own
  /// locally-recorded actions ("recent activity"), not a notification.
  ///
  /// Desktop surfaces that are specifically "Notifications" should generally
  /// exclude these.
  bool get isUserAction {
    final source = (metadata['source'] ?? '').toString().toLowerCase().trim();
    if (source == 'user_action' || source == 'useraction') {
      return true;
    }

    // Legacy fallback: older local action entries didn't carry an explicit
    // source tag. They are authored by "You" and typically don't include a
    // sender payload.
    final actor = (actorName ?? '').toString().toLowerCase().trim();
    if (actor == 'you' && !metadata.containsKey('sender')) {
      return true;
    }

    // Another legacy hint: older local actions often used a synthetic id.
    if (id.startsWith('user_action_')) {
      return true;
    }

    return false;
  }

  RecentActivity copyWith({
    String? id,
    ActivityCategory? category,
    String? title,
    String? description,
    DateTime? timestamp,
    bool? isRead,
    String? actorName,
    String? actionUrl,
    Map<String, dynamic>? metadata,
  }) {
    return RecentActivity(
      id: id ?? this.id,
      category: category ?? this.category,
      title: title ?? this.title,
      description: description ?? this.description,
      timestamp: timestamp ?? this.timestamp,
      isRead: isRead ?? this.isRead,
      actorName: actorName ?? this.actorName,
      actorAvatar: actorAvatar,
      actionUrl: actionUrl ?? this.actionUrl,
      metadata: metadata ?? this.metadata,
    );
  }
}
