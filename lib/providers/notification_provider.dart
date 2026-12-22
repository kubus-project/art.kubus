import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';
import '../features/web3/web3_announcement_filter.dart';
import '../features/web3/web3_entry_gate.dart';
import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import '../l10n/app_localizations_sl.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/stored_wallet_address.dart';
import '../services/socket_service.dart';
import '../services/push_notification_service.dart';
import '../utils/wallet_utils.dart';
import 'app_refresh_provider.dart';

String _normalizeIdentity(String? value) => (value ?? '').trim().toLowerCase();

/// A wallet's comparison key. 0x (EVM) addresses are hex, so their case is
/// folded. Other wallets (base58) are case-sensitive and compare as they are.
String _walletKey(String? wallet) {
  final value = WalletUtils.canonical(wallet);
  if (value.isEmpty) return '';
  return RegExp(r'^0x', caseSensitive: false).hasMatch(value)
      ? value.toLowerCase()
      : value;
}

/// Decides whether a socket payload is addressed to the current session.
///
/// - A payload that names an account (`recipientUserId`) is the session's when
///   the session's account id is known and equal. A wallet match never stands in
///   for a known account id, so a walletless session matches on its UUID alone.
///   When the session's account id is unknown (a token with no id claim), the
///   payload's recipient wallet equal to the session's wallet is the proof.
/// - A wallet-only payload (no `recipientUserId`) is the session's when both
///   wallets are known and equal (see [_walletKey] for the case rule).
/// - Empty or null identities never match.
/// - A payload that names neither is unaddressed. The server emits it only to
///   the owner's socket room, and that room is the gate.
bool isNotificationForCurrentIdentity({
  String? recipientUserId,
  String? recipientWallet,
  String? sessionAccountId,
  String? sessionWallet,
}) {
  final payloadUserId = _normalizeIdentity(recipientUserId);
  final payloadWallet = _walletKey(recipientWallet);
  if (payloadUserId.isEmpty && payloadWallet.isEmpty) return true;
  final sessionWalletKey = _walletKey(sessionWallet);
  final walletMatches = payloadWallet.isNotEmpty &&
      sessionWalletKey.isNotEmpty &&
      payloadWallet == sessionWalletKey;
  if (payloadUserId.isNotEmpty) {
    final sessionUserId = _normalizeIdentity(sessionAccountId);
    if (sessionUserId.isNotEmpty) return payloadUserId == sessionUserId;
    return walletMatches;
  }
  return walletMatches;
}

class NotificationProvider extends ChangeNotifier {
  final BackendApiService _backend = BackendApiService();
  final SocketService _socket = SocketService();
  final PushNotificationService _pushService;

  // Community notifications (likes, comments, follows)
  int _communityUnreadCount = 0;
  int _messageUnreadCount = 0;

  bool _hasNew = false;
  int _lastNotifVersion = 0;
  int _lastGlobalVersion = 0;
  AppRefreshProvider? _boundRefreshProvider;
  VoidCallback? _refreshListener;
  bool _initialized = false;
  bool _initializing = false;
  bool _refreshInFlight = false;
  bool _socketListenersRegistered = false;
  bool _summarySocketListenerRegistered = false;
  bool _connectListenerRegistered = false;
  String? _currentWallet;
  String? _currentAccountId;
  int _summaryRevision = 0;
  int _summaryRequestVersion = 0;
  final Set<String> _shownEventIds = <String>{};
  Timer? _scheduledServerSync;
  DateTime? _scheduledServerSyncDueAt;
  Timer? _cadenceTimer;
  Duration? _cadenceInterval;
  DateTime? _lastSubscriptionCheckAt;
  DateTime? _lastServerSync;
  final Duration _minServerSyncInterval = const Duration(seconds: 8);
  final Duration _degradedForegroundCadence = const Duration(seconds: 55);
  final Duration _degradedBackgroundCadence = const Duration(seconds: 150);
  final Duration _healthySocketCadence = const Duration(minutes: 5);
  final Duration _subscriptionCheckInterval = const Duration(minutes: 3);

  @visibleForTesting
  static int? parseOptionalNonNegativeInt(Object? value) {
    if (value is num) {
      if (!value.isFinite || value < 0 || value != value.truncateToDouble()) {
        return null;
      }
      return value.toInt();
    }
    final text = value?.toString().trim() ?? '';
    final parsedInt = int.tryParse(text);
    if (parsedInt != null) return parsedInt < 0 ? null : parsedInt;
    final parsedDouble = double.tryParse(text);
    if (parsedDouble == null ||
        !parsedDouble.isFinite ||
        parsedDouble < 0 ||
        parsedDouble != parsedDouble.truncateToDouble()) {
      return null;
    }
    return parsedDouble.toInt();
  }

