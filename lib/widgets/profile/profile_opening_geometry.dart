import 'dart:math' as math;
import 'dart:ui';

import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_offset_block.dart';
import '../navigation/kubus_island.dart';

/// The opening of a profile page (ruling R76): one cover picture behind a
/// portrait that looks over its lower edge.
///
/// Every measure comes from one master 899 units wide. The lower edge and both
/// sides of the portrait stand over the same part of the picture on a phone and
/// on a desktop, so a cover drawn around the portrait works in both.
class ProfileOpeningGeometry {
  const ProfileOpeningGeometry._({
    required this.coverWidth,
    required this.coverHeight,
    required this.plate,
    required this.plateLeft,
    required this.masterLeft,
    required this.masterTop,
    required this.masterHeight,
    required this.pageWidth,
  });

  static const double masterWidth = 899;
  static const double masterPlate = 254;
  static const double masterPlateLeft = 144;
  static const double widestRatio = 16 / 9;
  static const double narrowestRatio = 4 / 3;

  /// The page stops growing here; wider windows centre it.
  static const double maxPageWidth = 1440;

  /// What a maker is asked to draw.
  static const Size recommendedSize = Size(1920, 1080);

  /// [coverRatio] is width / height of the cover file.
  factory ProfileOpeningGeometry.desktop({
    required double width,
    double coverRatio = widestRatio,
  }) {
    final page = math.min(width, maxPageWidth);
    final coverWidth = (page - 40) * masterWidth / 1400;
    final master = _masterHeight(coverRatio);
    // The portrait keeps clear of the upright menu. Where the window is too
    // narrow for that, picture and portrait grow together and the picture is
    // cut on the right and above: the join stays the one the maker drew.
    final clearOfMenu = KubusIslandMetrics.uprightRailLeft(page) +
        KubusIslandMetrics.thickness +
        KubusOffsetBlock.desktopDepth +
        KubusSpace.s21;
    final scale =
        math.max(coverWidth / masterWidth, clearOfMenu / masterPlateLeft);
    final height = master * coverWidth / masterWidth;
    return ProfileOpeningGeometry._(
      coverWidth: coverWidth,
      coverHeight: height,
      plate: masterPlate * scale,
      plateLeft: masterPlateLeft * scale,
      masterLeft: 0,
      masterTop: master - height / scale,
      masterHeight: master,
      pageWidth: page,
    );
  }

  factory ProfileOpeningGeometry.phone({
    required double width,
    double coverRatio = widestRatio,
  }) {
    const gutter = 21.0;
    final plate = (width - 2 * gutter - 13) / 2;
    final scale = plate / masterPlate;
    final master = _masterHeight(coverRatio);
    // 3:4 of the width for a wide cover, up to a square for a 4:3 one, so the
    // safe area always stays below the controls.
    const wide = 1 / widestRatio, tall = 1 / narrowestRatio;
    final share = (master / masterWidth - wide) / (tall - wide);
    final tallest = width * (0.75 + 0.25 * share);
    final height = math.min(master * scale, tallest);
    return ProfileOpeningGeometry._(
      coverWidth: width,
      coverHeight: height,
      plate: plate,
      plateLeft: gutter,
      masterLeft: masterPlateLeft - gutter / scale,
      masterTop: master - height / scale,
      masterHeight: master,
      pageWidth: width,
    );
  }

  static double _masterHeight(double ratio) =>
      masterWidth / ratio.clamp(narrowestRatio, widestRatio);

  final double coverWidth;
  final double coverHeight;

  /// Side of the square portrait; half of it stands over the cover.
  final double plate;
  final double plateLeft;

  /// The window's corner inside the master, in master units.
  final double masterLeft;
  final double masterTop;
  final double masterHeight;

  /// Width of the page the measures belong to.
  final double pageWidth;

  double get scale => plate / masterPlate;
  double get plateTop => coverHeight - plate / 2;

  /// Desktop only: pictures, posts and badges start here ...
  double get contentLeft => math.max(plateLeft + 221, plateLeft + plate + 21);

  /// ... and everything about the person here.
  double get personLeft => coverWidth + 21;

  /// Master width / height: the ratio a placed cover is saved in.
  double get masterRatio => masterWidth / masterHeight;

  /// Where the whole source picture lies, relative to this window's corner.
  /// [focus] runs from 0 to 1 over the part that can move; [zoom] is 1 to 3.
  Rect sourceRect({
    required Size source,
    double zoom = 1,
    Offset focus = const Offset(0.5, 0.5),
  }) {
    final size = _sourceInMaster(source, zoom);
    return Rect.fromLTWH(
      ((masterWidth - size.width) * focus.dx - masterLeft) * scale,
      ((masterHeight - size.height) * focus.dy - masterTop) * scale,
      size.width * scale,
      size.height * scale,
    );
  }

  /// The part of [source], in its own pixels, that is saved as the cover.
  Rect sourceCrop({
    required Size source,
    double zoom = 1,
    Offset focus = const Offset(0.5, 0.5),
  }) {
    final size = _sourceInMaster(source, zoom);
    final k = size.width / source.width;
    return Rect.fromLTWH(
      (size.width - masterWidth) * focus.dx / k,
      (size.height - masterHeight) * focus.dy / k,
      masterWidth / k,
      masterHeight / k,
    );
  }

  /// How far the source can move in this window, in logical pixels.
  Offset travel({required Size source, double zoom = 1}) {
    final size = _sourceInMaster(source, zoom);
    return Offset(
      (size.width - masterWidth) * scale,
      (size.height - masterHeight) * scale,
    );
  }

  Size _sourceInMaster(Size source, double zoom) {
    final k = math.max(
          masterWidth / source.width,
          masterHeight / source.height,
        ) *
        zoom;
    return Size(source.width * k, source.height * k);
  }

  /// The area no control, rail or portrait covers on either screen.
  Rect get safeArea => Rect.fromLTRB(
        (0.17 * masterWidth - masterLeft) * scale,
        (0.48 * masterHeight - masterTop) * scale,
        (0.73 * masterWidth - masterLeft) * scale,
        (0.70 * masterHeight - masterTop) * scale,
      );
}
