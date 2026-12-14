import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import '../l10n/app_localizations_sl.dart';
import '../models/recent_activity.dart';
import '../config/config.dart';
import '../utils/reward_semantics.dart';
import '../services/backend_api_service.dart';
import '../services/recent_activity_read_state_store.dart';
import '../services/push_notification_service.dart';
import '../services/user_action_service.dart';
import 'profile_provider.dart';
import 'notification_provider.dart';
import '../utils/creator_display_format.dart';

const String _localNotificationSource = 'local_notification';

bool isActivityAvailable(RecentActivity activity) =>
    AppConfig.allowsDestination(AppDestination.resolve(activity));

class RecentActivityProvider extends ChangeNotifier {
  RecentActivityProvider({
    BackendApiService? backendApiService,
    PushNotificationService? pushNotificationService,
    UserActionService? userActionService,
    RecentActivityReadStateStore? readStateStore,
  })  : _backend = backendApiService ?? BackendApiService(),
        _pushNotifications =
            pushNotificationService ?? PushNotificationService(),
        _actions = userActionService ?? UserActionService(),
        _readStateStore = readStateStore ?? RecentActivityReadStateStore();

  final BackendApiService _backend;
  final PushNotificationService _pushNotifications;
  final UserActionService _actions;
  final RecentActivityReadStateStore _readStateStore;

  final int _maxItems = 60;
  static const Duration _minRefreshInterval = Duration(seconds: 25);
  List<RecentActivity> _activities = const [];
  List<dynamic>? _rawActivityRows;
  String _languageCode = 'en';
  bool _isLoading = false;
  bool _initialized = false;
  String? _error;
  DateTime? _lastSync;
  DateTime? _lastRefreshStartedAt;
  ProfileProvider? _profileProvider;
  VoidCallback? _profileListener;
  String? _ownerAccountId;
  String? _initializingAccountId;
  int _ownerEpoch = 0;
  int _refreshRequestVersion = 0;
  bool _disposed = false;
  NotificationProvider? _notificationProvider;
  Timer? _refreshDebounce;

  int _debugRefreshCount = 0;
  int _debugRefreshSkipped = 0;

  AppLocalizations get _l10n =>
      _languageCode == 'sl' ? AppLocalizationsSl() : AppLocalizationsEn();

  void setLanguageCode(String languageCode) {
    final normalized = languageCode.toLowerCase().split('-').first;
    final nextLanguageCode = normalized == 'sl' ? 'sl' : 'en';
    if (_languageCode == nextLanguageCode) return;

    _languageCode = nextLanguageCode;
    final rawRows = _rawActivityRows;
    if (rawRows == null) return;

    final localized = _preserveLocalReadState(_mapActivities(rawRows));
    _activities = localized.where(isActivityAvailable).take(_maxItems).toList();
    notifyListeners();
  }

  String? _profileAccountId() {
    final profile = _profileProvider;
    if (profile == null || !profile.isSignedIn) return null;
    final accountId = profile.currentUser?.accountId?.trim();
    return accountId == null || accountId.isEmpty ? null : accountId;
  }

  bool get _currentOwnerMatches =>
      _ownerAccountId != null && _ownerAccountId == _profileAccountId();

  List<RecentActivity> get activities => _currentOwnerMatches
      ? List.unmodifiable(_activities)
      : const <RecentActivity>[];
  List<RecentActivity> get unreadActivities =>
      List.unmodifiable(activities.where((activity) => !activity.isRead));
  bool get isLoading => _currentOwnerMatches && _isLoading;
  bool get initialized => _ownerAccountId == null
      ? _initialized
      : _currentOwnerMatches && _initialized;
  String? get error => _currentOwnerMatches ? _error : null;
  DateTime? get lastSync => _currentOwnerMatches ? _lastSync : null;
  bool get hasUnread => activities.any((activity) => !activity.isRead);

