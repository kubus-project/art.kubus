import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'notification_direct_target.dart';

/// [path] only when it resolves to this site's own origin.
String? _sameOriginPath(String? path) {
  final safe = safeNotificationClickPath(path);
  if (safe == null) return null;
  try {
    final origin = web.window.location.origin;
    return web.URL(safe, origin).origin == origin ? safe : null;
  } catch (_) {
    return null;
  }
}

void _openOnClick(web.Notification notification, String? targetPath) {
  final path = _sameOriginPath(targetPath);
  notification.onclick = ((web.Event _) {
    if (path == null) {
      web.window.location.assign('/notifications');
    } else {
      web.window.location.assign(path);
    }
  }).toJS;
}

Future<void> showNotification(String title, String body,
    [Map<String, dynamic>? data]) async {
  try {
    // An alert with no row in Updates opens its own target; the service
    // worker reads `clickPath` from the same data.
    final targetPath = data == null ? null : directNotificationWebPath(data);
    final options = web.NotificationOptions(
      body: body,
      // Keep payload simple and analyzer-friendly: a JSON string.
      // (Service workers/handlers can JSON-decode if needed.)
      data: data == null ? null : jsonEncode(notificationWebData(data)).toJS,
    );

    // If permission not granted, attempt to request it
    if (web.Notification.permission != 'granted') {
      final statusAny =
          await (web.Notification.requestPermission() as JSPromise<JSAny?>)
              .toDart;
      final status = (statusAny as JSString?)?.toDart;
      if (status != 'granted') return;
    }

    // Prefer service worker registration so notification persists even if tab is closed
    try {
      final swContainer = web.window.navigator.serviceWorker;
      final registration = await swContainer
          .register('/notification-click/worker.js'.toJS)
          .toDart;
      await (registration.showNotification(title, options)).toDart;
      return;
    } catch (_) {
      // ignore and fallback to in-page Notification
    }

    // Fallback to in-page Notification
    try {
      final notification = web.Notification(title, options);
      _openOnClick(notification, targetPath);
      return;
    } catch (_) {
      // ignore and fall back to title-only notification below
    }

    // Some bindings/environments may not accept options; use title-only.
    try {
      final notification = web.Notification(title);
      _openOnClick(notification, targetPath);
    } catch (_) {}
  } catch (_) {
    // ignore errors
  }
}
