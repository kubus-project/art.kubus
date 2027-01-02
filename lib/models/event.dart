import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'institution.dart';

class UserSummaryDto {
  final String id;
  final String? username;
  final String? displayName;
  final String? avatarUrl;
  final String? walletAddress;

  const UserSummaryDto({
    required this.id,
    this.username,
    this.displayName,
    this.avatarUrl,
    this.walletAddress,
  });

  factory UserSummaryDto.fromJson(Map<String, dynamic> json) {
    return UserSummaryDto(
      id: (json['id'] ?? json['userId'] ?? json['user_id'] ?? '').toString(),
      username: json['username']?.toString(),
      displayName: (json['displayName'] ?? json['display_name'])?.toString(),
      avatarUrl: (json['avatarUrl'] ?? json['avatar_url'] ?? json['avatar'])
          ?.toString(),
      walletAddress:
          (json['walletAddress'] ?? json['wallet_address'] ?? json['wallet'])
              ?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'displayName': displayName,
      'avatarUrl': avatarUrl,
      'walletAddress': walletAddress,
    };
  }
}

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  final str = value.toString();
  if (str.isEmpty) return null;
  return DateTime.tryParse(str);
}

bool _dateValueHasTime(dynamic value) =>
    value is DateTime ||
    value is String && RegExp(r'[Tt ]\d{2}').hasMatch(value);

/// A civil date or clock time stays independent of the device zone. UTC is
/// used to store its components; only an explicit source offset is an instant.
class EventScheduleTime {
  const EventScheduleTime._(this.value, this.isInstant, this.hasTime);

  EventScheduleTime.civil(DateTime day,
      {required int hour, required int minute})
      : this._(DateTime.utc(day.year, day.month, day.day, hour, minute), false,
            true);

  final DateTime value;
  final bool isInstant;
  final bool hasTime;

  static final _civil = RegExp(
    r'^([+-]?\d{4,6})-?(\d{2})-?(\d{2})(?:[Tt ](\d{2})(?::?(\d{2}))?(?::?(\d{2})(?:[.,]\d+)?)?)?$',
  );

  /// Parses the public API's date/time shapes without assigning the viewer's
  /// time zone to a civil date or floating clock value.
  static EventScheduleTime? parse(Object? raw, {bool? hasTime}) {
    if (raw == null) return null;
    final value =
        raw is DateTime ? raw.toIso8601String() : raw.toString().trim();
    if (value.isEmpty) return null;
    return _from(_parseDateTime(raw), value, hasTime ?? _dateValueHasTime(raw));
  }

  static tz.Location? location(String? name) {
    final normalized = name?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    if (!tz.timeZoneDatabase.isInitialized) tz_data.initializeTimeZones();
    try {
      return tz.timeZoneDatabase.locations[normalized];
    } on Object {
      return null;
    }
  }

  static EventScheduleTime? _from(DateTime? parsed, String? raw, bool hasTime) {
    final match = raw == null ? null : _civil.firstMatch(raw);
    if (match != null) {
      final civil = DateTime.tryParse(hasTime ? '${raw}Z' : '${raw}T00:00Z');
      if (civil == null ||
          civil.year != int.parse(match[1]!) ||
          civil.month != int.parse(match[2]!) ||
          civil.day != int.parse(match[3]!) ||
          civil.hour != int.parse(match[4] ?? '0') ||
          civil.minute != int.parse(match[5] ?? '0') ||
          civil.second != int.parse(match[6] ?? '0')) {
        return null;
      }
      return EventScheduleTime._(civil, false, hasTime);
    }
    if (parsed == null) return null;
    if (hasTime && parsed.isUtc) return EventScheduleTime._(parsed, true, true);
    if (raw != null) return null;
    return EventScheduleTime._(
        DateTime.utc(
            parsed.year,
            parsed.month,
            parsed.day,
            parsed.hour,
            parsed.minute,
            parsed.second,
            parsed.millisecond,
            parsed.microsecond),
        false,
        hasTime);
  }

