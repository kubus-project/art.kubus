import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/achievement_service.dart';
import 'package:art_kubus/widgets/achievement/badge_board.dart';
import 'package:art_kubus/widgets/achievement/badge_copy.dart';
import 'package:art_kubus/widgets/achievement/badge_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/badge_fixtures.dart';

int _plinthSteps(BadgeGeometry drawing) => {
      for (final face in drawing.faces)
        if (face.item < drawing.steps) face.item,
    }.length;

/// The object alone, without its plinth: what tells two badges apart.
String _object(String code) {
  final drawing = badgeGeometry(code, 1);
  return [
    for (final face in drawing.faces)
      if (face.item >= drawing.steps)
        '${face.ink} ${face.points.map((p) => '${p.dx.toStringAsFixed(3)},'
            '${p.dy.toStringAsFixed(3)}').join(' ')}',
  ].join('|');
}

void main() {
  test('the steps of every badge are its rarity', () {
    expect(
      ['common', 'uncommon', 'rare', 'epic', 'legendary', 'new']
          .map(badgeSteps),
      [1, 2, 3, 4, 5, 1],
    );
    for (final definition in [
      ...badgeDefinitions,
      ...comingDefinitions,
      ...eventDefinitions,
    ]) {
      final steps = badgeSteps(definition.rarity);
      final drawing = badgeGeometry(definition.code, steps);
      expect(drawing.steps, steps, reason: definition.code);
      expect(_plinthSteps(drawing), steps, reason: definition.code);
    }
  });

  test('every badge of the drawing has its own object', () {
    expect(drawnBadges, hasLength(23));
    final known = [
      ...badgeDefinitions,
      ...comingDefinitions,
      ...eventDefinitions,
    ].map((d) => d.code).toSet();
    expect(drawnBadges, known);
    expect(drawnBadges.map(_object).toSet(), hasLength(drawnBadges.length));
  });

  test('a badge without a drawing is the plain cube on its plinth', () {
    expect(_object('new_on_the_server'), _object('first_discovery'));
    expect(badgeGeometry('new_on_the_server', 4).steps, 4);
  });

  test('the geometry is built once', () {
    expect(
      identical(badgeGeometry('good_eye', 1), badgeGeometry('good_eye', 1)),
      isTrue,
    );
  });

  test('order in a series: rarity, then count, never progress', () {
    final board = BadgeBoard.from(
      [...badgeDefinitions.reversed, ...comingDefinitions],
      drawnProgress(),
    );
    expect(board.series.map((s) => s.category),
        ['discovery', 'street_art', 'ar', 'community']);
    Iterable<String> codes(int i) => board.series[i].badges.map((b) => b.code);
    expect(codes(0), [
      'first_discovery',
      'good_eye',
      'art_explorer',
      'art_master',
      'art_legend',
      'art_museum',
    ]);
    expect(codes(3), [
      'first_like',
      'first_comment',
      'first_post',
      'commentator',
      'popular_creator',
      'community_builder',
      'influencer',
    ]);
    expect(board.total, 20);
    expect(board.earned, 10);
    expect(board.newest?.code, 'street_art_scout');
    expect(board.nextAfter('art_master')?.code, 'art_legend');
    expect(board.nextAfter('art_museum'), isNull);
  });

  test('only what the server sends', () {
    final board = BadgeBoard.from(badgeDefinitions, const []);
    expect(board.total, 18);
    expect(board.byCode('good_eye'), isNull);
    expect(board.byCode('art_museum'), isNull);
    expect(board.reached('events'), isNull);
    expect(board.newest, isNull);
    expect(board.start?.code, 'first_discovery');
  });

  test('an unknown series goes to the end under the server\'s name', () {
    final board = BadgeBoard.from([
      badgeDefinition('one', 'night_walks', 'rare', 1),
      ...badgeDefinitions,
      ...eventDefinitions,
    ], const []);
    expect(board.series.last.category, 'night_walks');
    expect(board.series[4].category, 'events');
    final en = lookupAppLocalizations(const Locale('en'));
    expect(badgeSeriesName(en, 'night_walks'), 'Night walks');
  });

  test('every badge has a name and both sentences in both languages', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final sl = lookupAppLocalizations(const Locale('sl'));
    final ids = {
      ...drawnBadges,
      ...AchievementService.achievementDefinitions.values.map((d) => d.id),
    };
    for (final id in ids) {
      for (final l10n in [en, sl]) {
        expect(badgeTitle(l10n, id, '?'), isNot('?'), reason: id);
        expect(badgeDescription(l10n, id, 5, '?'), isNot('?'), reason: id);
        expect(badgeEarnedSentence(l10n, id, 5, '?'), isNot('?'), reason: id);
      }
      expect(badgeDescription(sl, id, 5, '?'),
          isNot(badgeDescription(en, id, 5, '?')),
          reason: id);
    }
    expect(badgeTitle(en, 'good_eye', '?'), 'Good eye');
    expect(badgeTitle(sl, 'good_eye', '?'), 'Dobro oko');
    expect(badgeTitle(en, 'art_museum', '?'), 'Your own museum');
    expect(badgeTitle(sl, 'art_museum', '?'), 'Tvoj muzej');
    expect(badgeTitle(sl, 'new_one', 'Sent name'), 'Sent name');
    expect(badgeRarityName(en, badgeSteps('epic')), 'Exceptional');
    expect(badgeRarityName(sl, badgeSteps('epic')), 'Izjemna');
  });

  test('Slovene counts take their plural forms', () {
    final sl = lookupAppLocalizations(const Locale('sl'));
    expect(
      [1, 2, 3, 5].map((n) => badgeEarnedSentence(sl, 'art_master', n, '?')),
      [
        'Najdeno imaš 1 umetnino.',
        'Najdeni imaš 2 umetnini.',
        'Najdene imaš 3 umetnine.',
        'Najdenih imaš 5 umetnin.',
      ],
    );
    expect(badgeEarnedSentence(sl, 'community_builder', 2, '?'),
        'Nabrala sta se 2 sledilca.');
  });
}
