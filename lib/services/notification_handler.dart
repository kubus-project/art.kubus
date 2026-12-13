import 'dart:convert';
import 'package:flutter/material.dart';
import '../config/config.dart';
import 'push_notification_service.dart';

/// Centralized notification handler for routing notification taps
///
/// This service handles all notification tap events and routes users
/// to the appropriate screens based on notification type.
class NotificationHandler {
  static final NotificationHandler _instance = NotificationHandler._internal();
  factory NotificationHandler() => _instance;
  NotificationHandler._internal();

  final PushNotificationService _notificationService =
      PushNotificationService();

  // Navigation callback - set by the app shell to route taps.
  // Signature avoids requiring a BuildContext so this handler stays platform-agnostic.
  ValueChanged<ResolvedDestination>? onNavigate;

  /// Initialize notification handler
  void initialize() {
    _notificationService.addOnNotificationTapListener(_handleNotificationTap);
    debugPrint('NotificationHandler: Initialized');
  }

  /// Handle notification tap events
  void _handleNotificationTap(String payload) {
    try {
      final data = jsonDecode(payload);
      if (data is! Map) return;
      final destination = AppDestination.resolve(data);
      if (!AppConfig.allowsDestination(destination)) return;
      if (destination.kind == AppDestination.ordinary &&
          destination.uri.path.isEmpty) {
        return;
      }
      if (destination.kind == AppDestination.messages &&
          (destination.id?.length ?? 0) > 128) {
        return;
      }
      onNavigate?.call(destination);
    } catch (e) {
      debugPrint('NotificationHandler: Error handling tap: ${e.runtimeType}');
    }
  }

  @visibleForTesting
  void handleNotificationPayloadForTesting(String payload) {
    _handleNotificationTap(payload);
  }

  /// Dispose handler
  void dispose() {
    _notificationService.removeOnNotificationTapListener(
      _handleNotificationTap,
    );
  }
}
