import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import '../l10n/app_localizations_sl.dart';
import '../services/account_cache_store.dart';
import '../services/account_identity.dart';
import '../models/recent_activity.dart';
import '../config/config.dart';
import '../features/web3/web3_announcement_filter.dart';
import '../features/web3/web3_entry_gate.dart';
import '../utils/reward_semantics.dart';
import '../services/backend_api_service.dart';
import '../services/recent_activity_read_state_store.dart';
import '../services/push_notification_service.dart';
import '../services/user_action_service.dart';
import 'profile_provider.dart';
import 'notification_provider.dart';
import '../utils/creator_display_format.dart';
import '../utils/app_language.dart';

const String _localNotificationSource = 'local_notification';

enum RecentActivityReadSource {
  notifications,
  localNotifications,
  readState,
  actions,
}

bool isActivityAvailable(RecentActivity activity) {
  final destination = AppDestination.resolve(activity);
  final notificationType = activity.metadata['notificationType']?.toString() ??
      activity.metadata['type']?.toString() ??
      activity.category.name;
  return AppConfig.allowsDestination(destination) &&
      Web3EntryGate.canHandleNotificationType(
        notificationType,
        payload: activity.metadata,
      );
}

class RecentActivityProvider extends ChangeNotifier {
  RecentActivityProvider({
    BackendApiService? backendApiService,
    Future<List<Map<String, dynamic>>> Function()? localNotificationsReader,
    Future<Set<String>> Function(String accountId)? localReadStateReader,
    Future<List<Map<String, dynamic>>> Function(String accountId)?
        recentActionsReader,
  })  : _backend = backendApiService ?? BackendApiService(),
        _localNotificationsReader = localNotificationsReader,
        _localReadStateReader = localReadStateReader,
        _recentActionsReader = recentActionsReader {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
  }

  final BackendApiService _backend;
  final PushNotificationService _pushNotifications = PushNotificationService();
  final UserActionService _actions = UserActionService();
  final RecentActivityReadStateStore _readStateStore =
      RecentActivityReadStateStore();
  final Future<List<Map<String, dynamic>>> Function()?
      _localNotificationsReader;
  final Future<Set<String>> Function(String accountId)? _localReadStateReader;
  final Future<List<Map<String, dynamic>>> Function(String accountId)?
      _recentActionsReader;

  final int _maxItems = 60;
  static const Duration _minRefreshInterval = Duration(seconds: 25);
  List<RecentActivity> _activities = const [];
  List<dynamic>? _rawActivityRows;
  List<dynamic> _remoteRows = const [];
  List<dynamic> _localRows = const [];
  List<dynamic> _actionRows = const [];
  Set<String> _localReadIds = <String>{};
  final Set<RecentActivityReadSource> _failedReadSources =
      <RecentActivityReadSource>{};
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
  AccountCacheScope _accountScope = AccountCacheScope.capture();
  bool _disposed = false;
  NotificationProvider? _notificationProvider;
  Listenable? _language;
  Timer? _refreshDebounce;

  AppLocalizations get _l10n => AppLanguage.texts;

  /// Rewrites the loaded rows after the app's language changed.
  void onLanguageChanged() {
    if (_disposed || _rawActivityRows == null) return;
    _rebuildActivities();
    notifyListeners();
  }

