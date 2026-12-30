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

  /// The height of the picture on the drawing.
  static const double masterPictureHeight = 599;

  /// The greeting with the fact under it, so the cubes stand still without it.
  static const double greetingHeight = 49;

  /// The second cube stands lower by the slope of the ramp.
  static const double cubeStep = 55.4;

  /// At least this high; a longer column makes it higher.
  double get openingHeight => 604 * scale;

  /// The button's foot stands this far under the picture's.
  double get pictureFoot => 5 * scale;
  double get squareInset => margin * scale;
  double get squareSize => 48 * scale;
  double get endMargin => 48 * scale;
  double get searchTop => 34 * scale;
  double get greetingGap => 55 * scale;
  double get cubesGap => 19 * scale;
  double get weekTop => 36 * scale;
  double get weekTitleLeft => 144 * scale;
  double get weekTitleWidth => 254 * scale;
  double get weekTitleGap => 21 * scale;
  double get weekWallTop => 14 * scale;
}
