import 'package:flutter/foundation.dart';

import '../../../models/art_marker.dart';
import '../../../models/public_venue_projection.dart';

/// What a venue's published programme looks like on its institution marker:
/// a small flag in the exhibition colour when it holds at least one exhibition
/// and one in the event colour when it holds at least one event.
///
/// The map draws no separate marker for an event or an exhibition that takes
/// place at an institution. The flags sit on the institution's own marker, at
/// the venue's true coordinates, and the programme itself stays in the
/// institution card and the nearby panel.
@immutable
class ProgrammeFlags {
  const ProgrammeFlags({this.exhibitions = 0, this.events = 0});

  static const ProgrammeFlags none = ProgrammeFlags();

  final int exhibitions;
  final int events;

  bool get hasExhibition => exhibitions > 0;
  bool get hasEvent => events > 0;
  bool get isEmpty => !hasExhibition && !hasEvent;

  /// What distinguishes one drawing of the badge from another: `x` for the
  /// exhibition flag, `e` for the event flag (exhibition first), empty for
  /// neither. Counts are deliberately not part of it: the drawing does not
  /// change when a venue gains a second event.
  String get key => '${hasExhibition ? 'x' : ''}${hasEvent ? 'e' : ''}';

  @override
  bool operator ==(Object other) =>
      other is ProgrammeFlags &&
      other.exhibitions == exhibitions &&
      other.events == events;

  @override
  int get hashCode => Object.hash(exhibitions, events);

  @override
  String toString() => 'ProgrammeFlags(exhibitions: $exhibitions, '
      'events: $events)';
}

const String _exhibitionCountKey = 'programmeExhibitionCount';
const String _eventCountKey = 'programmeEventCount';

extension ArtMarkerProgrammeFlags on ArtMarker {
  /// The programme flags the map screen attached to this marker.
  ProgrammeFlags get programmeFlags {
    final meta = metadata;
    if (meta == null) return ProgrammeFlags.none;
    final exhibitions = meta[_exhibitionCountKey];
    final events = meta[_eventCountKey];
    return ProgrammeFlags(
      exhibitions: exhibitions is int && exhibitions > 0 ? exhibitions : 0,
      events: events is int && events > 0 ? events : 0,
    );
  }
}

/// Allowance for an event that publishes only a start: it counts as still
/// happening for this long after it begins.
const Duration kProgrammeEventAssumedDuration = Duration(hours: 3);

/// The schedule statuses the public venue read emits for items that are going
/// ahead. The backend's vocabulary is `scheduled`, `postponed` and `cancelled`
/// (events) plus `new_date_to_be_announced` and friends (exhibitions); the read
/// itself already leaves out the last three. This is an allowlist on purpose:
/// a withdrawn, postponed, draft, archived or unknown status, or a missing
/// one, never flags an institution.
const Set<String> kProgrammeCountableStatuses = <String>{
  'scheduled',
  'published',
};

/// The flags of every venue in [venues], by the id of its institution marker.
/// A venue with nothing happening in its programme is left out.
///
/// A flag means "happening now", in the device's local time:
///  * an exhibition counts from the start of its first day (`startsOn`) to the
///    end of its last day (`endsOn`), both civil dates in local time;
///  * an event counts from the start of the local day it begins on until its
///    end (`endsAt`, else its start plus [kProgrammeEventAssumedDuration]);
///  * a programme that has not started, or is over, gives no flag;
///  * only items whose status is in [kProgrammeCountableStatuses] count, and
///    neither does a type whose feature is switched off.
Map<String, ProgrammeFlags> programmeFlagsByVenueMarker(
  Iterable<PublicVenueProjection> venues, {
  DateTime? now,
  bool includeEvents = true,
  bool includeExhibitions = true,
}) {
  final clock = now ?? DateTime.now();
  final result = <String, ProgrammeFlags>{};
  for (final venue in venues) {
    var exhibitions = 0;
    var events = 0;
    for (final item in venue.items) {
      if (!_isHappening(item, clock)) continue;
      if (item.type == 'exhibition') {
        if (includeExhibitions) exhibitions += 1;
      } else if (includeEvents) {
        events += 1;
      }
    }
    final flags = ProgrammeFlags(exhibitions: exhibitions, events: events);
    if (flags.isEmpty) continue;
    final previous = result[venue.markerId];
    result[venue.markerId] = previous == null
        ? flags
        : ProgrammeFlags(
            exhibitions: previous.exhibitions + flags.exhibitions,
            events: previous.events + flags.events,
          );
  }
  return Map<String, ProgrammeFlags>.unmodifiable(result);
}