  @visibleForTesting
  static double? parseOptionalNonNegativeDouble(Object? value) {
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString().trim() ?? '');
    return parsed != null && parsed.isFinite && parsed >= 0 ? parsed : null;
  }

  int _debugCadenceTicks = 0;
  int _debugSyncs = 0;
  int _debugSkippedSyncs = 0;
  // A wallet alone may request a notification session, so it counts here. This
  // gates network work only; nothing in the UI reads it as "signed in".
  bool get _hasAuthContext =>
      _backend.hasAuthSession || ((_currentWallet ?? '').isNotEmpty);

  AppLocalizations get _l10n {
    final languageCode =
        ui.PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    return languageCode == 'sl' ? AppLocalizationsSl() : AppLocalizationsEn();
  }

  // Web counts use the backend summary. Store builds filter unread notification
  // rows by destination and retain the summary's separate message count.
  // ChatProvider still owns conversation row state.
  int get unreadCount => _communityUnreadCount;
  int get messageUnreadCount => _messageUnreadCount;
  int get totalUnreadCount => _communityUnreadCount + _messageUnreadCount;
  bool get hasNew => _hasNew;

  NotificationProvider({PushNotificationService? pushService})
      : _pushService = pushService ?? PushNotificationService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    // Defer heavy work until the widget tree is ready; initialization is invoked
    // explicitly from ArtKubus after providers mount. This constructor must not
    // start async work so unit tests/builds without Material bindings stay safe.
  }

  Future<void> initialize({String? walletOverride, bool force = false}) async {
    if (_initializing) return;
    _initializing = true;

    debugPrint('NotificationProvider.initialize: START force=$force');

    try {
      try {
        await _backend.loadAuthToken();
      } catch (e) {
        debugPrint('NotificationProvider.initialize: loadAuthToken failed: $e');
      }

      final hasSession = await _backend.restoreExistingSession();
      if (!hasSession) {
        if (kDebugMode) {
          debugPrint(
            'NotificationProvider.initialize: skipping protected init - no restored auth session',
          );
        }
        _resetSessionState(clearUnreadCount: true);
        return;
      }

      final resolvedWallet = await _resolveWallet(walletOverride);
      final normalizedWallet = WalletUtils.normalize(resolvedWallet);
      final claims = _backend.getCurrentAuthTokenClaims();
      final rawAccountId =
          (claims?['id'] ?? claims?['user_id'] ?? claims?['sub'])
              ?.toString()
              .trim();
      final accountId =
          rawAccountId == null || rawAccountId.isEmpty ? null : rawAccountId;
      final walletChanged =
          _initialized && !WalletUtils.equals(normalizedWallet, _currentWallet);
      final accountChanged = _initialized && accountId != _currentAccountId;

      debugPrint(
        'NotificationProvider.initialize: wallet=$normalizedWallet, changed=$walletChanged',
      );

      // Always register listeners (idempotent)
      _registerSocketListeners();

      if (_initialized && !force && !walletChanged && !accountChanged) {
        debugPrint(
          'NotificationProvider.initialize: already initialized, skipping',
        );
        return;
      }

      if ((_initialized && walletChanged) || accountChanged) {
        _resetSessionState(clearUnreadCount: true);
      } else {
        _stopAutoRefreshLoop();
        _scheduledServerSync?.cancel();
        _scheduledServerSync = null;
        _scheduledServerSyncDueAt = null;
      }
      _currentWallet = normalizedWallet.isEmpty ? null : normalizedWallet;
      _currentAccountId = accountId;
      _initialized = true;

      // Ensure socket connection is alive. ChatProvider already connects, but
      // calling connect() again is safe and will no-op when already connected.
      try {
        await _socket.connect(_backend.baseUrl);
        // Ensure we are subscribed to the session's personal room so incoming
        // notifications are delivered. A walletless session subscribes by account.
        try {
          await _subscribePersonalRoom();
        } catch (e) {
          debugPrint(
            'NotificationProvider.initialize: subscribe to user room failed: $e',
          );
        }
        debugPrint('NotificationProvider.initialize: socket connected');
      } catch (e) {
        debugPrint(
          'NotificationProvider.initialize: socket connect failed: $e',
        );
      }

      // Refresh unread count immediately so UI reflects backend state.
      await refresh(force: true);
      _ensureCadenceTimer(forceRestart: true);
      debugPrint(
        'NotificationProvider.initialize: COMPLETE, unread=$_communityUnreadCount',
      );
    } finally {
      _initializing = false;
    }
  }

  Future<String?> _resolveWallet(String? override) async {
    if (!AppConfig.web3Enabled) return null;
    if (override != null && override.isNotEmpty) return override;
    try {
      if (_backend.hasAuthSession) {
        final me = await _backend.getMyProfile();
        if (me['success'] == true && me['data'] != null) {
          final data = me['data'] as Map<String, dynamic>;
          final wallet = (data['wallet_address'] ??
                  data['walletAddress'] ??
                  data['wallet'])
              ?.toString();
          if (wallet != null && wallet.isNotEmpty) return wallet;
        }
      }
    } catch (e) {
      debugPrint(
        'NotificationProvider._resolveWallet: getMyProfile failed: $e',
      );
    }

    // A cached wallet can belong to the account that used this device before
    // the current walletless account. Never use it as a room identity when the
    // authenticated token names an account but has no wallet claim.
    final claims = _backend.getCurrentAuthTokenClaims();
    final accountId = (claims?['id'] ?? claims?['user_id'] ?? claims?['sub'])
        ?.toString()
        .trim();
    if (accountId != null && accountId.isNotEmpty) return null;

    final tokenWallet = _backend.getCurrentAuthWalletAddress();
    if (tokenWallet != null && tokenWallet.isNotEmpty) return tokenWallet;

    try {
      final prefs = await SharedPreferences.getInstance();
      return StoredWalletAddress.read(
          prefs, const <String>['wallet_address', 'wallet']);
    } catch (e) {
      debugPrint('NotificationProvider._resolveWallet: prefs read failed: $e');
    }
    return null;
  }

  @visibleForTesting
  Future<String?> resolveWalletForTesting(String? override) =>
      _resolveWallet(override);

  void _registerSocketListeners() {
    if (!_socketListenersRegistered) {
      _socket.addNotificationListener(_handleSocketNotification);
      _socketListenersRegistered = true;
      debugPrint('NotificationProvider: notification listener registered');
    }
    if (!_summarySocketListenerRegistered) {
      _socket.addUnreadSummaryListener(_handleUnreadSummary);
      _summarySocketListenerRegistered = true;
    }
    if (!_connectListenerRegistered) {
      _socket.addConnectListener(_handleSocketReconnect);
      _connectListenerRegistered = true;
    }
  }

  void _resetSessionState({required bool clearUnreadCount}) {
    _scheduledServerSync?.cancel();
    _scheduledServerSync = null;
    _scheduledServerSyncDueAt = null;
    _stopAutoRefreshLoop();
    _lastSubscriptionCheckAt = null;
    _refreshInFlight = false;
    _lastServerSync = null;
    _currentWallet = null;
    _currentAccountId = null;
    _initialized = false;
    _summaryRevision++;
    _summaryRequestVersion++;
    _shownEventIds.clear();

    if (clearUnreadCount) {
      final changed =
          _communityUnreadCount != 0 || _messageUnreadCount != 0 || _hasNew;
      _communityUnreadCount = 0;
      _messageUnreadCount = 0;
      _hasNew = false;
      if (changed) {
        notifyListeners();
      }
    } else {
      _hasNew = _communityUnreadCount > 0;
    }
  }

  /// Unread counts belong to the account they were fetched for. A walletless
  /// switch leaves the wallet empty on both sides, so initialize() cannot tell
  /// the accounts apart. The identity change is the signal that can, and it
  /// arrives before any await. A same-account token refresh announces nothing.
  void _handleAccountIdentityChanged() {
    final held = (_currentAccountId ?? '').trim();
    if (held.isNotEmpty && held == AccountIdentity.accountKey) return;
    _resetSessionState(clearUnreadCount: true);
  }

  void _handleSocketReconnect() {
    unawaited(_refreshAfterSocketReconnect());
  }

  /// Subscribes the session's personal room. A walletless session has no wallet
  /// and subscribes by its account id. A wallet session subscribes by wallet and
  /// carries the account id along. Both come from the current session only.
  Future<void> _subscribePersonalRoom() async {
    final wallet = _currentWallet ?? '';
    final accountId = _currentAccountId ?? '';
    if (wallet.isEmpty && accountId.isEmpty) return;
    final ok = await _socket.connectAndSubscribe(
      _backend.baseUrl,
      wallet,
      accountId: accountId,
    );
    debugPrint('NotificationProvider: personal room subscribe result: $ok');
    if (!ok) {
      debugPrint(
        'NotificationProvider: connectAndSubscribe failed, falling back to subscribeUser',
      );
      _socket.subscribeUser(wallet, accountId: accountId);
    }
  }

  Future<void> _refreshAfterSocketReconnect() async {
    if (!_hasAuthContext) return;
    try {
      await _subscribePersonalRoom();
    } catch (e) {
      debugPrint('NotificationProvider: reconnect resubscribe failed: $e');
    }
    // Account rooms are joined from the authenticated socket token, so a
    // walletless account still receives summaries after reconnect.
    await refresh(force: true);
  }

  void _ensureCadenceTimer({bool forceRestart = false}) {
    final interval = _computeCadenceInterval();
    if (interval == null) {
      _cadenceTimer?.cancel();
      _cadenceTimer = null;
      _cadenceInterval = null;
      return;
    }

    if (!forceRestart &&
        _cadenceTimer != null &&
        _cadenceInterval == interval) {
      return;
    }

    _cadenceTimer?.cancel();
    _cadenceInterval = interval;
    if (kDebugMode) {
      debugPrint(
        'NotificationProvider: cadence interval set to ${interval.inSeconds}s',
      );
    }
    _cadenceTimer = Timer.periodic(interval, (_) {
      if (!_initialized) return;
      if (!_isForeground) return;
      _debugCadenceTicks++;
      _maybeCheckSubscription();
      if (_isSocketHealthyForNotifications()) {
        return;
      }
      _scheduleServerSync();
    });
  }

  Duration? _computeCadenceInterval() {
    if (!_initialized) return null;
    if (!_isForeground) return null;
    if (_isSocketHealthyForNotifications()) {
      return _isNotificationsSurfaceActive ? _healthySocketCadence : null;
    }
    final active = _isNotificationsSurfaceActive;
    return active ? _degradedForegroundCadence : _degradedBackgroundCadence;
  }

  bool get _isForeground => _boundRefreshProvider?.isAppForeground ?? true;

  bool get _isNotificationsSurfaceActive {
    return _boundRefreshProvider?.isViewActive(
          AppRefreshProvider.viewNotifications,
          grace: const Duration(minutes: 2),
          defaultIfUnknown: false,
        ) ??
        false;
  }

  bool _isSocketHealthyForNotifications() {
    final expectedWallet = WalletUtils.canonical(_currentWallet);
    if (!_socket.isConnected) return false;
    // Account rooms are joined from the authenticated socket token. A
    // walletless signed-in account is healthy as soon as its socket connects.
    if (expectedWallet.isEmpty) return _backend.hasAuthSession;
    final subscribed = WalletUtils.canonical(_socket.currentSubscribedWallet);
    return subscribed.isNotEmpty && subscribed == expectedWallet;
  }

  void handleAppForegroundChanged(bool isForeground) {
    _ensureCadenceTimer(forceRestart: true);
    if (isForeground) {
      if (_isSocketHealthyForNotifications()) {
        if (_isNotificationsSurfaceActive) {
          _scheduleServerSync(force: true);
        } else {
          _maybeCheckSubscription();
        }
      } else {
        _scheduleServerSync(force: true);
      }
    }
  }

  void handleViewVisibilityChanged() {
    _ensureCadenceTimer(forceRestart: true);
    if (_isNotificationsSurfaceActive && !_isSocketHealthyForNotifications()) {
      _scheduleServerSync();
    }
  }

  void _stopAutoRefreshLoop() {
    _cadenceTimer?.cancel();
    _cadenceTimer = null;
    _cadenceInterval = null;
  }

  void _scheduleServerSync({Duration? delay, bool force = false}) {
    if (!_hasAuthContext) {
      return;
    }
    if (!force &&
        delay == null &&
        _isSocketHealthyForNotifications() &&
        !_isNotificationsSurfaceActive) {
      return;
    }
    if (_refreshInFlight && !force) {
      _debugSkippedSyncs++;
      return;
    }
    final computedDelay =
        force ? (delay ?? Duration.zero) : _computeSyncDelay(delay);
    final dueAt = DateTime.now().add(computedDelay);
    if (!force &&
        _scheduledServerSync != null &&
        (_scheduledServerSync?.isActive ?? false) &&
        _scheduledServerSyncDueAt != null &&
        _scheduledServerSyncDueAt!.isBefore(dueAt)) {
      _debugSkippedSyncs++;
      return;
    }
    _scheduledServerSync?.cancel();
    _scheduledServerSyncDueAt = dueAt;
    _scheduledServerSync = Timer(computedDelay, () {
      _scheduledServerSync = null;
      _scheduledServerSyncDueAt = null;
      unawaited(_syncUnreadCount(force: force));
    });
  }

  Duration _computeSyncDelay(Duration? requested) {
    if (requested != null) return requested;
    if (_lastServerSync == null) return Duration.zero;
    final elapsed = DateTime.now().difference(_lastServerSync!);
    if (elapsed >= _minServerSyncInterval) return Duration.zero;
    return _minServerSyncInterval - elapsed;
  }

  Future<void> refresh({bool force = false}) async {
    if (!_hasAuthContext) {
      return;
    }

    if (force) {
      _scheduledServerSync?.cancel();
      await _syncUnreadCount(force: true);
      return;
    }

    _scheduleServerSync();
  }

  Future<void> _syncUnreadCount({bool force = false}) async {
    if (!_hasAuthContext) {
      return;
    }

    if (_refreshInFlight && !force) {
      debugPrint('NotificationProvider.refresh: already in flight, skipping');
      _debugSkippedSyncs++;
      return;
    }

    _refreshInFlight = true;
    try {
      try {
        await _backend.loadAuthToken();
      } catch (_) {}
      final hasSession = await _backend.restoreExistingSession();
      final token = _backend.getAuthToken();
      if (!hasSession || token == null || token.isEmpty) {
        debugPrint(
          'NotificationProvider.refresh: skipping unread fetch - no auth token available',
        );
        _resetSessionState(clearUnreadCount: true);
        return;
      }

      final requestVersion = ++_summaryRequestVersion;
      final observedRevision = _summaryRevision;
      final summary = await _backend.getUnreadNotificationSummary();
      if (summary == null ||
          requestVersion != _summaryRequestVersion ||
          observedRevision != _summaryRevision) {
        return;
      }
      var notificationUnreadCount = summary.notificationsUnreadCount;
      if (!Web3EntryGate.enabled) {
        final filteredCount = await _storeUnreadNotificationCount();
        if (requestVersion != _summaryRequestVersion ||
            observedRevision != _summaryRevision) {
          return;
        }
        // Without a filtered count the last one stays, never the unfiltered
        // one; the message count does not depend on it.
        notificationUnreadCount = filteredCount ?? _communityUnreadCount;
      }
      _applyUnreadSummary(<String, dynamic>{
        'notifications': <String, dynamic>{
          'unreadCount': notificationUnreadCount,
        },
        'messages': <String, dynamic>{
          'unreadCount': summary.messagesUnreadCount,
        },
        'totalUnreadCount': summary.totalUnreadCount,
        if (summary.generatedAt != null)
          'generatedAt': summary.generatedAt!.toIso8601String(),
      });
      _lastServerSync = DateTime.now();
      _debugSyncs++;
    } catch (e) {
      debugPrint('NotificationProvider.refresh error: $e');
    } finally {
      _refreshInFlight = false;
    }
  }

  Future<int?> _storeUnreadNotificationCount() async {
    const pageSize = 100;
    const maxPages = 100;
    var visibleCount = 0;
    try {
      for (var page = 1; page <= maxPages; page++) {
        final rows = await _backend.getNotificationsOrThrow(
          page: page,
          limit: pageSize,
          unreadOnly: true,
        );
        for (final row in rows) {
          final isRead = row['isRead'] ?? row['is_read'] ?? row['read'];
          if (isRead is bool && isRead) continue;
          final isUnread = row['isUnread'] ?? row['is_unread'];
          if (isUnread is bool && !isUnread) continue;

          final nestedPayload = _notificationMap(row['payload']);
          final nestedData = _notificationMap(row['data']);
          final rawEvent = _notificationMap(row['raw']);
          String type = '';
          for (final source in <Map<String, dynamic>>[
            rawEvent,
            _notificationMap(rawEvent['data']),
            nestedPayload,
            _notificationMap(nestedPayload['data']),
            nestedData,
            row,
          ]) {
            for (final key in const [
              'type',
              'interactionType',
              'interaction_type',
              'eventType',
              'event_type',
              'notificationType',
              'notification_type',
            ]) {
              final candidate = source[key]?.toString().trim() ?? '';
              if (candidate.isNotEmpty) {
                type = candidate;
                break;
              }
            }
            if (type.isNotEmpty) break;
          }
          final normalizedType = Web3EntryGate.notificationKind(type);
          if (normalizedType == 'message' ||
              normalizedType == 'dm' ||
              normalizedType == 'direct_message') {
            continue;
          }
          final effectivePayload = <String, dynamic>{...row, ...rawEvent};
          if (canShowAnnouncementRow(row) &&
              Web3EntryGate.canHandleNotificationType(
                type,
                payload: effectivePayload,
              )) {
            visibleCount++;
          }
        }
        if (rows.length < pageSize) return visibleCount;
      }
      // Avoid publishing a partial count if a pathological account exceeds
      // the bounded paging window.
      return null;
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
            'NotificationProvider: filtered unread count failed: $error');
      }
      return null;
    }
  }

  Map<String, dynamic> _notificationMap(Object? value) {
    if (value is Map<String, dynamic>) return Map<String, dynamic>.from(value);
    if (value is Map) {
      return value.map((key, dynamic item) => MapEntry(key.toString(), item));
    }
    if (value is String && value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map<String, dynamic>) {
          return Map<String, dynamic>.from(decoded);
        }
        if (decoded is Map) {
          return decoded.map(
            (key, dynamic item) => MapEntry(key.toString(), item),
          );
        }
      } catch (_) {}
    }
    return const <String, dynamic>{};
  }

  bool _isAddressedToCurrentSession(Map<String, dynamic> payload) {
    final nested = payload['data'] is Map
        ? Map<String, dynamic>.from(payload['data'] as Map)
        : const <String, dynamic>{};
    String? pick(List<String> keys) {
      for (final source in <Map<String, dynamic>>[payload, nested]) {
        for (final key in keys) {
          final value = source[key]?.toString();
          if (value != null && value.trim().isNotEmpty) return value;
        }
      }
      return null;
    }

    return isNotificationForCurrentIdentity(
      recipientUserId: pick(const ['recipientUserId', 'recipient_user_id']),
      recipientWallet: pick(const ['recipientWallet', 'recipient_wallet']),
      sessionAccountId: _currentAccountId,
      sessionWallet: _currentWallet,
    );
  }

  void _handleSocketNotification(Map<String, dynamic> data) {
    if (!_hasAuthContext) return;
    if (!_isAddressedToCurrentSession(data)) return;
    try {
      final typeRaw = (Web3EntryGate.enabled
                  ? (data['type'] ?? data['event'] ?? data['action'])
                  : _incomingNotificationType(data))
              ?.toString()
              .toLowerCase() ??
          '';
      if (!Web3EntryGate.canHandleNotificationType(typeRaw, payload: data)) {
        return;
      }
      final isReadEvent = typeRaw.contains('read') && !typeRaw.contains('new');
      if (isReadEvent) {
        _summaryRevision++;
        _scheduleServerSync(
          delay: const Duration(milliseconds: 300),
          force: true,
        );
        return;
      }
      _summaryRevision++;
      _scheduleServerSync(
        delay: const Duration(milliseconds: 300),
        force: true,
      );

      // Message notifications are represented by the chat transport and its
      // message-specific local notification. The summary event updates their
      // badge count; displaying this row as well would duplicate the DM alert.
      if (typeRaw == 'message' || typeRaw == 'dm') return;
      unawaited(handleIncomingNotification(data));
    } catch (e) {
      debugPrint('NotificationProvider._handleSocketNotification error: $e');
    }
  }

  String _incomingNotificationType(Map<String, dynamic> payload) {
    String from(Map<String, dynamic> source) {
      for (final key in const [
        'type',
        'notificationType',
        'notification_type',
        'interactionType',
        'interaction_type',
        'eventType',
        'event_type',
        'event',
        'action',
      ]) {
        final value = source[key]?.toString().trim() ?? '';
        if (value.isNotEmpty) return value;
      }
      return '';
    }

    final topLevel = from(payload);
    final nested = _notificationMap(payload['data']);
    final wrappedPayload = _notificationMap(payload['payload']);
    final raw = _notificationMap(payload['raw']);
    final nestedType = from(nested);
    if (topLevel.toLowerCase().startsWith('notification:')) {
      return nestedType.isNotEmpty
          ? nestedType
          : from(wrappedPayload).isNotEmpty
              ? from(wrappedPayload)
              : from(raw).isNotEmpty
                  ? from(raw)
                  : topLevel;
    }
    return topLevel.isNotEmpty
        ? topLevel
        : nestedType.isNotEmpty
            ? nestedType
            : from(wrappedPayload).isNotEmpty
                ? from(wrappedPayload)
                : from(raw);
  }

  void _handleUnreadSummary(Map<String, dynamic> payload) {
    if (!_hasAuthContext) return;
    if (!_isAddressedToCurrentSession(payload)) return;
    _summaryRevision++;
    _summaryRequestVersion++;
    _scheduledServerSync?.cancel();
    _scheduledServerSync = null;
    _scheduledServerSyncDueAt = null;
    if (!Web3EntryGate.enabled) {
      unawaited(_syncUnreadCount(force: true));
      _lastServerSync = DateTime.now();
      return;
    }
    _applyUnreadSummary(payload);
    _lastServerSync = DateTime.now();
  }

  void _applyUnreadSummary(Map<String, dynamic> payload) {
    final summary = NotificationUnreadSummary.fromJson(payload);
    final notifications = summary.notificationsUnreadCount < 0
        ? 0
        : summary.notificationsUnreadCount;
    final messages =
        summary.messagesUnreadCount < 0 ? 0 : summary.messagesUnreadCount;
    if (notifications == _communityUnreadCount &&
        messages == _messageUnreadCount) {
      return;
    }
    _communityUnreadCount = notifications;
    _messageUnreadCount = messages;
    _hasNew = notifications > 0;
    notifyListeners();
  }

  /// Bind to the AppRefreshProvider to receive global or specific refresh triggers.
  void bindToRefresh(AppRefreshProvider appRefresh) {
    try {
      if (identical(_boundRefreshProvider, appRefresh) &&
          _refreshListener != null) {
        return;
      }

      if (_boundRefreshProvider != null && _refreshListener != null) {
        try {
          _boundRefreshProvider!.removeListener(_refreshListener!);
        } catch (_) {}
      }

      _boundRefreshProvider = appRefresh;
      _lastNotifVersion = appRefresh.notificationsVersion;
      _lastGlobalVersion = appRefresh.globalVersion;
      _refreshListener = () {
        try {
          handleViewVisibilityChanged();
          if (!_hasAuthContext) {
            return;
          }
          final notificationsChanged =
              appRefresh.notificationsVersion != _lastNotifVersion;
          final globalChanged = appRefresh.globalVersion != _lastGlobalVersion;

          if (!notificationsChanged && !globalChanged) {
            return;
          }

          if (notificationsChanged) {
            _lastNotifVersion = appRefresh.notificationsVersion;
          }
          if (globalChanged) {
            _lastGlobalVersion = appRefresh.globalVersion;
          }

          final notificationsSurfaceActive = _isNotificationsSurfaceActive;
          final socketHealthy = _isSocketHealthyForNotifications();

          if (notificationsChanged) {
            if (notificationsSurfaceActive) {
              refresh(force: true);
            } else if (!socketHealthy) {
              _scheduleServerSync();
            } else {
              _maybeCheckSubscription();
            }
            return;
          }

          if (globalChanged && notificationsSurfaceActive) {
            refresh(force: true);
            return;
          }

          if (globalChanged && !socketHealthy) {
            _scheduleServerSync();
          }
        } catch (e) {
          /* ignore */
        }
      };
      appRefresh.addListener(_refreshListener!);
      _ensureCadenceTimer(forceRestart: true);
    } catch (e) {
      // ignore
    }
  }

  Map<String, int> get debugCounters => <String, int>{
        'cadenceTicks': _debugCadenceTicks,
        'syncs': _debugSyncs,
        'skippedSyncs': _debugSkippedSyncs,
      };

  void increment([int by = 1]) {
    if (by > 0) unawaited(refresh(force: true));
  }

  void reset() {
    if (_hasAuthContext) {
      unawaited(refresh(force: true));
      return;
    }
    _resetSessionState(clearUnreadCount: true);
  }

  /// Centralized handler for incoming socket `notification:new` events.
  /// - Deduplicates stable event IDs and shows localized local copy. Unread
  ///   counts are updated only from the authoritative summary endpoint/event.
  Future<void> handleIncomingNotification(Map<String, dynamic> payload) async {
    try {
      // Parse notification type and relevant payload fields
      // Work on a mutable copy for potential raw wrappers
      var parsedPayload = Map<String, dynamic>.from(payload);
      // `data` is not always a map (a string or a list must not throw here).
      String legacyTypeOf(Map<String, dynamic> event) {
        final nested = event['data'];
        return (event['type'] ??
                event['interactionType'] ??
                (nested is Map ? nested['type'] : null) ??
                '')
            .toString();
      }

      String resolvedType = Web3EntryGate.enabled
          ? legacyTypeOf(parsedPayload)
          : _incomingNotificationType(parsedPayload);
      final shouldParseRaw = Web3EntryGate.enabled
          ? resolvedType.isEmpty
          : resolvedType.isEmpty ||
              resolvedType.toLowerCase().startsWith('notification:');
      if (shouldParseRaw && parsedPayload['raw'] != null) {
        try {
          final raw = parsedPayload['raw'];
          if (raw is String) {
            final parsed = jsonDecode(raw) as Map<String, dynamic>?;
            if (parsed != null) {
              parsedPayload = Web3EntryGate.enabled
                  ? Map<String, dynamic>.from(parsed)
                  : <String, dynamic>{...parsedPayload, ...parsed};
            }
          } else if (raw is Map) {
            parsedPayload = Web3EntryGate.enabled
                ? Map<String, dynamic>.from(raw)
                : <String, dynamic>{
                    ...parsedPayload,
                    ...Map<String, dynamic>.from(raw),
                  };
          }
        } catch (_) {}
        resolvedType = Web3EntryGate.enabled
            ? legacyTypeOf(parsedPayload)
            : _incomingNotificationType(parsedPayload);
      }

      if (!_isAddressedToCurrentSession(parsedPayload)) return;

      final normalizedType = resolvedType.toLowerCase();
      if (!Web3EntryGate.canHandleNotificationType(
        normalizedType,
        payload: parsedPayload,
      )) {
        return;
      }
      final data = (parsedPayload['data'] is Map)
          ? Map<String, dynamic>.from(parsedPayload['data'] as Map)
          : <String, dynamic>{};
      final eventId = (parsedPayload['eventId'] ??
              parsedPayload['event_id'] ??
              data['eventId'] ??
              parsedPayload['id'])
          ?.toString()
          .trim();
      if (eventId != null && eventId.isNotEmpty) {
        if (_shownEventIds.contains(eventId)) return;
        _shownEventIds.add(eventId);
        if (_shownEventIds.length > 512) {
          _shownEventIds.remove(_shownEventIds.first);
        }
      }

      // ChatProvider owns the message transport and presents one localized DM
      // alert per stable message ID. Avoid a second alert from this row event.
      if (normalizedType == 'message' || normalizedType == 'dm') return;

      String? usableText(Object? value, {bool identifier = false}) {
        if (value is String) {
          final trimmed = value.trim();
          return trimmed.isEmpty ? null : trimmed;
        }
        if (identifier && value is num && value.isFinite) {
          return value.toString();
        }
        return null;
      }

      String? readText(
        List<String> names, {
        bool identifier = false,
        Map<String, List<String>> nestedMapFields =
            const <String, List<String>>{},
      }) {
        for (final source in <Map<String, dynamic>>[data, parsedPayload]) {
          for (final entry in nestedMapFields.entries) {
            final nestedFields = source[entry.key];
            if (nestedFields is! Map) continue;
            for (final name in entry.value) {
              final value = usableText(
                nestedFields[name],
                identifier: identifier,
              );
              if (value != null) return value;
            }
          }
          for (final name in names) {
            final value = usableText(source[name], identifier: identifier);
            if (value != null) return value;
          }
        }
        return null;
      }

      // The field's own parser decides what is usable, so a nested value that
      // is a number but out of range cannot hide a good outer one.
      T? readNumber<T extends num>(
        List<String> names,
        T? Function(Object? value) parse,
      ) {
        for (final source in <Map<String, dynamic>>[data, parsedPayload]) {
          for (final name in names) {
            final rawValue = source[name];
            if (rawValue is! num && rawValue is! String) continue;
            final value = parse(rawValue);
            if (value != null) return value;
          }
        }
        return null;
      }

      final postId = readText(<String>['postId', 'targetId'], identifier: true);
      final comment = readText(<String>['commentPreview', 'comment']);
      final userName = readText(
        <String>['userName', 'authorName'],
        nestedMapFields: <String, List<String>>{
          'sender': <String>['displayName', 'username', 'name'],
        },
      );
      final userAvatar = readText(
        <String>['avatar'],
        nestedMapFields: <String, List<String>>{
          'sender': <String>['avatar', 'avatarUrl'],
        },
      );
      final followerWallet = readText(
        <String>['followerWallet', 'walletAddress', 'wallet', 'userId'],
        identifier: true,
      );

      // Show local notification for community interactions and other types
      try {
        final l10n = _l10n;
        await _pushService.initialize();
        await _pushService.waitForPermissionSettlement();
        final canDisplayLocally = await _pushService.refreshPermissionStatus();
        if (!canDisplayLocally) {
          if (kDebugMode) {
            debugPrint(
              'NotificationProvider: skipping local notification display '
              '(permission not granted yet)',
            );
          }
          return;
        }
        switch (normalizedType) {
          case 'comment':
            await _pushService.showCommunityInteractionNotification(
              postId: postId ?? '',
              type: 'comment',
              userName: userName ?? l10n.notificationSomeoneFallback,
              comment: comment,
            );
            break;
          case 'like':
            await _pushService.showCommunityInteractionNotification(
              postId: postId ?? '',
              type: 'like',
              userName: userName ?? l10n.notificationSomeoneFallback,
            );
            break;
          case 'share':
            await _pushService.showCommunityInteractionNotification(
              postId: postId ?? '',
              type: 'share',
              userName: userName ?? l10n.notificationSomeoneFallback,
            );
            break;
          case 'repost':
            await _pushService.showCommunityInteractionNotification(
              postId: postId ?? '',
              type: 'repost',
              userName: userName ?? l10n.notificationSomeoneFallback,
            );
            break;
          case 'mention':
            await _pushService.showCommunityInteractionNotification(
              postId: postId ?? '',
              type: 'mention',
              userName: userName ?? l10n.notificationSomeoneFallback,
            );
            break;
          case 'follow':
          case 'follower':
          case 'followed':
            final followerId = followerWallet ?? '';
            if (followerId.isNotEmpty) {
              await _pushService.showFollowerNotification(
                userId: followerId,
                userName: userName ?? l10n.notificationSomeoneFallback,
                userAvatar: userAvatar,
              );
            }
            break;
          case 'reward':
            await _pushService.showRewardNotification(
              title: l10n.notificationRecognitionRecordedTitle,
              amount: readNumber(
                <String>['amount'],
                parseOptionalNonNegativeInt,
              ),
              reasonCode: readText(<String>['reasonCode', 'reason']),
              currency: readText(<String>['currency', 'rewardCurrency']),
            );
            break;
          case 'artwork_discovery':
            await _pushService.showArtworkDiscoveryNotification(
              artworkId:
                  readText(<String>['artworkId'], identifier: true) ?? '',
              title: readText(<String>['title']) ?? '',
              artist: readText(<String>['artist']) ?? '',
            );
            break;
          case 'nft_minting':
            await _pushService.showNFTMintingNotification(
              artworkId:
                  readText(<String>['artworkId'], identifier: true) ?? '',
              artworkTitle: readText(<String>['artworkTitle']) ?? '',
              status: readText(<String>['status']) ?? '',
              transactionId:
                  readText(<String>['transactionId'], identifier: true),
            );
            break;
          case 'trading':
            final tradeType = readText(<String>['tradeType']);
            if (tradeType == null) break;
            await _pushService.showTradingNotification(
              tradeId: readText(<String>['tradeId'], identifier: true) ?? '',
              type: tradeType,
              artworkTitle: readText(<String>['artworkTitle']) ?? '',
              amount: readNumber(
                <String>['amount'],
                parseOptionalNonNegativeDouble,
              ),
              buyerName: readText(<String>['buyerName']),
              sellerName: readText(<String>['sellerName']),
            );
            break;
          case 'achievement':
            await _pushService.showAchievementNotification(
              achievementId: readText(
                    <String>['achievementId'],
                    identifier: true,
                  ) ??
                  '',
              rewardTokens: Web3EntryGate.enabled
                  ? readNumber(
                      <String>['rewardTokens'],
                      parseOptionalNonNegativeInt,
                    )
                  : null,
            );
            break;
          default:
            // For other types, do not show a local notification but we already updated UI counters
            break;
        }
      } catch (e) {
        debugPrint(
          'NotificationProvider: failed to show local notification: $e',
        );
      }
    } catch (e) {
      // ignore
    }
  }

  @override
  void dispose() {
    if (_socketListenersRegistered) {
      _socket.removeNotificationListener(_handleSocketNotification);
      _socketListenersRegistered = false;
    }
    if (_summarySocketListenerRegistered) {
      _socket.removeUnreadSummaryListener(_handleUnreadSummary);
      _summarySocketListenerRegistered = false;
    }
    if (_connectListenerRegistered) {
      _socket.removeConnectListener(_handleSocketReconnect);
      _connectListenerRegistered = false;
    }
    if (_boundRefreshProvider != null && _refreshListener != null) {
      try {
        _boundRefreshProvider!.removeListener(_refreshListener!);
      } catch (_) {}
    }
    _boundRefreshProvider = null;
    _refreshListener = null;
    _scheduledServerSync?.cancel();
    _scheduledServerSync = null;
    _scheduledServerSyncDueAt = null;
    _stopAutoRefreshLoop();
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  Map<String, Object> get debugSnapshot => <String, Object>{
        'initialized': _initialized,
        'hasAuthContext': _hasAuthContext,
        'currentWallet': _currentWallet ?? '',
        'unreadCount': _communityUnreadCount,
        'messageUnreadCount': _messageUnreadCount,
        'totalUnreadCount': totalUnreadCount,
        'hasNew': _hasNew,
        'refreshBound': _refreshListener != null,
        'socketListenersRegistered': _socketListenersRegistered,
        'connectListenerRegistered': _connectListenerRegistered,
        'cadenceTimerActive': _cadenceTimer?.isActive ?? false,
        'scheduledSyncActive': _scheduledServerSync?.isActive ?? false,
        'currentSubscribedWallet': _socket.currentSubscribedWallet ?? '',
      };

  @visibleForTesting
  void setAuthenticatedSessionForTesting({String? wallet, String? accountId}) {
    _currentWallet = wallet;
    _currentAccountId = accountId;
    _initialized = true;
  }

  @visibleForTesting
  Future<void> subscribePersonalRoomForTesting() => _subscribePersonalRoom();

  @visibleForTesting
  void handleUnreadSummaryForTesting(Map<String, dynamic> payload) {
    _handleUnreadSummary(payload);
  }

  @visibleForTesting
  void handleNotificationForTesting(Map<String, dynamic> payload) {
    _handleSocketNotification(payload);
  }

  @visibleForTesting
  Future<void> handleSocketReconnectForTesting() =>
      _refreshAfterSocketReconnect();

  void _maybeCheckSubscription() {
    final now = DateTime.now();
    final last = _lastSubscriptionCheckAt;
    if (last != null && now.difference(last) < _subscriptionCheckInterval) {
      return;
    }
    _lastSubscriptionCheckAt = now;
    try {
      final expectedWallet = WalletUtils.canonical(_currentWallet);
      final expectedAccount = (_currentAccountId ?? '').trim();
      if (expectedWallet.isEmpty && expectedAccount.isEmpty) return;
      // A wallet session is matched by wallet; a walletless one by account id.
      final subscribedMatches = expectedWallet.isNotEmpty
          ? WalletUtils.canonical(_socket.currentSubscribedWallet) ==
              expectedWallet
          : (_socket.currentSubscribedAccountId ?? '') == expectedAccount;
      if (!subscribedMatches) {
        debugPrint(
          'NotificationProvider: subscription check mismatch, attempting resubscribe',
        );
        _subscribePersonalRoom().catchError((Object e) {
          debugPrint('NotificationProvider: connectAndSubscribe error: $e');
        });
      }
    } catch (e) {
      debugPrint('NotificationProvider._maybeCheckSubscription failed: $e');
    }
  }
}
