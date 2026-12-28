import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'device_notification_preference.dart';
import 'notification_direct_target.dart';
import 'notification_show_gate.dart';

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
  if (!await isDeviceNotificationEnabled()) return;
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

    await showWebNotificationWithRechecks<web.ServiceWorkerRegistration>(
      isEnabled: isDeviceNotificationEnabled,
      ensurePermission: () async {
        if (web.Notification.permission == 'granted') return true;
        final statusAny =
            await (web.Notification.requestPermission() as JSPromise<JSAny?>)
                .toDart;
        return (statusAny as JSString?)?.toDart == 'granted';
      },
      register: () => web.window.navigator.serviceWorker
          .register('/notification-click/worker.js'.toJS)
          .toDart,
      showRegistered: (registration) async {
        await (registration.showNotification(title, options)).toDart;
      },
      showWithOptions: () async {
        final notification = web.Notification(title, options);
        _openOnClick(notification, targetPath);
      },
      showTitleOnly: () async {
        final notification = web.Notification(title);
        _openOnClick(notification, targetPath);
      },
    );
  } catch (_) {
    // ignore errors
  }
}
