import 'dart:math' as math;

import '../../features/web3/web3_entry_gate.dart';
import '../../models/achievement_progress.dart';
import '../../models/achievements.dart' as backend;
import 'badge_models.dart';

/// One badge as the app draws it: the server's definition joined with this
/// account's progress. Nothing here is computed from anything but those two.
class AchievementBadge {
  const AchievementBadge({
    required this.definition,
    required this.done,
    required this.needed,
    required this.earned,
    required this.recorded,
    this.earnedAt,
  });

  final backend.AchievementDefinition definition;
  final int done;
  final int needed;
  final bool earned;

  /// The server has unlocked it, and paid what it pays. A step already passed
  /// when the badge was added is [earned] before that.
  final bool recorded;
  final DateTime? earnedAt;

  String get code => definition.code;
  String get category => definition.category.trim().toLowerCase();

  /// Steps of the plinth, from the rarity the server sends.
  int get steps => badgeSteps(definition.rarity);

  /// How far the way is walked, 0 to 1.
  double get share => earned ? 1 : (done / needed).clamp(0.0, 1.0).toDouble();
}

/// The badges of one category, from the lowest plinth to the highest.
class BadgeSeries {
  const BadgeSeries(this.category, this.badges);

  final String category;
  final List<AchievementBadge> badges;

  int get earned => badges.where((b) => b.earned).length;
}

/// The series the app knows, in the order of the page.
const List<String> badgeSeriesOrder = [
  'discovery',
  'street_art',
  'ar',
  'community',
  'events',
];

/// The order of the approved drawing, for badges of one rarity and count.
const List<String> _drawingOrder = [
  'first_discovery',
  'good_eye',
  'art_explorer',
  'art_master',
  'art_legend',
  'art_museum',
  'street_art_spotter',
  'street_art_scout',
  'street_art_curator',
  'street_art_patron',
  'first_ar_view',
  'ar_enthusiast',
  'ar_pro',
  'first_like',
  'first_comment',
  'first_post',
  'commentator',
  'popular_creator',
  'influencer',
  'community_builder',
  'event_attendee',
  'gallery_visitor',
  'workshop_participant',
];

/// The badges of one account in their series.
class BadgeBoard {
  const BadgeBoard._(this.series);

  factory BadgeBoard.from(
    List<backend.AchievementDefinition> definitions,
    List<AchievementProgress> progress,
  ) {
    final byId = <String, AchievementProgress>{
      for (final entry in progress) entry.achievementId: entry,
    };
    final groups = <String, List<(int, AchievementBadge)>>{};
    for (final (index, definition) in definitions.indexed) {
      if (!Web3EntryGate.canShowAchievement(
        definition.code,
        category: definition.category,
        title: definition.title,
        description: definition.description,
      )) {
        continue;
      }
      final record = byId[definition.code];
      final needed =
          definition.requiredCount > 0 ? definition.requiredCount : 1;
      final done = record?.currentProgress ?? 0;
      final complete = (record?.isCompleted ?? false) || done >= needed;
      final badge = AchievementBadge(
        definition: definition,
        done: done,
        needed: needed,
        earned: complete,
        recorded: record?.isCompleted ?? false,
        earnedAt: complete ? record?.completedDate : null,
      );
      final drawn = _drawingOrder.indexOf(definition.code);
      (groups[badge.category] ??= []).add((
        drawn < 0 ? _drawingOrder.length + index : drawn,
        badge,
      ));
    }
    final order = [
      for (final category in badgeSeriesOrder)
        if (groups.containsKey(category)) category,
      for (final category in groups.keys)
        if (!badgeSeriesOrder.contains(category)) category,
    ];
    return BadgeBoard._(List.unmodifiable([
      for (final category in order)
        BadgeSeries(
          category,
          List.unmodifiable(
            (groups[category]!
                  ..sort((a, b) {
                    var by = a.$2.steps.compareTo(b.$2.steps);
                    if (by == 0) by = a.$2.needed.compareTo(b.$2.needed);
                    return by != 0 ? by : a.$1.compareTo(b.$1);
                  }))
                .map((e) => e.$2),
          ),
        ),
    ]));
  }

  final List<BadgeSeries> series;

  List<AchievementBadge> get badges => [for (final s in series) ...s.badges];
  int get total => series.fold(0, (sum, s) => sum + s.badges.length);
  int get earned => series.fold(0, (sum, s) => sum + s.earned);

  AchievementBadge? byCode(String code) {
    for (final badge in badges) {
      if (badge.code == code) return badge;
    }
    return null;
  }

  /// The badge earned last, by its recorded date.
  AchievementBadge? get newest {
    AchievementBadge? newest;
    for (final badge in badges) {
      if (!badge.earned) continue;
      final at = badge.earnedAt;
      final held = newest?.earnedAt;
      if (newest == null ||
          (at != null && (held == null || at.isAfter(held)))) {
        newest = badge;
      }
    }
    return newest;
  }

  /// Where an account with nothing earned begins: the first badge of Found.
  AchievementBadge? get start =>
      series.isEmpty ? null : series.first.badges.first;

  /// The badge after [code] in its series.
  AchievementBadge? nextAfter(String code) {
    for (final s in series) {
      final at = s.badges.indexWhere((b) => b.code == code);
      if (at >= 0) {
        return at + 1 < s.badges.length ? s.badges[at + 1] : null;
      }
    }
    return null;
  }

  /// The few badges a preview shows: the newest earned, then the nearest.
  List<AchievementBadge> preview(int count) {
    final earned = badges.where((b) => b.earned).indexed.toList()
      ..sort((a, b) {
        final at = a.$2.earnedAt, bt = b.$2.earnedAt;
        final by = at == null || bt == null
            ? (at == null ? 1 : 0) - (bt == null ? 1 : 0)
            : bt.compareTo(at);
        return by != 0 ? by : a.$1.compareTo(b.$1);
      });
    final open = badges.where((b) => !b.earned).indexed.toList()
      ..sort((a, b) {
        final by = b.$2.share.compareTo(a.$2.share);
        return by != 0 ? by : a.$1.compareTo(b.$1);
      });
    return [
      ...earned.map((e) => e.$2),
      ...open.map((e) => e.$2),
    ].take(count).toList();
  }

  /// Null when no series of [category] exists: nothing counts it then.
  int? reached(String category) {
    for (final s in series) {
      if (s.category == category) {
        return s.badges.fold<int>(0, (most, b) => math.max(most, b.done));
      }
    }
    return null;
  }
}
