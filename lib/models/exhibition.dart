import 'event.dart';
import 'package:timezone/timezone.dart' as tz;

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  final str = value.toString();
  if (str.isEmpty) return null;
  return DateTime.tryParse(str);
}

num? _toNum(dynamic value) {
  if (value == null) return null;
  if (value is num) return value;
  return num.tryParse(value.toString());
}

String? _optionalText(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  return value.trim();
}

class Exhibition {
  final String id;
  final String? eventId;
  final String title;
  final String? description;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String? startsAtRaw;
  final String? endsAtRaw;
  final String? startsOn;
  final String? endsOn;
  final String? startLocal;
  final String? endLocal;
  final String? timeZone;
  final String? endTimeZone;
  final String? startPrecision;
  final String? endPrecision;
  final EventSourceAttribution? sourceAttribution;
  final String? locationName;
  final String? venueInstitutionId;
  final String? venueInstitutionName;
  final double? lat;
  final double? lng;
  final String? coverUrl;
  final String? status; // draft|published
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? myRole;
  final UserSummaryDto? host;
  final List<String> artworkIds;

  /// Linked program event ids (exhibition_events join table, including the
  /// legacy single eventId until data is migrated).
  final List<String> eventIds;

  /// Expanded linked events when the backend returns them inline.
  final List<KubusEvent> linkedEvents;

  const Exhibition({
    required this.id,
    this.eventId,
    required this.title,
    this.description,
    this.startsAt,
    this.endsAt,
    this.startsAtRaw,
    this.endsAtRaw,
    this.startsOn,
    this.endsOn,
    this.startLocal,
    this.endLocal,
    this.timeZone,
    this.endTimeZone,
    this.startPrecision,
    this.endPrecision,
    this.sourceAttribution,
    this.locationName,
    this.venueInstitutionId,
    this.venueInstitutionName,
    this.lat,
    this.lng,
    this.coverUrl,
    this.status,
    this.createdAt,
    this.updatedAt,
    this.myRole,
    this.host,
    this.artworkIds = const <String>[],
    this.eventIds = const <String>[],
    this.linkedEvents = const <KubusEvent>[],
  });

  bool get isPublished => (status ?? '').toLowerCase() == 'published';

  /// Known to be unpublished: nobody else can open its page yet. A record
  /// that came without a status is not taken for a draft.
  bool get isDraft => (status ?? '').trim().toLowerCase() == 'draft';

  bool get _startIsDay => startPrecision?.toLowerCase() == 'date';
  bool get _endIsDay => endPrecision?.toLowerCase() == 'date';
  Object? get _startValue => _startIsDay
      ? startsOn ?? startLocal ?? startsAtRaw ?? startsAt
      : startsAtRaw ?? startsAt ?? startsOn ?? startLocal;
  Object? get _endValue => _endIsDay
      ? endsOn ?? endLocal ?? endsAtRaw ?? endsAt
      : endsAtRaw ?? endsAt ?? endsOn ?? endLocal;

  EventScheduleTime? get startSchedule =>
      EventScheduleTime.parse(_startValue, hasTime: _startIsDay ? false : null);

  EventScheduleTime? get endSchedule =>
      EventScheduleTime.parse(_endValue, hasTime: _endIsDay ? false : null);

  /// The start and end as they are shown; see [EventScheduleTime.wall]. A day
  /// that only came as an instant is still shown.
  DateTime? get startWall =>
      EventScheduleTime.shown(startSchedule, _startValue, timeZone) ??
      EventScheduleTime.wall(startsAtRaw ?? startsAt, timeZone: timeZone);
  DateTime? get endWall =>
      EventScheduleTime.shown(
          endSchedule, _endValue, endTimeZone ?? timeZone) ??
      EventScheduleTime.wall(endsAtRaw ?? endsAt,
          timeZone: endTimeZone ?? timeZone);

  tz.Location? get startScheduleLocation =>
      EventScheduleTime.location(timeZone);
  tz.Location? get endScheduleLocation =>
      EventScheduleTime.location(endTimeZone ?? timeZone);