/// The next instant after [now] at which a flag of [venues] starts or ends, or
/// null when none will. The map re-reads the flags then, without a request.
DateTime? nextProgrammeBoundary(
  Iterable<PublicVenueProjection> venues, {
  DateTime? now,
}) {
  final clock = now ?? DateTime.now();
  DateTime? next;
  void consider(DateTime? at) {
    if (at == null || !at.isAfter(clock)) return;
    if (next == null || at.isBefore(next!)) next = at;
  }

  for (final venue in venues) {
    for (final item in venue.items) {
      if (!_hasCountableStatus(item)) continue;
      final window = _windowOf(item);
      if (window == null) continue;
      consider(window.start);
      consider(window.end);
    }
  }
  return next;
}

bool programmeFlagMapsEqual(
  Map<String, ProgrammeFlags> a,
  Map<String, ProgrammeFlags> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

bool _hasCountableStatus(PublicVenueItemProjection item) =>
    kProgrammeCountableStatuses.contains(item.scheduleStatus);

bool _isHappening(PublicVenueItemProjection item, DateTime now) {
  if (!_hasCountableStatus(item)) return false;
  final window = _windowOf(item);
  if (window == null) return false;
  final start = window.start;
  final end = window.end;
  return (start == null || !now.isBefore(start)) &&
      (end == null || now.isBefore(end));
}

/// When [item] is happening: from [start] (inclusive) to [end] (exclusive),
/// either of which is null when open. Null when nothing about its time is
/// known, so it cannot be said to be happening.
({DateTime? start, DateTime? end})? _windowOf(PublicVenueItemProjection item) {
  DateTime? start;
  DateTime? end;
  if (item.type == 'exhibition') {
    final startsOn = item.startsOn;
    final endsOn = item.endsOn;
    start = startsOn != null
        ? DateTime(startsOn.year, startsOn.month, startsOn.day)
        : item.startsAt;
    end = endsOn != null
        ? DateTime(endsOn.year, endsOn.month, endsOn.day + 1)
        : item.endsAt;
  } else {
    final startsAt = item.startsAt?.toLocal();
    if (startsAt != null) {
      start = DateTime(startsAt.year, startsAt.month, startsAt.day);
    }
    end = item.endsAt ?? startsAt?.add(kProgrammeEventAssumedDuration);
  }
  if (start == null && end == null) return null;
  return (start: start, end: end);
}

/// Puts [ProgrammeFlags] on the institution markers of a loaded marker list.
///
/// A flagged marker is a copy of the loaded one carrying the counts in its
/// metadata, so the icon pipeline, the sync engine and the filters see the
/// state through the marker alone. Copies are remembered per source marker and
/// flag state: an unchanged marker keeps the same instance from one apply to
/// the next, which keeps selection and entrance bookkeeping from treating
/// every refresh as new data.
class ProgrammeFlagDecorator {
  final Map<String, _Decorated> _cache = <String, _Decorated>{};

  /// [markers] with the flags of [flagsByMarkerId] applied to the institution
  /// markers they name. Returns [markers] itself when nothing is flagged.
  List<ArtMarker> apply(
    List<ArtMarker> markers,
    Map<String, ProgrammeFlags> flagsByMarkerId,
  ) {
    if (flagsByMarkerId.isEmpty) {
      _cache.clear();
      return markers;
    }
    var changed = false;
    final alive = <String>{};
    final result = <ArtMarker>[];
    for (final marker in markers) {
      final flags = flagsByMarkerId[marker.id];
      if (flags == null ||
          flags.isEmpty ||
          marker.type != ArtMarkerType.institution) {
        result.add(marker);
        continue;
      }
      alive.add(marker.id);
      final cached = _cache[marker.id];
      if (cached != null &&
          identical(cached.source, marker) &&
          cached.flags == flags) {
        result.add(cached.decorated);
        changed = true;
        continue;
      }
      final decorated = marker.copyWith(
        metadata: <String, dynamic>{
          ...?marker.metadata,
          if (flags.hasExhibition) _exhibitionCountKey: flags.exhibitions,
          if (flags.hasEvent) _eventCountKey: flags.events,
        },
      );
      _cache[marker.id] = _Decorated(marker, flags, decorated);
      result.add(decorated);
      changed = true;
    }
    _cache.removeWhere((id, _) => !alive.contains(id));
    return changed ? result : markers;
  }
}

class _Decorated {
  const _Decorated(this.source, this.flags, this.decorated);

  final ArtMarker source;
  final ProgrammeFlags flags;
  final ArtMarker decorated;
}