  /// Stands for the zone of this device in tests, which may run in UTC.
  @visibleForTesting
  static tz.Location? deviceZoneForTesting;

  /// The clock a reader sees: an instant in [zone] or, without one, on this
  /// device; a civil value as it is.
  DateTime forDisplay(tz.Location? zone) {
    if (!isInstant) return value;
    final shown = zone ?? deviceZoneForTesting;
    return shown == null ? value.toLocal() : tz.TZDateTime.from(value, shown);
  }

  /// The clock to show for a stored event or exhibition value. Every screen
  /// that prints a date or an hour of one reads it here.
  ///
  /// A named [timeZone] shows an instant in that zone. Without one an instant
  /// is shown on this device, and a civil date or clock stays as stored. A
  /// zone that is named but unknown here keeps the stated clock. The result
  /// carries the clock in its fields; it is not an instant.
  static DateTime? wall(Object? raw, {String? timeZone, bool? hasTime}) =>
      shown(parse(raw, hasTime: hasTime), raw, timeZone);

  /// [wall] for a value that is already parsed from [raw].
  static DateTime? shown(
      EventScheduleTime? schedule, Object? raw, String? timeZone) {
    if (schedule == null) return null;
    final zone = location(timeZone);
    final unknownZone = zone == null && (timeZone?.trim().isNotEmpty ?? false);
    if (zone == null && (!schedule.isInstant || unknownZone)) {
      final stated = _stated(raw);
      if (stated != null) return stated;
    }
    final at = schedule.forDisplay(zone);
    return DateTime.utc(at.year, at.month, at.day, at.hour, at.minute,
        at.second, at.millisecond, at.microsecond);
  }

  /// The date and clock as the source wrote them, its offset left aside.
  static DateTime? _stated(Object? raw) {
    final match = RegExp(
      r'^([+-]?\d{4,6})-?(\d{2})-?(\d{2})(?:[Tt ](\d{2})(?::?(\d{2}))?(?::?(\d{2})(?:[.,](\d+))?)?)?',
    ).firstMatch(raw is DateTime ? raw.toIso8601String() : '${raw ?? ''}');
    if (match == null) return null;
    return DateTime.utc(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
      int.parse(match[4] ?? '0'),
      int.parse(match[5] ?? '0'),
      int.parse(match[6] ?? '0'),
      int.tryParse((match[7] ?? '').padRight(3, '0').substring(0, 3)) ?? 0,
    );
  }

  /// The instant a clock chosen by a person names: in [zone] or, without one,
  /// on this device. Null when that clock does not exist there.
  DateTime? instantIn(tz.Location? zone) {
    final named = zone ?? deviceZoneForTesting;
    if (isInstant || named != null) return resolve(named);
    final local = DateTime(value.year, value.month, value.day, value.hour,
        value.minute, value.second, value.millisecond, value.microsecond);
    return local.hour == value.hour && local.minute == value.minute
        ? local.toUtc()
        : null;
  }

  /// The instant this chosen clock names where the zone is named but unknown
  /// here: in the offset that [raw], the stored value, was written with, UTC
  /// without one. [shown] then shows the chosen clock again.
  DateTime instantBesideStated(Object? raw) {
    if (isInstant) return value;
    final offset = RegExp(r'[Tt ]\d{2}.*([+-])(\d{2}):?(\d{2})?$')
        .firstMatch(raw is String ? raw.trim() : '');
    if (offset == null) return value;
    final ahead = Duration(
        hours: int.parse(offset[2]!), minutes: int.parse(offset[3] ?? '0'));
    return offset[1] == '-' ? value.add(ahead) : value.subtract(ahead);
  }

