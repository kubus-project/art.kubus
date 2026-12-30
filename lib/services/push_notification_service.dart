import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show kDebugMode, kIsWeb, visibleForTesting;
import 'notification_direct_target.dart';
import 'notification_helper.dart';
import 'notification_show_helper.dart' as webshow;
import 'notification_show_gate.dart';
import 'device_notification_preference.dart';
import 'account_identity.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import '../l10n/app_localizations_sl.dart';
import '../features/web3/web3_entry_gate.dart';
import '../models/art_marker.dart';
import '../utils/reward_semantics.dart';
import 'account_cache_store.dart';

/// Push notification service for AR proximity alerts and community updates
class PushNotificationService {
  static final PushNotificationService _instance =
      PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
  }

  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _permissionGranted = false;
  bool _permissionRequestInProgress = false;
  Completer<void>? _permissionRequestCompleter;
  String? _pendingLaunchTapPayload;
  String _languageCode = 'en';

  @visibleForTesting
  Future<bool> Function()? deviceNotificationEnabledForTesting;

  @visibleForTesting
  Future<void> Function()? localNotificationDisplayForTesting;

  AppLocalizations get _l10n =>
      _languageCode == 'sl' ? AppLocalizationsSl() : AppLocalizationsEn();

  Future<void> _showLocalNotification({
    required int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
    String? payload,
  }) async {
    final generation = notificationShowGate.capture();
    if (!notificationShowGate.isCurrent(generation)) return;
    if (payload != null) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map) {
          final data = decoded.map(
            (key, dynamic value) => MapEntry(key.toString(), value),
          );
          final type = data['type']?.toString() ?? '';
          if (!Web3EntryGate.canHandleNotificationType(type, payload: data)) {
            return;
          }
        }
      } catch (_) {
        // Keep existing behavior for non-JSON local payloads.
      }
    }
    final enabled = await (deviceNotificationEnabledForTesting?.call() ??
        isDeviceNotificationEnabled());
    if (!enabled || !notificationShowGate.isCurrent(generation)) return;
    await notificationShowGate.show(generation, () async {
      final testDisplay = localNotificationDisplayForTesting;
      if (testDisplay != null) {
        await testDisplay();
        return;
      }
      await _flutterLocalNotificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: payload,
      );
    });
  }

  /// Push copy follows the selected app language, which is bound centrally by
  /// RecentActivityProvider from LocaleProvider.
  void setAppLanguageCode(String languageCode) {
    final normalized = languageCode.toLowerCase().split('-').first;
    _languageCode = normalized == 'sl' ? 'sl' : 'en';
  }

  @visibleForTesting
  AppLocalizations get localizationsForTesting => _l10n;

  @visibleForTesting
  set permissionGrantedForTesting(bool granted) => _permissionGranted = granted;

  // Callbacks for notification actions
  Function(String, Map<String, dynamic>)? onNotificationReceived;

  final List<Function(String)> _notificationTapListeners = <Function(String)>[];
  final List<Function(String, Map<String, dynamic>)>
      _notificationReceivedListeners =
      <Function(String, Map<String, dynamic>)>[];

  void addOnNotificationTapListener(Function(String) listener) {
    if (_notificationTapListeners.contains(listener)) return;
    _notificationTapListeners.add(listener);
    _dispatchPendingLaunchTapIfReady();
  }

  void removeOnNotificationTapListener(Function(String) listener) {
    _notificationTapListeners.remove(listener);
  }

  void addOnNotificationReceivedListener(
    Function(String, Map<String, dynamic>) listener,
  ) {
    if (_notificationReceivedListeners.contains(listener)) return;
    _notificationReceivedListeners.add(listener);
  }

  void removeOnNotificationReceivedListener(
    Function(String, Map<String, dynamic>) listener,
  ) {
    _notificationReceivedListeners.remove(listener);
  }

  /// Initialize push notification service
  Future<void> initialize() async {
    if (_initialized) return;

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@drawable/ic_notification');

    const DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await _flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    try {
      final launchDetails = await _flutterLocalNotificationsPlugin
          .getNotificationAppLaunchDetails();
      final payload = launchDetails?.notificationResponse?.payload;
      if (launchDetails?.didNotificationLaunchApp == true &&
          payload != null &&
          payload.trim().isNotEmpty) {
        _pendingLaunchTapPayload = payload;
        _dispatchPendingLaunchTapIfReady();
      }
    } catch (e) {
      debugPrint(
        'PushNotificationService: launch notification lookup failed: $e',
      );
    }

    _initialized = true;
    await _checkPermission();
    debugPrint('PushNotificationService: Initialized');
  }

  /// Check notification permission status
  Future<bool> _checkPermission() async {
    if (!_initialized) await initialize();

    final prefs = await SharedPreferences.getInstance();
    if (kIsWeb) {
      // On web (including Chromium), rely on the browser's Notification permission
      // instead of plugin/shared pref state.
      _permissionGranted = await isWebNotificationPermissionGranted();
      await prefs.setBool(
        'notification_permission_granted',
        _permissionGranted,
      );
      return _permissionGranted;
    }

    if (_permissionRequestInProgress) {
      await waitForPermissionSettlement(timeout: const Duration(seconds: 3));
    }

    try {
      final permissionStatus = await Permission.notification.status;
      _permissionGranted = permissionStatus.isGranted;
      await prefs.setBool(
        'notification_permission_granted',
        _permissionGranted,
      );
      return _permissionGranted;
    } catch (e) {
      debugPrint(
        'PushNotificationService: Runtime permission check failed: $e',
      );
    }

    _permissionGranted =
        prefs.getBool('notification_permission_granted') ?? false;

    return _permissionGranted;
  }

  /// Returns current runtime permission state and updates internal cache.
  Future<bool> refreshPermissionStatus() async {
    return _checkPermission();
  }

  /// Waits briefly for an in-flight permission request to settle.
  Future<void> waitForPermissionSettlement({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final pending = _permissionRequestCompleter;
    if (pending == null) return;
    try {
      await pending.future.timeout(timeout);
    } catch (_) {
      // Ignore timeout/errors; caller can continue with current state.
    }
  }

  /// Request notification permission
  Future<bool> requestPermission() async {
    _permissionRequestInProgress = true;
    _permissionRequestCompleter = Completer<void>();
    try {
      // Web: use browser Permission API + fallback
      if (kIsWeb) {
        // Important: keep this as "directly called from a user gesture" with no
        // extra async initialization before Notification.requestPermission(),
        // otherwise the browser may suppress the prompt.
        final granted = await requestWebNotificationPermission();
        _permissionGranted = granted;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(
          'notification_permission_granted',
          _permissionGranted,
        );
        debugPrint(
          'PushNotificationService (web): Permission granted: $_permissionGranted',
        );
        return _permissionGranted;
      }

      if (!_initialized) await initialize();

      // Request permission on iOS
      final bool? granted = await _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);

      // Request permission on Android 13+
      final bool? grantedAndroid = await _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();

      var resolvedPermission = granted ?? grantedAndroid ?? false;
      try {
        final runtimeStatus = await Permission.notification.status;
        resolvedPermission = runtimeStatus.isGranted;
      } catch (_) {
        // Fall back to plugin result when runtime status isn't available.
      }

      _permissionGranted = resolvedPermission;

      // Store permission status
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(
        'notification_permission_granted',
        _permissionGranted,
      );

      debugPrint(
        'PushNotificationService: Permission granted: $_permissionGranted',
      );
      return _permissionGranted;
    } catch (e) {
      debugPrint('PushNotificationService requestPermission failed: $e');
      return false;
    } finally {
      _permissionRequestInProgress = false;
      _permissionRequestCompleter?.complete();
      _permissionRequestCompleter = null;
    }
  }

  /// Handle notification tap
  void _onNotificationTapped(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null) {
      try {
        final data = jsonDecode(payload) as Map<String, dynamic>;
        final type = Web3EntryGate.enabled
            ? data['type'] as String?
            : data['type']?.toString();
        if (!Web3EntryGate.canHandleNotificationType(type ?? '',
            payload: data)) {
          return;
        }
        _dispatchNotificationTap(payload);

        if (type != null) {
          onNotificationReceived?.call(type, data);

          for (final listener
              in List<Function(String, Map<String, dynamic>)>.from(
            _notificationReceivedListeners,
          )) {
            try {
              listener(type, data);
            } catch (_) {
              // Ignore listener errors.
            }
          }
        }
      } catch (e) {
        debugPrint('Error parsing notification payload: $e');
      }
    }
  }

  void _dispatchPendingLaunchTapIfReady() {
    final payload = _pendingLaunchTapPayload;
    if (payload == null || _notificationTapListeners.isEmpty) return;
    _pendingLaunchTapPayload = null;
    scheduleMicrotask(() => _dispatchNotificationTap(payload));
  }

  @visibleForTesting
  void queueLaunchTapForTesting(String payload) {
    _pendingLaunchTapPayload = payload;
    _dispatchPendingLaunchTapIfReady();
  }

  @visibleForTesting
  void handleNotificationTapForTesting(String payload) {
    _onNotificationTapped(NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotification,
      payload: payload,
    ));
  }

  void _dispatchNotificationTap(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        final data = decoded.map(
          (key, dynamic value) => MapEntry(key.toString(), value),
        );
        if (!Web3EntryGate.canHandleNotificationType(
          data['type']?.toString() ?? '',
          payload: data,
        )) {
          return;
        }
      }
    } catch (_) {
      // Preserve the existing tap delivery contract for non-JSON payloads.
    }
    for (final listener in List<Function(String)>.from(
      _notificationTapListeners,
    )) {
      try {
        listener(payload);
      } catch (_) {
        // Ignore listener errors.
      }
    }
  }

  /// Show AR proximity notification
  Future<void> showARProximityNotification({
    required ArtMarker marker,
    required double distance,
  }) async {
    if (!_permissionGranted) return;
    final copy = arArtworkNearbyCopy(
      _l10n,
      artworkTitle: marker.name,
      distanceMeters: distance.round(),
    );
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'ar_proximity',
          'markerId': marker.id,
          'artworkId': marker.artworkId,
          'distance': distance,
          'actionUrl': 'app://artwork/${marker.artworkId}',
        };
        await webshow.showNotification(
          copy.title,
          copy.body,
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showARProximityNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'ar_proximity',
      _l10n.pushChannelArNearbyName,
      channelDescription: _l10n.pushChannelArNearbyDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@drawable/ic_notification',
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'ar_proximity',
      'markerId': marker.id,
      'artworkId': marker.artworkId,
      'distance': distance,
      'actionUrl': 'app://artwork/${marker.artworkId}',
    });

    await _showLocalNotification(
      id: marker.id.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show community post notification
  Future<void> showCommunityNotification({
    required String postId,
    required String authorName,
    required String content,
    String? imageUrl,
  }) async {
    if (!_permissionGranted) return;
    final copy = communityPostCopy(
      _l10n,
      authorName: authorName,
      content: content,
    );

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'community',
      _l10n.pushChannelCommunityName,
      channelDescription: _l10n.pushChannelCommunityDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'community_post',
      'postId': postId,
      'authorName': authorName,
      'actionUrl': 'app://posts/$postId',
    });
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'community_post',
          'postId': postId,
          'authorName': authorName,
          'content': content,
          if (imageUrl != null) 'imageUrl': imageUrl,
          'actionUrl': 'app://posts/$postId',
        };
        await webshow.showNotification(
          copy.title,
          copy.body,
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showCommunityNotification failed: $e',
        );
      }
    }

    await _showLocalNotification(
      id: postId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show one localized direct-message alert. The stable message event ID is
  /// used as the platform notification ID so duplicate socket aliases replace
  /// the same alert instead of creating duplicates.
  /// "New message" alone when no name of the sender is known.
  @visibleForTesting
  static String directMessageTitle(AppLocalizations l10n, String senderName) =>
      senderName.trim().isEmpty
          ? l10n.messagesNewTitle
          : l10n.notificationDirectMessageTitle(senderName.trim());

  Future<void> showDirectMessageNotification({
    required String eventId,
    required String conversationId,
    required String senderName,
    required String content,
    // The alert comes from the chat socket, not from a notification row, so
    // there may be no row in Updates: the tap opens the conversation itself.
    bool localOnly = true,
  }) async {
    if (!_permissionGranted) return;
    final l10n = _l10n;
    final preview = content.trim().isEmpty
        ? l10n.notificationDirectMessageEmptyBody
        : content.trim().length > 160
            ? '${content.trim().substring(0, 157)}…'
            : content.trim();
    final actionUrl = 'app://messages/${Uri.encodeComponent(conversationId)}';
    final payload = jsonEncode(<String, Object?>{
      'type': 'direct_message',
      'eventId': eventId,
      'conversationId': conversationId,
      'actionUrl': actionUrl,
      if (localOnly) notificationDirectTargetKey: true,
    });
    final title = directMessageTitle(l10n, senderName);

    if (kIsWeb) {
      try {
        await webshow.showNotification(title, preview, <String, dynamic>{
          'type': 'direct_message',
          'eventId': eventId,
          'conversationId': conversationId,
          'actionUrl': actionUrl,
          if (localOnly) notificationDirectTargetKey: true,
        });
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) direct-message notification failed: $e',
        );
      }
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'messages',
        l10n.notificationMessagesChannelName,
        channelDescription: l10n.notificationMessagesChannelName,
        channelAction: AndroidNotificationChannelAction.update,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        showWhen: true,
        icon: '@drawable/ic_notification',
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
    await _showLocalNotification(
      id: eventId.hashCode,
      title: title,
      body: preview,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show artwork discovery notification
  Future<void> showArtworkDiscoveryNotification({
    required String artworkId,
    required String title,
    required String artist,
  }) async {
    if (!_permissionGranted) return;
    final l10n = _l10n;
    final safeTitle = _notificationArtworkTitle(l10n, title);
    final safeArtist = artist.trim();
    final copy = artworkDiscoveryCopy(
      l10n,
      artworkTitle: title,
      artist: artist,
    );
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'artwork_discovery',
          'artworkId': artworkId,
          'title': safeTitle,
          'artist': safeArtist,
          'actionUrl': 'app://artwork/$artworkId',
        };
        await webshow.showNotification(
          copy.title,
          copy.body,
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showArtworkDiscoveryNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'artwork_discovery',
      _l10n.pushChannelFindsName,
      channelDescription: _l10n.pushChannelFindsDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@drawable/ic_notification',
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'artwork_discovery',
      'artworkId': artworkId,
      'actionUrl': 'app://artwork/$artworkId',
    });

    await _showLocalNotification(
      id: artworkId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show token reward notification
  Future<void> showRewardNotification({
    required String title,
    required int? amount,
    required String? reasonCode,
    String? currency,
  }) async {
    if (!Web3EntryGate.canHandleNotificationType('reward')) return;
    if (!_permissionGranted) return;
    final l10n = _l10n;
    final hasKub8Unit = isExplicitKub8Currency(currency);
    final copy = rewardCopy(
      l10n,
      amount: amount,
      reasonCode: reasonCode,
      currency: currency,
    );
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'reward',
          if (hasKub8Unit && amount != null) 'amount': amount,
          if (hasKub8Unit) 'currency': 'KUB8',
          'actionUrl': 'app://rewards',
        };
        await webshow.showNotification(title, copy.body, mapData);
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showRewardNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'rewards',
      l10n.pushRecognitionChannelName,
      channelDescription: l10n.pushRecognitionChannelDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@drawable/ic_notification',
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'reward',
      if (hasKub8Unit) 'amount': amount,
      if (hasKub8Unit) 'currency': 'KUB8',
      'actionUrl': 'app://rewards',
    });

    await _showLocalNotification(
      id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
      title: title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Cancel specific notification
  Future<void> cancelNotification(int id) async {
    await _flutterLocalNotificationsPlugin.cancel(id: id);
  }

  /// Cancel all notifications
  Future<void> cancelAllNotifications() async {
    if (kIsWeb) {
      await webshow.closeNotifications();
      return;
    }
    await notificationShowGate.afterPending(
      _flutterLocalNotificationsPlugin.cancelAll,
    );
  }

  void _handleAccountIdentityChanged() {
    notificationShowGate.invalidate();
    unawaited(_cancelForAccountChange());
  }

  Future<void> _cancelForAccountChange() async {
    try {
      await cancelAllNotifications();
    } catch (_) {}
  }

  /// Get pending notifications
  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    return await _flutterLocalNotificationsPlugin.pendingNotificationRequests();
  }

  /// Show NFT minting notification
  Future<void> showNFTMintingNotification({
    required String artworkId,
    required String artworkTitle,
    required String status, // 'started', 'success', 'failed'
    String? transactionId,
    // True when this device made the alert and no row in Updates matches it.
    bool localOnly = false,
  }) async {
    if (!Web3EntryGate.canHandleNotificationType('nft_minting')) return;
    if (!_permissionGranted) return;
    final l10n = _l10n;
    final safeTitle = _notificationArtworkTitle(l10n, artworkTitle);
    final normalizedStatus = status.trim().toLowerCase();
    final copy = nftMintingCopy(
      l10n,
      artworkTitle: safeTitle,
      status: normalizedStatus,
    );
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'nft_minting',
          'artworkId': artworkId,
          'artworkTitle': safeTitle,
          'status': normalizedStatus,
          'transactionId': transactionId,
          'actionUrl': 'app://artwork/$artworkId',
          if (localOnly) notificationDirectTargetKey: true,
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showNFTMintingNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'nft_minting',
      l10n.pushArchiveObjectCreationChannelName,
      channelDescription: l10n.pushArchiveObjectCreationChannelDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@drawable/ic_notification',
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'nft_minting',
      'artworkId': artworkId,
      'status': normalizedStatus,
      if (transactionId != null) 'transactionId': transactionId,
      'actionUrl': 'app://artwork/$artworkId',
      if (localOnly) notificationDirectTargetKey: true,
    });

    await _showLocalNotification(
      id: artworkId.hashCode + status.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show trading notification
  Future<void> showTradingNotification({
    required String tradeId,
    required String? type,
    required String artworkTitle,
    required double? amount,
    String? buyerName,
    String? sellerName,
    // True when this device made the alert and no row in Updates matches it.
    bool localOnly = false,
  }) async {
    if (!Web3EntryGate.canHandleNotificationType('trading')) return;
    final l10n = _l10n;
    final safeArtworkTitle = _notificationArtworkTitle(l10n, artworkTitle);
    final copy = tradingNotificationCopy(
      l10n,
      type: type,
      artworkTitle: safeArtworkTitle,
      amount: amount,
      buyerName: buyerName,
    );
    if (copy == null) {
      if (kDebugMode) {
        debugPrint(
          'PushNotificationService: Ignoring unsupported trading notification type '
          '${type ?? '(missing)'}.',
        );
      }
      return;
    }
    if (!_permissionGranted) return;
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'trading',
          'tradeId': tradeId,
          'tradeType': type,
          'artworkTitle': safeArtworkTitle,
          if (amount != null && amount.isFinite && amount >= 0)
            'amount': amount,
          'buyerName': buyerName,
          'sellerName': sellerName,
          'actionUrl': 'app://trade/$tradeId',
          if (localOnly) notificationDirectTargetKey: true,
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showTradingNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'trading',
      _l10n.pushChannelTradingName,
      channelDescription: _l10n.pushChannelTradingDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@drawable/ic_notification',
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'trading',
      'tradeId': tradeId,
      'tradeType': type,
      'artworkTitle': safeArtworkTitle,
      'actionUrl': 'app://trade/$tradeId',
      if (localOnly) notificationDirectTargetKey: true,
    });

    await _showLocalNotification(
      id: tradeId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show achievement notification
  Future<void> showAchievementNotification({
    required String achievementId,
    required int? rewardTokens,
    String? badgeIcon,
  }) async {
    if (!_permissionGranted) return;
    if (!Web3EntryGate.canShowAchievement(achievementId)) return;
    final visibleRewardTokens = Web3EntryGate.enabled ? rewardTokens : null;
    final copy = achievementCopy(
      _l10n,
      achievementId: achievementId,
      rewardTokens: visibleRewardTokens,
    );
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'achievement',
          'achievementId': achievementId,
          if (visibleRewardTokens != null) 'rewardTokens': visibleRewardTokens,
          'actionUrl': 'app://achievement/$achievementId',
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showAchievementNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'achievements',
      _l10n.pushChannelAchievementsName,
      channelDescription: _l10n.pushChannelAchievementsDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@drawable/ic_notification',
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'achievement',
      'achievementId': achievementId,
      'actionUrl': 'app://achievement/$achievementId',
    });

    await _showLocalNotification(
      id: achievementId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show community interaction notification (likes, comments, shares)
  Future<void> showCommunityInteractionNotification({
    required String postId,
    required String type, // 'like', 'comment', 'share', 'mention'
    required String userName,
    String? comment,
  }) async {
    if (!_permissionGranted) return;

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'community_interactions',
      _l10n.pushChannelReactionsName,
      channelDescription: _l10n.pushChannelReactionsDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'community_interaction',
      'interactionType': type,
      'postId': postId,
      'userName': userName,
      'actionUrl': 'app://posts/$postId',
    });

    final copy = communityInteractionCopy(
      _l10n,
      type: type,
      actorName: userName,
      comment: comment,
    );
    final title = copy.title;
    final body = copy.body;

    if (kIsWeb) {
      // For web, use the browser/unified notification helper to show a notification via service worker or Notification API
      try {
        final mapData = {
          'type': 'community_interaction',
          'interactionType': type,
          'postId': postId,
          'userName': userName,
          'comment': comment,
          'actionUrl': 'app://posts/$postId',
        };
        await webshow.showNotification(title, body, mapData);
        return;
      } catch (e) {
        // fallback to native/local notifications if show fails
        debugPrint('PushNotificationService (web) show failed: $e');
      }
    }

    await _showLocalNotification(
      id: '$postId-$type-${DateTime.now().millisecondsSinceEpoch}'.hashCode,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Localized title/body for community interactions. Titles carry no emoji,
  /// the actor is always named, and a missing actor falls back to the
  /// localized "Someone" label. Unknown types use the generic activity copy.
  @visibleForTesting
  static ({String title, String body}) communityInteractionCopy(
    AppLocalizations l10n, {
    required String type,
    String? actorName,
    String? comment,
  }) {
    final trimmedName = actorName?.trim() ?? '';
    final name =
        trimmedName.isNotEmpty ? trimmedName : l10n.notificationSomeoneFallback;
    switch (type) {
      case 'like':
        return (
          title: l10n.notificationCommunityLikeTitle,
          body: _fitNotificationBody(
            (values) => l10n.notificationCommunityLikeBody(values['name']!),
            <String, String>{'name': name},
          ),
        );
      case 'comment':
        final text = _truncateNotificationText(comment?.trim() ?? '', 60);
        return (
          title: l10n.notificationCommunityCommentTitle,
          body: text.isEmpty
              ? _fitNotificationBody(
                  (values) =>
                      l10n.notificationCommunityCommentBody(values['name']!),
                  <String, String>{'name': name},
                )
              : _fitNotificationBody(
                  (values) => l10n.notificationCommunityCommentWithTextBody(
                    values['name']!,
                    values['comment']!,
                  ),
                  <String, String>{'name': name, 'comment': text},
                ),
        );
      case 'share':
        return (
          title: l10n.notificationCommunityShareTitle,
          body: _fitNotificationBody(
            (values) => l10n.notificationCommunityShareBody(values['name']!),
            <String, String>{'name': name},
          ),
        );
      case 'repost':
        return (
          title: l10n.notificationCommunityRepostTitle,
          body: _fitNotificationBody(
            (values) => l10n.notificationCommunityRepostBody(values['name']!),
            <String, String>{'name': name},
          ),
        );
      case 'mention':
        return (
          title: l10n.notificationCommunityMentionTitle,
          body: _fitNotificationBody(
            (values) => l10n.notificationCommunityMentionBody(values['name']!),
            <String, String>{'name': name},
          ),
        );
      default:
        return (
          title: l10n.notificationCommunityActivityTitle,
          body: _fitNotificationBody(
            (values) => l10n.notificationCommunityActivityBody(values['name']!),
            <String, String>{'name': name},
          ),
        );
    }
  }

  @visibleForTesting
  static ({String title, String body}) arArtworkNearbyCopy(
    AppLocalizations l10n, {
    required String artworkTitle,
    required int distanceMeters,
  }) {
    final safeTitle = _notificationArtworkTitle(l10n, artworkTitle);
    return (
      title: l10n.pushArArtworkNearbyTitle,
      body: _fitNotificationBody(
        (values) => l10n.pushArArtworkNearbyBody(
          values['artworkTitle']!,
          distanceMeters,
        ),
        <String, String>{'artworkTitle': safeTitle},
      ),
    );
  }

  @visibleForTesting
  static ({String title, String body}) artworkDiscoveryCopy(
    AppLocalizations l10n, {
    required String artworkTitle,
    required String artist,
  }) {
    final safeTitle = _notificationArtworkTitle(l10n, artworkTitle);
    final safeArtist = artist.trim();
    return (
      title: l10n.notificationArtworkDiscoveredTitle,
      body: safeArtist.isEmpty
          ? l10n.notificationArtworkDiscoveredTitleOnlyBody(safeTitle)
          : l10n.notificationArtworkDiscoveredBody(safeTitle, safeArtist),
    );
  }

  @visibleForTesting
  static ({String title, String body}) nftMintingCopy(
    AppLocalizations l10n, {
    required String artworkTitle,
    required String status,
  }) {
    final safeTitle = _notificationArtworkTitle(l10n, artworkTitle);
    return switch (status.trim().toLowerCase()) {
      'started' => (
          title: l10n.pushArchiveObjectCreatingTitle,
          body: l10n.pushArchiveObjectCreatingBody(safeTitle),
        ),
      'success' => (
          title: l10n.pushArchiveObjectCreatedTitle,
          body: l10n.pushArchiveObjectCreatedBody(safeTitle),
        ),
      'failed' => (
          title: l10n.pushArchiveObjectCreationFailedTitle,
          body: l10n.pushArchiveObjectCreationFailedBody(safeTitle),
        ),
      _ => (
          title: l10n.recentActivityArchiveObjectUpdateTitle,
          body: l10n.recentActivityArchiveObjectFallbackDescription(safeTitle),
        ),
    };
  }

  @visibleForTesting
  static ({String title, String body}) communityPostCopy(
    AppLocalizations l10n, {
    required String authorName,
    required String content,
  }) {
    final name = _notificationActorName(l10n, authorName);
    final preview = content.trim();
    return (
      title: _fitNotificationBody(
        (values) => l10n.pushCommunityNewPostTitle(values['authorName']!),
        <String, String>{'authorName': name},
      ),
      body: preview.isEmpty
          ? l10n.pushCommunityNewPostWithoutPreviewBody
          : _fitNotificationBody(
              (values) => l10n.pushCommunityNewPostBody(
                values['postPreview']!,
              ),
              <String, String>{'postPreview': preview},
            ),
    );
  }

  @visibleForTesting
  static ({String title, String body}) achievementCopy(
    AppLocalizations l10n, {
    required String achievementId,
    required int? rewardTokens,
  }) {
    final achievementTitle = localizedAchievementTitle(l10n, achievementId);
    // Never "+0 KUB8".
    if (rewardTokens != null && rewardTokens <= 0) rewardTokens = null;
    final body = achievementTitle == null
        ? rewardTokens == null
            ? l10n.pushAchievementUnlockedUnknownWithoutRewardBody
            : l10n.pushAchievementUnlockedUnknownBody(rewardTokens)
        : rewardTokens == null
            ? l10n.pushAchievementUnlockedKnownWithoutRewardBody(
                achievementTitle,
              )
            : l10n.pushAchievementUnlockedKnownBody(
                achievementTitle,
                rewardTokens,
              );
    return (title: l10n.pushAchievementUnlockedTitle, body: body);
  }

  @visibleForTesting
  static ({String title, String body}) rewardCopy(
    AppLocalizations l10n, {
    required int? amount,
    required String? reasonCode,
    String? currency,
  }) {
    final reason = localizedAchievementTitle(l10n, reasonCode);
    final hasKub8Unit = isExplicitKub8Currency(currency);
    final body = hasKub8Unit && amount != null && amount >= 0
        ? reason == null
            ? l10n.pushRecognitionRewardWithoutReasonBody(amount)
            : l10n.pushRecognitionRewardWithReasonBody(amount, reason)
        : reason ?? l10n.recentActivityNewRecognitionDescription;
    return (title: l10n.notificationRecognitionRecordedTitle, body: body);
  }

  @visibleForTesting
  static ({String title, String body}) tradingReceivedOfferCopy(
    AppLocalizations l10n, {
    required String artworkTitle,
    required double? amount,
    String? buyerName,
  }) {
    final safeArtworkTitle = artworkTitle.trim().isEmpty
        ? l10n.recentActivityFallbackArtworkTitle
        : artworkTitle.trim();
    final safeBuyerName = _notificationActorName(l10n, buyerName);
    final validAmount =
        amount != null && amount.isFinite && amount >= 0 ? amount : null;
    final body = validAmount == null
        ? l10n.pushTradeOfferReceivedWithoutAmountBody(safeArtworkTitle)
        : _fitNotificationBody(
            (values) => l10n.pushTradeOfferReceivedBody(
              values['buyerName']!,
              values['amount']!,
              values['artworkTitle']!,
            ),
            <String, String>{
              'buyerName': safeBuyerName,
              'amount': validAmount.toString(),
              'artworkTitle': safeArtworkTitle,
            },
          );
    return (title: l10n.pushTradeOfferReceivedTitle, body: body);
  }

  @visibleForTesting
  static ({String title, String body})? tradingNotificationCopy(
    AppLocalizations l10n, {
    required String? type,
    required String artworkTitle,
    required double? amount,
    String? buyerName,
  }) {
    switch (type) {
      case 'offer_received':
        return tradingReceivedOfferCopy(
          l10n,
          artworkTitle: artworkTitle,
          amount: amount,
          buyerName: buyerName,
        );
      case 'offer_accepted':
        return (
          title: l10n.pushOfferAcceptedTitle,
          body: l10n.pushOfferAcceptedBody(_notificationArtworkTitle(
            l10n,
            artworkTitle,
          )),
        );
      case 'sale_completed':
        return (
          title: l10n.pushSaleTitle,
          body: tradingSaleCompletedBody(
            l10n,
            artworkTitle: artworkTitle,
            amount: amount,
          ),
        );
      default:
        return null;
    }
  }

  @visibleForTesting
  static String tradingSaleCompletedBody(
    AppLocalizations l10n, {
    required String artworkTitle,
    required double? amount,
  }) {
    final validAmount =
        amount != null && amount.isFinite && amount >= 0 ? amount : null;
    return validAmount == null
        ? l10n.pushTradeSaleCompletedWithoutAmountBody
        : l10n.pushSaleBody(
            _notificationArtworkTitle(l10n, artworkTitle),
            '$validAmount',
          );
  }

  /// Maps the app's stable achievement identifiers to app-language labels.
  /// Unrecognized server text is deliberately not echoed into user-facing copy.
  static String? localizedAchievementTitle(
    AppLocalizations l10n,
    Object? rawCode,
  ) {
    var code = rawCode?.toString().trim().toLowerCase() ?? '';
    if (code.startsWith('achievement:')) {
      code = code.substring('achievement:'.length);
    }
    return switch (code) {
      'first_discovery' => l10n.pushAchievementFirstDiscoveryTitle,
      'art_explorer' => l10n.pushAchievementArtExplorerTitle,
      'art_master' => l10n.pushAchievementArtMasterTitle,
      'art_legend' => l10n.pushAchievementArtLegendTitle,
      'good_eye' => l10n.pushAchievementGoodEyeTitle,
      'art_museum' => l10n.pushAchievementArtMuseumTitle,
      'first_ar_view' => l10n.pushAchievementFirstArViewTitle,
      'ar_enthusiast' => l10n.pushAchievementArEnthusiastTitle,
      'ar_pro' => l10n.pushAchievementArProTitle,
      'first_artwork' => l10n.pushAchievementFirstArtworkTitle,
      'first_nft_mint' => l10n.pushAchievementFirstNftMintTitle,
      'nft_collector' => l10n.pushAchievementNftCollectorTitle,
      'nft_trader' => l10n.pushAchievementNftTraderTitle,
      'first_post' => l10n.pushAchievementFirstPostTitle,
      'influencer' => l10n.pushAchievementInfluencerTitle,
      'community_builder' => l10n.pushAchievementCommunityBuilderTitle,
      'first_like' => l10n.pushAchievementFirstLikeTitle,
      'popular_creator' => l10n.pushAchievementPopularCreatorTitle,
      'first_comment' => l10n.pushAchievementFirstCommentTitle,
      'commentator' => l10n.pushAchievementCommentatorTitle,
      'first_trade' => l10n.pushAchievementFirstTradeTitle,
      'smart_trader' => l10n.pushAchievementSmartTraderTitle,
      'market_master' => l10n.pushAchievementMarketMasterTitle,
      'early_adopter' => l10n.pushAchievementEarlyAdopterTitle,
      'beta_tester' => l10n.pushAchievementBetaTesterTitle,
      'art_supporter' => l10n.pushAchievementArtSupporterTitle,
      'event_attendee' => l10n.pushAchievementEventAttendeeTitle,
      'gallery_visitor' => l10n.pushAchievementGalleryVisitorTitle,
      'workshop_participant' => l10n.pushAchievementWorkshopParticipantTitle,
      'street_art_spotter' => l10n.pushAchievementStreetArtSpotterTitle,
      'street_art_scout' => l10n.pushAchievementStreetArtScoutTitle,
      'street_art_curator' => l10n.pushAchievementStreetArtCuratorTitle,
      'street_art_patron' => l10n.pushAchievementStreetArtPatronTitle,
      _ => null,
    };
  }

  @visibleForTesting
  static ({String title, String body}) collectionCopy(
    AppLocalizations l10n, {
    required String type,
    required String artworkTitle,
    required String collectorName,
    int? collectionCount,
  }) {
    final safeCollectionCount = collectionCount != null && collectionCount >= 0
        ? collectionCount
        : null;
    switch (type) {
      case 'added':
        final name = _notificationActorName(l10n, collectorName);
        final safeTitle = _notificationArtworkTitle(l10n, artworkTitle);
        return (
          title: l10n.pushCollectionAddedTitle,
          body: _fitNotificationBody(
            (values) => l10n.pushCollectionAddedBody(
              values['collectorName']!,
              values['artworkTitle']!,
            ),
            <String, String>{
              'collectorName': name,
              'artworkTitle': safeTitle,
            },
          ),
        );
      case 'milestone':
        return (
          title: l10n.pushCollectionMilestoneTitle,
          body: safeCollectionCount == null
              ? l10n.pushCollectionMilestoneWithoutCountBody
              : l10n.pushCollectionMilestoneBody(safeCollectionCount),
        );
      default:
        return (title: '', body: '');
    }
  }

  @visibleForTesting
  static ({String title, String body}) auctionCopy(
    AppLocalizations l10n, {
    required String type,
    required String artworkTitle,
    double? currentBid,
    String? bidderName,
  }) {
    final safeTitle = _notificationArtworkTitle(l10n, artworkTitle);
    final name = _notificationActorName(l10n, bidderName);
    final safeCurrentBid =
        currentBid != null && currentBid.isFinite && currentBid >= 0
            ? currentBid
            : null;
    final body = switch (type) {
      'started' => _fitNotificationBody(
          (values) => l10n.pushAuctionStartedBody(values['artworkTitle']!),
          <String, String>{'artworkTitle': safeTitle},
        ),
      'bid_placed' => safeCurrentBid == null
          ? l10n.pushAuctionBidPlacedWithoutAmountBody(name)
          : _fitNotificationBody(
              (values) => l10n.pushAuctionBidPlacedBody(
                values['bidderName']!,
                safeCurrentBid,
              ),
              <String, String>{'bidderName': name},
            ),
      'outbid' => _fitNotificationBody(
          (values) => l10n.pushAuctionOutbidBody(values['artworkTitle']!),
          <String, String>{'artworkTitle': safeTitle},
        ),
      'won' => l10n.recentActivityAuctionWonDescription(safeTitle),
      'ended' => _fitNotificationBody(
          (values) => l10n.pushAuctionEndedBody(values['artworkTitle']!),
          <String, String>{'artworkTitle': safeTitle},
        ),
      _ => '',
    };
    return (title: l10n.pushAuctionUpdateTitle, body: body);
  }

  @visibleForTesting
  static ({String title, String body}) collaborationCopy(
    AppLocalizations l10n, {
    required String type,
    required String projectTitle,
    String? collaboratorName,
  }) {
    final name = _notificationActorName(l10n, collaboratorName);
    final safeProjectTitle = projectTitle.trim();
    final body = switch (type) {
      'invited' => safeProjectTitle.isEmpty
          ? l10n.recentActivityCollaborationInvitedWithoutTitleDescription(name)
          : _fitNotificationBody(
              (values) => l10n.pushCollaborationInvitedBody(
                values['collaboratorName']!,
                values['projectTitle']!,
              ),
              <String, String>{
                'collaboratorName': name,
                'projectTitle': safeProjectTitle,
              },
            ),
      'contribution' => safeProjectTitle.isEmpty
          ? l10n.recentActivityCollaborationContributionWithoutTitleDescription(
              name,
            )
          : _fitNotificationBody(
              (values) => l10n.pushCollaborationContributionBody(
                values['collaboratorName']!,
                values['projectTitle']!,
              ),
              <String, String>{
                'collaboratorName': name,
                'projectTitle': safeProjectTitle,
              },
            ),
      'completed' => safeProjectTitle.isEmpty
          ? l10n.recentActivityCollaborationCompletedWithoutTitleDescription
          : _fitNotificationBody(
              (values) => l10n.pushCollaborationCompletedBody(
                values['projectTitle']!,
              ),
              <String, String>{'projectTitle': safeProjectTitle},
            ),
      _ => '',
    };
    return (title: l10n.pushCollaborationTitle, body: body);
  }

  @visibleForTesting
  static ({String title, String body}) collabInviteCopy(
    AppLocalizations l10n, {
    required String entityType,
    String? inviterName,
    String? entityTitle,
  }) {
    final type = switch (entityType.trim().toLowerCase()) {
      'event' || 'events' => 'Event',
      'exhibition' || 'exhibitions' => 'Exhibition',
      _ => 'Item',
    };
    final name = _notificationActorName(l10n, inviterName);
    final title = entityTitle?.trim() ?? '';
    final body = title.isEmpty
        ? switch (type) {
            'Event' => l10n.pushCollabInviteEventBody(name),
            'Exhibition' => l10n.pushCollabInviteExhibitionBody(name),
            _ => l10n.pushCollabInviteItemBody(name),
          }
        : _fitNotificationBody(
            (values) => switch (type) {
              'Event' => l10n.pushCollabInviteNamedEventBody(
                  values['inviterName']!,
                  values['entityTitle']!,
                ),
              'Exhibition' => l10n.pushCollabInviteNamedExhibitionBody(
                  values['inviterName']!,
                  values['entityTitle']!,
                ),
              _ => l10n.pushCollabInviteNamedItemBody(
                  values['inviterName']!,
                  values['entityTitle']!,
                ),
            },
            <String, String>{'inviterName': name, 'entityTitle': title},
          );
    return (title: l10n.pushCollabInviteTitle, body: body);
  }

  @visibleForTesting
  static ({String title, String body}) arEventCopy(
    AppLocalizations l10n, {
    required String type,
    required String eventTitle,
  }) {
    final safeTitle = eventTitle.trim();
    final body = safeTitle.isEmpty
        ? l10n.recentActivityArFallbackDescription
        : switch (type) {
            'starting_soon' => _fitNotificationBody(
                (values) => l10n.pushArEventStartingSoonBody(
                  values['eventTitle']!,
                ),
                <String, String>{'eventTitle': safeTitle},
              ),
            'live' => _fitNotificationBody(
                (values) => l10n.pushArEventLiveBody(values['eventTitle']!),
                <String, String>{'eventTitle': safeTitle},
              ),
            'reminder' => _fitNotificationBody(
                (values) => l10n.pushArEventReminderBody(values['eventTitle']!),
                <String, String>{'eventTitle': safeTitle},
              ),
            'ended' => _fitNotificationBody(
                (values) => l10n.pushArEventEndedBody(values['eventTitle']!),
                <String, String>{'eventTitle': safeTitle},
              ),
            _ => '',
          };
    return (title: l10n.pushArEventTitle, body: body);
  }

  @visibleForTesting
  static ({String title, String body}) challengeCopy(
    AppLocalizations l10n, {
    required String type,
    required String challengeTitle,
    int? progress,
    int? total,
  }) {
    final safeTitle = challengeTitle.trim();
    final body = switch (type) {
      'available' => safeTitle.isEmpty
          ? l10n.recentActivityChallengeAvailableWithoutTitleDescription
          : _fitNotificationBody(
              (values) => l10n.pushChallengeAvailableBody(
                values['challengeTitle']!,
              ),
              <String, String>{'challengeTitle': safeTitle},
            ),
      'progress' => progress == null || total == null
          ? l10n.pushChallengeProgressWithoutCountsBody
          : l10n.pushChallengeProgressBody(progress, total),
      'completed' => safeTitle.isEmpty
          ? l10n.recentActivityChallengeCompletedWithoutTitleDescription
          : _fitNotificationBody(
              (values) => l10n.pushChallengeCompletedBody(
                values['challengeTitle']!,
              ),
              <String, String>{'challengeTitle': safeTitle},
            ),
      _ => '',
    };
    return (title: l10n.pushChallengeTitle, body: body);
  }

  @visibleForTesting
  static ({String title, String body}) stakingCopy(
    AppLocalizations l10n, {
    required String type,
    double? rewardAmount,
    String? poolName,
  }) {
    final pool = poolName?.trim() ?? '';
    final hasPool = pool.isNotEmpty;
    final safeRewardAmount =
        rewardAmount != null && rewardAmount.isFinite && rewardAmount >= 0
            ? rewardAmount
            : null;
    final body = switch (type) {
      'reward' => safeRewardAmount == null
          ? hasPool
              ? _fitNotificationBody(
                  (values) => l10n.pushStakingRewardWithoutAmountBody(
                    values['poolName']!,
                  ),
                  <String, String>{'poolName': pool},
                )
              : l10n.pushStakingRewardWithoutDetailsBody
          : hasPool
              ? _fitNotificationBody(
                  (values) => l10n.pushStakingRewardBody(
                    safeRewardAmount,
                    values['poolName']!,
                  ),
                  <String, String>{'poolName': pool},
                )
              : l10n.pushStakingRewardWithoutPoolBody(safeRewardAmount),
      'unstake_ready' => hasPool
          ? l10n.recentActivityStakingUnstakeReadyDescription(pool)
          : l10n.recentActivityStakingUnstakeReadyWithoutPoolDescription,
      'pool_update' => hasPool
          ? _fitNotificationBody(
              (values) => l10n.pushStakingPoolUpdatedBody(
                values['poolName']!,
              ),
              <String, String>{'poolName': pool},
            )
          : l10n.pushStakingPoolUpdatedWithoutNameBody,
      _ => '',
    };
    return (title: l10n.pushStakingUpdateTitle, body: body);
  }

  /// Localized title/body for a new follower.
  @visibleForTesting
  static ({String title, String body}) followerNotificationCopy(
    AppLocalizations l10n, {
    required String userName,
  }) {
    final trimmedName = userName.trim();
    final name =
        trimmedName.isNotEmpty ? trimmedName : l10n.notificationSomeoneFallback;
    return (
      title: l10n.notificationFollowerTitle,
      body: _fitNotificationBody(
        (values) => l10n.notificationFollowerBody(values['name']!),
        <String, String>{'name': name},
      ),
    );
  }

  static String _truncateNotificationText(String text, int maxRunes) {
    if (text.runes.length <= maxRunes) return text;
    final visibleRunes = maxRunes > 1 ? maxRunes - 1 : 0;
    return '${String.fromCharCodes(text.runes.take(visibleRunes))}…';
  }

  static String _notificationActorName(
    AppLocalizations l10n,
    String? value,
  ) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? l10n.notificationSomeoneFallback : trimmed;
  }

  static String _notificationArtworkTitle(
    AppLocalizations l10n,
    String value,
  ) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? l10n.recentActivityFallbackArtworkTitle : trimmed;
  }

  static String _fitNotificationBody(
    String Function(Map<String, String> values) render,
    Map<String, String> textValues,
  ) {
    final values = <String, String>{
      for (final entry in textValues.entries)
        entry.key: _truncateNotificationText(entry.value.trim(), 60),
    };
    var body = render(values);
    while (body.runes.length > 90) {
      String? longestKey;
      var longestValueLength = 0;
      for (final entry in values.entries) {
        final length = entry.value.runes.length;
        if (length > longestValueLength) {
          longestKey = entry.key;
          longestValueLength = length;
        }
      }
      if (longestKey == null || longestValueLength <= 1) break;

      final excess = body.runes.length - 90;
      final nextLength = longestValueLength - excess;
      final nextLimit = nextLength > 0 ? nextLength : 1;
      var shortened = _truncateNotificationText(values[longestKey]!, nextLimit);
      if (shortened == values[longestKey]) {
        shortened = _truncateNotificationText(
          values[longestKey]!,
          longestValueLength - 1,
        );
      }
      values[longestKey] = shortened;
      final nextBody = render(values);
      if (nextBody == body) break;
      body = nextBody;
    }
    return body;
  }

  /// Show follower notification
  Future<void> showFollowerNotification({
    required String userId,
    required String userName,
    String? userAvatar,
  }) async {
    if (!_permissionGranted) return;
    final copy = followerNotificationCopy(_l10n, userName: userName);
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'follower',
          'userId': userId,
          'userName': userName,
          'userAvatar': userAvatar,
          'actionUrl': 'app://user/$userId',
        };
        await webshow.showNotification(
          copy.title,
          copy.body,
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showFollowerNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'followers',
      _l10n.pushChannelFollowersName,
      channelDescription: _l10n.pushChannelFollowersDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'follower',
      'userId': userId,
      'actionUrl': 'app://user/$userId',
    });

    await _showLocalNotification(
      id: userId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show collection notification (added to collection, collection milestone)
  Future<void> showCollectionNotification({
    required String type, // 'added', 'milestone'
    required String artworkTitle,
    String? collectorName,
    int? collectionCount,
  }) async {
    if (!_permissionGranted) return;
    final safeTitle = _notificationArtworkTitle(_l10n, artworkTitle);
    final safeCollectionCount = collectionCount != null && collectionCount >= 0
        ? collectionCount
        : null;
    final copy = collectionCopy(
      _l10n,
      type: type,
      artworkTitle: safeTitle,
      collectorName: collectorName ?? '',
      collectionCount: safeCollectionCount,
    );
    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'collection',
          'collectionType': type,
          'artworkTitle': safeTitle,
          'collectorName': collectorName,
          'collectionCount': safeCollectionCount,
          'actionUrl': 'app://collections',
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showCollectionNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'collections',
      _l10n.pushChannelCollectionsName,
      channelDescription: _l10n.pushChannelCollectionsDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'collection',
      'collectionType': type,
      'actionUrl': 'app://collections',
    });

    await _showLocalNotification(
      id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Show system notification (updates, maintenance, announcements)
  Future<void> showSystemNotification({
    required String title,
    required String message,
    String? actionUrl,
  }) async {
    if (!Web3EntryGate.canHandleNotificationType(
      'system',
      payload: <String, dynamic>{if (actionUrl != null) 'actionUrl': actionUrl},
    )) {
      return;
    }
    if (!_permissionGranted) return;
    if (kIsWeb) {
      try {
        final mapData = {'type': 'system', 'actionUrl': actionUrl};
        await webshow.showNotification(title, message, mapData);
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showSystemNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'system',
      _l10n.pushChannelSystemName,
      channelDescription: _l10n.pushChannelSystemDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.max,
      priority: Priority.max,
      showWhen: true,
      icon: '@drawable/ic_notification',
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payload = jsonEncode({
      'type': 'system',
      if (actionUrl != null) 'actionUrl': actionUrl,
    });

    await _showLocalNotification(
      id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
      title: title,
      body: message,
      notificationDetails: details,
      payload: payload,
    );
  }

  // ============ Extended notification types ============

  /// Push notification for auction events
  /// Notifies users about auction start, bid updates, and auction end.
  Future<void> showAuctionNotification({
    required String auctionId,
    required String type, // 'started', 'bid_placed', 'outbid', 'won', 'ended'
    required String artworkTitle,
    double? currentBid,
    String? bidderName,
  }) async {
    if (!Web3EntryGate.canHandleNotificationType('auction')) return;
    final cacheAccount = AccountCacheStore.owner;
    final cacheGeneration = AccountCacheStore.generation;
    if (!_permissionGranted) return;
    final safeTitle = _notificationArtworkTitle(_l10n, artworkTitle);
    final safeCurrentBid =
        currentBid != null && currentBid.isFinite && currentBid >= 0
            ? currentBid
            : null;
    final copy = auctionCopy(
      _l10n,
      type: type,
      artworkTitle: safeTitle,
      currentBid: safeCurrentBid,
      bidderName: bidderName,
    );

    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'auction',
          'auctionId': auctionId,
          'eventType': type,
          'artworkTitle': safeTitle,
          if (safeCurrentBid != null) 'currentBid': safeCurrentBid,
          'bidderName': bidderName,
          'actionUrl': 'app://auction/$auctionId',
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        await _storeInAppNotification(
          cacheAccount,
          cacheGeneration,
          'auction',
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showAuctionNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'auction',
      _l10n.pushChannelAuctionsName,
      channelDescription: _l10n.pushChannelAuctionsDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@drawable/ic_notification',
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payloadData = {
      'type': 'auction',
      'auctionId': auctionId,
      'eventType': type,
      'artworkTitle': safeTitle,
      if (safeCurrentBid != null) 'currentBid': safeCurrentBid,
      if (bidderName != null) 'bidderName': bidderName,
      'actionUrl': 'app://auction/$auctionId',
    };

    await _showLocalNotification(
      id: auctionId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: jsonEncode(payloadData),
    );

    await _storeInAppNotification(
      cacheAccount,
      cacheGeneration,
      'auction',
      payloadData,
    );
  }

  /// Push notification for collaborative art projects
  /// Notifies users about invitations, contributions, and project updates.
  Future<void> showCollaborationNotification({
    required String projectId,
    required String type, // 'invited', 'contribution', 'completed'
    required String projectTitle,
    String? collaboratorName,
  }) async {
    final cacheAccount = AccountCacheStore.owner;
    final cacheGeneration = AccountCacheStore.generation;
    if (!_permissionGranted) return;
    final copy = collaborationCopy(
      _l10n,
      type: type,
      projectTitle: projectTitle,
      collaboratorName: collaboratorName,
    );

    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'collaboration',
          'projectId': projectId,
          'eventType': type,
          'projectTitle': projectTitle,
          'collaboratorName': collaboratorName,
          'actionUrl': 'app://project/$projectId',
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        await _storeInAppNotification(
          cacheAccount,
          cacheGeneration,
          'collaboration',
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showCollaborationNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'collaboration',
      _l10n.pushChannelSharedWorkName,
      channelDescription: _l10n.pushChannelSharedWorkDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payloadData = {
      'type': 'collaboration',
      'projectId': projectId,
      'eventType': type,
      'projectTitle': projectTitle,
      if (collaboratorName != null) 'collaboratorName': collaboratorName,
      'actionUrl': 'app://project/$projectId',
    };

    await _showLocalNotification(
      id: projectId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: jsonEncode(payloadData),
    );

    await _storeInAppNotification(
      cacheAccount,
      cacheGeneration,
      'collaboration',
      payloadData,
    );
  }

  /// Push notification for collaboration invites on events/exhibitions.
  /// Payload type: `collab_invite`
  Future<void> showCollabInviteNotification({
    required String inviteId,
    required String entityType,
    required String entityId,
    required String role,
    String? inviterName,
    String? entityTitle,
  }) async {
    final cacheAccount = AccountCacheStore.owner;
    final cacheGeneration = AccountCacheStore.generation;
    if (!_permissionGranted) return;
    final copy = collabInviteCopy(
      _l10n,
      entityType: entityType,
      inviterName: inviterName,
      entityTitle: entityTitle,
    );

    final payloadData = {
      'type': 'collab_invite',
      'inviteId': inviteId,
      'entityType': entityType,
      'entityId': entityId,
      'role': role,
      if (inviterName != null) 'inviterName': inviterName,
      if (entityTitle != null) 'entityTitle': entityTitle,
      'actionUrl': 'app://collab/invite/$inviteId',
    };

    if (kIsWeb) {
      try {
        await webshow.showNotification(copy.title, copy.body, payloadData);
        await _storeInAppNotification(
          cacheAccount,
          cacheGeneration,
          'collab_invite',
          payloadData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showCollabInviteNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'collab_invites',
      _l10n.pushChannelInvitesName,
      channelDescription: _l10n.pushChannelInvitesDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _showLocalNotification(
      id: inviteId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: jsonEncode(payloadData),
    );

    await _storeInAppNotification(
      cacheAccount,
      cacheGeneration,
      'collab_invite',
      payloadData,
    );
  }

  /// Push notification for AR events
  /// Notifies users about AR exhibitions, virtual galleries, and live AR events.
  Future<void> showAREventNotification({
    required String eventId,
    required String eventTitle,
    required String type, // 'starting_soon', 'live', 'reminder', 'ended'
    DateTime? startTime,
  }) async {
    final cacheAccount = AccountCacheStore.owner;
    final cacheGeneration = AccountCacheStore.generation;
    if (!_permissionGranted) return;
    final copy = arEventCopy(
      _l10n,
      type: type,
      eventTitle: eventTitle,
    );

    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'ar_event',
          'eventId': eventId,
          'eventTitle': eventTitle,
          'eventType': type,
          'startTime': startTime?.toIso8601String(),
          'actionUrl': 'app://ar_event/$eventId',
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        await _storeInAppNotification(
          cacheAccount,
          cacheGeneration,
          'ar_event',
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showAREventNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'ar_events',
      _l10n.pushChannelArEventsName,
      channelDescription: _l10n.pushChannelArEventsDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payloadData = {
      'type': 'ar_event',
      'eventId': eventId,
      'eventTitle': eventTitle,
      'eventType': type,
      if (startTime != null) 'startTime': startTime.toIso8601String(),
      'actionUrl': 'app://ar_event/$eventId',
    };

    await _showLocalNotification(
      id: eventId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: jsonEncode(payloadData),
    );

    await _storeInAppNotification(
      cacheAccount,
      cacheGeneration,
      'ar_event',
      payloadData,
    );
  }

  /// Push notification for challenges
  /// Notifies users about new challenges, progress, and completion.
  Future<void> showChallengeNotification({
    required String challengeId,
    required String challengeTitle,
    required String type, // 'available', 'progress', 'completed'
    int? progress,
    int? total,
  }) async {
    final cacheAccount = AccountCacheStore.owner;
    final cacheGeneration = AccountCacheStore.generation;
    if (!_permissionGranted) return;
    final copy = challengeCopy(
      _l10n,
      type: type,
      challengeTitle: challengeTitle,
      progress: progress,
      total: total,
    );

    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'challenge',
          'challengeId': challengeId,
          'eventType': type,
          'challengeTitle': challengeTitle,
          'progress': progress,
          'total': total,
          'actionUrl': 'app://challenge/$challengeId',
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        await _storeInAppNotification(
          cacheAccount,
          cacheGeneration,
          'challenge',
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showChallengeNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'challenges',
      _l10n.pushChannelChallengesName,
      channelDescription: _l10n.pushChannelChallengesDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payloadData = {
      'type': 'challenge',
      'challengeId': challengeId,
      'eventType': type,
      'challengeTitle': challengeTitle,
      if (progress != null) 'progress': progress,
      if (total != null) 'total': total,
      'actionUrl': 'app://challenge/$challengeId',
    };

    await _showLocalNotification(
      id: challengeId.hashCode,
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: jsonEncode(payloadData),
    );

    await _storeInAppNotification(
      cacheAccount,
      cacheGeneration,
      'challenge',
      payloadData,
    );
  }

  /// Push notification for token staking updates
  /// Notifies users about rewards, unstaking, and pool updates.
  Future<void> showStakingNotification({
    required String type, // 'reward', 'unstake_ready', 'pool_update'
    double? rewardAmount,
    String? poolName,
  }) async {
    if (!Web3EntryGate.canHandleNotificationType('staking')) return;
    final cacheAccount = AccountCacheStore.owner;
    final cacheGeneration = AccountCacheStore.generation;
    if (!_permissionGranted) return;
    final safeRewardAmount =
        rewardAmount != null && rewardAmount.isFinite && rewardAmount >= 0
            ? rewardAmount
            : null;
    final copy = stakingCopy(
      _l10n,
      type: type,
      rewardAmount: safeRewardAmount,
      poolName: poolName,
    );

    if (kIsWeb) {
      try {
        final mapData = {
          'type': 'staking',
          'eventType': type,
          if (safeRewardAmount != null) 'rewardAmount': safeRewardAmount,
          'poolName': poolName,
          'actionUrl': 'app://staking',
        };
        await webshow.showNotification(copy.title, copy.body, mapData);
        await _storeInAppNotification(
          cacheAccount,
          cacheGeneration,
          'staking',
          mapData,
        );
        return;
      } catch (e) {
        debugPrint(
          'PushNotificationService (web) showStakingNotification failed: $e',
        );
      }
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'staking',
      _l10n.pushChannelStakingName,
      channelDescription: _l10n.pushChannelStakingDescription,
      channelAction: AndroidNotificationChannelAction.update,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      showWhen: true,
      icon: '@drawable/ic_notification',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payloadData = {
      'type': 'staking',
      'eventType': type,
      if (safeRewardAmount != null) 'rewardAmount': safeRewardAmount,
      if (poolName != null) 'poolName': poolName,
      'actionUrl': 'app://staking',
    };

    await _showLocalNotification(
      id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
      title: copy.title,
      body: copy.body,
      notificationDetails: details,
      payload: jsonEncode(payloadData),
    );

    await _storeInAppNotification(
      cacheAccount,
      cacheGeneration,
      'staking',
      payloadData,
    );
  }

  /// Dispose service
  void dispose() {
    onNotificationReceived = null;
  }

  @visibleForTesting
  Future<void> storeInAppNotificationForTesting({
    String type = 'synthetic',
    Map<String, dynamic> payload = const <String, dynamic>{},
  }) =>
      _storeInAppNotification(
          AccountCacheStore.owner, AccountCacheStore.generation, type, payload);

  static int _localNotificationSequence = 0;

  Future<void> _storeInAppNotification(
    String account,
    int generation,
    String type,
    Map<String, dynamic> payload,
  ) async {
    if (!Web3EntryGate.canHandleNotificationType(type, payload: payload)) {
      return;
    }
    if (account.isEmpty) {
      return;
    }
    final existing = await getInAppNotifications();
    if (account != AccountCacheStore.owner ||
        generation != AccountCacheStore.generation) {
      return;
    }
    final storedAt = DateTime.now().toUtc();
    existing.insert(0, <String, dynamic>{
      // Stable and language-free: read marks are keyed by this id.
      'id': 'local-$type-${storedAt.microsecondsSinceEpoch}-'
          '${_localNotificationSequence++}',
      'source': 'local_notification',
      'type': type,
      'payload': payload,
      'timestamp': storedAt.toIso8601String(),
    });
    await AccountCacheStore.write(
        'in_app_notifications', existing.take(100).toList(),
        account: account, generation: generation, ttl: const Duration(days: 7));
  }

  /// Only the authenticated account's recent local notifications are visible.
  Future<List<Map<String, dynamic>>> getInAppNotifications() async {
    final account = AccountCacheStore.owner;
    final generation = AccountCacheStore.generation;
    final raw = await AccountCacheStore.read('in_app_notifications');
    if (account.isEmpty ||
        account != AccountCacheStore.owner ||
        generation != AccountCacheStore.generation) {
      return <Map<String, dynamic>>[];
    }
    if (raw is! List) {
      return <Map<String, dynamic>>[];
    }
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => Web3EntryGate.canHandleNotificationType(
              item['type']?.toString() ?? '',
              payload: item,
            ))
        .where((item) {
      final timestamp = DateTime.tryParse(item['timestamp']?.toString() ?? '');
      return timestamp != null &&
          timestamp.isAfter(cutoff) &&
          !timestamp.isAfter(DateTime.now());
    }).toList();
  }
}
