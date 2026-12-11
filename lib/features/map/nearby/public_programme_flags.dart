import '../../../models/art_marker.dart';
import '../../../models/programme_flags.dart';
import '../../../models/public_venue_projection.dart';

export '../../../models/programme_flags.dart';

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

/// The ids of the events and exhibitions that count as happening now at the
/// venues in [venues], under the same rules as [programmeFlagsByVenueMarker].
/// Such a programme shows as a flag on its institution, so a marker of its own
/// for the same event or exhibition is left off the map. The result maps each
/// item id to the id of the institution marker that carries its flag.
Map<String, String> programmeCountedItemIds(
  Iterable<PublicVenueProjection> venues, {
  DateTime? now,
  bool includeEvents = true,
  bool includeExhibitions = true,
}) {
  final clock = now ?? DateTime.now();
  final ids = <String, String>{};
  for (final venue in venues) {
    for (final item in venue.items) {
      if (!_isHappening(item, clock)) continue;
      final isExhibition = item.type == 'exhibition';
      if (isExhibition ? !includeExhibitions : !includeEvents) continue;
      ids[item.id.toLowerCase()] = venue.markerId;
    }
  }
  return Map<String, String>.unmodifiable(ids);
}

bool _hasCountableStatus(PublicVenueItemProjection item) =>
    kProgrammeCountableStatuses.contains(item.scheduleStatus);

bool _isHappening(PublicVenueItemProjection item, DateTime now) {
  if (!_hasCountableStatus(item)) return false;
  final window = _windowOf(item);
  if (window == null) return false;
  final end = window.end;
  return !now.isBefore(window.start) && (end == null || now.isBefore(end));
}

/// When [item] is happening: from [start] (inclusive) to [end] (exclusive),
/// which is null when open. Null when no start is known: a programme item
/// flags from its start, so one that does not say when it begins cannot be said
/// to be happening (an end alone, months ahead, must not flag today).
({DateTime start, DateTime? end})? _windowOf(PublicVenueItemProjection item) {
  DateTime? start;
  DateTime? end;
  if (item.type == 'exhibition') {
    // The official dates are civil dates. An exhibition that has none is timed
    // by the local days its instants fall on, so it flags from the start of
    // its first local day to the end of its last local day, like the others.
    final startsOn = item.startsOn;
    final endsOn = item.endsOn;
    final startsAt = item.startsAt?.toLocal();
    final endsAt = item.endsAt?.toLocal();
    start = startsOn != null
        ? DateTime(startsOn.year, startsOn.month, startsOn.day)
        : (startsAt == null
            ? null
            : DateTime(startsAt.year, startsAt.month, startsAt.day));
    end = endsOn != null
        ? DateTime(endsOn.year, endsOn.month, endsOn.day + 1)
        : (endsAt == null
            ? null
            : DateTime(endsAt.year, endsAt.month, endsAt.day + 1));
    // An exhibition that says when it opened but never when it closes is not
    // taken to run forever: the flag lasts the day it opens, as an event's
    // does. (The venue read never sends one that has started; this guards
    // stale or hand-fed data.)
    if (end == null && start != null) {
      end = DateTime(start.year, start.month, start.day + 1);
    }
  } else {
    final startsAt = item.startsAt?.toLocal();
    if (startsAt != null) {
      start = DateTime(startsAt.year, startsAt.month, startsAt.day);
    }
    end = item.endsAt ?? startsAt?.add(kProgrammeEventAssumedDuration);
  }
  if (start == null) return null;
  return (start: start, end: end);
}

/// Puts [ProgrammeFlags] on the institution markers of a loaded marker list.
///
/// A flagged marker is a copy of the loaded one carrying the counts in its
/// private `programmeFlags` field (never read from or written to the wire
/// shape, so a marker cannot claim a programme through its own metadata), so
/// the icon pipeline, the sync engine and the filters see the
/// state through the marker alone. Copies are remembered per source marker and
/// flag state: an unchanged marker keeps the same instance from one apply to
/// the next, which keeps selection and entrance bookkeeping from treating
/// every refresh as new data.
///
/// A creator's own marker of type event or exhibition whose subject is a
/// programme item that currently counts at a held venue is left out of the
/// result when the institution marker that carries its flag is in the list:
/// that programme shows as a flag on its institution, and only a programme that
/// is not at an institution keeps its own marker. A marker named in `keepIds`
/// (the selected one, a deep-link target) is never left out, so the card the
/// user has open does not close under them.
class ProgrammeFlagDecorator {
  final Map<String, _Decorated> _cache = <String, _Decorated>{};
  List<ArtMarker>? _lastResult;

  /// [markers] with the flags of [flagsByMarkerId] applied to the institution
  /// markers they name. Returns [markers] itself when nothing is flagged, and
  /// the previous result itself when it would hold the very same markers again
  /// (so a downstream identity check sees no change). [institutionProgrammeIds]
  /// is the result of [programmeCountedItemIds]; [keepIds] are marker ids that
  /// are never left out.
  List<ArtMarker> apply(
    List<ArtMarker> markers,
    Map<String, ProgrammeFlags> flagsByMarkerId, {
    Map<String, String> institutionProgrammeIds = const <String, String>{},
    Set<String> keepIds = const <String>{},
  }) {
    if (flagsByMarkerId.isEmpty) {
      _cache.clear();
      _lastResult = null;
      return markers;
    }
    var flagged = false;
    final alive = <String>{};
    final result = <ArtMarker>[];
    // A programme marker is left out only for a flag that can be seen: its
    // host institution marker must be in this very list.
    final hosts = institutionProgrammeIds.isEmpty
        ? const <String>{}
        : <String>{
            for (final marker in markers)
              if (marker.type == ArtMarkerType.institution) marker.id,
          };
    for (final marker in markers) {
      if (institutionProgrammeIds.isNotEmpty &&
          !keepIds.contains(marker.id) &&
          _isInstitutionProgrammeMarker(
              marker, institutionProgrammeIds, hosts)) {
        flagged = true;
        continue;
      }
      final flags = flagsByMarkerId[marker.id];
      if (flags == null ||
          flags.isEmpty ||
          marker.type != ArtMarkerType.institution) {
        result.add(marker);
        continue;
      }
      alive.add(marker.id);
      flagged = true;
      final cached = _cache[marker.id];
      if (cached != null &&
          identical(cached.source, marker) &&
          cached.flags == flags) {
        result.add(cached.decorated);
        continue;
      }
      final decorated = marker.copyWith(programmeFlags: flags);
      _cache[marker.id] = _Decorated(marker, flags, decorated);
      result.add(decorated);
    }
    _cache.removeWhere((id, _) => !alive.contains(id));
    if (!flagged) {
      _lastResult = null;
      return markers;
    }
    final previous = _lastResult;
    if (previous != null && _sameInstances(previous, result)) return previous;
    return _lastResult = result;
  }

  static bool _isInstitutionProgrammeMarker(
    ArtMarker marker,
    Map<String, String> hostByItemId,
    Set<String> hostMarkerIds,
  ) {
    if (marker.type != ArtMarkerType.event &&
        marker.type != ArtMarkerType.exhibition) {
      return false;
    }
    final subject = marker.subjectId;
    if (subject == null) return false;
    final host = hostByItemId[subject.toLowerCase()];
    return host != null && hostMarkerIds.contains(host);
  }

  static bool _sameInstances(List<ArtMarker> a, List<ArtMarker> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }
}

class _Decorated {
  const _Decorated(this.source, this.flags, this.decorated);

  final ArtMarker source;
  final ProgrammeFlags flags;
  final ArtMarker decorated;
}
