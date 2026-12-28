import 'dart:convert';

import '../../models/recent_activity.dart';
import 'web3_entry_gate.dart';

/// Kinds without an [ActivityCategory] of their own that the app still words
/// itself, so the server's text is never printed for them.
const Set<String> cachedPushNotificationTypes = <String>{
  'auction',
  'collaboration',
  'collab_invite',
  'challenge',
  'staking',
};

/// Whether a store build may list and count this notice.
///
/// A notice of a kind the app does not know is printed as the server wrote it.
/// If that text names web3, the store build neither lists nor counts it. A
/// known kind has the app's own words, so its text decides nothing: a comment
/// about a green wallet stays.
bool canShowAnnouncementRow(Map<String, dynamic> row) {
  if (Web3EntryGate.enabled) return true;
  final event = _map(row['raw']);
  final sources = <Map<String, dynamic>>[
    row,
    event,
    for (final outer in <Map<String, dynamic>>[row, event])
      for (final key in const <String>['payload', 'data']) ...[
        _map(outer[key]),
        _map(_map(outer[key])['data']),
      ],
  ];

  final kinds = _values(sources, const <String>[
    'type',
    'interactionType',
    'interaction_type',
    'eventType',
    'event_type',
    'notificationType',
    'notification_type',
    'category',
  ]).map(Web3EntryGate.notificationKind);
  if (kinds.isEmpty || kinds.any(_hasOwnWords)) return true;

  return !_values(sources, const <String>[
    'title',
    'body',
    'message',
    'description',
    'userAuthoredTitle',
    'userAuthoredBody',
    'postPreview',
    'postText',
    'postContent',
    'contentPreview',
  ]).any(Web3EntryGate.mentionsWeb3);
}

bool _hasOwnWords(String kind) =>
    kind == 'system' ||
    cachedPushNotificationTypes.contains(kind) ||
    activityCategoryFromString(kind) != ActivityCategory.system;

Iterable<String> _values(
  List<Map<String, dynamic>> sources,
  List<String> keys,
) =>
    <String>[
      for (final source in sources)
        for (final key in keys)
          if (source[key] is String &&
              (source[key] as String).trim().isNotEmpty)
            source[key] as String,
    ];

Map<String, dynamic> _map(Object? value) {
  if (value is String && value.trim().isNotEmpty) {
    try {
      return _map(jsonDecode(value));
    } catch (_) {
      return const <String, dynamic>{};
    }
  }
  if (value is Map) {
    return value.map((key, dynamic item) => MapEntry(key.toString(), item));
  }
  return const <String, dynamic>{};
}