  void bindProfileProvider(ProfileProvider provider) {
    if (identical(_profileProvider, provider)) return;
    final previous = _profileProvider;
    final listener = _profileListener;
    if (previous != null && listener != null) {
      previous.removeListener(listener);
    }
    _profileProvider = provider;
    _profileListener = _handleProfileProviderChange;
    provider.addListener(_profileListener!);
    if (_syncProfileOwner()) _notifyAfterProfileChange();
  }

  bool _syncProfileOwner() {
    final nextAccountId = _profileAccountId();
    if (nextAccountId == _ownerAccountId) return false;
    _ownerAccountId = nextAccountId;
    _ownerEpoch++;
    _refreshRequestVersion++;
    _activities = const <RecentActivity>[];
    _rawActivityRows = null;
    _isLoading = false;
    _initialized = nextAccountId == null;
    _error = null;
    _lastSync = null;
    _lastRefreshStartedAt = null;
    _initializingAccountId = null;
    _refreshDebounce?.cancel();
    _refreshDebounce = null;
    return true;
  }

  void _handleProfileProviderChange() {
    if (!_syncProfileOwner()) return;
    _notifyAfterProfileChange();
    if (_ownerAccountId != null) unawaited(initialize(force: true));
  }

  void _notifyAfterProfileChange() {
    Future<void>.microtask(() {
      if (!_disposed) notifyListeners();
    });
  }

  Future<void> initialize({bool force = false}) async {
    if (_syncProfileOwner()) _notifyAfterProfileChange();
    final ownerAccountId = _ownerAccountId;
    if (ownerAccountId == null) {
      _initialized = true;
      return;
    }
    if (_initializingAccountId == ownerAccountId) return;
    if (_initialized && !force) return;
    final ownerEpoch = _ownerEpoch;
    _initializingAccountId = ownerAccountId;
    try {
      await refresh(force: true);
      if (_ownerEpoch == ownerEpoch && _ownerAccountId == ownerAccountId) {
        _initialized = true;
      }
    } finally {
      if (_ownerEpoch == ownerEpoch &&
          _initializingAccountId == ownerAccountId) {
        _initializingAccountId = null;
      }
    }
  }

  bool _isCurrentRefresh(String accountId, int ownerEpoch, int requestVersion) {
    return !_disposed &&
        _ownerEpoch == ownerEpoch &&
        _ownerAccountId == accountId &&
        _refreshRequestVersion == requestVersion &&
        _profileAccountId() == accountId;
  }

  void bindNotificationProvider(NotificationProvider? provider) {
    if (_notificationProvider == provider) return;
    _notificationProvider?.removeListener(_handleNotificationProviderChange);
    _notificationProvider = provider;
    _notificationProvider?.addListener(_handleNotificationProviderChange);
    if (_notificationProvider?.hasNew ?? false) {
      // Schedule refresh in microtask to avoid synchronous notifyListeners
      // during ProxyProvider update callback, which would cause infinite recursion.
      Future.microtask(() => refresh(force: true));
    }
  }