  factory Exhibition.fromJson(Map<String, dynamic> json) {
    final startsAtRaw = json['startsAt'] ?? json['starts_at'];
    final endsAtRaw = json['endsAt'] ?? json['ends_at'];
    final sourceUrl = json['sourceUrl'] ??
        json['officialSourceUrl'] ??
        json['source_url'] ??
        json['official_source_url'];
    final sourceLabel = json['sourceLabel'] ?? json['source_label'];
    final hostRaw = json['host'];
    final artworkIdsRaw = json['artworkIds'] ?? json['artwork_ids'];
    final artworkIds = <String>[];
    if (artworkIdsRaw is List) {
      for (final v in artworkIdsRaw) {
        final s = v?.toString().trim();
        if (s != null && s.isNotEmpty) artworkIds.add(s);
      }
    }
    final eventIdsRaw = json['eventIds'] ?? json['event_ids'];
    final eventIds = <String>[];
    if (eventIdsRaw is List) {
      for (final v in eventIdsRaw) {
        final s = v?.toString().trim();
        if (s != null && s.isNotEmpty) eventIds.add(s);
      }
    }
    final legacyEventId =
        (json['eventId'] ?? json['event_id'])?.toString().trim();
    if (legacyEventId != null &&
        legacyEventId.isNotEmpty &&
        !eventIds.contains(legacyEventId)) {
      eventIds.add(legacyEventId);
    }
    final linkedEventsRaw = json['linkedEvents'] ?? json['linked_events'];
    final linkedEvents = <KubusEvent>[];
    if (linkedEventsRaw is List) {
      for (final v in linkedEventsRaw) {
        if (v is Map<String, dynamic>) {
          linkedEvents.add(KubusEvent.fromJson(v));
        } else if (v is Map) {
          linkedEvents.add(KubusEvent.fromJson(Map<String, dynamic>.from(v)));
        }
      }
    }
    return Exhibition(
      id: (json['id'] ?? '').toString(),
      eventId: (json['eventId'] ?? json['event_id'])?.toString(),
      title: (json['title'] ?? '').toString(),
      description: json['description']?.toString(),
      startsAt: _parseDateTime(startsAtRaw),
      endsAt: _parseDateTime(endsAtRaw),
      startsAtRaw: startsAtRaw?.toString(),
      endsAtRaw: endsAtRaw?.toString(),
      startsOn: _optionalText(json['startsOn'] ?? json['starts_on']),
      endsOn: _optionalText(json['endsOn'] ?? json['ends_on']),
      startLocal: _optionalText(json['startLocal'] ?? json['start_local']),
      endLocal: _optionalText(json['endLocal'] ?? json['end_local']),
      timeZone: _optionalText(json['timeZone'] ?? json['time_zone']),
      endTimeZone: _optionalText(json['endTimeZone'] ?? json['end_time_zone']),
      startPrecision:
          _optionalText(json['startPrecision'] ?? json['start_precision']),
      endPrecision:
          _optionalText(json['endPrecision'] ?? json['end_precision']),
      sourceAttribution: EventSourceAttribution.fromJson(
        json['sourceAttribution'] ??
            <String, Object?>{'label': sourceLabel, 'sourceUrl': sourceUrl},
      ),
      locationName: (json['locationName'] ?? json['location_name'])?.toString(),
      venueInstitutionId:
          _venueId(json['venueInstitution'] ?? json['venue_institution']),
      venueInstitutionName:
          _venueName(json['venueInstitution'] ?? json['venue_institution']),
      lat: (_toNum(json['lat'] ?? json['latitude']))?.toDouble(),
      lng: (_toNum(json['lng'] ?? json['longitude']))?.toDouble(),
      coverUrl: (json['coverUrl'] ??
              json['cover_url'] ??
              json['coverImage'] ??
              json['cover_image'] ??
              json['coverImageUrl'] ??
              json['cover_image_url'] ??
              json['thumbnailUrl'] ??
              json['thumbnail_url'])
          ?.toString(),
      status: json['status']?.toString(),
      createdAt: _parseDateTime(json['createdAt'] ?? json['created_at']),
      updatedAt: _parseDateTime(json['updatedAt'] ?? json['updated_at']),
      myRole: (json['myRole'] ?? json['my_role'])?.toString(),
      host: hostRaw is Map<String, dynamic>
          ? UserSummaryDto.fromJson(hostRaw)
          : null,
      artworkIds: artworkIds,
      eventIds: eventIds,
      linkedEvents: linkedEvents,
    );
  }

