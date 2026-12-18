import '../utils/geo_bounds.dart';
import 'event.dart';

/// The largest area one public venue read accepts: the route rejects a wider
/// box than this instead of scanning the world. The client holds its own
/// requests to it.
const double kPublicVenueMaxLatitudeSpan = 20;
const double kPublicVenueMaxLongitudeSpan = 30;

/// What a viewport's span may exceed the route limits by before it counts as
/// world scale: a span that is exactly the limit on paper is often a few ulps
/// over it once computed.
const double kPublicVenueSpanTolerance = 1e-9;

/// Whether the public venue read answers [bounds]: both spans inside the
/// route's limits (a dateline crossing counts its true width). The service
/// guard and the viewport loader both ask this, so they cannot drift apart.
bool isPublicVenueBoundsReadable(GeoBounds bounds) {
  final longitudeSpan = bounds.crossesDateline
      ? 360 - bounds.west + bounds.east
      : bounds.east - bounds.west;
  return bounds.north - bounds.south <=
          kPublicVenueMaxLatitudeSpan + kPublicVenueSpanTolerance &&
      longitudeSpan <= kPublicVenueMaxLongitudeSpan + kPublicVenueSpanTolerance;
}

/// Read-only public map projection for one institution venue.
class PublicVenueProjection {
  const PublicVenueProjection({
    required this.markerId,
    required this.institutionId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.items,
  });

  final String markerId;
  final String institutionId;
  final String name;
  final double latitude;
  final double longitude;
  final List<PublicVenueItemProjection> items;

  static List<PublicVenueProjection> listFromJson(Object? raw) {
    if (raw is! List) return const [];
    final result = <PublicVenueProjection>[];
    final seen = <String>{};
    for (final venue in raw) {
      if (venue is! Map) continue;
      final institutionId = _text(venue['institutionId']);
      if (institutionId == null) continue;
      final parsed = fromJson(venue, expectedInstitutionId: institutionId);
      if (parsed == null || !seen.add(parsed.markerId)) continue;
      result.add(parsed);
    }
    return List.unmodifiable(result);
  }

  PublicVenueItemProjection? itemForTarget(String id, String type) {
    final matches = items
        .where((item) => item.id == id && item.type == type.toLowerCase())
        .toList(growable: false);
    return matches.length == 1 ? matches.single : null;
  }

  static PublicVenueProjection? fromJson(
    Object? raw, {
    required String expectedInstitutionId,
  }) {
    if (raw is! Map) return null;
    final markerId = _text(raw['markerId']);
    final institutionId = _text(raw['institutionId']);
    final name = _text(raw['name']);
    final lat = _coordinate(raw['lat'], min: -90, max: 90);
    final lng = _coordinate(raw['lng'], min: -180, max: 180);
    final roster = raw['items'];
    if (!_isUuid(expectedInstitutionId) ||
        markerId == null ||
        !_isUuid(markerId) ||
        institutionId != expectedInstitutionId ||
        name == null ||
        lat == null ||
        lng == null ||
        roster is! List) {
      return null;
    }
    final items = <PublicVenueItemProjection>[];
    for (final item in roster) {
      // Publication and venue linkage are enforced by the public endpoint.
      // Never display a row which explicitly contradicts those guarantees.
      if (item is Map &&
          _text(item['type'])?.toLowerCase() == 'exhibition' &&
          (item['isPublic'] == false ||
              (item.containsKey('visibility') &&
                  item['visibility'] != 'public') ||
              (item.containsKey('status') && item['status'] != 'published') ||
              (item.containsKey('venueInstitutionId') &&
                  item['venueInstitutionId'] != institutionId))) {
        continue;
      }
      final parsed = PublicVenueItemProjection.fromJson(item);
      if (parsed == null) return null;
      items.add(parsed);
    }
    return PublicVenueProjection(
      markerId: markerId,
      institutionId: institutionId!,
      name: name,
      latitude: lat,
      longitude: lng,
      items: List.unmodifiable(items),
    );
  }
}

class PublicVenueItemProjection {
  const PublicVenueItemProjection({
    required this.id,
    required this.type,
    required this.title,
    this.sourceAttribution,
    this.startsAt,
    this.endsAt,
    this.startsOn,
    this.endsOn,
    this.timeZone,
    this.scheduleStatus,
  });

  final String id;
  final String type;
  final String title;
  final EventSourceAttribution? sourceAttribution;

  /// Instants (UTC) for timed items. Events carry these.
  final DateTime? startsAt;
  final DateTime? endsAt;

  /// Civil dates (UTC midnight of the calendar day) for date-only items.
  /// Exhibitions carry these instead of instants.
  final DateTime? startsOn;
  final DateTime? endsOn;
  final String? timeZone;

  /// Publisher schedule state such as `scheduled` or `cancelled`.
  final String? scheduleStatus;

  static PublicVenueItemProjection? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _text(raw['id']);
    final type = _text(raw['type']);
    final title = _text(raw['title']);
    final normalizedType = type?.toLowerCase();
    if (id == null ||
        !_isUuid(id) ||
        title == null ||
        (normalizedType != 'event' && normalizedType != 'exhibition')) {
      return null;
    }
    return PublicVenueItemProjection(
      id: id,
      type: normalizedType!,
      title: title,
      sourceAttribution:
          EventSourceAttribution.fromJson(raw['sourceAttribution']),
      startsAt: _instant(raw['startsAt']),
      endsAt: _instant(raw['endsAt']),
      startsOn: _civilDate(raw['startsOn']),
      endsOn: _civilDate(raw['endsOn']),
      timeZone: _text(raw['timeZone']),
      scheduleStatus: _text(raw['scheduleStatus'])?.toLowerCase(),
    );
  }
}

DateTime? _instant(Object? value) {
  final text = _text(value);
  if (text == null) return null;
  return DateTime.tryParse(text)?.toUtc();
}

DateTime? _civilDate(Object? value) {
  final text = _text(value);
  if (text == null) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final parsed = DateTime.utc(year, month, day);
  return parsed.month == month && parsed.day == day ? parsed : null;
}

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

double? _coordinate(Object? value, {required double min, required double max}) {
  final parsed = value is num ? value.toDouble() : null;
  return parsed != null && parsed.isFinite && parsed >= min && parsed <= max
      ? parsed
      : null;
}

bool _isUuid(String value) => RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);
