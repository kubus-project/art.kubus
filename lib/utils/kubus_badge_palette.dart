import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// The colours of a badge drawing, as the approved drawing (`draw.js`) sets
/// them: the series colour, stone, grey, ink and gold, each with a lit top and
/// a shaded side; unpainted plaster for a badge not earned yet.
@immutable
class KubusBadgePalette {
  const KubusBadgePalette._(this.fills, this.line, this.shadow);

  final Map<String, Color> fills;
  final Color line;

  /// The solid offset block under an earned drawing.
  final Color shadow;

  Color fill(String ink) => fills[ink]!;

  /// The series colour of a category, light and dark.
  static Color series(String category, {required bool dark}) {
    final pair = switch (category.trim().toLowerCase()) {
      'discovery' => (
          KubusBadgeColors.discoveryLight,
          KubusBadgeColors.discoveryDark
        ),
      'street_art' => (
          KubusBadgeColors.streetArtLight,
          KubusBadgeColors.streetArtDark
        ),
      'ar' => (KubusBadgeColors.arLight, KubusBadgeColors.arDark),
      'community' => (
          KubusBadgeColors.communityLight,
          KubusBadgeColors.communityDark
        ),
      'events' => (KubusBadgeColors.eventsLight, KubusBadgeColors.eventsDark),
      'exhibition' => (KubusColors.exhibitionLight, KubusColors.exhibitionDark),
      // A series the app does not know yet.
      _ => (KubusBadgeColors.otherLight, KubusBadgeColors.otherDark),
    };
    return dark ? pair.$2 : pair.$1;
  }

  static final Map<(String, bool, bool), KubusBadgePalette> _cache = {};

  factory KubusBadgePalette.of(
    String category, {
    required bool dark,
    required bool earned,
  }) =>
      _cache.putIfAbsent(
        (category.trim().toLowerCase(), dark, earned),
        () => _build(category, dark, earned),
      );

  /// [s] above 0 mixes white in, below 0 black.
  static Color _tint(Color c, double s) =>
      Color.lerp(c, s > 0 ? Colors.white : Colors.black, s.abs())!;

  static KubusBadgePalette _build(String category, bool dark, bool earned) {
    final fills = <String, Color>{};
    void put(String key, Color main, Color top, Color side) {
      fills[key] = main;
      fills['$key+'] = top;
      fills['$key-'] = side;
    }

    final shadow =
        dark ? KubusBadgeColors.offsetDark : KubusBadgeColors.offsetLight;
    if (earned) {
      final a = series(category, dark: dark);
      final gold =
          dark ? KubusBadgeColors.goldDark : KubusBadgeColors.goldLight;
      put('a', a, _tint(a, 0.38), _tint(a, -0.29));
      put('y', gold, _tint(gold, 0.45), _tint(gold, -0.26));
      put(
        'i',
        dark ? KubusBadgeColors.inkDark : KubusBadgeColors.inkLight,
        dark ? KubusBadgeColors.inkTopDark : KubusBadgeColors.inkTopLight,
        dark ? KubusBadgeColors.inkSideDark : KubusBadgeColors.inkSideLight,
      );
      put(
        'j',
        dark ? KubusBadgeColors.greyDark : KubusBadgeColors.greyLight,
        dark ? KubusBadgeColors.greyTopDark : KubusBadgeColors.greyTopLight,
        KubusBadgeColors.greySide,
      );
      put(
        's',
        dark ? KubusBadgeColors.stoneDark : KubusBadgeColors.stoneLight,
        dark ? KubusBadgeColors.stoneTopDark : KubusBadgeColors.stoneTopLight,
        dark ? KubusBadgeColors.stoneSideDark : KubusBadgeColors.stoneSideLight,
      );
      return KubusBadgePalette._(
        fills,
        dark ? KubusBadgeColors.lineDark : KubusBadgeColors.lineLight,
        shadow,
      );
    }
    // Not earned yet: the unpainted plaster model. Same forms, no colour.
    final plaster = dark
        ? const [
            KubusBadgeColors.plasterDark,
            KubusBadgeColors.plasterTopDark,
            KubusBadgeColors.plasterSideDark
          ]
        : const [
            KubusBadgeColors.plasterLight,
            KubusBadgeColors.plasterTopLight,
            KubusBadgeColors.plasterSideLight
          ];
    final grey = dark
        ? const [
            KubusBadgeColors.plasterGreyDark,
            KubusBadgeColors.plasterGreyTopDark,
            KubusBadgeColors.plasterGreySideDark
          ]
        : const [
            KubusBadgeColors.plasterGreyLight,
            KubusBadgeColors.plasterGreyTopLight,
            KubusBadgeColors.plasterGreySideLight
          ];
    for (final key in const ['a', 's', 'y']) {
      put(key, plaster[0], plaster[1], plaster[2]);
    }
    for (final key in const ['i', 'j']) {
      put(key, grey[0], grey[1], grey[2]);
    }
    return KubusBadgePalette._(
      fills,
      dark
          ? KubusBadgeColors.plasterLineDark
          : KubusBadgeColors.plasterLineLight,
      shadow,
    );
  }
}