  Future<void> refresh({bool force = false}) async {
    if (_syncProfileOwner()) _notifyAfterProfileChange();
    final ownerAccountId = _ownerAccountId;
    if (ownerAccountId == null || !_currentOwnerMatches) {
      _activities = const <RecentActivity>[];
      _isLoading = false;
      _error = null;
      _initialized = true;
      return;
    }
    if (_isLoading && !force) return;
    final now = DateTime.now();
    if (!force && _lastRefreshStartedAt != null) {
      final elapsed = now.difference(_lastRefreshStartedAt!);
      if (elapsed < _minRefreshInterval) {
        _debugRefreshSkipped++;
        return;
      }
    }
    final ownerEpoch = _ownerEpoch;
    final requestVersion = ++_refreshRequestVersion;
    _lastRefreshStartedAt = now;
    _isLoading = true;
    if (_activities.isEmpty) {
      notifyListeners();
    }

    try {
      var remote = <Map<String, dynamic>>[];
      var notificationReadFailed = false;
      try {
        remote = await _backend.getNotificationsOrThrow(limit: 100);
      } catch (e, st) {
        notificationReadFailed = true;
        if (kDebugMode) {
          debugPrint(
              'RecentActivityProvider notification read failed: $e\n$st');
        }
      }
      if (!_isCurrentRefresh(ownerAccountId, ownerEpoch, requestVersion)) {
        return;
      }
      final local = await _pushNotifications.getInAppNotifications();
      if (!_isCurrentRefresh(ownerAccountId, ownerEpoch, requestVersion)) {
        return;
      }
      final localReadIds =
          await _readStateStore.readLocalNotificationIds(ownerAccountId);
      if (!_isCurrentRefresh(ownerAccountId, ownerEpoch, requestVersion)) {
        return;
      }
      final actions = await _actions.getRecentActions(
        accountId: ownerAccountId,
        limit: 30,
      );
      if (!_isCurrentRefresh(ownerAccountId, ownerEpoch, requestVersion)) {
        return;
      }
      final localRows = [
        for (final item in local)
          <String, dynamic>{...item, 'source': _localNotificationSource},
      ];
      final rawRows = <dynamic>[...remote, ...localRows, ...actions];
      final mapped = _mapActivities(rawRows);
      final persisted = _applyLocalReadState(mapped, localReadIds);
      final merged = _preserveLocalReadState(persisted);
      _activities = merged.where(isActivityAvailable).take(_maxItems).toList();
      _rawActivityRows = rawRows;
      if (notificationReadFailed) {
        _error = 'Unable to load your recent activity';
      } else {
        _lastSync = DateTime.now();
        _error = null;
        _debugRefreshCount++;
      }
      _initialized = true;
    } catch (e, st) {
      if (_isCurrentRefresh(ownerAccountId, ownerEpoch, requestVersion) &&
          kDebugMode) {
        debugPrint('RecentActivityProvider.refresh error: $e\n$st');
      }
      if (_isCurrentRefresh(ownerAccountId, ownerEpoch, requestVersion)) {
        _error = 'Unable to load your recent activity';
      }
    } finally {
      if (_isCurrentRefresh(ownerAccountId, ownerEpoch, requestVersion)) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Mark only notifications as read locally.
  ///
  /// The RecentActivityProvider is a unified timeline (notifications + local
  /// in-app notifications + the user's own actions). Surfaces that are
  /// specifically "Notifications" should mark only notification entries as
  /// read so we don't accidentally mutate the semantics of user-action items.
  Future<void> markAllNotificationsReadLocally() async {
    if (!_currentOwnerMatches) return;
    final ownerAccountId = _ownerAccountId!;
    final localReadIds = <String>{
      for (final activity in _activities)
        if (activity.metadata['source'] == _localNotificationSource)
          activity.id,
    };
    var changed = false;
    _activities = _activities.map((activity) {
      if (activity.isRead) return activity;
      if (activity.isUserAction) return activity;
      changed = true;
      return activity.copyWith(isRead: true);
    }).toList(growable: false);

    if (changed) {
      notifyListeners();
    }
    if (localReadIds.isNotEmpty) {
      await _readStateStore.persistLocalNotificationIds(
        ownerAccountId,
        localReadIds,
      );
    }
  }

  void _handleNotificationProviderChange() {
    if ((_notificationProvider?.hasNew ?? false) == false) return;
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 400), () {
      refresh();
    });
  }

  Map<String, int> get debugCounters => <String, int>{
        'refreshCount': _debugRefreshCount,
        'refreshSkipped': _debugRefreshSkipped,
      };