  void bindLanguage(Listenable language) {
    _language?.removeListener(onLanguageChanged);
    _language = language..addListener(onLanguageChanged);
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

  @visibleForTesting
  Set<RecentActivityReadSource> get failedReadSources =>
      Set.unmodifiable(_failedReadSources);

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
    _clearSourceData();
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
    if (_disposed) return;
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

  Future<void> refresh({bool force = false}) => _refreshSources(
        RecentActivityReadSource.values.toSet(),
        force: force,
      );

  /// Retries only the reads that failed in the last refresh.
  Future<void> retryFailedReads() {
    final failed = Set<RecentActivityReadSource>.of(_failedReadSources);
    if (failed.isEmpty) return Future<void>.value();
    return _refreshSources(failed, force: true);
  }

  Future<void> _refreshSources(
    Set<RecentActivityReadSource> sources, {
    required bool force,
  }) async {
    if (_disposed) return;
    if (_syncProfileOwner()) _notifyAfterProfileChange();
    final ownerAccountId = _ownerAccountId;
    if (ownerAccountId == null || !_currentOwnerMatches) {
      _activities = const <RecentActivity>[];
      _rawActivityRows = null;
      _clearSourceData();
      _isLoading = false;
      _error = null;
      _initialized = true;
      return;
    }
    if (_isLoading && !force) return;
    final now = DateTime.now();
    if (!force && _lastRefreshStartedAt != null) {
      final elapsed = now.difference(_lastRefreshStartedAt!);
      if (elapsed < _minRefreshInterval) return;
    }
    final ownerEpoch = _ownerEpoch;
    final requestVersion = ++_refreshRequestVersion;
    _lastRefreshStartedAt = now;
    _isLoading = true;
    if (_activities.isEmpty) notifyListeners();

    bool isCurrent() =>
        _isCurrentRefresh(ownerAccountId, ownerEpoch, requestVersion);

    try {
      for (final source in sources) {
        try {
          await _readSource(source, ownerAccountId, isCurrent);
          if (!isCurrent()) return;
          _failedReadSources.remove(source);
        } catch (error, stackTrace) {
          if (!isCurrent()) return;
          _failedReadSources.add(source);
          if (kDebugMode) {
            debugPrint(
                'RecentActivityProvider $source read failed: $error\n$stackTrace');
          }
        }
      }
      if (!isCurrent()) return;
      _rebuildActivities();
      _error = _failedReadSources.isEmpty
          ? null
          : 'Unable to load your recent activity';
      if (sources.contains(RecentActivityReadSource.notifications) &&
          !_failedReadSources
              .contains(RecentActivityReadSource.notifications)) {
        _lastSync = DateTime.now();
      }
      _initialized = true;
    } finally {
      if (isCurrent()) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _readSource(
    RecentActivityReadSource source,
    String accountId,
    bool Function() isCurrent,
  ) async {
    switch (source) {
      case RecentActivityReadSource.notifications:
        {
          await _backend.loadAuthToken();
          if (!isCurrent()) return;
          final hasSession = await _backend.restoreExistingSession();
          if (!isCurrent()) return;
          if (!hasSession) {
            throw StateError('The notification session could not be restored');
          }
          final rows = await _backend.getNotificationsOrThrow(limit: 100);
          if (!isCurrent()) return;
          _remoteRows = rows;
          return;
        }
      case RecentActivityReadSource.localNotifications:
        {
          final rows = await (_localNotificationsReader?.call() ??
              _pushNotifications.getInAppNotifications());
          if (!isCurrent()) return;
          _localRows = [
            for (final item in rows)
              <String, dynamic>{...item, 'source': _localNotificationSource},
          ];
          return;
        }
      case RecentActivityReadSource.readState:
        {
          final ids = await (_localReadStateReader?.call(accountId) ??
              _readStateStore.readLocalNotificationIds(accountId));
          if (!isCurrent()) return;
          _localReadIds = ids;
          return;
        }
      case RecentActivityReadSource.actions:
        {
          final rows = await (_recentActionsReader?.call(accountId) ??
              _actions.getRecentActions(accountId: accountId));
          if (!isCurrent()) return;
          _actionRows = rows;
          return;
        }
    }
  }

  void _rebuildActivities() {
    final rawRows = <dynamic>[..._remoteRows, ..._localRows, ..._actionRows];
    final mapped = _mapActivities(rawRows);
    final persisted = _applyLocalReadState(mapped, _localReadIds);
    final merged = _preserveLocalReadState(persisted);
    _activities = merged.where(isActivityAvailable).take(_maxItems).toList();
    _rawActivityRows = rawRows;
  }

  void _handleAccountIdentityChanged() {
    if (_disposed) return;
    final nextAccountScope = AccountCacheScope.capture();
    if (_accountScope.account == nextAccountScope.account &&
        _accountScope.generation == nextAccountScope.generation) {
      return;
    }
    _accountScope = nextAccountScope;
    _ownerEpoch++;
    _refreshRequestVersion++;
    _initializingAccountId = null;
    _refreshDebounce?.cancel();
    _refreshDebounce = null;

    // Without a profile there is nothing to load, so the empty state is
    // already the settled one. With a profile nothing is loaded here: the
    // session may already belong to the next account while the profile still
    // names the previous one, and a read now would file one account's activity
    // under the other. The profile listener loads once the profile follows.
    final settledWithoutProfile = _profileAccountId() == null;
    final changed = _activities.isNotEmpty ||
        _isLoading ||
        _initialized != settledWithoutProfile ||
        _error != null ||
        _lastSync != null;
    _activities = const [];
    _rawActivityRows = null;
    _clearSourceData();
    _isLoading = false;
    _initialized = settledWithoutProfile;
    _error = null;
    _lastSync = null;
    _lastRefreshStartedAt = null;
    if (changed) notifyListeners();
  }

  void _clearSourceData() {
    _remoteRows = const <dynamic>[];
    _localRows = const <dynamic>[];
    _actionRows = const <dynamic>[];
    _localReadIds = <String>{};
    _failedReadSources.clear();
  }

  /// Mark only notifications as read locally.
  ///
  /// The RecentActivityProvider is a unified timeline (notifications + local
  /// in-app notifications + the user's own actions). Surfaces that are
  /// specifically "Notifications" should mark only notification entries as
  /// read so we don't accidentally mutate the semantics of user-action items.
  Future<void> markAllNotificationsReadLocally() async {
    if (_disposed) return;
    if (!_currentOwnerMatches) return;
    final ownerAccountId = _ownerAccountId!;
    final localReadIds = <String>{
      for (final activity in _activities)
        if (activity.metadata['source'] == _localNotificationSource)
          activity.id,
    };
    _localReadIds.addAll(localReadIds);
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
    if (_disposed) return;
    if ((_notificationProvider?.hasNew ?? false) == false) return;
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 400), () {
      refresh();
    });
  }

  // Old-form ids of id-less local rows, by their current id.
  final Map<String, Set<String>> _legacyLocalIds = <String, Set<String>>{};

  List<RecentActivity> _mapActivities(List<dynamic> rawList) {
    _legacyLocalIds.clear();
    final List<RecentActivity> mapped = [];
    final Set<String> seen = <String>{};
    for (final item in rawList) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      try {
        final activity = _mapSingle(map);
        if (activity == null) continue;
        if (!canShowAnnouncementRow(map)) continue;
        if (_isEmptyPlaceholderRow(map, activity)) continue;
        if (seen.add(activity.id)) {
          mapped.add(activity);
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('RecentActivityProvider: failed to map activity: $e');
        }
      }
    }
    // An old id passes its read mark to one row only. Rows that shared it
    // were shown as one row, the first stored, so that row keeps the mark.
    final claimed = <String>{};
    for (final activity in mapped) {
      _legacyLocalIds[activity.id]
          ?.removeWhere((legacy) => !claimed.add(legacy));
    }
    mapped.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return mapped;
  }

