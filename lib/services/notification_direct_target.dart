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
  if (data[notificationDirectTargetKey] != true) return null;
  final destination = AppDestination.resolve(data);
  if (!AppConfig.allowsDestination(destination)) return null;
  if (destination.kind == AppDestination.ordinary &&
      destination.uri.path.isEmpty) {
    return null;
  }
  return destination;
}

/// Browser path a notification click opens for [data], or null for Updates.
String? directNotificationWebPath(Map<dynamic, dynamic> data) {
  final destination = directNotificationDestination(data);
  final type = destination?.kind.entityType;
  final id = destination?.id;
  if (destination == null || type == null || id == null) return null;
  return const ShareDeepLinkCodec().canonicalPathFor(type, id);
}
