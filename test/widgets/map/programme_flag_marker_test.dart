import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/programme_flags.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/app_color_utils.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/art_marker_cube.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canonical map-model programme flag coverage. Retired arch glyph checks stay
/// isolated below and are labelled as legacy renderer unit tests.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(const <String, Object>{}));

  ({ColorScheme scheme, KubusColorRoles roles}) themeFor(bool dark) {
    final themes = ThemeProvider();
    final data = dark ? themes.darkTheme : themes.lightTheme;
    return (
      scheme: data.colorScheme,
      roles: data.extension<KubusColorRoles>()!
    );
  }

  Color subject(String type, bool dark) {
    final t = themeFor(dark);
    return AppColorUtils.markerSubjectColor(
      markerType: type,
      scheme: t.scheme,
      roles: t.roles,
    );
  }

  ArtMarker venue({bool exhibition = false, bool event = false}) => ArtMarker(
        id: 'preview-venue-fixed',
        name: 'Preview venue',
        description: '',
        position: const LatLng(46.0569, 14.5058),
        type: ArtMarkerType.institution,
        category: 'General',
        createdAt: DateTime.utc(2026, 1, 1),
        createdBy: 'programme-flag-test',
        programmeFlags: ProgrammeFlags(
          exhibitions: exhibition ? 1 : 0,
          events: event ? 1 : 0,
        ),
      );

  Future<Uint8List> renderCanonicalModel(
    WidgetTester tester, {
    required bool dark,
    KubusColorRoles? roleOverride,
    bool exhibition = false,
    bool event = false,
    bool selected = false,
    double pixelRatio = 1,
  }) async {
    final t = themeFor(dark);
    final marker = venue(exhibition: exhibition, event: event);
    final model = MarkerModel.forMarker(marker);
    late Uint8List png;
    await tester.runAsync(() async {
      png = await ArtMarkerCubeIconRenderer.renderModelPng(
        modelKey: model.image(selected: selected),
        marker: marker,
        scheme: t.scheme,
        roles: roleOverride ?? t.roles,
        isDark: dark,
        pixelRatio: pixelRatio,
      );
    });
    return png;
  }

  Future<Uint8List> renderLegacyGlyph(
    WidgetTester tester, {
    required bool dark,
    KubusColorRoles? roleOverride,
    bool exhibition = false,
    bool event = false,
    bool selected = false,
    double pixelRatio = 1,
  }) async {
    final t = themeFor(dark);
    late Uint8List png;
    await tester.runAsync(() async {
      png = await ArtMarkerCubeIconRenderer.renderMarkerPng(
        baseColor: subject('institution', dark),
        icon: Icons.museum_outlined,
        tier: ArtMarkerSignal.subtle,
        shape: ArtMapMarkerShape.arch,
        scheme: t.scheme,
        roles: roleOverride ?? t.roles,
        isDark: dark,
        forceGlow: selected,
        pixelRatio: pixelRatio,
        exhibitionFlag: exhibition,
        eventFlag: event,
      );
    });
    return png;
  }

  Future<({int width, int height, ByteData data})> decode(
    WidgetTester tester,
    Uint8List png,
  ) async {
    late ui.Image image;
    late ByteData data;
    await tester.runAsync(() async {
      image = await decodeImageFromList(png);
      data = (await image.toByteData())!;
    });
    return (width: image.width, height: image.height, data: data);
  }

  /// The x of the leftmost pixel that is exactly [color] (flat fills only), or
  /// null. Only rows above [belowY] count, which is above the body.
  int? firstX(
    ({int width, int height, ByteData data}) img,
    Color color, {
    required int belowY,
  }) {
    final r = (color.r * 255).round();
    final g = (color.g * 255).round();
    final b = (color.b * 255).round();
    for (var x = 0; x < img.width; x++) {
      for (var y = 0; y < belowY; y++) {
        final i = (y * img.width + x) * 4;
        if (img.data.getUint8(i + 3) == 255 &&
            img.data.getUint8(i) == r &&
            img.data.getUint8(i + 1) == g &&
            img.data.getUint8(i + 2) == b) {
          return x;
        }
      }
    }
    return null;
  }

  for (final dark in const [false, true]) {
    final theme = dark ? 'dark' : 'light';

    group(
        'isolated legacy glyph renderer unit tests ($theme; not canonical map evidence)',
        () {
      testWidgets('is taller by the flag headroom, and the body stays put',
          (tester) async {
        final plain =
            await decode(tester, await renderLegacyGlyph(tester, dark: dark));
        final flagged = await decode(
          tester,
          await renderLegacyGlyph(tester,
              dark: dark, exhibition: true, event: true),
        );
        // The grounded sprite is square, with no pedestal below the body.
        expect(plain.width, 56);
        expect(plain.height, 56);
        expect(flagged.height, plain.height + 24);
        expect(flagged.width, plain.width);

        // The body is the same drawing at the same distance from the bottom.
        const headroom = 24;
        for (final dx in const [-12, 0, 12]) {
          for (final dy in const [-8, 0, 8]) {
            final x = 28 + dx;
            final y = 32 + dy;
            int channel(
              ({int width, int height, ByteData data}) img,
              int row,
              int c,
            ) =>
                img.data.getUint8((row * img.width + x) * 4 + c);
            for (var c = 0; c < 4; c++) {
              expect(
                channel(flagged, y + headroom, c),
                channel(plain, y, c),
                reason: 'body pixel ($x,$y) channel $c',
              );
            }
          }
        }
      });

      testWidgets('draws each flag in its own colour, exhibition first',
          (tester) async {
        final gold = subject('exhibition', dark);
        final coral = subject('event', dark);
        expect(gold, isNot(coral));
        // Rows above the body (its top is at 10 + headroom).
        const above = 24 + 8;

        final none = await decode(
            tester, await renderLegacyGlyph(tester, dark: dark));
        final x = await decode(
            tester,
            await renderLegacyGlyph(tester,
                dark: dark, exhibition: true));
        final e = await decode(tester,
            await renderLegacyGlyph(tester, dark: dark, event: true));
        final xe = await decode(tester,
            await renderLegacyGlyph(tester,
                dark: dark, exhibition: true, event: true));

        expect(firstX(none, gold, belowY: above), isNull);
        expect(firstX(none, coral, belowY: above), isNull);

        expect(firstX(x, gold, belowY: above), isNotNull);
        expect(firstX(x, coral, belowY: above), isNull);

        expect(firstX(e, coral, belowY: above), isNotNull);
        expect(firstX(e, gold, belowY: above), isNull);

        final goldAt = firstX(xe, gold, belowY: above);
        final coralAt = firstX(xe, coral, belowY: above);
        expect(goldAt, isNotNull);
        expect(coralAt, isNotNull);
        expect(goldAt!, lessThan(coralAt!), reason: 'exhibition stands first');
      });

      testWidgets('event flag follows the event role override', (tester) async {
        final t = themeFor(dark);
        const eventOverride = Color(0xFF245A49);
        const statCoralOverride = Color(0xFFB36B20);
        final roles = t.roles.copyWith(
          event: eventOverride,
          statCoral: statCoralOverride,
        );
        final image = await decode(
          tester,
          await renderLegacyGlyph(
            tester,
            dark: dark,
            roleOverride: roles,
            event: true,
          ),
        );

        expect(firstX(image, eventOverride, belowY: 24 + 8), isNotNull);
        expect(firstX(image, statCoralOverride, belowY: 24 + 8), isNull);
      });

      testWidgets(
          'the exhibition pennant is swallow-tailed and the event pennant '
          'straight, so type does not rest on colour alone', (tester) async {
        final violet = subject('exhibition', dark);
        final coral = subject('event', dark);
        int count(
          ({int width, int height, ByteData data}) img,
          Color color,
        ) {
          final r = (color.r * 255).round();
          final g = (color.g * 255).round();
          final b = (color.b * 255).round();
          var n = 0;
          for (var y = 0; y < 32; y++) {
            for (var x = 0; x < img.width; x++) {
              final i = (y * img.width + x) * 4;
              if (img.data.getUint8(i + 3) == 255 &&
                  img.data.getUint8(i) == r &&
                  img.data.getUint8(i + 1) == g &&
                  img.data.getUint8(i + 2) == b) {
                n++;
              }
            }
          }
          return n;
        }

        final x = await decode(
            tester,
            await renderLegacyGlyph(tester,
                dark: dark, exhibition: true));
        final e = await decode(tester,
            await renderLegacyGlyph(tester, dark: dark, event: true));
        // Both pennants are 13 x 10 px; the notch takes about 22 px from one.
        expect(count(e, coral) - count(x, violet), greaterThan(12),
            reason: 'the exhibition pennant has a notch cut into its free end');
      });

      testWidgets(
          'each flag state is a different image, and a repeat is the '
          'same one', (tester) async {
        final images = <String, Uint8List>{
          '': await renderLegacyGlyph(tester, dark: dark),
          'x': await renderLegacyGlyph(tester, dark: dark, exhibition: true),
          'e': await renderLegacyGlyph(tester, dark: dark, event: true),
          'xe': await renderLegacyGlyph(tester,
              dark: dark, exhibition: true, event: true),
        };
        final distinct = <String>{
          for (final bytes in images.values) bytes.join(','),
        };
        expect(distinct, hasLength(4));
        final again = await renderLegacyGlyph(tester,
            dark: dark, exhibition: true, event: true);
        expect(again, images['xe']);
      });

      testWidgets(
          'an exhibition marker is violet, and a cached gold sprite is not '
          'reused', (tester) async {
        final t = themeFor(dark);
        final violet = subject('exhibition', dark);
        expect(
            violet, dark ? const Color(0xFFB39DDB) : const Color(0xFF673AB7));

        Future<Uint8List> pill(Color base) async {
          late Uint8List png;
          await tester.runAsync(() async {
            png = await ArtMarkerCubeIconRenderer.renderMarkerPng(
              baseColor: base,
              icon: Icons.museum_outlined,
              tier: ArtMarkerSignal.subtle,
              shape: ArtMapMarkerShape.pill,
              scheme: t.scheme,
              roles: t.roles,
              isDark: dark,
              forceGlow: false,
              pixelRatio: 1,
            );
          });
          return png;
        }

        // The old gold goes through the cache first, as a stale sprite would.
        final gold = await pill(t.roles.achievementGold);
        final now = await pill(violet);
        expect(now, isNot(gold));
        // The body is shaded, so compare the mean colour of its opaque pixels
        // with the two candidates.
        Color mean(({int width, int height, ByteData data}) img) {
          var r = 0, g = 0, b = 0, n = 0;
          for (var i = 0; i < img.width * img.height * 4; i += 4) {
            if (img.data.getUint8(i + 3) > 250) {
              r += img.data.getUint8(i);
              g += img.data.getUint8(i + 1);
              b += img.data.getUint8(i + 2);
              n++;
            }
          }
          expect(n, greaterThan(200));
          return Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n);
        }

        double dist(Color a, Color b) =>
            (a.r - b.r) * (a.r - b.r) +
            (a.g - b.g) * (a.g - b.g) +
            (a.b - b.b) * (a.b - b.b);

        final nowMean = mean(await decode(tester, now));
        final goldMean = mean(await decode(tester, gold));
        expect(dist(nowMean, violet),
            lessThan(dist(nowMean, t.roles.achievementGold)));
        expect(dist(goldMean, t.roles.achievementGold),
            lessThan(dist(goldMean, violet)));
      });

      testWidgets('the pole stands behind the body: the body face is untouched',
          (tester) async {
        const headroom = 24;
        const poleX = 24; // one flag: its pole is 4 px left of the centre (28)
        final plain =
            await decode(tester, await renderLegacyGlyph(tester, dark: dark));
        final flagged = await decode(
          tester,
          await renderLegacyGlyph(tester, dark: dark, exhibition: true),
        );
        int px(({int width, int height, ByteData data}) img, int x, int y,
                int c) =>
            img.data.getUint8((y * img.width + x) * 4 + c);

        // The pole is planted 9 px into the body, so these rows hold it in the
        // flagged badge; the body face there must be the plain badge's own.
        for (final bodyY in const [14, 16, 18]) {
          for (var c = 0; c < 4; c++) {
            expect(
              px(flagged, poleX, bodyY + headroom, c),
              px(plain, poleX, bodyY, c),
              reason: 'body pixel ($poleX,$bodyY) channel $c is not painted '
                  'over by the pole',
            );
          }
        }
        // Above the body the same column is the pole itself.
        expect(px(flagged, poleX, 28, 3), greaterThan(240));
        expect(px(plain, poleX, 28 - headroom, 3), lessThan(100));
      });

      testWidgets('the selected badge carries the flags too', (tester) async {
        final gold = subject('exhibition', dark);
        final img = await decode(
          tester,
          await renderLegacyGlyph(tester,
              dark: dark, exhibition: true, selected: true),
        );
        expect(img.height, 56 + 24);
        expect(firstX(img, gold, belowY: 32), isNotNull);
      });
    });
  }

  for (final dark in const [false, true]) {
    final theme = dark ? 'dark' : 'light';

    group('canonical map model PNG ($theme)', () {
      testWidgets(
          'renders no flag, exhibition, event and both as distinct states with the body anchored',
          (tester) async {
        final states = <String, Uint8List>{
          'none': await renderCanonicalModel(tester, dark: dark),
          'exhibition': await renderCanonicalModel(
              tester, dark: dark, exhibition: true),
          'event': await renderCanonicalModel(tester, dark: dark, event: true),
          'both': await renderCanonicalModel(
              tester, dark: dark, exhibition: true, event: true),
        };
        final plain = await decode(tester, states['none']!);
        final exhibition = await decode(tester, states['exhibition']!);
        final event = await decode(tester, states['event']!);
        final both = await decode(tester, states['both']!);

        expect(plain.width, 56);
        expect(plain.height, 56);
        for (final flagged in [exhibition, event, both]) {
          expect(flagged.width, plain.width);
          expect(flagged.height, plain.height + 24);
        }

        final violet = subject('exhibition', dark);
        final coral = subject('event', dark);
        const aboveBody = 24 + 8;
        expect(firstX(plain, violet, belowY: aboveBody), isNull);
        expect(firstX(plain, coral, belowY: aboveBody), isNull);
        expect(firstX(exhibition, violet, belowY: aboveBody), isNotNull);
        expect(firstX(exhibition, coral, belowY: aboveBody), isNull);
        expect(firstX(event, coral, belowY: aboveBody), isNotNull);
        expect(firstX(event, violet, belowY: aboveBody), isNull);
        final violetAt = firstX(both, violet, belowY: aboveBody);
        final coralAt = firstX(both, coral, belowY: aboveBody);
        expect(violetAt, isNotNull);
        expect(coralAt, isNotNull);
        expect(violetAt!, lessThan(coralAt!), reason: 'exhibition stands first');

        final uniqueStates = <String>{
          for (final png in states.values) png.join(','),
        };
        expect(uniqueStates, hasLength(4));
        expect(
          await renderCanonicalModel(
              tester, dark: dark, exhibition: true, event: true),
          states['both'],
        );

        // Flags are painted behind the model, with only 24 px of headroom
        // added above it. The venue body stays at the same coordinate anchor.
        int channel(
          ({int width, int height, ByteData data}) img,
          int x,
          int y,
          int c,
        ) =>
            img.data.getUint8((y * img.width + x) * 4 + c);
        for (final dx in const [-12, 0, 12]) {
          for (final dy in const [-8, 0, 8]) {
            final x = 28 + dx;
            final y = 28 + dy;
            for (var c = 0; c < 4; c++) {
              expect(
                channel(both, x, y + 24, c),
                channel(plain, x, y, c),
                reason: 'canonical venue body pixel ($x,$y) channel $c',
              );
            }
          }
        }
      });

      testWidgets('selected model keeps both role-overridden flags',
          (tester) async {
        final t = themeFor(dark);
        const exhibitionOverride = Color(0xFF315F9A);
        const eventOverride = Color(0xFF8A4F27);
        final roles = t.roles.copyWith(
          exhibition: exhibitionOverride,
          event: eventOverride,
        );
        final ordinary = await renderCanonicalModel(
          tester,
          dark: dark,
          exhibition: true,
          event: true,
          roleOverride: roles,
        );
        final selected = await renderCanonicalModel(
          tester,
          dark: dark,
          exhibition: true,
          event: true,
          selected: true,
          roleOverride: roles,
        );
        expect(selected, isNot(ordinary));

        final image = await decode(tester, selected);
        expect(image.height, 56 + 24);
        expect(firstX(image, exhibitionOverride, belowY: 24 + 8), isNotNull);
        expect(firstX(image, eventOverride, belowY: 24 + 8), isNotNull);
      });
    });
  }

  // Canonical model output for owner review. Set KUBUS_FLAG_PREVIEW_DIR to a
  // folder; the two files each keep the four states in horizontal order.
  testWidgets('writes a canonical map model preview when asked',
      (tester) async {
    final dir = Platform.environment['KUBUS_FLAG_PREVIEW_DIR'];
    if (dir == null || dir.isEmpty) {
      markTestSkipped('KUBUS_FLAG_PREVIEW_DIR not set');
      return;
    }
    const scale = 4.0;
    const states = <(bool, bool)>[
      (false, false),
      (true, false),
      (false, true),
      (true, true),
    ];
    for (final dark in const [false, true]) {
      final images = <ui.Image>[];
      for (final (x, e) in states) {
        final png = await renderCanonicalModel(tester,
            dark: dark, exhibition: x, event: e, pixelRatio: scale);
        late ui.Image image;
        await tester.runAsync(() async {
          image = await decodeImageFromList(png);
        });
        images.add(image);
      }
      const cell = 100.0;
      final width = cell * scale * states.length;
      final height = cell * scale;
      late Uint8List out;
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(
          Rect.fromLTWH(0, 0, width, height),
          Paint()
            ..color = dark ? const Color(0xFF14181B) : const Color(0xFFEFEDE6),
        );
        for (var i = 0; i < images.length; i++) {
          final image = images[i];
          canvas.drawImage(
            image,
            Offset(
              i * cell * scale + (cell * scale - image.width) / 2,
              height - image.height - 6 * scale,
            ),
            Paint(),
          );
          // The coordinate dot the badge hovers above.
          canvas.drawCircle(
            Offset(i * cell * scale + cell * scale / 2, height - 6 * scale),
            3 * scale,
            Paint()
              ..color =
                  dark ? const Color(0xFFF2F2F2) : const Color(0xFF202020),
          );
        }
        final picture = recorder.endRecording();
        final image = await picture.toImage(width.round(), height.round());
        out = (await image.toByteData(format: ui.ImageByteFormat.png))!
            .buffer
            .asUint8List();
      });
      File('$dir/flagged-institution-${dark ? 'dark' : 'light'}.png')
          .writeAsBytesSync(out);
    }
  });
}
