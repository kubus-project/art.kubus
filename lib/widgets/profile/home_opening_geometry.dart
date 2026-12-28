import 'profile_opening_geometry.dart';

/// Where things stand on the desktop Home opening (screens-1, home-d).
///
/// These are the drawing's positions, not spacing: each is measured on the
/// 899 px wide picture and grows with it, as the profile opening does.
class HomeOpeningGeometry {
  const HomeOpeningGeometry._(this.scale);

  factory HomeOpeningGeometry.atScale(double scale) = HomeOpeningGeometry._;

  factory HomeOpeningGeometry.forCover(double coverWidth) =>
      HomeOpeningGeometry._(coverWidth / ProfileOpeningGeometry.masterWidth);

  /// The picture's scale against the drawing.
  final double scale;

  /// A cube with a 48 px edge.
  static const double cubeWidth = 83;

  /// The page margin where the opening is stacked.
  static const double margin = 40;

  /// From the greeting to the fact under it.
  static const double factGap = 3;

  /// Above the stacked week wall.
  static const double reflowWeekGap = 14;

  double get pictureRatioHeight => 604 * scale;
  double get squareInset => margin * scale;
  double get squareSize => 48 * scale;
  double get endMargin => 48 * scale;
  double get searchTop => 34 * scale;
  double get greetingTop => 144 * scale;
  double get detailsTop => 356 * scale;
  double get weekTop => 36 * scale;
  double get weekTitleWidth => 254 * scale;
  double get weekWallTop => 14 * scale;

  /// The room left of the week wall: margin, title and the gap after it.
  double get weekWallStart => 459 * scale;

  /// The two cubes stand on a falling stair.
  double cubeLeft(double start, int index) =>
      index == 0 ? start : start + 96 * scale;
  double cubeTop(int index) => (index == 0 ? 212 : 267.4) * scale;
}
