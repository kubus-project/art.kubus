import 'package:flutter/material.dart';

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
      'discovery' => (const Color(0xFF00897B), const Color(0xFF4ECDC4)),
      'street_art' => (const Color(0xFFFFA000), const Color(0xFFFFB300)),
      'ar' => (const Color(0xFF1F5FD0), const Color(0xFF3F83FF)),
      'community' => (const Color(0xFF92278F), const Color(0xFFC77DD0)),
      'events' => (const Color(0xFFE53935), const Color(0xFFFF6B6B)),
      // A series the app does not know yet.
      _ => (const Color(0xFF5F6D71), const Color(0xFF87949A)),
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

  static Color _tint(Color c, double s) {
    int mix(double channel) =>
        ((channel * 255) * (1 - s.abs()) + (s > 0 ? s : 0) * 255).round();
    return Color.fromARGB(255, mix(c.r), mix(c.g), mix(c.b));
  }

  static KubusBadgePalette _build(String category, bool dark, bool earned) {
    final fills = <String, Color>{};
    void put(String key, Color main, Color top, Color side) {
      fills[key] = main;
      fills['$key+'] = top;
      fills['$key-'] = side;
    }

    final shadow = dark ? const Color(0xFF3A4447) : const Color(0xFFC9CEC7);
    if (earned) {
      final a = series(category, dark: dark);
      final gold = dark ? const Color(0xFFFFD700) : const Color(0xFFFFC107);
      put('a', a, _tint(a, 0.38), _tint(a, -0.29));
      put('y', gold, _tint(gold, 0.45), _tint(gold, -0.26));
      put(
        'i',
        dark ? const Color(0xFF1D272A) : const Color(0xFF11181B),
        dark ? const Color(0xFF3A4447) : const Color(0xFF465357),
        dark ? const Color(0xFF11181B) : const Color(0xFF090C0E),
      );
      put(
        'j',
        dark ? const Color(0xFF5A6468) : const Color(0xFF5F6D71),
        dark ? const Color(0xFF7F8B8F) : const Color(0xFF87949A),
        const Color(0xFF465357),
      );
      put(
        's',
        dark ? const Color(0xFFC3CAC6) : const Color(0xFFD9DDD6),
        dark ? const Color(0xFFEAECE7) : const Color(0xFFFFFFFF),
        dark ? const Color(0xFF87949A) : const Color(0xFFA9B3B3),
      );
      return KubusBadgePalette._(
        fills,
        dark ? const Color(0xFFC9CEC7) : const Color(0xFF39494D),
        shadow,
      );
    }
    // Not earned yet: the unpainted plaster model. Same forms, no colour.
    final plaster = dark
        ? const [Color(0xFF2A3539), Color(0xFF354246), Color(0xFF1F292C)]
        : const [Color(0xFFECEEE9), Color(0xFFFBFCFA), Color(0xFFDCDFD9)];
    final grey = dark
        ? const [Color(0xFF354246), Color(0xFF40505A), Color(0xFF2A3539)]
        : const [Color(0xFFDCDFD9), Color(0xFFECEEE9), Color(0xFFCDD2CB)];
    for (final key in const ['a', 's', 'y']) {
      put(key, plaster[0], plaster[1], plaster[2]);
    }
    for (final key in const ['i', 'j']) {
      put(key, grey[0], grey[1], grey[2]);
    }
    return KubusBadgePalette._(
      fills,
      dark ? const Color(0xFF6F7D82) : const Color(0xFF8A969A),
      shadow,
    );
  }
}
