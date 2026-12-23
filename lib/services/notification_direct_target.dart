import '../config/config.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';

/// Payload key set by an alert that has no matching row in Updates (it is
/// created on this device only). Tapping such an alert opens its own target,
/// because there is no row where the person could open it instead.
const String notificationDirectTargetKey = 'noUpdatesRow';

String? _text(Object? value) {
  if (value is! String && value is! num) return null;
  final text = value.toString().trim();
  return text.isEmpty || text == 'null' ? null : text;
}

/// The target a tap must open directly, or null when the tap opens Updates.
///
/// Nearby-artwork alerts open their marker on the map (as on `dev`). Alerts
/// that carry [notificationDirectTargetKey] keep the target their payload
/// names. Works the same for a guest and a signed-in person.
ResolvedDestination? directNotificationDestination(Map<dynamic, dynamic> raw) {
  final data = raw.map((key, value) => MapEntry(key.toString(), value));
  final type = _text(data['type'])?.toLowerCase();
  if (type == 'ar_proximity') {
    final markerId = _text(data['markerId']);
    if (markerId == null || markerId.length > 128) return null;
    final destination = AppDestination.resolve(
        ShareDeepLinkTarget(type: ShareEntityType.marker, id: markerId));
    return AppConfig.allowsDestination(destination) ? destination : null;
  }
  if (type == 'spatial_scan_offered') {
    // The server's alert opens the answer page itself, also for someone signed
    // out: the page asks them to sign in first.
    final destination = AppDestination.resolve(data);
    final id = destination.id;
    if (id == null || id.length > 128) return null;
    return AppConfig.allowsDestination(destination) ? destination : null;
  }
  if (data[notificationDirectTargetKey] != true) return null;
  final destination = AppDestination.resolve(data);
  if (!AppConfig.allowsDestination(destination)) return null;
  if (destination.kind == AppDestination.ordinary &&
      destination.uri.path.isEmpty) {
    return null;
  }
  // As on dev: a conversation id this long is never routed to.
  if (destination.kind == AppDestination.messages &&
      (destination.id?.length ?? 0) > 128) {
    return null;
  }
  return destination;
}

/// A click path is one slash, then characters with no backslash, no space and
/// no control character: a browser reads `/\evil.com` and `/<TAB>/evil.com` as
/// another host. `web/notification-click/worker.js` holds the same rule
/// (checked by a source test) and also compares the resolved origin.
const String notificationClickPathPattern = r'^/(?!/)[^\\\x00-\x20\x7f]*$';

/// [path] when it stays on this site by the rule above, else null (Updates).
String? safeNotificationClickPath(Object? path) {
  if (path is! String) return null;
  return RegExp(notificationClickPathPattern).hasMatch(path) ? path : null;
}

/// Browser path a notification click opens for [data], or null for Updates.
/// Only the app's own computed path counts: a `clickPath` already in [data]
/// is never used.
String? directNotificationWebPath(Map<dynamic, dynamic> data) {
  final destination = directNotificationDestination(data);
  if (destination == null) return null;
  final id = destination.id;
  if (id == null) return null;
  if (destination.kind == AppDestination.messages) {
    return safeNotificationClickPath(
        '/messages?conversationId=${Uri.encodeQueryComponent(id)}');
  }
  if (destination.kind == AppDestination.preparedScan) {
    return safeNotificationClickPath(
        '/prepared-scan/${Uri.encodeComponent(id)}');
  }
  final type = destination.kind.entityType;
  if (type == null) return null;
  return safeNotificationClickPath(
      const ShareDeepLinkCodec().canonicalPathFor(type, id));
}

/// The data a browser notification carries: [data] without any `clickPath` it
/// arrived with, plus the app's own computed one when the alert has a target.
Map<String, dynamic> notificationWebData(Map<String, dynamic> data) {
  final path = directNotificationWebPath(data);
  return <String, dynamic>{
    for (final entry in data.entries)
      if (entry.key != 'clickPath') entry.key: entry.value,
    if (path != null) 'clickPath': path,
  };
}
