import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/app_color_utils.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/art_marker_cube.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A map marker's canonical silhouette per category, and the cluster image.
///
/// The silhouette is the semantic category language, so it is asserted
/// explicitly.
({ThemeData theme, ColorScheme scheme, KubusColorRoles roles}) _themeFor(
  bool isDark,
) {
  final themes = ThemeProvider();
  final theme = isDark ? themes.darkTheme : themes.lightTheme;
  return (
    theme: theme,
    scheme: theme.colorScheme,
    roles: theme.extension<KubusColorRoles>()!,
  );
}

Color _subject(ArtMarkerType type, bool isDark) {
  final t = _themeFor(isDark);
  return AppColorUtils.markerSubjectColor(
    markerType: type.name,
    metadata: null,
    scheme: t.scheme,
    roles: t.roles,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(const <String, Object>{}));

  group('canonical silhouettes are preserved', () {
    test('each category keeps its own shape', () {
      expect(
        {for (final t in ArtMarkerType.values) t: ArtMapMarkerShape.forType(t)},
        <ArtMarkerType, ArtMapMarkerShape>{
          ArtMarkerType.artwork: ArtMapMarkerShape.roundedSquare,
          ArtMarkerType.streetArt: ArtMapMarkerShape.diamond,
          ArtMarkerType.institution: ArtMapMarkerShape.arch,
          ArtMarkerType.event: ArtMapMarkerShape.pill,
          ArtMarkerType.exhibition: ArtMapMarkerShape.pill,
          ArtMarkerType.residency: ArtMapMarkerShape.hexagon,
          ArtMarkerType.drop: ArtMapMarkerShape.capsule,
          ArtMarkerType.experience: ArtMapMarkerShape.portalHex,
          ArtMarkerType.other: ArtMapMarkerShape.circle,
        },
      );
    });
  });

  group('rendered cluster', () {
    Future<({int width, ByteData data})> decode(
      WidgetTester tester,
      Uint8List png,
    ) async {
      late ui.Image image;
      late ByteData data;
      await tester.runAsync(() async {
        image = await decodeImageFromList(png);
        data = (await image.toByteData())!;
      });
      return (width: image.width, data: data);
    }

    Color pixel(({int width, ByteData data}) img, int x, int y) {
      final i = (y * img.width + x) * 4;
      return Color.fromARGB(
        img.data.getUint8(i + 3),
        img.data.getUint8(i),
        img.data.getUint8(i + 1),
        img.data.getUint8(i + 2),
      );
    }

    testWidgets(
        'a mixed cluster renders without throwing and differs from a '
        'homogeneous one', (tester) async {
      final t = _themeFor(false);
      ClusterCategoryBadge badge(ArtMarkerType type, int count) =>
          ClusterCategoryBadge(
            shape: ArtMapMarkerShape.forType(type),
            color: _subject(type, false),
            count: count,
            icon: Icons.place,
          );
      late Uint8List single;
      late Uint8List mixed;
      await tester.runAsync(() async {
        single = await ArtMarkerCubeIconRenderer.renderClusterPng(
          count: 9,
          baseColor: _subject(ArtMarkerType.artwork, false),
          scheme: t.scheme,
          isDark: false,
          categories: [badge(ArtMarkerType.artwork, 9)],
          pixelRatio: 1,
        );
        mixed = await ArtMarkerCubeIconRenderer.renderClusterPng(
          count: 9,
          baseColor: _subject(ArtMarkerType.artwork, false),
          scheme: t.scheme,
          isDark: false,
          categories: [
            badge(ArtMarkerType.artwork, 5),
            badge(ArtMarkerType.streetArt, 3),
            badge(ArtMarkerType.institution, 1),
          ],
          pixelRatio: 1,
        );
      });
      expect(single, isNotEmpty);
      expect(mixed, isNotEmpty);
      expect(mixed, isNot(single));
    });

    for (final dominant in const [
      ArtMarkerType.artwork,
      ArtMarkerType.streetArt,
    ]) {
      testWidgets(
          'a mixed ${dominant.name} cluster fits its canvas: no body or pip '
          'is cut at an edge', (tester) async {
        final t = _themeFor(false);
        ClusterCategoryBadge badge(ArtMarkerType type, int count) =>
            ClusterCategoryBadge(
              shape: ArtMapMarkerShape.forType(type),
              color: _subject(type, false),
              count: count,
              icon: Icons.place,
            );
        final others = ArtMarkerType.values
            .where((type) => type != dominant)
            .take(3)
            .toList();
        late Uint8List png;
        await tester.runAsync(() async {
          png = await ArtMarkerCubeIconRenderer.renderClusterPng(
            count: 9,
            baseColor: _subject(dominant, false),
            scheme: t.scheme,
            isDark: false,
            categories: [
              badge(dominant, 6),
              for (final type in others) badge(type, 1),
            ],
            pixelRatio: 1,
          );
        });
        final img = await decode(tester, png);
        final height = img.data.lengthInBytes ~/ (img.width * 4);
        double edgeAlpha(int x) {
          var peak = 0.0;
          for (var y = 0; y < height; y++) {
            peak = math.max(peak, pixel(img, x, y).a);
          }
          return peak;
        }

        // Opaque shapes stop short of both side edges; only a soft shadow
        // may reach them.
        expect(edgeAlpha(0), lessThan(0.5), reason: 'left edge');
        expect(edgeAlpha(img.width - 1), lessThan(0.5), reason: 'right edge');
      });
    }
  });
}