  List<RecentActivity> _mapActivities(List<dynamic> rawList) {
    final List<RecentActivity> mapped = [];
    final Set<String> seen = <String>{};
    for (final item in rawList) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      try {
        final activity = _mapSingle(map);
        if (activity == null) continue;
        if (seen.add(activity.id)) {
          mapped.add(activity);
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('RecentActivityProvider: failed to map activity: $e');
        }
      }
    }
    mapped.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return mapped;
  }

  List<RecentActivity> _preserveLocalReadState(List<RecentActivity> next) {
    if (_activities.isEmpty) {
      return next;
    }
    final Map<String, RecentActivity> existingById = {
      for (final activity in _activities) activity.id: activity,
    };

    return next.map((activity) {
      final previous = existingById[activity.id];
      if (previous == null) return activity;
      if (previous.isRead && !activity.isRead) {
        return activity.copyWith(isRead: true);
      }
      return activity;
    }).toList();
  }

  List<RecentActivity> _applyLocalReadState(
    List<RecentActivity> activities,
    Set<String> readIds,
  ) =>
      activities.map((activity) {
        if (activity.metadata['source'] == _localNotificationSource &&
            readIds.contains(activity.id) &&
            !activity.isRead) {
          return activity.copyWith(isRead: true);
        }
        return activity;
      }).toList(growable: false);

  RecentActivity? _mapSingle(Map<String, dynamic> raw) {
    final type = _string(raw['type']) ??
        _string(raw['interactionType']) ??
        _string(raw['eventType']) ??
        'system';
    final data = <String, dynamic>{
      ..._extractData(raw['payload']),
      ..._extractData(raw['data']),
    };
    final customMetadata = _extractData(raw['metadata']);
    final sender = _extractData(raw['sender']);

    final actorDisplayName = _string(sender['displayName']) ??
        _string(sender['display_name']) ??
        _string(raw['actorName']) ??
        _string(raw['authorName']);
    final actorUsername = _string(sender['username']) ??
        _string(sender['userName']) ??
        _string(raw['userName']);
    final actorWallet = _string(sender['walletAddress']) ??
        _string(sender['wallet_address']) ??
        _string(sender['wallet']) ??
        _string(sender['id']);
    final actorFormatted = CreatorDisplayFormat.format(
      fallbackLabel: _l10n.notificationSomeoneFallback,
      displayName: actorDisplayName,
      username: actorUsername,
      wallet: actorWallet,
    );
    final actorName = actorFormatted.primary;
    final actorAvatar = _string(sender['avatar']) ??
        _string(sender['avatarUrl']) ??
        _string(raw['actorAvatar']);
    final timestamp = _parseTimestamp(raw['timestamp'] ??
        raw['createdAt'] ??
        raw['time'] ??
        data['timestamp']);
    final id = _string(raw['id']) ??
        _string(raw['notificationId']) ??
        _buildSyntheticId(type, timestamp, actorName, data);
    var category = activityCategoryFromString(type);
    if (category == ActivityCategory.system) {
      final fallbackType = _string(data['interactionType']) ??
          _string(data['eventType']) ??
          _string(data['category']);
      if (fallbackType != null) {
        category = activityCategoryFromString(fallbackType);
      }
    }
    final resolvedTitle =
        _string(raw['title']) ?? _defaultTitle(category, actorName, data);
    final resolvedDescription = _string(raw['message']) ??
        _string(raw['description']) ??
        _string(raw['body']) ??
        _defaultDescription(
          category,
          actorName,
          data,
          activityType: _string(data['eventType']) ??
              _string(data['interactionType']) ??
              _string(data['category']) ??
              type,
        );
    final actionUrl = _string(raw['actionUrl']) ??
        _string(raw['action_url']) ??
        _string(data['actionUrl']) ??
        _string(data['action_url']);
    final explicitRead =
        _bool(raw['isRead']) ?? _bool(raw['is_read']) ?? _bool(raw['read']);
    final explicitUnread = _bool(raw['isUnread']) ?? _bool(raw['is_unread']);
    final isLikelyInAppNotification =
        raw.containsKey('payload') && raw.containsKey('body');
    final isRead = explicitRead ??
        (explicitUnread != null ? !explicitUnread : null) ??
        (isLikelyInAppNotification ? false : true);

    final metadata = <String, dynamic>{
      // Some server notices carry the typed IDs at the top level.
      for (final key in const [
        'postId',
        'post_id',
        'artworkId',
        'artwork_id',
        'eventId',
        'event_id',
        'markerId',
        'marker_id',
        'userId',
        'user_id',
        'conversationId',
        'conversation_id',
        'entityType',
        'entityId',
        'entity_type',
        'entity_id',
        'targetType',
        'targetId',
        'target_type',
        'target_id',
      ])
        if (raw.containsKey(key)) key: raw[key],
      ...customMetadata,
      ...data,
      'type': data['type'] ?? customMetadata['type'] ?? type,
      if (raw.containsKey('source')) 'source': raw['source'],
      if (sender.isNotEmpty) 'sender': sender,
      if (raw.containsKey('extra')) 'extra': raw['extra'],
    };

    return RecentActivity(
      id: id,
      category: category,
      title: resolvedTitle,
      description: resolvedDescription,
      timestamp: timestamp,
      isRead: isRead,
      actorName: actorName,
      actorAvatar: actorAvatar,
      actionUrl: actionUrl,
      metadata: metadata,
    );
  }

  Map<String, dynamic> _extractData(dynamic value) {
    if (value is Map<String, dynamic>) return Map<String, dynamic>.from(value);
    if (value is Map) {
      return value.map((key, dynamic value) => MapEntry(key.toString(), value));
    }
    if (value is String && value.isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map<String, dynamic>) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        return {'raw': value};
      }
    }
    return const <String, dynamic>{};
  }

  String? _string(dynamic value) {
    if (value == null) return null;
    if (value is String) {
      if (value.trim().isEmpty) return null;
      return value;
    }
    return value.toString();
  }

  bool? _bool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return null;
  }

  DateTime _parseTimestamp(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is DateTime) return value;
    if (value is int) {
      final isSeconds = value < 10000000000;
      return DateTime.fromMillisecondsSinceEpoch(
          isSeconds ? value * 1000 : value);
    }
    if (value is num) {
      final millis = value.toInt();
      final isSeconds = millis < 10000000000;
      return DateTime.fromMillisecondsSinceEpoch(
          isSeconds ? millis * 1000 : millis);
    }
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }
    return DateTime.now();
  }

  String _buildSyntheticId(String? type, DateTime timestamp, String? actor,
      Map<String, dynamic> data) {
    final parts = [
      type ?? 'system',
      timestamp.toIso8601String(),
      actor ?? '',
      data['targetId']?.toString() ?? data['postId']?.toString() ?? '',
    ];
    return parts.where((element) => element.isNotEmpty).join('-');
  }

  String _defaultTitle(
      ActivityCategory category, String? actor, Map<String, dynamic> data) {
    final l10n = _l10n;
    switch (category) {
      case ActivityCategory.like:
        return l10n.notificationCommunityLikeTitle;
      case ActivityCategory.comment:
        return l10n.notificationCommunityCommentTitle;
      case ActivityCategory.discovery:
        return l10n.notificationArtworkDiscoveredTitle;
      case ActivityCategory.reward:
        return l10n.recentActivityRecognitionRecordedTitle;
      case ActivityCategory.follow:
        return l10n.notificationFollowerTitle;
      case ActivityCategory.share:
        return l10n.notificationCommunityShareTitle;
      case ActivityCategory.mention:
        return l10n.notificationCommunityMentionTitle;
      case ActivityCategory.nft:
        return l10n.recentActivityArchiveObjectUpdateTitle;
      case ActivityCategory.ar:
        return l10n.recentActivityArEventTitle;
      case ActivityCategory.save:
        return l10n.recentActivitySavedTitle(
          _savedTargetTitle(data).toString(),
        );
      case ActivityCategory.achievement:
        return l10n.recentActivityAchievementUnlockedTitle;
      case ActivityCategory.system:
        return data['title']?.toString() ?? l10n.recentActivitySystemTitle;
    }
  }

  String _defaultDescription(
    ActivityCategory category,
    String? actor,
    Map<String, dynamic> data, {
    String? activityType,
  }) {
    final l10n = _l10n;
    final actorName = actor ?? l10n.notificationSomeoneFallback;
    switch (category) {
      case ActivityCategory.like:
        final targetType = _string(data['targetType'])?.trim().toLowerCase();
        if (targetType == null || targetType == 'post') {
          return l10n.notificationCommunityLikeBody(actorName);
        }
        return switch (targetType) {
          'comment' => l10n.recentActivityLikeCommentDescription(actorName),
          'artwork' => l10n.recentActivityLikeArtworkDescription(actorName),
          _ => l10n.recentActivityLikeOtherDescription(actorName),
        };
      case ActivityCategory.comment:
        final comment = data['commentPreview'] ?? data['comment'];
        return comment == null
            ? l10n.notificationCommunityCommentBody(actorName)
            : l10n.notificationCommunityCommentWithTextBody(
                actorName,
                comment.toString(),
              );
      case ActivityCategory.discovery:
        return data['artworkTitle'] != null
            ? l10n.notificationArtworkDiscoveredTitleOnlyBody(
                data['artworkTitle'],
              )
            : l10n.recentActivityArtworkDiscoveredFallbackDescription;
      case ActivityCategory.reward:
        final amount =
            data['amount'] ?? data['rewards'] ?? data['rewardTokens'];
        return AppConfig.allowsDestination(AppDestination.wallet) &&
                hasExplicitKub8ActivityAmount(
                  data,
                  isAchievement: false,
                  activityType: activityType,
                ) &&
                amount != null
            ? l10n.recentActivityKub8AmountDescription(amount)
            : l10n.recentActivityNewRecognitionDescription;
      case ActivityCategory.follow:
        return l10n.notificationFollowerBody(actorName);
      case ActivityCategory.share:
        return l10n.notificationCommunityShareBody(actorName);
      case ActivityCategory.mention:
        return l10n.notificationCommunityMentionBody(actorName);
      case ActivityCategory.nft:
        final title =
            data['artworkTitle'] ?? l10n.recentActivityFallbackArtworkTitle;
        final status = _string(data['status']);
        return status == null
            ? l10n.recentActivityArchiveObjectFallbackDescription(title)
            : l10n.recentActivityArchiveObjectStatusDescription(status, title);
      case ActivityCategory.ar:
        return data['eventTitle']?.toString() ??
            l10n.recentActivityArFallbackDescription;
      case ActivityCategory.save:
        return l10n.recentActivitySavedDescription(
          actorName,
          _savedTargetTitle(data).toString(),
        );
      case ActivityCategory.achievement:
        final title = data['title']?.toString();
        if (title == null || title.isEmpty) {
          return l10n.recentActivityAchievementUnlockedDescription;
        }
        if (!AppConfig.allowsDestination(AppDestination.wallet) ||
            !hasExplicitKub8ActivityAmount(
              data,
              isAchievement: true,
              activityType: activityType,
            )) {
          return title;
        }
        final amount = data['rewardTokens'] ?? data['amount'];
        return amount == null
            ? title
            : l10n.recentActivityAchievementKub8Description(title, amount);
      case ActivityCategory.system:
        return data['message']?.toString() ??
            l10n.recentActivitySystemFallbackDescription;
    }
  }

  Object _savedTargetTitle(Map<String, dynamic> data) =>
      data['targetTitle'] ??
      data['title'] ??
      data['artworkTitle'] ??
      data['targetType'] ??
      _l10n.recentActivityFallbackItemTitle;

  @override
  void dispose() {
    final profile = _profileProvider;
    final listener = _profileListener;
    if (profile != null && listener != null) profile.removeListener(listener);
    _notificationProvider?.removeListener(_handleNotificationProviderChange);
    _refreshDebounce?.cancel();
    _disposed = true;
    super.dispose();
  }
}
