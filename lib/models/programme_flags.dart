import 'package:flutter/foundation.dart';

/// Allowance for an event that publishes only a start: it counts as still
/// happening for this long after it begins. The assumed end is never shown or
/// sent (R70).
const Duration kProgrammeEventAssumedDuration = Duration(hours: 3);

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
