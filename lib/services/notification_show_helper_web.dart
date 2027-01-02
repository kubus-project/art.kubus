import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'device_notification_preference.dart';
import 'notification_direct_target.dart';
import 'notification_show_gate.dart';

final Set<web.Notification> _openNotifications = <web.Notification>{};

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
  _openNotifications.add(notification);
  notification.onclose = ((web.Event _) {
    _openNotifications.remove(notification);
  }).toJS;
  final path = _sameOriginPath(targetPath);
  notification.onclick = ((web.Event _) {
    if (path == null) {
      web.window.location.assign('/notifications');
    } else {
      web.window.location.assign(path);
    }
  }).toJS;
}

Future<void> closeNotifications() async {
  await notificationShowGate.afterPending(() async {
    for (final notification in _openNotifications.toList(growable: false)) {
      try {
        notification.close();
      } catch (_) {
        // A dismissed browser notification needs no further cleanup.
      }
    }
    _openNotifications.clear();

    await closeRegisteredNotifications<web.ServiceWorkerRegistration,
        web.Notification>(
      getRegistration: () => web.window.navigator.serviceWorker
          .getRegistration('/notification-click/')
          .toDart,
      getNotifications: (registration) async =>
          (await registration.getNotifications().toDart).toDart,
      close: (notification) => notification.close(),
    );
  });
}

Future<void> showNotification(String title, String body,
    [Map<String, dynamic>? data]) async {
  final showGeneration = notificationShowGate.capture();
  if (!notificationShowGate.isCurrent(showGeneration) ||
      !await isDeviceNotificationEnabled() ||
      !notificationShowGate.isCurrent(showGeneration)) {
    return;
  }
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
      isCurrent: () => notificationShowGate.isCurrent(showGeneration),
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
        await notificationShowGate.show(showGeneration, () async {
          await (registration.showNotification(title, options)).toDart;
        });
      },
      showWithOptions: () async {
        await notificationShowGate.show(showGeneration, () async {
          final notification = web.Notification(title, options);
          _openOnClick(notification, targetPath);
        });
      },
      showTitleOnly: () async {
        await notificationShowGate.show(showGeneration, () async {
          final notification = web.Notification(title);
          _openOnClick(notification, targetPath);
        });
      },
    );
  } catch (_) {
    // ignore errors
  }
}
