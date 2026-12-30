import 'dart:math' as math;

/// Which way a square title runs.
enum KubusSlant {
  /// Down, like the logo. Screens reached from the island.
  falling,

  /// Up, away from the back arrow. Screens entered with Back.
  rising,
}

/// The geometry of one slanted title, with the numbers of the approved boards.
///
/// A slanted word is a ramp. Everything placed around it (the corners, a cube
/// stair, a gallery that follows the slope) asks this class for the word's
/// edge. x counts from the left edge of the word, y from the top of its line.
class KubusTitleRamp {
  KubusTitleRamp({
    required this.word,
    required double widthAt96,
    required this.square,
    required this.slant,
  })  : _scale = square / 10,
        width = widthAt96 * square / 10;

  /// Vertical change per pixel along a 30 degree slope.
  static final double slope = math.tan(math.pi / 6);

  /// The free space kept around the word.
  static const double clearance = 13;

  /// The space between the word and a cube stair.
  static const double stairGap = 21;

  static const double _lineHeight = 104;
  static const double _inkTop = 22;
  static const double _inkBottom = 97;

  /// Where the squares font really puts its baseline in that line. The boards'
  /// ink bottom sits lower and is kept for the room a word reserves.
  static const double _baseline = 92.32;
  static const double _descender = 21;

  /// The f hangs one row under the line, not two.
  static const double _shortDescender = 8;

  /// One row of squares: 0.12 em.
  static const double _row = 11.52;

  /// The measured span ends in one empty column after the stop.
  static const double _emptyColumn = 10;

  /// The boards measured their words in a substitute font, about this much
  /// wider than the squares. The two size limits were set in that measure, so
  /// it is added back: every approved word keeps the size it was approved in.
  static const double _boardMeasure = 42;

  final String word;

  /// The width of one square: 13, 10 or 8, and below 8 only where a screen is
  /// too narrow for it.
  final double square;
  final KubusSlant slant;

  /// The measured width of the word with its stop.
  final double width;
  final double _scale;

  /// 96 px type draws 10 px squares.
  double get fontSize => square == 10 ? 96 : square / 0.104;
  double get lineHeight => _lineHeight * _scale;

  /// Where the ink ends: the right edge of the stop.
  double get end => math.max(0, width - _emptyColumn * _scale);

  /// How far the word climbs or falls.
  double get drop => slope * end;

  /// Accents reach above the letters: three rows on most capitals, two under a
  /// flat mark or a ring, one on a small letter.
  double get _accent {
    if (word.contains(_capitalAccents)) return 3 * _row * _scale;
    if (word.contains(_lowerAccents)) return 2 * _row * _scale;
    if (word.contains(_smallAccents)) return _row * _scale;
    return 0;
  }

  double get _tail {
    if (word.contains(_descenders)) return _descender * _scale;
    return word.contains('f') ? _shortDescender * _scale : 0;
  }

  static final RegExp _descenders =
      RegExp('[gjpqyQ,;ØøÇçýÿĄąĘęġĢģĮįĶķĻļŅņŞşŢţŲųȘșȚț]');

  /// Whether [letter] reaches below the line of the others.
  static bool hasDescender(String letter) =>
      letter == 'f' || _descenders.hasMatch(letter);
  static final RegExp _capitalAccents =
      RegExp('[ÀÁÂÃÄÅÈÉÊÌÍÎÑÒÓÔÕÖÙÚÛÜÝĂĆČĎĚŃŇŐŘŚŠŤŮŰŹŽ]');
  static final RegExp _lowerAccents = RegExp('[ËÏåĀĊĒĖĠĪŪůŸŻ]');
  static final RegExp _smallAccents =
      RegExp('[Øàáâãäèéêìíîñòóôõöùúûüýăćčěģīńňőřśšűźž]');

  /// How far an accent would stand above the line's top. The title moves down
  /// by this much.
  double get overshoot => math.max(0, _accent - _inkTop * _scale);

  /// How far the word's baseline has fallen at [x].
  double _fall(double x) {
    final along = slope * math.min(math.max(x, 0), end);
    return slant == KubusSlant.falling ? along : drop - along;
  }

  /// How far under the line's top the middle of a rising word's stop is. The
  /// stop is the word's high end.
  double get stopMiddle => (_baseline - _row / 2 + slope * _row / 2) * _scale;

  /// The upper edge of the ink at [x].
  double topAt(double x) => _inkTop * _scale - _accent + _fall(x);

  /// The upper edge of [letter] under the line's top, before the slant. The
  /// small letters start two rows under the capitals.
  double letterTop(String letter) {
    final rows = letter.contains(_capitalAccents)
        ? -3
        : letter.contains(_lowerAccents)
            ? -2
            : letter.contains(_smallAccents)
                ? -1
                : _smallLetters.hasMatch(letter)
                    ? 2
                    : 0;
    return (_inkTop + rows * _row) * _scale;
  }

  static final RegExp _smallLetters = RegExp(r'^[acegmnopqrsuvwxyz]$');

  /// The lower edge of the ink at [x].
  double bottomAt(double x) => _inkBottom * _scale + _tail + _fall(x);

  /// The lowest ink of the whole word; content starts 34 px under it.
  double get lowest => _inkBottom * _scale + _tail + drop;

  /// The middle of the ink, for data set beside the word.
  double get inkMiddle => (_inkTop * _scale + _inkBottom * _scale + drop) / 2;

  /// The square size for a word that measures [widthAt96] at 96 px.
  ///
  /// [room] is the width the word may take. [desktopRoom] is the width of the
  /// title columns on desktop, null on a phone or tablet. The result is null
  /// when the word does not fit at 6 px squares, the family's floor: the title
  /// is then set in Sofia Sans.
  static double? squareFor({
    required double widthAt96,
    required double room,
    double? desktopRoom,
  }) {
    if (desktopRoom != null) {
      final wide = (widthAt96 + _boardMeasure) * 1.3;
      if (wide <= math.min(desktopRoom, room)) return 13;
      if (widthAt96 - _emptyColumn + clearance <= room) return 10;
    } else if (widthAt96 + _boardMeasure <= 300 && fits(10, widthAt96, room)) {
      return 10;
    }
    for (final square in const <double>[8, 7, 6]) {
      if (fits(square, widthAt96, room)) return square;
    }
    return null;
  }

  /// Whether the ink stays inside [room].
  static bool fits(double square, double widthAt96, double room) =>
      (widthAt96 - _emptyColumn) * square / 10 <= room;
}
