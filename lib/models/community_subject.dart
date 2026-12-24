import 'event.dart' show EventScheduleTime;

class CommunitySubjectRef {
  final String type;
  final String id;
  final String? title;
  final String? subtitle;
  final String? imageUrl;
  final String? ownerName;

  /// When an event subject starts, if the payload carries it. Read only: it
  /// is never sent back with a new post.
  final DateTime? startsAt;

  /// False when the payload gave a date only: the day is then shown, not a
  /// time of day.
  final bool startsAtHasTime;

  /// Where an event subject takes place, if the payload carries it.
  final String? venue;

  const CommunitySubjectRef({
    required this.type,
    required this.id,
    this.title,
    this.subtitle,
    this.imageUrl,
    this.ownerName,
    this.startsAt,
    this.startsAtHasTime = true,
    this.venue,
  });

  String get normalizedType => type.trim().toLowerCase();

  String get key => '$normalizedType::$id';

  factory CommunitySubjectRef.fromJson(Map<String, dynamic> json) {
    final start = _eventStart(json);
    return CommunitySubjectRef(
      type: (json['type'] ?? json['subjectType'] ?? json['subject_type'] ?? '')
          .toString()
          .trim(),
      id: (json['id'] ?? json['subjectId'] ?? json['subject_id'] ?? '')
          .toString()
          .trim(),
      title: _nullableString(json['title']),
      subtitle: _nullableString(json['subtitle']),
      imageUrl: _nullableString(json['imageUrl'] ?? json['image_url']),
      ownerName: _nullableString(json['ownerName'] ?? json['owner_name']),
      startsAt: start?.displayValue,
      startsAtHasTime: start?.hasTime ?? true,
      venue: _eventVenue(json),
    );
  }

  Map<String, dynamic> toJson() => {
        'type': normalizedType,
        'id': id,
        if (title != null) 'title': title,
        if (subtitle != null) 'subtitle': subtitle,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (ownerName != null) 'ownerName': ownerName,
      };
}

String? _nullableString(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

/// The start of an event subject, with the same keys and the same civil-date
/// rules as `KubusEvent` (event.dart): a date without a zone is a calendar
/// date and is never shifted by the viewer's time zone; an instant is shown in
/// the viewer's zone. Only an event subject reads these keys.
({DateTime displayValue, bool hasTime})? _eventStart(Map<String, dynamic> map) {
  if (!_isEventMap(map)) return null;
  final raw = _nullableString(
    map['startsAt'] ??
        map['starts_at'] ??
        map['startDate'] ??
        map['start_date'],
  );
  final schedule = EventScheduleTime.parse(raw);
  if (schedule == null) return null;
  final zone = _nullableString(map['timeZone'] ?? map['time_zone']);
  return (
    displayValue: EventScheduleTime.shown(schedule, raw, zone)!,
    hasTime: schedule.hasTime,
  );
}

bool _isEventMap(Map<String, dynamic> map) =>
    (map['type'] ?? map['subjectType'] ?? map['subject_type'] ?? '')
        .toString()
        .trim()
        .toLowerCase() ==
    'event';

/// The venue name: a plain string, or the `name` of a venue object (as in
/// `KubusEvent`). Only an event subject reads it.
String? _eventVenue(Map<String, dynamic> map) {
  if (!_isEventMap(map)) return null;
  final venue = map['venue'];
  if (venue is Map) return _nullableString(venue['name']);
  return _nullableString(venue ?? map['locationName'] ?? map['location_name']);
}

class CommunitySubjectPreview {
  final CommunitySubjectRef ref;
  final String title;
  final String? subtitle;
  final String? imageUrl;

  /// Event subjects: when it starts and where, when the payload carries them.
  final DateTime? startsAt;
  final bool startsAtHasTime;
  final String? venue;

  const CommunitySubjectPreview({
    required this.ref,
    required this.title,
    this.subtitle,
    this.imageUrl,
    this.startsAt,
    this.startsAtHasTime = true,
    this.venue,
  });

  /// An event preview with a start can be drawn as the Feed's event post.
  bool get isDatedEvent => ref.normalizedType == 'event' && startsAt != null;

  factory CommunitySubjectPreview.fromMap(Map<String, dynamic> map) {
    final start = _eventStart(map);
    final type =
        (map['type'] ?? map['subjectType'] ?? map['subject_type'] ?? '')
            .toString();
    final id =
        (map['id'] ?? map['subjectId'] ?? map['subject_id'] ?? '').toString();
    final image = map['imageUrl'] ??
        map['image_url'] ??
        map['coverImageUrl'] ??
        map['cover_image_url'] ??
        map['coverUrl'] ??
        map['cover_url'] ??
        map['thumbnailUrl'] ??
        map['thumbnail_url'] ??
        map['avatar'] ??
        map['avatarUrl'] ??
        map['avatar_url'];
    return CommunitySubjectPreview(
      ref: CommunitySubjectRef(type: type, id: id),
      title: (map['title'] ?? map['name'] ?? 'Untitled').toString(),
      subtitle: map['subtitle']?.toString(),
      imageUrl: image?.toString(),
      startsAt: start?.displayValue,
      startsAtHasTime: start?.hasTime ?? true,
      venue: _eventVenue(map),
    );
  }
}