  bool _isEmptyPlaceholderRow(
    Map<String, dynamic> raw,
    RecentActivity activity,
  ) {
    if (activity.category != ActivityCategory.system) return false;
    final data = <String, dynamic>{
      ..._extractData(raw['payload']),
      ..._extractData(raw['data']),
    };
    final type = _string(raw['type']) ??
        _string(raw['interactionType']) ??
        _string(raw['eventType']) ??
        'system';
    final payloadType = _string(data['type']) ?? type;
    final notificationType = (payloadType == 'community_interaction'
            ? _string(data['interactionType']) ?? payloadType
            : payloadType)
        .toLowerCase();
    final typedCategory =
        activityCategoryFromString(type) != ActivityCategory.system ||
            activityCategoryFromString(_string(data['interactionType']) ??
                    _string(data['eventType']) ??
                    _string(data['category']) ??
                    notificationType) !=
                ActivityCategory.system;
    if (typedCategory ||
        notificationType == 'system' ||
        _isCachedPushNotificationType(notificationType)) {
      return false;
    }
    final title = _string(raw['title']);
    final body = _string(raw['body']) ??
        _string(raw['message']) ??
        _string(raw['description']);
    final authoredTitle = _string(data['userAuthoredTitle']);
    final authoredBody = _explicitAnnouncementBody(data);
    final en = AppLocalizationsEn();
    final sl = AppLocalizationsSl();

    bool isFallback(String? value, {required bool titleField}) {
      if (value == null) return true;
      final normalized = value.trim().toLowerCase();
      final fallbacks = titleField
          ? <String>{en.recentActivitySystemTitle, sl.recentActivitySystemTitle}
          : <String>{
              en.recentActivitySystemFallbackDescription,
              sl.recentActivitySystemFallbackDescription,
            };
      if (fallbacks.map((text) => text.toLowerCase()).contains(normalized)) {
        return true;
      }
      return _isMachineLabel(value, raw, data);
    }

    // Keep typed events and any row with human authored/server copy. Exclude
    // only unknown rows whose available fields are empty, machine labels, or
    // the localized generic fallback text. This runs before the feed limit,
    // while _mapSingle remains stable for cached/read-state callers.
    return isFallback(title, titleField: true) &&
        isFallback(body, titleField: false) &&
        isFallback(authoredTitle, titleField: true) &&
        isFallback(authoredBody, titleField: false);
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
            (readIds.contains(activity.id) ||
                (_legacyLocalIds[activity.id]?.any(readIds.contains) ??
                    false)) &&
            !activity.isRead) {
          return activity.copyWith(isRead: true);
        }
        return activity;
      }).toList(growable: false);

  @visibleForTesting
  RecentActivity? mapRowForTesting(Map<String, dynamic> raw) => _mapSingle(raw);

  RecentActivity? _mapSingle(Map<String, dynamic> raw) {
    final rawEvent = Web3EntryGate.enabled
        ? const <String, dynamic>{}
        : _extractData(raw['raw']);
    final type = _string(raw['type']) ??
        _string(raw['interactionType']) ??
        _string(raw['eventType']) ??
        (!Web3EntryGate.enabled
            ? _string(raw['notificationType']) ??
                _string(rawEvent['type']) ??
                _string(rawEvent['interactionType']) ??
                _string(rawEvent['eventType']) ??
                _string(rawEvent['notificationType'])
            : null) ??
        'system';
    final data = <String, dynamic>{
      ..._extractData(rawEvent['payload']),
      ..._extractData(rawEvent['data']),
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
    final rawTimestamp = raw['timestamp'] ??
        raw['createdAt'] ??
        raw['time'] ??
        data['timestamp'];
    final timestamp = _parseTimestamp(rawTimestamp);
    // A row without an id gets one from its raw fields only: the language
    // never changes it, so a read mark survives a language switch.
    final explicitId = _string(raw['id']) ?? _string(raw['notificationId']);
    final id = explicitId ??
        _buildSyntheticId(
          type,
          _stableTimestampKey(rawTimestamp),
          CreatorDisplayFormat.format(
            fallbackLabel: '',
            displayName: actorDisplayName,
            username: actorUsername,
            wallet: actorWallet,
          ).primary,
          data,
          _rawContentKey(raw),
        );
    if (explicitId == null) {
      // The ids earlier builds gave this row: accepted when matching a read
      // mark, never written again.
      final legacy = <String>{};
      final parsed = _parsedTimestampOrNull(rawTimestamp);
      if (parsed != null) {
        for (final fallback in <String>[
          AppLocalizationsEn().notificationSomeoneFallback,
          AppLocalizationsSl().notificationSomeoneFallback,
        ]) {
          legacy.add(_buildSyntheticId(
            type,
            parsed.toIso8601String(),
            CreatorDisplayFormat.format(
              fallbackLabel: fallback,
              displayName: actorDisplayName,
              username: actorUsername,
              wallet: actorWallet,
            ).primary,
            data,
            null,
          ));
        }
        legacy.remove(id);
      }
      if (legacy.isNotEmpty) _legacyLocalIds[id] = legacy;
    }
    final payloadType = _string(data['type']) ?? type;
    final notificationType = (payloadType == 'community_interaction'
            ? _string(data['interactionType']) ?? payloadType
            : payloadType)
        .toLowerCase();
    final gateType = _string(data['type']) ??
        _string(data['interactionType']) ??
        _string(data['eventType']) ??
        _string(data['notificationType']) ??
        _string(rawEvent['type']) ??
        _string(rawEvent['interactionType']) ??
        _string(rawEvent['eventType']) ??
        _string(rawEvent['notificationType']) ??
        notificationType;
    var category = activityCategoryFromString(type);
    if (category == ActivityCategory.system) {
      final fallbackType = _string(data['interactionType']) ??
          _string(data['eventType']) ??
          _string(data['category']) ??
          notificationType;
      category = activityCategoryFromString(fallbackType);
    }
    final isKnownType = category != ActivityCategory.system ||
        notificationType == 'system' ||
        _isCachedPushNotificationType(notificationType);
    final announcementCopy = isKnownType ? null : _announcementCopy(raw, data);
    final own = raw['source'] == 'user_action'
        ? _ownActionCopy(category, {...customMetadata, ...data})
        : null;
    final resolvedTitle = own != null
        ? own.$1
        : isKnownType
            ? _defaultTitle(
                category,
                actorName,
                data,
                notificationType: notificationType,
              )
            : announcementCopy!.$1;
    final resolvedDescription = own != null
        ? own.$2
        : isKnownType
            ? _defaultDescription(
                category,
                actorName,
                data,
                notificationType: notificationType,
                activityType: _string(data['eventType']) ??
                    _string(data['interactionType']) ??
                    _string(data['category']) ??
                    type,
              )
            : announcementCopy!.$2;
    final actionUrl = _string(raw['actionUrl']) ??
        _string(raw['action_url']) ??
        _string(rawEvent['actionUrl']) ??
        _string(rawEvent['action_url']) ??
        _string(data['actionUrl']) ??
        _string(data['action_url']);
    final explicitRead =
        _bool(raw['isRead']) ?? _bool(raw['is_read']) ?? _bool(raw['read']);
    final explicitUnread = _bool(raw['isUnread']) ?? _bool(raw['is_unread']);
    final isLikelyInAppNotification = raw.containsKey('payload') &&
        (raw['source'] == _localNotificationSource || raw.containsKey('body'));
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
      if (!Web3EntryGate.enabled) 'notificationType': gateType,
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

  String _buildSyntheticId(String? type, String timestampKey, String? actor,
      Map<String, dynamic> data, String? contentKey) {
    final parts = [
      type ?? 'system',
      timestampKey,
      actor ?? '',
      data['targetId']?.toString() ?? data['postId']?.toString() ?? '',
      contentKey ?? '',
    ];
    return parts.where((element) => element.isNotEmpty).join('-');
  }

  /// A timestamp that was stored, as stored: parsed when it parses, the raw
  /// text when it does not, nothing when absent. Never the current time.
  DateTime? _parsedTimestampOrNull(dynamic value) {
    if (value is DateTime) return value;
    if (value is num) return _parseTimestamp(value);
    if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
    return null;
  }

  String _stableTimestampKey(dynamic value) {
    final parsed = _parsedTimestampOrNull(value);
    if (parsed != null) return parsed.toIso8601String();
    if (value is String) return value.trim();
    return '';
  }

  /// Short hash of what the row stored (title, body, payload), so two rows
  /// that share type and time stay two rows. No localized text goes in.
  String _rawContentKey(Map<String, dynamic> raw) {
    String text(dynamic value) {
      if (value == null) return '';
      if (value is String) return value;
      try {
        return jsonEncode(value);
      } catch (_) {
        return '';
      }
    }

    final source = '${text(raw['title'])}\u0000${text(raw['body'])}'
        '\u0000${text(raw['payload'])}';
    if (source.replaceAll('\u0000', '').isEmpty) return '';
    var hash = 0x811c9dc5;
    for (final unit in source.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// Title and detail of something the person did. Those rows come without a
  /// sender, and the sentences below speak of what somebody else did.
  (String, String)? _ownActionCopy(
    ActivityCategory category,
    Map<String, dynamic> target,
  ) {
    final l10n = _l10n;
    final isPost = target['targetType'] == 'post';
    // A post has no name: its words are the detail.
    final name = isPost
        ? null
        : _string(target['targetTitle']) ??
            _string(target['artworkTitle']) ??
            _string(target['institutionName']);
    final detail = (isPost
            ? _string(target['targetTitle']) ?? _postExcerpt(target)
            : _string(target['artistName']) ?? _string(target['place'])) ??
        '';
    return switch (category) {
      ActivityCategory.like when isPost => (
          l10n.postDetailPostLikedToast,
          detail
        ),
      ActivityCategory.like when name != null => (
          l10n.recentActivityLikedTitle(name),
          detail
        ),
      ActivityCategory.save => (
          name == null
              ? l10n.recentActivitySavedWithoutTitleTitle
              : l10n.recentActivitySavedTitle(name),
          detail
        ),
      ActivityCategory.follow => (
          name == null
              ? l10n.commonFollowing
              : l10n.recentActivityFollowedTitle(name),
          ''
        ),
      ActivityCategory.share when isPost => (
          l10n.communityComposerPostCreatedToast,
          detail
        ),
      _ => null,
    };
  }

  String _defaultTitle(
    ActivityCategory category,
    String? actor,
    Map<String, dynamic> data, {
    required String notificationType,
  }) {
    final l10n = _l10n;
    switch (notificationType) {
      case 'repost':
        return l10n.notificationCommunityRepostTitle;
      case 'auction':
        return l10n.recentActivityAuctionUpdateTitle;
      case 'collaboration':
        return l10n.recentActivityCollaborationUpdateTitle;
      case 'collab_invite':
        return l10n.recentActivityCollaborationInviteTitle;
      case 'challenge':
        return l10n.recentActivityChallengeTitle;
      case 'staking':
        return l10n.recentActivityStakingUpdateTitle;
    }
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
        final title = _savedTargetTitle(data);
        return title == null
            ? l10n.recentActivitySavedWithoutTitleTitle
            : l10n.recentActivitySavedTitle(title);
      case ActivityCategory.achievement:
        return l10n.recentActivityAchievementUnlockedTitle;
      case ActivityCategory.system:
        return l10n.recentActivitySystemTitle;
    }
  }

  String _defaultDescription(
    ActivityCategory category,
    String? actor,
    Map<String, dynamic> data, {
    required String notificationType,
    String? activityType,
  }) {
    final l10n = _l10n;
    final actorName = actor ?? l10n.notificationSomeoneFallback;
    switch (notificationType) {
      case 'auction':
        return _auctionDescription(data);
      case 'collaboration':
        return _collaborationDescription(data);
      case 'collab_invite':
        final inviter = _payloadActor(data, 'inviterName');
        final title = _contentText(data['entityTitle']);
        return title == null
            ? l10n.recentActivityCollaborationInvitedWithoutTitleDescription(
                inviter,
              )
            : l10n.recentActivityCollaborationInviteDescription(inviter, title);
      case 'challenge':
        return _challengeDescription(data);
      case 'staking':
        return _stakingDescription(data);
    }
    switch (category) {
      case ActivityCategory.like:
        final targetType = _string(data['targetType'])?.trim().toLowerCase();
        final postExcerpt = _postExcerpt(data);
        if (targetType == null || targetType == 'post') {
          if (postExcerpt != null) {
            return l10n.notificationCommunityLikeWithPostTextBody(
              actorName,
              postExcerpt,
            );
          }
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
        final artworkTitle = _contentText(data['artworkTitle']);
        return artworkTitle != null
            ? l10n.notificationArtworkDiscoveredTitleOnlyBody(
                artworkTitle,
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
        final postExcerpt = _postExcerpt(data);
        if (postExcerpt != null) {
          return switch (notificationType) {
            'repost' => l10n.notificationCommunityRepostWithPostTextBody(
                actorName,
                postExcerpt,
              ),
            _ => l10n.notificationCommunityShareWithPostTextBody(
                actorName,
                postExcerpt,
              ),
          };
        }
        if (notificationType == 'repost') {
          return l10n.notificationCommunityRepostBody(actorName);
        }
        return l10n.notificationCommunityShareBody(actorName);
      case ActivityCategory.mention:
        final postExcerpt = _postExcerpt(data);
        if (postExcerpt != null) {
          return l10n.notificationCommunityMentionWithPostTextBody(
            actorName,
            postExcerpt,
          );
        }
        return l10n.notificationCommunityMentionBody(actorName);
      case ActivityCategory.nft:
        final title = _contentText(data['artworkTitle']) ??
            l10n.recentActivityFallbackArtworkTitle;
        return switch (_string(data['status'])?.trim().toLowerCase()) {
          'started' => l10n.recentActivityArchiveObjectStartedDescription(
              title,
            ),
          'success' => l10n.recentActivityArchiveObjectSucceededDescription(
              title,
            ),
          'failed' => l10n.recentActivityArchiveObjectFailedDescription(
              title,
            ),
          _ => l10n.recentActivityArchiveObjectFallbackDescription(title),
        };
      case ActivityCategory.ar:
        final eventTitle = _contentText(data['eventTitle']) ??
            _contentText(data['artworkTitle']);
        return eventTitle == null
            ? l10n.recentActivityArFallbackDescription
            : l10n.recentActivityArEventDescription(eventTitle);
      case ActivityCategory.save:
        final title = _savedTargetTitle(data);
        return title == null
            ? l10n.recentActivitySavedWithoutTitleDescription
            : l10n.recentActivitySavedDescription(actorName, title);
      case ActivityCategory.achievement:
        final achievementCode = _string(data['achievementId']) ??
            _string(data['achievementCode']) ??
            _string(data['code']);
        final title = PushNotificationService.localizedAchievementTitle(
          l10n,
          achievementCode,
        );
        if (title == null || title.isEmpty) {
          return l10n.recentActivityAchievementUnlockedDescription;
        }
        if (!AppConfig.allowsDestination(AppDestination.wallet) ||
            !hasExplicitKub8ActivityAmount(
              data,
              isAchievement: true,
              activityType: activityType,
            )) {
          return l10n.recentActivityAchievementUnlockedWithTitleDescription(
            title,
          );
        }
        final amount = data['rewardTokens'] ?? data['amount'];
        return amount == null
            ? l10n.recentActivityAchievementUnlockedWithTitleDescription(
                title,
              )
            : l10n.recentActivityAchievementKub8Description(title, amount);
      case ActivityCategory.system:
        return l10n.recentActivitySystemFallbackDescription;
    }
  }

  String? _savedTargetTitle(Map<String, dynamic> data) =>
      _contentText(data['targetTitle']) ??
      _genericTargetText(data['title'], data) ??
      _contentText(data['artworkTitle']);

  bool _isCachedPushNotificationType(String type) =>
      cachedPushNotificationTypes.contains(type.trim().toLowerCase());

  (String, String) _announcementCopy(
    Map<String, dynamic> raw,
    Map<String, dynamic> data,
  ) {
    final l10n = _l10n;
    final rawTitle = _string(raw['title']);
    final rawBody = _string(raw['body']) ??
        _string(raw['message']) ??
        _string(raw['description']);
    final title = _hasMatchingAnnouncementLocale(raw, data)
        ? _announcementText(rawTitle, raw, data)
        : _string(data['userAuthoredTitle']);
    final body = _hasMatchingAnnouncementLocale(raw, data)
        ? _announcementText(rawBody, raw, data)
        : _explicitAnnouncementBody(data);
    // The list leaves such a row out (canShowAnnouncementRow). A row mapped any
    // other way still never prints it.
    final namesWeb3 = !Web3EntryGate.enabled &&
        (Web3EntryGate.mentionsWeb3(title) || Web3EntryGate.mentionsWeb3(body));
    if (namesWeb3 || (title == null && body == null)) {
      return (
        l10n.recentActivitySystemTitle,
        l10n.recentActivitySystemFallbackDescription,
      );
    }
    return (
      title ?? l10n.recentActivitySystemTitle,
      body ?? l10n.recentActivitySystemFallbackDescription,
    );
  }

  bool _hasMatchingAnnouncementLocale(
    Map<String, dynamic> raw,
    Map<String, dynamic> data,
  ) {
    final appLanguage = _l10n.localeName.toLowerCase();
    const localeFields = <String>{
      'locale',
      'language',
      'languageCode',
      'contentLocale',
      'contentLanguage',
    };
    for (final fields in <Map<String, dynamic>>[raw, data]) {
      for (final key in localeFields) {
        final value = _string(fields[key]);
        if (value == null) continue;
        final language = value.trim().toLowerCase().replaceAll('_', '-');
        if (language == appLanguage || language.startsWith('$appLanguage-')) {
          return true;
        }
      }
    }
    return false;
  }

  String? _explicitAnnouncementBody(Map<String, dynamic> data) {
    for (final key in const <String>[
      'userAuthoredBody',
      'postPreview',
      'postText',
      'postContent',
      'contentPreview',
    ]) {
      final value = _string(data[key]);
      if (value != null) return value;
    }
    return null;
  }

  String? _announcementText(
    String? value,
    Map<String, dynamic> raw,
    Map<String, dynamic> data,
  ) {
    if (value == null || _isMachineLabel(value, raw, data)) return null;
    return value;
  }

  bool _isMachineLabel(
    String value,
    Map<String, dynamic> raw,
    Map<String, dynamic> data,
  ) {
    final normalized = value.trim().toLowerCase();
    if (RegExp(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)+$').hasMatch(normalized)) {
      return true;
    }
    const enumFields = <String>{
      'type',
      'interactionType',
      'eventType',
      'category',
      'targetType',
      'status',
      'entityType',
      'role',
    };
    for (final fields in <Map<String, dynamic>>[raw, data]) {
      for (final key in enumFields) {
        final candidate = _string(fields[key]);
        if (candidate != null && candidate.trim().toLowerCase() == normalized) {
          return true;
        }
      }
    }
    return const <String>{
      'institution',
      'artwork',
      'event',
      'exhibition',
      'pending',
      'approved',
      'rejected',
      'active',
      'inactive',
      'started',
      'success',
      'failed',
      'completed',
      'processing',
      'published',
      'draft',
      'cancelled',
    }.contains(normalized);
  }

  String? _contentText(dynamic value) => _string(value);

  String? _genericTargetText(dynamic value, Map<String, dynamic> data) {
    final text = _string(value);
    if (text == null) return null;
    final rawContext = <String, dynamic>{'type': data['type']};
    return _isMachineLabel(text, rawContext, data) ? null : text;
  }

  String? _postExcerpt(Map<String, dynamic> data) =>
      _string(data['postExcerpt']) ??
      _string(data['postPreview']) ??
      _string(data['postText']) ??
      _string(data['postContent']) ??
      _string(data['contentPreview']);

  String _payloadActor(Map<String, dynamic> data, String key) =>
      _string(data[key])?.trim().isNotEmpty == true
          ? _string(data[key])!.trim()
          : _l10n.notificationSomeoneFallback;

  String _auctionDescription(Map<String, dynamic> data) {
    final l10n = _l10n;
    final title = _contentText(data['artworkTitle'])?.trim();
    final amount = data['currentBid'];
    final amountMissing = _isMissingDisplayValue(amount);
    final bidderName = _payloadActor(data, 'bidderName');
    return switch (_string(data['eventType'])?.trim().toLowerCase()) {
      'started' => title == null
          ? l10n.recentActivityAuctionStartedWithoutTitleDescription
          : l10n.recentActivityAuctionStartedDescription(title),
      'bid_placed' => amountMissing
          ? title == null
              ? l10n.recentActivityAuctionBidPlacedWithoutDetailsDescription(
                  bidderName,
                )
              : l10n.recentActivityAuctionBidPlacedWithoutAmountDescription(
                  bidderName,
                  title,
                )
          : title == null
              ? l10n.recentActivityAuctionBidPlacedWithoutTitleDescription(
                  bidderName,
                  amount,
                )
              : l10n.recentActivityAuctionBidPlacedDescription(
                  bidderName,
                  amount,
                  title,
                ),
      'outbid' => title == null
          ? l10n.recentActivityAuctionOutbidWithoutTitleDescription
          : l10n.recentActivityAuctionOutbidDescription(title),
      'won' => title == null
          ? l10n.recentActivityAuctionWonWithoutTitleDescription
          : l10n.recentActivityAuctionWonDescription(title),
      'ended' => title == null
          ? l10n.recentActivityAuctionEndedWithoutTitleDescription
          : l10n.recentActivityAuctionEndedDescription(title),
      _ => l10n.recentActivitySystemFallbackDescription,
    };
  }

  String _collaborationDescription(Map<String, dynamic> data) {
    final l10n = _l10n;
    final title = _contentText(data['projectTitle'])?.trim();
    final collaboratorName = _payloadActor(data, 'collaboratorName');
    return switch (_string(data['eventType'])?.trim().toLowerCase()) {
      'invited' => title == null
          ? l10n.recentActivityCollaborationInvitedWithoutTitleDescription(
              collaboratorName,
            )
          : l10n.recentActivityCollaborationInvitedDescription(
              collaboratorName,
              title,
            ),
      'contribution' => title == null
          ? l10n.recentActivityCollaborationContributionWithoutTitleDescription(
              collaboratorName,
            )
          : l10n.recentActivityCollaborationContributionDescription(
              collaboratorName,
              title,
            ),
      'completed' => title == null
          ? l10n.recentActivityCollaborationCompletedWithoutTitleDescription
          : l10n.recentActivityCollaborationCompletedDescription(title),
      _ => l10n.recentActivitySystemFallbackDescription,
    };
  }

  String _challengeDescription(Map<String, dynamic> data) {
    final l10n = _l10n;
    final title = _contentText(data['challengeTitle'])?.trim();
    final progress = data['progress'];
    final total = data['total'];
    final countsMissing =
        _isMissingDisplayValue(progress) || _isMissingDisplayValue(total);
    return switch (_string(data['eventType'])?.trim().toLowerCase()) {
      'available' => title == null
          ? l10n.recentActivityChallengeAvailableWithoutTitleDescription
          : l10n.recentActivityChallengeAvailableDescription(title),
      'progress' => countsMissing
          ? l10n.recentActivityChallengeProgressWithoutCountsDescription
          : title == null
              ? l10n.recentActivityChallengeProgressWithoutTitleDescription(
                  progress,
                  total,
                )
              : l10n.recentActivityChallengeProgressDescription(
                  title,
                  progress,
                  total,
                ),
      'completed' => title == null
          ? l10n.recentActivityChallengeCompletedWithoutTitleDescription
          : l10n.recentActivityChallengeCompletedDescription(title),
      _ => l10n.recentActivitySystemFallbackDescription,
    };
  }

  String _stakingDescription(Map<String, dynamic> data) {
    final l10n = _l10n;
    final pool = _contentText(data['poolName'])?.trim();
    final amount = data['rewardAmount'];
    final amountMissing = _isMissingDisplayValue(amount);
    return switch (_string(data['eventType'])?.trim().toLowerCase()) {
      'reward' => amountMissing
          ? pool == null
              ? l10n.recentActivityStakingRewardWithoutDetailsDescription
              : l10n.recentActivityStakingRewardWithoutAmountDescription(pool)
          : pool == null
              ? l10n.recentActivityStakingRewardWithoutPoolDescription(amount)
              : l10n.recentActivityStakingRewardDescription(amount, pool),
      'unstake_ready' => pool == null
          ? l10n.recentActivityStakingUnstakeReadyWithoutPoolDescription
          : l10n.recentActivityStakingUnstakeReadyDescription(pool),
      'pool_update' => pool == null
          ? l10n.recentActivityStakingPoolUpdateWithoutNameDescription
          : l10n.recentActivityStakingPoolUpdateDescription(pool),
      _ => l10n.recentActivitySystemFallbackDescription,
    };
  }

  bool _isMissingDisplayValue(Object? value) =>
      value == null || (value is String && value.trim().isEmpty);

  @override
  void dispose() {
    _disposed = true;
    _ownerEpoch++;
    _refreshRequestVersion++;
    _initializingAccountId = null;
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
    final profile = _profileProvider;
    final listener = _profileListener;
    if (profile != null && listener != null) profile.removeListener(listener);
    _notificationProvider?.removeListener(_handleNotificationProviderChange);
    _language?.removeListener(onLanguageChanged);
    _refreshDebounce?.cancel();
    super.dispose();
  }
}