  static String? _venueId(Object? value) {
    if (value is! Map) return null;
    final id = _optionalText(value['id']);
    return id != null && RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id) ? id : null;
  }

  static String? _venueName(Object? value) =>
      value is Map ? _optionalText(value['name']) : null;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'eventId': eventId,
      'title': title,
      'description': description,
      'startsAt': startsAtRaw ?? startsAt?.toIso8601String(),
      'endsAt': endsAtRaw ?? endsAt?.toIso8601String(),
      if (startsOn != null) 'startsOn': startsOn,
      if (endsOn != null) 'endsOn': endsOn,
      if (startLocal != null) 'startLocal': startLocal,
      if (endLocal != null) 'endLocal': endLocal,
      if (timeZone != null) 'timeZone': timeZone,
      if (endTimeZone != null) 'endTimeZone': endTimeZone,
      if (startPrecision != null) 'startPrecision': startPrecision,
      if (endPrecision != null) 'endPrecision': endPrecision,
      if (sourceAttribution?.label != null)
        'sourceLabel': sourceAttribution!.label,
      if (sourceAttribution?.sourceUrl != null)
        'sourceUrl': sourceAttribution!.sourceUrl.toString(),
      'locationName': locationName,
      if (venueInstitutionId != null || venueInstitutionName != null)
        'venueInstitution': {
          if (venueInstitutionId != null) 'id': venueInstitutionId,
          if (venueInstitutionName != null) 'name': venueInstitutionName,
        },
      'lat': lat,
      'lng': lng,
      'coverUrl': coverUrl,
      'status': status,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'myRole': myRole,
      'host': host?.toJson(),
      'artworkIds': artworkIds,
      'eventIds': eventIds,
    };
  }

  Exhibition copyWith({
    String? id,
    String? eventId,
    String? title,
    String? description,
    DateTime? startsAt,
    DateTime? endsAt,
    String? startsOn,
    String? endsOn,
    String? startLocal,
    String? endLocal,
    String? timeZone,
    String? endTimeZone,
    String? startPrecision,
    String? endPrecision,
    EventSourceAttribution? sourceAttribution,
    String? locationName,
    String? venueInstitutionId,
    String? venueInstitutionName,
    double? lat,
    double? lng,
    String? coverUrl,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? myRole,
    UserSummaryDto? host,
    List<String>? artworkIds,
    List<String>? eventIds,
    List<KubusEvent>? linkedEvents,
  }) {
    return Exhibition(
      id: id ?? this.id,
      eventId: eventId ?? this.eventId,
      title: title ?? this.title,
      description: description ?? this.description,
      startsAt: startsAt ?? this.startsAt,
      endsAt: endsAt ?? this.endsAt,
      startsAtRaw: startsAt == null ? startsAtRaw : startsAt.toIso8601String(),
      endsAtRaw: endsAt == null ? endsAtRaw : endsAt.toIso8601String(),
      startsOn: startsOn ?? this.startsOn,
      endsOn: endsOn ?? this.endsOn,
      startLocal: startLocal ?? this.startLocal,
      endLocal: endLocal ?? this.endLocal,
      timeZone: timeZone ?? this.timeZone,
      endTimeZone: endTimeZone ?? this.endTimeZone,
      startPrecision: startPrecision ?? this.startPrecision,
      endPrecision: endPrecision ?? this.endPrecision,
      sourceAttribution: sourceAttribution ?? this.sourceAttribution,
      locationName: locationName ?? this.locationName,
      venueInstitutionId: venueInstitutionId ?? this.venueInstitutionId,
      venueInstitutionName: venueInstitutionName ?? this.venueInstitutionName,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      coverUrl: coverUrl ?? this.coverUrl,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      myRole: myRole ?? this.myRole,
      host: host ?? this.host,
      artworkIds: artworkIds ?? this.artworkIds,
      eventIds: eventIds ?? this.eventIds,
      linkedEvents: linkedEvents ?? this.linkedEvents,
    );
  }
}

class ExhibitionPoap {
  final String id;
  final String code;
  final String title;
  final String? description;
  final String? iconUrl;
  final int rewardKub8;
  final String rarity;
  final String exhibitionId;
  final String? proofType; // marker_attendance | scan_proof
  final bool isPoap;
  final DateTime? createdAt;

  const ExhibitionPoap({
    required this.id,
    required this.code,
    required this.title,
    this.description,
    this.iconUrl,
    required this.rewardKub8,
    required this.rarity,
    required this.exhibitionId,
    this.proofType,
    required this.isPoap,
    this.createdAt,
  });

