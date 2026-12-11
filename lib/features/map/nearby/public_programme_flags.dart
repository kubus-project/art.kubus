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

/// The flags of every venue in [venues], by the id of its institution marker.
/// A venue with nothing current in its programme is left out.
///
/// Ended and cancelled items do not count, and neither does a type whose
/// feature is switched off.
Map<String, ProgrammeFlags> programmeFlagsByVenueMarker(
  Iterable<PublicVenueProjection> venues, {
  DateTime? now,
  bool includeEvents = true,
  bool includeExhibitions = true,
}) {
  final clock = (now ?? DateTime.now()).toUtc();
  final result = <String, ProgrammeFlags>{};
  for (final venue in venues) {
    var exhibitions = 0;
    var events = 0;
    for (final item in venue.items) {
      if (!_isCurrent(item, clock)) continue;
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

bool _isCurrent(PublicVenueItemProjection item, DateTime now) {
  if (item.scheduleStatus == 'cancelled' || item.scheduleStatus == 'canceled') {
    return false;
  }
  final end = _endOf(item);
  return end == null || end.isAfter(now);
}

/// The first instant at which [item] is over, or null when it cannot be told.
DateTime? _endOf(PublicVenueItemProjection item) {
  final endsAt = item.endsAt;
  if (endsAt != null) return endsAt;
  final endsOn = item.endsOn;
  if (endsOn != null) return endsOn.add(const Duration(days: 1));
  if (item.type == 'event' && item.startsAt != null) {
    return item.startsAt!.add(kProgrammeEventAssumedDuration);
  }
  return null;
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
