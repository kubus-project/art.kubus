import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import '../l10n/app_localizations_sl.dart';
import '../services/account_cache_store.dart';
import '../services/account_identity.dart';
import '../models/recent_activity.dart';
import '../config/config.dart';
import '../utils/reward_semantics.dart';
import '../services/backend_api_service.dart';
import '../services/push_notification_service.dart';
import '../services/user_action_service.dart';
import 'notification_provider.dart';
import '../utils/creator_display_format.dart';

bool isActivityAvailable(RecentActivity activity) =>
    AppConfig.allowsDestination(AppDestination.resolve(activity));

class RecentActivityProvider extends ChangeNotifier {
  RecentActivityProvider({
    BackendApiService? backendApiService,
    PushNotificationService? pushNotificationService,
    UserActionService? userActionService,
  })  : _backend = backendApiService ?? BackendApiService(),
        _pushNotifications =
            pushNotificationService ?? PushNotificationService(),
        _actions = userActionService ?? UserActionService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
  }

  final BackendApiService _backend;
  final PushNotificationService _pushNotifications;
  final UserActionService _actions;

  final int _maxItems = 60;
  static const Duration _minRefreshInterval = Duration(seconds: 25);
  List<RecentActivity> _activities = const [];
  bool _isLoading = false;
  bool _initialized = false;
  String? _error;
  DateTime? _lastSync;
  DateTime? _lastRefreshStartedAt;
  AccountCacheScope _accountScope = AccountCacheScope.capture();
  int _sessionGeneration = 0;
  int _refreshRequestVersion = 0;
  int? _initializingSession;
  int _initializationRequestVersion = 0;
  bool _disposed = false;
  NotificationProvider? _notificationProvider;
  Timer? _refreshDebounce;

  int _debugRefreshCount = 0;
  int _debugRefreshSkipped = 0;

  AppLocalizations get _l10n {
    final languageCode =
        ui.PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    return languageCode == 'sl' ? AppLocalizationsSl() : AppLocalizationsEn();
  }

  List<RecentActivity> get activities => List.unmodifiable(_activities);
  List<RecentActivity> get unreadActivities =>
      List.unmodifiable(_activities.where((activity) => !activity.isRead));
  bool get isLoading => _isLoading;
  bool get initialized => _initialized;
  String? get error => _error;
  DateTime? get lastSync => _lastSync;
  bool get hasUnread => _activities.any((activity) => !activity.isRead);

  Future<void> initialize({bool force = false}) async {
    if (_disposed) return;
    final session = _sessionGeneration;
    if (_initializingSession == session) return;
    if (_initialized && !force) return;
    final requestVersion = ++_initializationRequestVersion;
    _initializingSession = session;
    try {
      await refresh(force: true);
      if (requestVersion != _initializationRequestVersion ||
          session != _sessionGeneration) {
        return;
      }
      _initialized = true;
    } finally {
      if (requestVersion == _initializationRequestVersion &&
          _initializingSession == session) {
        _initializingSession = null;
      }
    }
  }

  void bindNotificationProvider(NotificationProvider? provider) {
    if (_disposed) return;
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
    if (_disposed) return;
    if (_isLoading && !force) return;
    final session = _sessionGeneration;
    final now = DateTime.now();
    if (!force && _lastRefreshStartedAt != null) {
      final elapsed = now.difference(_lastRefreshStartedAt!);
      if (elapsed < _minRefreshInterval) {
        _debugRefreshSkipped++;
        return;
      }
    }
    _lastRefreshStartedAt = now;
    final requestVersion = ++_refreshRequestVersion;
    _isLoading = true;
    if (_activities.isEmpty) {
      notifyListeners();
    }

    try {
      await _backend.loadAuthToken();
      if (!_isCurrentRefresh(session, requestVersion)) return;
      final hasSession = await _backend.restoreExistingSession();
      if (!_isCurrentRefresh(session, requestVersion)) return;
      final remote = hasSession
          ? await _backend.getNotifications(limit: 100)
          : const <Map<String, dynamic>>[];
      if (!_isCurrentRefresh(session, requestVersion)) return;
      final local = await _pushNotifications.getInAppNotifications();
      if (!_isCurrentRefresh(session, requestVersion)) return;
      final actions = await _actions.getRecentActions(limit: 30);
      if (!_isCurrentRefresh(session, requestVersion)) return;
      final mapped = _mapActivities([...remote, ...local, ...actions]);
      final merged = _preserveLocalReadState(mapped);
      _activities = merged.where(isActivityAvailable).take(_maxItems).toList();
      _lastSync = DateTime.now();
      _error = null;
      _debugRefreshCount++;
    } catch (e, st) {
      if (!_isCurrentRefresh(session, requestVersion)) return;
      if (kDebugMode) {
        debugPrint('RecentActivityProvider.refresh error: $e\n$st');
      }
      _error = 'Unable to load your recent activity';
    } finally {
      if (_isCurrentRefresh(session, requestVersion)) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  bool _isCurrentRefresh(int session, int requestVersion) =>
      !_disposed &&
      session == _sessionGeneration &&
      requestVersion == _refreshRequestVersion;

  void _handleAccountIdentityChanged() {
    if (_disposed) return;
    final nextAccountScope = AccountCacheScope.capture();
    if (_accountScope.account == nextAccountScope.account &&
        _accountScope.generation == nextAccountScope.generation) {
      return;
    }
    _accountScope = nextAccountScope;
    _sessionGeneration++;
    _refreshRequestVersion++;
    _initializationRequestVersion++;
    _initializingSession = null;
    _refreshDebounce?.cancel();
    _refreshDebounce = null;

    final changed = _activities.isNotEmpty ||
        _isLoading ||
        _initialized ||
        _error != null ||
        _lastSync != null;
    _activities = const [];
    _isLoading = false;
    _initialized = false;
    _error = null;
    _lastSync = null;
    _lastRefreshStartedAt = null;
    if (changed) notifyListeners();
  }

  void markAllReadLocally() {
    if (_disposed) return;
    if (!hasUnread) return;
    _activities = _activities
        .map((activity) =>
            activity.isRead ? activity : activity.copyWith(isRead: true))
        .toList(growable: false);
    notifyListeners();
  }

  /// Mark only notifications as read locally.
  ///
  /// The RecentActivityProvider is a unified timeline (notifications + local
  /// in-app notifications + the user's own actions). Surfaces that are
  /// specifically "Notifications" should mark only notification entries as
  /// read so we don't accidentally mutate the semantics of user-action items.
  void markAllNotificationsReadLocally() {
    if (_disposed) return;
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
  }

  void _handleNotificationProviderChange() {
    if (_disposed) return;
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
        return 'New Like';
      case ActivityCategory.comment:
        return 'New Comment';
      case ActivityCategory.discovery:
        return 'Artwork Discovered';
      case ActivityCategory.reward:
        return l10n.recentActivityRecognitionRecordedTitle;
      case ActivityCategory.follow:
        return 'New Follower';
      case ActivityCategory.share:
        return 'Post Shared';
      case ActivityCategory.mention:
        return 'You were mentioned';
      case ActivityCategory.nft:
        return l10n.recentActivityArchiveObjectUpdateTitle;
      case ActivityCategory.ar:
        return 'AR Event';
      case ActivityCategory.save:
        final targetTitle = data['targetTitle'] ??
            data['title'] ??
            data['artworkTitle'] ??
            data['targetType'] ??
            'item';
        return 'Saved ${targetTitle.toString()}';
      case ActivityCategory.achievement:
        return 'Achievement Unlocked';
      case ActivityCategory.system:
        return data['title']?.toString() ?? 'Activity';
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
        return '$actorName liked your ${data['targetType'] ?? 'post'}';
      case ActivityCategory.comment:
        final comment = data['commentPreview'] ?? data['comment'];
        final snippet = comment?.toString() ?? 'commented on your post';
        return '$actorName: $snippet';
      case ActivityCategory.discovery:
        return data['artworkTitle'] != null
            ? 'Discovered ${data['artworkTitle']}'
            : 'A new artwork was discovered';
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
        return '$actorName started following you';
      case ActivityCategory.share:
        return '$actorName shared your post';
      case ActivityCategory.mention:
        return '$actorName mentioned you';
      case ActivityCategory.nft:
        final status = data['status'] ?? 'update';
        return l10n.recentActivityArchiveObjectStatusDescription(
          status,
          data['artworkTitle'] ?? l10n.recentActivityFallbackArtworkTitle,
        );
      case ActivityCategory.ar:
        return data['eventTitle']?.toString() ?? 'New AR activity nearby';
      case ActivityCategory.save:
        final targetTitle = data['targetTitle'] ??
            data['title'] ??
            data['artworkTitle'] ??
            data['targetType'] ??
            'item';
        return '$actorName saved ${targetTitle.toString()}';
      case ActivityCategory.achievement:
        final title = data['title']?.toString();
        if (title == null || title.isEmpty) {
          return 'You unlocked a new achievement';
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
        return data['message']?.toString() ?? 'Stay tuned for more updates';
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionGeneration++;
    _refreshRequestVersion++;
    _initializationRequestVersion++;
    _initializingSession = null;
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
    _notificationProvider?.removeListener(_handleNotificationProviderChange);
    _refreshDebounce?.cancel();
    super.dispose();
  }
}