  factory ExhibitionPoap.fromJson(Map<String, dynamic> json) {
    return ExhibitionPoap(
      id: (json['id'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      title: (json['title'] ?? json['name'] ?? '').toString(),
      description: json['description']?.toString(),
      iconUrl:
          (json['iconUrl'] ?? json['icon_url'] ?? json['icon'])?.toString(),
      rewardKub8: (json['rewardKub8'] ?? json['reward_kub8'] ?? 0) is num
          ? (json['rewardKub8'] ?? json['reward_kub8'] ?? 0).toInt()
          : int.tryParse((json['rewardKub8'] ?? json['reward_kub8'] ?? '0')
                  .toString()) ??
              0,
      rarity: (json['rarity'] ?? 'common').toString(),
      exhibitionId:
          (json['exhibitionId'] ?? json['exhibition_id'] ?? '').toString(),
      proofType: (json['proofType'] ?? json['proof_type'])?.toString(),
      isPoap: (json['isPoap'] ?? json['is_poap'] ?? false) == true,
      createdAt: _parseDateTime(json['createdAt'] ?? json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'code': code,
      'title': title,
      'description': description,
      'iconUrl': iconUrl,
      'rewardKub8': rewardKub8,
      'rarity': rarity,
      'exhibitionId': exhibitionId,
      if (proofType != null) 'proofType': proofType,
      'isPoap': isPoap,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}

class ExhibitionPoapStatus {
  final String exhibitionId;
  final String? exhibitionStatus;
  final ExhibitionPoap poap;
  final bool claimed;
  final String? eligibilityState;
  final String? eligibilityReason;
  final bool canClaim;
  final String? proofType;
  final int linkedMarkerCount;
  final String? latestAttendanceMarkerId;
  final DateTime? latestAttendanceAt;

  const ExhibitionPoapStatus({
    required this.exhibitionId,
    required this.exhibitionStatus,
    required this.poap,
    required this.claimed,
    this.eligibilityState,
    this.eligibilityReason,
    this.canClaim = false,
    this.proofType,
    this.linkedMarkerCount = 0,
    this.latestAttendanceMarkerId,
    this.latestAttendanceAt,
  });

  bool get hasConfiguredBadge =>
      poap.id.trim().isNotEmpty || poap.code.trim().isNotEmpty;

  factory ExhibitionPoapStatus.fromJson(Map<String, dynamic> json) {
    final poapRaw = json['poap'];
    final eligibilityRaw = json['eligibility'];
    final eligibility = eligibilityRaw is Map<String, dynamic>
        ? eligibilityRaw
        : (eligibilityRaw is Map
            ? Map<String, dynamic>.from(eligibilityRaw)
            : null);
    final latestAttendanceRaw = eligibility?['latestAttendance'];
    final latestAttendance = latestAttendanceRaw is Map<String, dynamic>
        ? latestAttendanceRaw
        : (latestAttendanceRaw is Map
            ? Map<String, dynamic>.from(latestAttendanceRaw)
            : null);
    return ExhibitionPoapStatus(
      exhibitionId:
          (json['exhibitionId'] ?? json['exhibition_id'] ?? '').toString(),
      exhibitionStatus:
          (json['exhibitionStatus'] ?? json['exhibition_status'])?.toString(),
      poap: poapRaw is Map<String, dynamic>
          ? ExhibitionPoap.fromJson(poapRaw)
          : ExhibitionPoap.fromJson(const {}),
      claimed: json['claimed'] == true,
      eligibilityState:
          (eligibility?['state'] ?? eligibility?['eligibilityState'])
              ?.toString(),
      eligibilityReason:
          (eligibility?['reason'] ?? eligibility?['eligibilityReason'])
              ?.toString(),
      canClaim: (eligibility?['canClaim'] == true) ||
          (eligibility?['can_claim'] == true),
      proofType:
          (eligibility?['proofType'] ?? eligibility?['proof_type'])?.toString(),
      linkedMarkerCount: (eligibility?['linkedMarkerCount'] ??
              eligibility?['linked_marker_count']) is num
          ? (eligibility?['linkedMarkerCount'] ??
                  eligibility?['linked_marker_count'])
              .toInt()
          : int.tryParse((eligibility?['linkedMarkerCount'] ??
                      eligibility?['linked_marker_count'] ??
                      '0')
                  .toString()) ??
              0,
      latestAttendanceMarkerId:
          (latestAttendance?['markerId'] ?? latestAttendance?['marker_id'])
              ?.toString(),
      latestAttendanceAt: _parseDateTime(
          latestAttendance?['attendedAt'] ?? latestAttendance?['attended_at']),
    );
  }
}
