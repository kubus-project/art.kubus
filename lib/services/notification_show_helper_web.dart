import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

void _openUpdatesOnClick(web.Notification notification) {
  notification.onclick = ((web.Event _) {
    web.window.location.assign('/notifications');
  }).toJS;
}

Future<void> showNotification(String title, String body,
    [Map<String, dynamic>? data]) async {
  try {
    final options = web.NotificationOptions(
      body: body,
      // Keep payload simple and analyzer-friendly: a JSON string.
      // (Service workers/handlers can JSON-decode if needed.)
      data: data == null ? null : jsonEncode(data).toJS,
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
      _openUpdatesOnClick(notification);
      return;
    } catch (_) {
      // ignore and fall back to title-only notification below
    }

    // Some bindings/environments may not accept options; use title-only.
    try {
      final notification = web.Notification(title);
      _openUpdatesOnClick(notification);
    } catch (_) {}
  } catch (_) {
    // ignore errors
  }
}
