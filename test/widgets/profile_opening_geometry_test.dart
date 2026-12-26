import 'dart:ui';

import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

/// The portrait's box in the picture's own pixels: what a maker draws around.
Rect joinInSource(ProfileOpeningGeometry g, Size source,
    {double zoom = 1, Offset focus = const Offset(0.5, 0.5)}) {
  final r = g.sourceRect(source: source, zoom: zoom, focus: focus);
  final k = r.width / source.width;
  return Rect.fromLTRB(
    (g.plateLeft - r.left) / k,
    (g.plateTop - r.top) / k,
    (g.plateLeft + g.plate - r.left) / k,
    (g.coverHeight - r.top) / k,
  );
}

void main() {
  const sources = [Size(1920, 1080), Size(1500, 1500), Size(1000, 1600)];

  test('the approved measures stand at 1440 and at 390', () {
    final desk = ProfileOpeningGeometry.desktop(width: 1440);
    expect(desk.coverWidth, closeTo(899, 0.01));
    expect(desk.coverHeight, closeTo(505.69, 0.01));
    expect(desk.plate, closeTo(254, 0.01));
    expect(desk.plateLeft, closeTo(144, 0.01));
    expect(desk.contentLeft, closeTo(419, 0.01));
    expect(desk.personLeft, closeTo(920, 0.01));
    final phone = ProfileOpeningGeometry.phone(width: 390);
    expect(phone.coverHeight, closeTo(292.5, 0.01));
    expect(phone.plate, closeTo(167.5, 0.01));
    expect(phone.plateTop, closeTo(208.75, 0.01));
  });

  test('a wide window keeps the page, a narrow desktop clears the menu', () {
    expect(ProfileOpeningGeometry.desktop(width: 1900).coverWidth,
        closeTo(899, 0.01));
    final narrow = ProfileOpeningGeometry.desktop(width: 1024);
    expect(
        narrow.plateLeft,
        closeTo(
            KubusIslandMetrics.uprightRailLeft(1024) +
                KubusIslandMetrics.thickness +
                8 +
                21,
            0.1));
    expect(
        narrow.contentLeft, closeTo(narrow.plateLeft + narrow.plate + 21, 0.1));
    expect(narrow.personLeft, closeTo(652.9, 0.1));
  });

  test('only a window with the upright menu makes room for it', () {
    for (final width in [761.0, 899.0]) {
      final g = ProfileOpeningGeometry.desktop(width: width);
      expect(g.scale, closeTo(g.coverWidth / 899, 0.0001));
      expect(g.masterTop, closeTo(0, 0.01));
    }
    final upright = ProfileOpeningGeometry.desktop(width: 900);
    expect(
        upright.plateLeft, closeTo(KubusIslandMetrics.uprightInset(900), 0.01));
  });

  test('the portrait covers the same part of the picture on every width', () {
    for (final source in sources) {
      final ratio = source.width / source.height;
      final saved =
          ProfileOpeningGeometry.desktop(width: 1440, coverRatio: ratio)
              .masterRatio;
      for (final zoom in [1.0, 1.7, 3.0]) {
        for (final focus in const [Offset(0.5, 0.5), Offset(0.1, 1)]) {
          final expected = joinInSource(
              ProfileOpeningGeometry.desktop(width: 1440, coverRatio: saved),
              source,
              zoom: zoom,
              focus: focus);
          for (final g in [
            for (final w in [761.0, 900.0, 1024.0, 1300.0])
              ProfileOpeningGeometry.desktop(width: w, coverRatio: saved),
            for (final w in [320.0, 390.0, 534.0])
              ProfileOpeningGeometry.phone(width: w, coverRatio: saved),
          ]) {
            final join = joinInSource(g, source, zoom: zoom, focus: focus);
            expect(join.left, closeTo(expected.left, 0.01));
            expect(join.top, closeTo(expected.top, 0.01));
            expect(join.right, closeTo(expected.right, 0.01));
            expect(join.bottom, closeTo(expected.bottom, 0.01));
          }
        }
      }
    }
  });

  test('the picture always fills the window, and the saved crop is inside it',
      () {
    for (final source in sources) {
      final ratio = source.width / source.height;
      for (final g in [
        ProfileOpeningGeometry.desktop(width: 1440, coverRatio: ratio),
        ProfileOpeningGeometry.desktop(width: 1024, coverRatio: ratio),
        ProfileOpeningGeometry.desktop(width: 761, coverRatio: ratio),
        ProfileOpeningGeometry.phone(width: 320, coverRatio: ratio),
        ProfileOpeningGeometry.phone(width: 390, coverRatio: ratio),
      ]) {
        for (final focus in const [Offset.zero, Offset(1, 1)]) {
          final r = g.sourceRect(source: source, zoom: 1.4, focus: focus);
          expect(r.left, lessThanOrEqualTo(0.001));
          expect(r.top, lessThanOrEqualTo(0.001));
          expect(r.right, greaterThanOrEqualTo(g.coverWidth - 0.001));
          expect(r.bottom, greaterThanOrEqualTo(g.coverHeight - 0.001));
          final crop = g.sourceCrop(source: source, zoom: 1.4, focus: focus);
          expect(crop.left, greaterThanOrEqualTo(-0.001));
          expect(crop.top, greaterThanOrEqualTo(-0.001));
          expect(crop.right, lessThanOrEqualTo(source.width + 0.001));
          expect(crop.bottom, lessThanOrEqualTo(source.height + 0.001));
          expect(crop.width / crop.height, closeTo(g.masterRatio, 0.001));
        }
      }
    }
  });

  test('the safe area touches neither the portrait nor the controls', () {
    for (final ratio in [16 / 9, 4 / 3]) {
      for (final g in [
        ProfileOpeningGeometry.desktop(width: 1440, coverRatio: ratio),
        ProfileOpeningGeometry.phone(width: 390, coverRatio: ratio),
      ]) {
        expect(g.safeArea.bottom, lessThan(g.plateTop));
        expect(g.safeArea.right, lessThan(g.coverWidth));
        expect(g.safeArea.top, greaterThan(34 + 48 + 8));
      }
    }
  });
}