  /// UTC when a zone or offset was supplied, otherwise the floating clock.
  /// A gap has no matching offset; a fold has more than one.
  DateTime? resolve(tz.Location? zone) {
    if (isInstant || zone == null) return value;
    final wall = value.microsecondsSinceEpoch;
    DateTime? match;
    for (final offset in zone.zones.map((item) => item.offset).toSet()) {
      final candidate = DateTime.fromMicrosecondsSinceEpoch(
          wall - offset * Duration.microsecondsPerMillisecond,
          isUtc: true);
      if (zone.timeZone(candidate.millisecondsSinceEpoch).offset != offset) {
        continue;
      }
      if (match != null) return null;
      match = candidate;
    }
    return match;
  }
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

Uri? _externalUri(Object? value) {
  final uri = Uri.tryParse(_optionalText(value) ?? '');
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

class EventSourceAttribution {
  const EventSourceAttribution({
    this.label,
    this.sourceUrl,
    this.license,
    this.licenseUrl,
    this.datasetUrl,
    this.adaptation,
  });

  final String? label;
  final Uri? sourceUrl;
  final String? license;
  final Uri? licenseUrl;
  final Uri? datasetUrl;
  final String? adaptation;

  bool get adaptedToEventFacts => adaptation == 'Adapted to event facts';

  static EventSourceAttribution? fromJson(Object? value) {
    if (value is! Map) return null;
    final label = _optionalText(value['label']);
    final sourceUrl = _externalUri(value['sourceUrl']);
    final license = _optionalText(value['license']);
    final licenseUrl = _externalUri(value['licenseUrl']);
    final datasetUrl = _externalUri(value['datasetUrl']);
    final adaptation = _optionalText(value['adaptation']);
    if (label == null &&
        sourceUrl == null &&
        license == null &&
        datasetUrl == null) {
      return null;
    }
    return EventSourceAttribution(
      label: label,
      sourceUrl: sourceUrl,
      license: license,
      licenseUrl: licenseUrl,
      datasetUrl: datasetUrl,
      adaptation: adaptation,
    );
  }

  Map<String, dynamic> toJson() => {
        if (label != null) 'label': label,
        if (sourceUrl != null) 'sourceUrl': sourceUrl.toString(),
        if (license != null) 'license': license,
        if (licenseUrl != null) 'licenseUrl': licenseUrl.toString(),
        if (datasetUrl != null) 'datasetUrl': datasetUrl.toString(),
        if (adaptation != null) 'adaptation': adaptation,
      };
}

class EventVenue {
  const EventVenue({
    this.id,
    this.name,
    this.publicUrl,
    this.city,
    this.country,
  });

  final String? id;
  final String? name;
  final Uri? publicUrl;
  final String? city;
  final String? country;

  static EventVenue? fromJson(Object? value) {
    if (value is! Map) return null;
    return EventVenue(
      id: _optionalText(value['id']),
      name: _optionalText(value['name']),
      publicUrl: _externalUri(value['publicUrl']),
      city: _optionalText(value['city']),
      country: _optionalText(value['country']),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (name != null) 'name': name,
        if (publicUrl != null) 'publicUrl': publicUrl.toString(),
        if (city != null) 'city': city,
        if (country != null) 'country': country,
      };
}

class EventLocationProvenance {
  const EventLocationProvenance({
    required this.kind,
    this.institutionId,
    this.dataSources = const [],
  });

  final String kind;
  final String? institutionId;
  final List<InstitutionDataSource> dataSources;

  static EventLocationProvenance? fromJson(Object? value) {
    if (value is! Map) return null;
    final kind = _optionalText(value['kind']);
    if (kind == null) return null;
    return EventLocationProvenance(
      kind: kind,
      institutionId: _optionalText(value['institutionId']),
      dataSources: InstitutionDataSource.listFromJson(
        value['dataSources'],
        useLicenseFallback: false,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'kind': kind,
        if (institutionId != null) 'institutionId': institutionId,
        'dataSources': [
          for (final source in dataSources)
            source.toJson(useLicenseFallback: false),
        ],
      };
}

class KubusEvent {
  final String id;
  final String title;
  final String? description;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String? startsAtRaw;
  final String? endsAtRaw;
  final bool startsAtHasTime;
  final bool endsAtHasTime;
  final String? locationName;
  final String? city;
  final String? country;
  final double? lat;
  final double? lng;
  final String? coverUrl;
  final String? status; // draft|published (server-defined)
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? myRole; // viewer|editor|publisher|admin|owner (server-defined)
  final UserSummaryDto? host;
  final EventSourceAttribution? sourceAttribution;
  final String? timeZone;
  final String? scheduleStatus;
  final EventVenue? venue;
  final EventLocationProvenance? locationProvenance;

  /// Stored facts of an event; null means unknown, and an unknown price is not
  /// free. The codes are the server's.
  final String? eventType;
  final String? category;
  final int? capacity;
  final double? priceAmount;
  final String? priceCurrency;
  final bool? isFree;
  final String? registrationUrl;
  final Set<String>? _responseFields;

  /// Program relation context, present when this event was loaded through an
  /// exhibition program (opening|artist_talk|guided_tour|workshop|...).
  final String? relationType;
  final int sortOrder;

  const KubusEvent({
    required this.id,
    required this.title,
    this.description,
    this.startsAt,
    this.endsAt,
    this.startsAtRaw,
    this.endsAtRaw,
    this.startsAtHasTime = true,
    this.endsAtHasTime = true,
    this.locationName,
    this.city,
    this.country,
    this.lat,
    this.lng,
    this.coverUrl,
    this.status,
    this.createdAt,
    this.updatedAt,
    this.myRole,
    this.host,
    this.sourceAttribution,
    this.timeZone,
    this.scheduleStatus,
    this.venue,
    this.locationProvenance,
    this.eventType,
    this.category,
    this.capacity,
    this.priceAmount,
    this.priceCurrency,
    this.isFree,
    this.registrationUrl,
    this.relationType,
    this.sortOrder = 0,
    Set<String>? responseFields,
  }) : _responseFields = responseFields;

  bool get isPublished => (status ?? '').toLowerCase() == 'published';

  /// Known to be unpublished: nobody else can open its page yet. A record
  /// that came without a status is not taken for a draft.
  bool get isDraft => (status ?? '').trim().toLowerCase() == 'draft';

  EventScheduleTime? get startSchedule =>
      EventScheduleTime._from(startsAt, startsAtRaw, startsAtHasTime);
  EventScheduleTime? get endSchedule =>
      EventScheduleTime._from(endsAt, endsAtRaw, endsAtHasTime);

  /// The start and end as they are shown; see [EventScheduleTime.wall].
  DateTime? get startWall =>
      EventScheduleTime.shown(startSchedule, startsAtRaw ?? startsAt, timeZone);
  DateTime? get endWall =>
      EventScheduleTime.shown(endSchedule, endsAtRaw ?? endsAt, timeZone);

  DateTime? get startInstant => _knownInstant(startSchedule, startsAtHasTime);
  DateTime? get endInstant => _knownInstant(endSchedule, endsAtHasTime);

  DateTime? _knownInstant(EventScheduleTime? schedule, bool hasTime) {
    if (!hasTime || schedule == null) return null;
    if (schedule.isInstant) return schedule.value;
    final zone = scheduleLocation;
    return zone == null ? null : schedule.resolve(zone);
  }

  static String? _scheduleJson(DateTime? parsed, String? raw, bool hasTime) {
    if (raw != null) return raw;
    if (parsed == null) return null;
    final iso = parsed.toIso8601String();
    return hasTime ? iso : iso.split('T').first;
  }

  /// The event names a zone that is not known here.
  bool get hasUnknownZone =>
      scheduleLocation == null && (timeZone?.trim().isNotEmpty ?? false);

  tz.Location? get scheduleLocation {
    return EventScheduleTime.location(timeZone);
  }

  bool get hasVerifiedVenue =>
      venue?.name != null &&
      venue?.id != null &&
      locationProvenance?.kind == 'verified_venue' &&
      locationProvenance?.institutionId == venue?.id;

  factory KubusEvent.fromJson(Map<String, dynamic> json) {
    final hostRaw = json['host'];
    final startsAtRaw = json['startsAt'] ??
        json['starts_at'] ??
        json['startDate'] ??
        json['start_date'];
    final endsAtRaw = json['endsAt'] ??
        json['ends_at'] ??
        json['endDate'] ??
        json['end_date'];
    final zoneName = _optionalText(json['timeZone']);
    return KubusEvent(
      responseFields: json.keys.map(_canonicalField).toSet(),
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: json['description']?.toString(),
      startsAt: _parseDateTime(startsAtRaw),
      endsAt: _parseDateTime(endsAtRaw),
      startsAtRaw: startsAtRaw is DateTime
          ? startsAtRaw.toIso8601String()
          : startsAtRaw?.toString(),
      endsAtRaw: endsAtRaw is DateTime
          ? endsAtRaw.toIso8601String()
          : endsAtRaw?.toString(),
      startsAtHasTime: _dateValueHasTime(startsAtRaw),
      endsAtHasTime: _dateValueHasTime(endsAtRaw),
      locationName:
          (json['locationName'] ?? json['location_name'] ?? json['location'])
              ?.toString(),
      city: json['city']?.toString(),
      country: json['country']?.toString(),
      lat: (_toNum(json['lat'] ?? json['latitude']))?.toDouble(),
      lng: (_toNum(json['lng'] ?? json['longitude']))?.toDouble(),
      coverUrl: (json['coverUrl'] ?? json['cover_url'])?.toString(),
      status: json['status']?.toString(),
      createdAt: _parseDateTime(json['createdAt'] ?? json['created_at']),
      updatedAt: _parseDateTime(json['updatedAt'] ?? json['updated_at']),
      myRole: (json['myRole'] ?? json['my_role'])?.toString(),
      host: hostRaw is Map<String, dynamic>
          ? UserSummaryDto.fromJson(hostRaw)
          : null,
      sourceAttribution: EventSourceAttribution.fromJson(
        json['sourceAttribution'],
      ),
      timeZone: zoneName,
      scheduleStatus: _optionalText(json['scheduleStatus']),
      venue: EventVenue.fromJson(json['venue']),
      locationProvenance: EventLocationProvenance.fromJson(
        json['locationProvenance'],
      ),
      eventType: _optionalText(json['eventType'] ?? json['event_type']),
      category: _optionalText(json['category']),
      capacity: (_toNum(json['capacity']))?.toInt(),
      priceAmount:
          (_toNum(json['priceAmount'] ?? json['price_amount']))?.toDouble(),
      priceCurrency:
          _optionalText(json['priceCurrency'] ?? json['price_currency']),
      isFree: json['isFree'] is bool
          ? json['isFree'] as bool
          : json['is_free'] is bool
              ? json['is_free'] as bool
              : null,
      registrationUrl:
          _optionalText(json['registrationUrl'] ?? json['registration_url']),
      relationType: (json['relationType'] ?? json['relation_type'])?.toString(),
      sortOrder:
          (_toNum(json['sortOrder'] ?? json['sort_order']))?.toInt() ?? 0,
    );
  }

  // Only an explicitly supplied field can replace a cached fact. This also
  // lets a new programme revision remove a date or venue by sending null.
  KubusEvent mergePublicSummary(KubusEvent previous) {
    final incoming = toJson();
    final merged = previous.toJson();
    var changed = false;
    for (final name in _responseFields ?? incoming.keys) {
      if (name == 'myRole' && myRole == null) continue;
      if (name == 'host' && host == null) continue;
      if (name == 'updatedAt' && updatedAt == null) continue;
      if (_sameField(merged[name], incoming[name])) continue;
      merged[name] = incoming[name];
      changed = true;
    }
    return changed ? KubusEvent.fromJson(merged) : previous;
  }

  // Both sides are normalized model JSON. Nested source/venue records can
  // have equal values even when two API calls allocated different maps.
  static bool _sameField(Object? left, Object? right) {
    if (left is Map && right is Map) {
      return left.length == right.length &&
          left.keys.every(
            (key) =>
                right.containsKey(key) && _sameField(left[key], right[key]),
          );
    }
    if (left is List && right is List) {
      if (left.length != right.length) return false;
      for (var index = 0; index < left.length; index++) {
        if (!_sameField(left[index], right[index])) return false;
      }
      return true;
    }
    return left == right;
  }

  static String _canonicalField(String field) => switch (field) {
        'starts_at' || 'startDate' || 'start_date' => 'startsAt',
        'ends_at' || 'endDate' || 'end_date' => 'endsAt',
        'location' || 'location_name' => 'locationName',
        'latitude' => 'lat',
        'longitude' => 'lng',
        'cover_url' => 'coverUrl',
        'created_at' => 'createdAt',
        'updated_at' => 'updatedAt',
        'my_role' => 'myRole',
        'relation_type' => 'relationType',
        'sort_order' => 'sortOrder',
        'event_type' => 'eventType',
        'price_amount' => 'priceAmount',
        'price_currency' => 'priceCurrency',
        'is_free' => 'isFree',
        'registration_url' => 'registrationUrl',
        _ => field,
      };

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'startsAt': _scheduleJson(startsAt, startsAtRaw, startsAtHasTime),
      'endsAt': _scheduleJson(endsAt, endsAtRaw, endsAtHasTime),
      'locationName': locationName,
      'city': city,
      'country': country,
      'lat': lat,
      'lng': lng,
      'coverUrl': coverUrl,
      'status': status,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'myRole': myRole,
      'host': host?.toJson(),
      if (sourceAttribution != null)
        'sourceAttribution': sourceAttribution!.toJson(),
      if (timeZone != null) 'timeZone': timeZone,
      if (scheduleStatus != null) 'scheduleStatus': scheduleStatus,
      if (venue != null) 'venue': venue!.toJson(),
      if (locationProvenance != null)
        'locationProvenance': locationProvenance!.toJson(),
      if (eventType != null) 'eventType': eventType,
      if (category != null) 'category': category,
      if (capacity != null) 'capacity': capacity,
      if (priceAmount != null) 'priceAmount': priceAmount,
      if (priceCurrency != null) 'priceCurrency': priceCurrency,
      if (isFree != null) 'isFree': isFree,
      if (registrationUrl != null) 'registrationUrl': registrationUrl,
      if (relationType != null) 'relationType': relationType,
      'sortOrder': sortOrder,
    };
  }

  KubusEvent copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? startsAt,
    DateTime? endsAt,
    String? locationName,
    String? city,
    String? country,
    double? lat,
    double? lng,
    String? coverUrl,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? myRole,
    UserSummaryDto? host,
    String? relationType,
    int? sortOrder,
  }) {
    return KubusEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      startsAt: startsAt ?? this.startsAt,
      endsAt: endsAt ?? this.endsAt,
      startsAtRaw: startsAt == null ? startsAtRaw : startsAt.toIso8601String(),
      endsAtRaw: endsAt == null ? endsAtRaw : endsAt.toIso8601String(),
      startsAtHasTime: startsAt == null ? startsAtHasTime : true,
      endsAtHasTime: endsAt == null ? endsAtHasTime : true,
      locationName: locationName ?? this.locationName,
      city: city ?? this.city,
      country: country ?? this.country,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      coverUrl: coverUrl ?? this.coverUrl,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      myRole: myRole ?? this.myRole,
      host: host ?? this.host,
      sourceAttribution: sourceAttribution,
      timeZone: timeZone,
      scheduleStatus: scheduleStatus,
      venue: venue,
      locationProvenance: locationProvenance,
      relationType: relationType ?? this.relationType,
      sortOrder: sortOrder ?? this.sortOrder,
      eventType: eventType,
      category: category,
      capacity: capacity,
      priceAmount: priceAmount,
      priceCurrency: priceCurrency,
      isFree: isFree,
      registrationUrl: registrationUrl,
    );
  }
}

/// First-class POAP badge owned by an event (mirrors the exhibition POAP
/// payload returned by `GET /api/events/:id/poap`).
class EventPoap {
  final String id;
  final String code;
  final String title;
  final String? description;
  final String? iconUrl;
  final int rewardKub8;
  final String rarity;
  final String eventId;
  final String? proofType; // marker_attendance | scan_proof
  final bool isPoap;
  final DateTime? createdAt;

  const EventPoap({
    required this.id,
    required this.code,
    required this.title,
    this.description,
    this.iconUrl,
    required this.rewardKub8,
    required this.rarity,
    required this.eventId,
    this.proofType,
    required this.isPoap,
    this.createdAt,
  });

  factory EventPoap.fromJson(Map<String, dynamic> json, {String? eventId}) {
    final rewardRaw = json['rewardKub8'] ?? json['reward_kub8'] ?? 0;
    return EventPoap(
      id: (json['id'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      title: (json['title'] ?? json['name'] ?? '').toString(),
      description: json['description']?.toString(),
      iconUrl:
          (json['iconUrl'] ?? json['icon_url'] ?? json['icon'])?.toString(),
      rewardKub8: rewardRaw is num
          ? rewardRaw.toInt()
          : int.tryParse(rewardRaw.toString()) ?? 0,
      rarity: (json['rarity'] ?? 'common').toString(),
      eventId: (eventId ??
              json['subjectId'] ??
              json['subject_id'] ??
              json['eventId'] ??
              json['event_id'] ??
              '')
          .toString(),
      proofType: (json['proofType'] ?? json['proof_type'])?.toString(),
      isPoap: (json['isPoap'] ?? json['is_poap'] ?? false) == true,
      createdAt: _parseDateTime(json['createdAt'] ?? json['created_at']),
    );
  }
}

class EventPoapStatus {
  final String eventId;
  final String? eventStatus;
  final EventPoap poap;
  final bool claimed;
  final String? eligibilityState;
  final String? eligibilityReason;
  final bool canClaim;
  final String? proofType;
  final int linkedMarkerCount;
  final String? latestAttendanceMarkerId;
  final DateTime? latestAttendanceAt;
  final int unlockedAchievementsCount;
  final double? totalKub8Earned;

  const EventPoapStatus({
    required this.eventId,
    required this.eventStatus,
    required this.poap,
    required this.claimed,
    this.eligibilityState,
    this.eligibilityReason,
    this.canClaim = false,
    this.proofType,
    this.linkedMarkerCount = 0,
    this.latestAttendanceMarkerId,
    this.latestAttendanceAt,
    this.unlockedAchievementsCount = 0,
    this.totalKub8Earned,
  });

  factory EventPoapStatus.fromJson(Map<String, dynamic> json) {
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
    final achievementRaw = json['achievement'];
    final achievement = achievementRaw is Map<String, dynamic>
        ? achievementRaw
        : (achievementRaw is Map
            ? Map<String, dynamic>.from(achievementRaw)
            : null);
    final unlockedRaw = achievement?['unlocked'];
    final markerCountRaw = eligibility?['linkedMarkerCount'] ??
        eligibility?['linked_marker_count'] ??
        0;

    final eventId = (json['eventId'] ?? json['event_id'] ?? '').toString();
    return EventPoapStatus(
      eventId: eventId,
      eventStatus: (json['eventStatus'] ?? json['event_status'])?.toString(),
      poap: poapRaw is Map<String, dynamic>
          ? EventPoap.fromJson(poapRaw, eventId: eventId)
          : EventPoap.fromJson(const {}, eventId: eventId),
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
      linkedMarkerCount: markerCountRaw is num
          ? markerCountRaw.toInt()
          : int.tryParse(markerCountRaw.toString()) ?? 0,
      latestAttendanceMarkerId:
          (latestAttendance?['markerId'] ?? latestAttendance?['marker_id'])
              ?.toString(),
      latestAttendanceAt: _parseDateTime(
          latestAttendance?['attendedAt'] ?? latestAttendance?['attended_at']),
      unlockedAchievementsCount: unlockedRaw is List ? unlockedRaw.length : 0,
      totalKub8Earned: (_toNum(achievement?['totalKub8Earned']))?.toDouble(),
    );
  }
}
