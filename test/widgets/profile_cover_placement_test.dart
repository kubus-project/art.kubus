import 'dart:async';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/screens/community/profile_cover_placement_screen.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/profile/profile_cover_placement.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image_lib;
import 'package:provider/provider.dart';

import '../support/account_session_fixture.dart';

Uint8List _markedPng(int width, int height) {
  final image = image_lib.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(x, y, x % 251, y % 251, (x + y) % 251);
    }
  }
  return Uint8List.fromList(image_lib.encodePng(image));
}

Uint8List _smallPng() {
  final image = image_lib.Image(width: 192, height: 108);
  image.clear(image_lib.ColorRgb8(30, 80, 120));
  return Uint8List.fromList(image_lib.encodePng(image));
}

UserProfile _profileForAccount(String accountId) => UserProfile(
      id: 'profile-$accountId',
      userId: accountId,
      walletAddress: '',
      username: 'cover-test',
      displayName: 'Cover test',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

Uint8List _widePng() {
  final image = image_lib.Image(width: 384, height: 108);
  image.clear(image_lib.ColorRgb8(30, 80, 120));
  return Uint8List.fromList(image_lib.encodePng(image));
}

// Sixteen pixels: the encoder turns a two pixel frame black.
Uint8List _animatedGif() {
  final first = image_lib.Image(width: 16, height: 16)
    ..clear(image_lib.ColorRgb8(255, 0, 0));
  first.addFrame(
    image_lib.Image(width: 16, height: 16)
      ..clear(image_lib.ColorRgb8(0, 0, 255)),
  );
  return Uint8List.fromList(image_lib.encodeGif(first));
}

Rect _portraitJoinInSource(
  ProfileOpeningGeometry geometry,
  Size source,
  ProfileCoverPlacement placement,
) {
  final visible = geometry.sourceRect(
    source: source,
    zoom: placement.zoom,
    focus: placement.focus,
  );
  final pixelScale = visible.width / source.width;
  return Rect.fromLTRB(
    (geometry.plateLeft - visible.left) / pixelScale,
    (geometry.plateTop - visible.top) / pixelScale,
    (geometry.plateLeft + geometry.plate - visible.left) / pixelScale,
    (geometry.coverHeight - visible.top) / pixelScale,
  );
}

Widget _withIslandProviders(
  Widget child, {
  ProfileProvider? profile,
}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => profile ?? ProfileProvider(),
        ),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
      ],
      child: child,
    );

void _useTallPhoneSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Pixel cropping runs in a second isolate, which the test clock does not move.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  group('profile cover source crop', () {
    test('starts wide, square, and tall pictures at the agreed vertical focus',
        () {
      expect(
        ProfileCoverPlacement.initial(const Size(1600, 900)).focus.dy,
        0.35,
      );
      expect(
        ProfileCoverPlacement.initial(const Size(1200, 1200)).focus.dy,
        0.4,
      );
      expect(
        ProfileCoverPlacement.initial(const Size(900, 1600)).focus.dy,
        0.5,
      );
    });

    test('keeps the portrait corner pixels for wide, square and tall sources',
        () async {
      for (final sourceSize in const [
        Size(1920, 1080),
        Size(1500, 1500),
        Size(1000, 1600),
      ]) {
        final source = _markedPng(
          sourceSize.width.toInt(),
          sourceSize.height.toInt(),
        );
        final placement = ProfileCoverPlacement.initial(sourceSize);
        final desktop = ProfileOpeningGeometry.desktop(
          width: 1440,
          coverRatio: sourceSize.width / sourceSize.height,
        );
        final phone = ProfileOpeningGeometry.phone(
          width: 390,
          coverRatio: desktop.masterRatio,
        );
        final expectedSource = desktop.sourceCrop(
          source: sourceSize,
          zoom: placement.zoom,
          focus: placement.focus,
        );
        final joinDesktop =
            _portraitJoinInSource(desktop, sourceSize, placement);
        final joinPhone = _portraitJoinInSource(phone, sourceSize, placement);
        expect(joinPhone.left, closeTo(joinDesktop.left, 0.02));
        expect(joinPhone.top, closeTo(joinDesktop.top, 0.02));

        final cropped = await ProfileCoverImageProcessor.crop(
          bytes: source,
          fileName: 'marked.png',
          sourceSize: sourceSize,
          placement: placement,
        );
        final output = image_lib.decodeImage(cropped.bytes)!;
        expect(
            output.width / output.height, closeTo(desktop.masterRatio, 0.002));

        final cropLeft = expectedSource.left.round();
        final cropTop = expectedSource.top.round();
        final decodedSource = image_lib.decodeImage(source)!;
        for (final join in [joinDesktop, joinPhone]) {
          final sourceMarkerX = join.left.round();
          final sourceMarkerY = join.top.round();
          final outputMarker = output.getPixel(
            sourceMarkerX - cropLeft,
            sourceMarkerY - cropTop,
          );
          final sourceMarker = decodedSource.getPixel(
            sourceMarkerX,
            sourceMarkerY,
          );
          expect(outputMarker.r, sourceMarker.r);
          expect(outputMarker.g, sourceMarker.g);
          expect(outputMarker.b, sourceMarker.b);
        }
      }
    });

    test('a photograph wider than the saved cover keeps all that was shown',
        () async {
      // Red fades in from left to right, green from top to bottom.
      const width = 3840, height = 2160;
      final photo = image_lib.Image(width: width, height: height);
      for (final pixel in photo) {
        pixel
          ..r = pixel.x * 255 ~/ (width - 1)
          ..g = pixel.y * 255 ~/ (height - 1)
          ..b = 0;
      }
      final bytes = Uint8List.fromList(image_lib.encodePng(photo, level: 1));
      for (final zoom in const [1.0, 1.5]) {
        final prepared = await ProfileCoverImageProcessor.inspect(bytes: bytes);
        final initial = ProfileCoverPlacement.initial(prepared.sourceSize);
        final placement = ProfileCoverPlacement(
          zoom: zoom,
          focus: initial.focus,
        );
        final shown = ProfileOpeningGeometry.desktop(
          width: 1440,
          coverRatio: width / height,
        ).sourceCrop(
          source: prepared.sourceSize,
          zoom: placement.zoom,
          focus: placement.focus,
        );
        final result = await ProfileCoverImageProcessor.crop(
          bytes: bytes,
          fileName: 'large.png',
          sourceSize: prepared.sourceSize,
          placement: placement,
        );
        final saved = image_lib.decodeImage(result.bytes)!;
        expect(saved.width, 1920);
        expect(saved.width / saved.height, closeTo(result.masterRatio, 0.002));
        final first = saved.getPixel(0, 0);
        final last = saved.getPixel(saved.width - 1, saved.height - 1);
        expect(first.r, closeTo(shown.left * 255 / width, 2));
        expect(first.g, closeTo(shown.top * 255 / height, 2));
        expect(last.r, closeTo(shown.right * 255 / width, 2));
        expect(last.g, closeTo(shown.bottom * 255 / height, 2));
      }
    });

    test('a photograph stays a JPEG, a see-through picture a PNG', () async {
      Future<ProfileCoverCropResult> saved(Uint8List bytes, String name) async {
        final prepared = await ProfileCoverImageProcessor.inspect(bytes: bytes);
        return ProfileCoverImageProcessor.crop(
          bytes: prepared.previewBytes,
          fileName: name,
          sourceSize: prepared.sourceSize,
          placement: ProfileCoverPlacement.initial(prepared.sourceSize),
        );
      }

      final photo = image_lib.Image(width: 192, height: 108)
        ..clear(image_lib.ColorRgb8(30, 80, 120));
      final jpeg = await saved(
        Uint8List.fromList(image_lib.encodeJpg(photo)),
        'photo.jpg',
      );
      expect(jpeg.fileName, 'photo-cover.jpg');
      expect(jpeg.bytes.take(3), [0xff, 0xd8, 0xff]);

      final glass = image_lib.Image(width: 192, height: 108, numChannels: 4)
        ..clear(image_lib.ColorRgba8(30, 80, 120, 90));
      final png = await saved(
        Uint8List.fromList(image_lib.encodePng(glass)),
        'glass',
      );
      expect(png.fileName, 'glass-cover.png');
    });

    test('measures pictures with a call the browser has too', () {
      // On the web ImageDescriptor throws when it is asked for its width, so
      // every chosen cover "did not load" there while these tests passed.
      final users = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) => RegExp(r'ImageDescriptor\s*\.\s*encoded')
              .hasMatch(file.readAsStringSync()))
          .map((file) => file.path)
          .toList();
      expect(users, isEmpty);
    });

    test('applies EXIF orientation before measuring and cropping', () async {
      final image = image_lib.Image(width: 800, height: 400);
      image.clear(image_lib.ColorRgb8(0, 0, 0));
      image.exif.imageIfd.orientation = 6;
      final bytes =
          Uint8List.fromList(image_lib.encodeJpg(image, quality: 100));
      final prepared = await ProfileCoverImageProcessor.inspect(
        bytes: bytes,
      );

      expect(prepared.sourceSize, const Size(400, 800));
      expect(prepared.animated, isFalse);
      final preview = image_lib.decodeImage(prepared.previewBytes)!;
      expect(preview.width, 400);
      expect(preview.height, 800);

      final result = await ProfileCoverImageProcessor.crop(
        bytes: bytes,
        fileName: 'turned.jpg',
        sourceSize: prepared.sourceSize,
        placement: ProfileCoverPlacement.initial(prepared.sourceSize),
      );
      final cropped = image_lib.decodeImage(result.bytes)!;
      expect(cropped.width, 400);
      expect(cropped.height, 300);
      expect(result.masterRatio, closeTo(4 / 3, 0.001));
    });

    test('keeps moving GIF bytes unchanged', () async {
      final bytes = _animatedGif();
      final prepared = await ProfileCoverImageProcessor.inspect(
        bytes: bytes,
      );
      final result = await ProfileCoverImageProcessor.crop(
        bytes: bytes,
        fileName: 'moving.gif',
        sourceSize: prepared.sourceSize,
        placement: ProfileCoverPlacement.initial(prepared.sourceSize),
        animated: prepared.animated,
      );

      expect(prepared.animated, isTrue);
      final preview = image_lib.decodeImage(prepared.previewBytes)!;
      expect(preview.getPixel(0, 0).r, greaterThan(preview.getPixel(0, 0).b));
      expect(result.bytes, orderedEquals(bytes));
      expect(result.fileName, 'moving.gif');
    });

    test('bounds a large decode and keeps the source and crop proportions',
        () async {
      const sourceWidth = 5000;
      const sourceHeight = 2813;
      final sourceImage = image_lib.Image(
        width: sourceWidth,
        height: sourceHeight,
      )..clear(image_lib.ColorRgb8(90, 110, 130));
      final bytes = Uint8List.fromList(image_lib.encodePng(sourceImage));

      final prepared = await ProfileCoverImageProcessor.inspect(bytes: bytes);
      expect(prepared.sourceSize.longestSide, 4096);
      expect(
        prepared.sourceSize.width / prepared.sourceSize.height,
        closeTo(sourceWidth / sourceHeight, 0.002),
      );

      final placement = ProfileCoverPlacement.initial(prepared.sourceSize);
      final result = await ProfileCoverImageProcessor.crop(
        bytes: bytes,
        fileName: 'large.png',
        sourceSize: prepared.sourceSize,
        placement: placement,
      );
      final output = image_lib.decodeImage(result.bytes)!;
      expect(output.width, 1920);
      expect(output.width / output.height, closeTo(result.masterRatio, 0.002));
    });

    test('does not enlarge small pictures and caps large crops at 1920px',
        () async {
      final small = _smallPng();
      final smallResult = await ProfileCoverImageProcessor.crop(
        bytes: small,
        fileName: 'small.png',
        sourceSize: const Size(192, 108),
        placement: ProfileCoverPlacement.initial(const Size(192, 108)),
      );
      final smallOutput = image_lib.decodeImage(smallResult.bytes)!;
      expect(smallOutput.width, lessThanOrEqualTo(192));
      expect(smallOutput.height, lessThanOrEqualTo(108));

      final largeSize = const Size(2400, 1600);
      final largePicture = image_lib.Image(width: 2400, height: 1600)
        ..clear(image_lib.ColorRgb8(90, 110, 130));
      final large = Uint8List.fromList(image_lib.encodePng(largePicture));
      final largeResult = await ProfileCoverImageProcessor.crop(
        bytes: large,
        fileName: 'large.png',
        sourceSize: largeSize,
        placement: ProfileCoverPlacement.initial(largeSize),
      );
      final largeOutput = image_lib.decodeImage(largeResult.bytes)!;
      expect(largeOutput.width, 1920);
      expect(largeOutput.width / largeOutput.height,
          closeTo(largeResult.masterRatio, 0.002));
    });
  });

  group('profile cover placement controls', () {
    testWidgets('drag and zoom clamp and either view shares the crop',
        (tester) async {
      final key = GlobalKey<ProfileCoverPlacementScreenState>();
      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfileCoverPlacementScreen(
          key: key,
          bytes: _smallPng(),
          fileName: 'small.png',
          portraitBuilder: (_) => const ColoredBox(color: Colors.black),
          onUseCover: (_, __, ___) async => true,
        ),
      )));
      await _settle(tester);

      expect(
          find.byKey(const Key('profile_cover_view_desktop')), findsOneWidget);
      expect(find.byKey(const Key('profile_cover_view_phone')), findsOneWidget);
      final slider = find.byKey(const Key('profile_cover_zoom'));
      await tester.ensureVisible(slider);
      final sliderRect = tester.getRect(slider);
      await tester.tapAt(Offset(sliderRect.right - 8, sliderRect.center.dy));
      await _settle(tester);
      expect(key.currentState!.debugZoom, greaterThan(1));

      await tester.drag(
        find.byKey(const Key('profile_cover_view_phone')),
        const Offset(-3000, -3000),
      );
      await _settle(tester);
      expect(key.currentState!.debugFocus.dx, 1);
      expect(key.currentState!.debugFocus.dy, 1);
      final phoneCrop = key.currentState!.debugPhoneCrop;
      final desktopCrop = key.currentState!.debugDesktopCrop;
      expect(phoneCrop.left, closeTo(desktopCrop.left, 0.02));
      expect(phoneCrop.top, closeTo(desktopCrop.top, 0.02));

      await tester.drag(
        find.byKey(const Key('profile_cover_view_desktop')),
        const Offset(5000, 5000),
      );
      await _settle(tester);
      expect(key.currentState!.debugFocus, Offset.zero);
      tester.view.reset();
    });

    testWidgets('on a tablet Back stands at the edge of the page',
        (tester) async {
      tester.view.physicalSize = const Size(834, 1112);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfileCoverPlacementScreen(
          bytes: _markedPng(1600, 900),
          fileName: 'tablet-cover.png',
          portraitBuilder: (_) => const SizedBox.expand(),
          onUseCover: (_, __, ___) async => true,
        ),
      )));
      await _settle(tester);
      final edge = KubusGrid.forWidth(834).gutter;
      expect(tester.getTopLeft(find.byType(KubusBackSquare)).dx,
          lessThanOrEqualTo(edge));
      final desktop = tester
          .getRect(find.byKey(const Key('profile_cover_view_desktop_surface')));
      expect(desktop.left, edge);
      expect(desktop.right, lessThanOrEqualTo(834 - edge));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone finger moves the crop while the page scrolls outside',
        (tester) async {
      final key = GlobalKey<ProfileCoverPlacementScreenState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfileCoverPlacementScreen(
          key: key,
          bytes: _markedPng(900, 1200),
          fileName: 'phone-cover.png',
          portraitBuilder: (_) => const SizedBox.expand(),
          onUseCover: (_, __, ___) async => true,
        ),
      )));
      await _settle(tester);

      final view = find.byKey(const Key('profile_cover_view_phone'));
      final scroll =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      final beforeDrag = scroll.position.pixels;
      final beforeFocus = key.currentState!.debugFocus.dy;
      await tester.drag(view, const Offset(0, -80));
      await _settle(tester);
      expect(key.currentState!.debugFocus.dy, isNot(beforeFocus));
      expect(scroll.position.pixels, closeTo(beforeDrag, 0.1));

      final l = AppLocalizations.of(tester.element(find.byType(
        ProfileCoverPlacementScreen,
      )))!;
      final help = find.text(l.profileCoverPlacementSharedHelp);
      await Scrollable.ensureVisible(tester.element(help), alignment: 0.5);
      await _settle(tester);
      final beforePageDrag = scroll.position.pixels;
      await tester.drag(help, const Offset(0, 80));
      await _settle(tester);
      expect(scroll.position.pixels, lessThan(beforePageDrag));
    });

    testWidgets('pinch and mouse wheel still zoom the phone preview',
        (tester) async {
      final key = GlobalKey<ProfileCoverPlacementScreenState>();
      _useTallPhoneSurface(tester);
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfileCoverPlacementScreen(
          key: key,
          bytes: _markedPng(1200, 900),
          fileName: 'phone-cover.png',
          portraitBuilder: (_) => const SizedBox.expand(),
          onUseCover: (_, __, ___) async => true,
        ),
      )));
      await _settle(tester);

      final view = find.byKey(const Key('profile_cover_view_phone'));
      final rect = tester.getRect(view);
      final beforePinch = key.currentState!.debugZoom;
      final first = await tester.startGesture(
        Offset(rect.center.dx - 25, rect.center.dy),
        pointer: 11,
      );
      final second = await tester.startGesture(
        Offset(rect.center.dx + 25, rect.center.dy),
        pointer: 12,
      );
      await first.moveTo(Offset(rect.center.dx - 55, rect.center.dy));
      await second.moveTo(Offset(rect.center.dx + 55, rect.center.dy));
      await tester.pump();
      await first.up();
      await second.up();
      await _settle(tester);
      expect(key.currentState!.debugZoom, greaterThan(beforePinch));

      final beforeWheel = key.currentState!.debugZoom;
      final wheel = TestPointer(13, PointerDeviceKind.mouse)
        ..hover(rect.center);
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, -120)));
      await tester.pump();
      expect(key.currentState!.debugZoom, greaterThan(beforeWheel));
    });

    testWidgets('an animated preview still lets the phone page scroll over it',
        (tester) async {
      final key = GlobalKey<ProfileCoverPlacementScreenState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfileCoverPlacementScreen(
          key: key,
          bytes: _animatedGif(),
          fileName: 'moving.gif',
          portraitBuilder: (_) => const SizedBox.expand(),
          onUseCover: (_, __, ___) async => true,
        ),
      )));
      await _settle(tester);

      final scroll =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      final beforeScroll = scroll.position.pixels;
      final beforeFocus = key.currentState!.debugFocus;
      await tester.drag(
        find.byKey(const Key('profile_cover_view_phone')),
        const Offset(0, -80),
      );
      await _settle(tester);
      expect(key.currentState!.debugFocus, beforeFocus);
      expect(scroll.position.pixels, greaterThan(beforeScroll));
    });

    // Width: desktop view left and width, phone view left and width.
    for (final (width, desktop, phone) in const [
      (390.0, (21.0, 348.0), (21.0, 254.0)),
      (1440.0, (144.0, 832.0), (1010.0, 390.0)),
    ]) {
      testWidgets('both views stand in place at $width and show the safe area',
          (tester) async {
        tester.view.physicalSize = Size(width, 1500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_withIslandProviders(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProfileCoverPlacementScreen(
            bytes: _smallPng(),
            fileName: 'small.png',
            portraitBuilder: (_) => const Placeholder(),
            onUseCover: (_, __, ___) async => true,
          ),
        )));
        await _settle(tester);
        for (final (view, (left, size)) in [
          ('desktop', desktop),
          ('phone', phone),
        ]) {
          final rect =
              tester.getRect(find.byKey(Key('profile_cover_view_$view')));
          expect(rect.left, closeTo(left, 1), reason: view);
          expect(rect.width, closeTo(size, 1), reason: view);
        }
        expect(find.byType(Placeholder), findsNWidgets(2));
        for (final on in [false, true]) {
          if (on) {
            await tester.tap(find.byKey(const Key('profile_cover_safe_area')));
            await _settle(tester);
          }
          expect(
              tester
                  .widget<KubusCheckSquare>(
                      find.byKey(const Key('profile_cover_safe_area_square')))
                  .value,
              on);
          for (final view in ['desktop', 'phone']) {
            expect(find.byKey(Key('profile_cover_view_${view}_safe_area')),
                on ? findsOneWidget : findsNothing);
          }
        }
      });
    }

    testWidgets('a very wide window shows the 1440 page, centred',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<Rect> desktopView(double width) async {
        tester.view.physicalSize = Size(width, 1100);
        await tester.pumpWidget(_withIslandProviders(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProfileCoverPlacementScreen(
            key: ValueKey(width),
            bytes: _smallPng(),
            fileName: 'small.png',
            portraitBuilder: (_) => const ColoredBox(color: Colors.black),
            onUseCover: (_, __, ___) async => true,
          ),
        )));
        await _settle(tester);
        return tester
            .getRect(find.byKey(const Key('profile_cover_view_desktop')));
      }

      final drawn = await desktopView(1440);
      for (final width in <double>[1500, 1920, 2560]) {
        final wide = await desktopView(width);
        expect(wide.left, closeTo(drawn.left + (width - 1440) / 2, .6),
            reason: '$width');
        expect(wide.width, closeTo(drawn.width, .6), reason: '$width');
      }
    });

    testWidgets('Reset restores the aspect-specific starting placement',
        (tester) async {
      final key = GlobalKey<ProfileCoverPlacementScreenState>();
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfileCoverPlacementScreen(
          key: key,
          bytes: _smallPng(),
          fileName: 'wide.png',
          portraitBuilder: (_) => const SizedBox.expand(),
          onUseCover: (_, __, ___) async => true,
        ),
      )));
      await _settle(tester);
      final slider = find.byKey(const Key('profile_cover_zoom'));
      await tester.ensureVisible(slider);
      final sliderRect = tester.getRect(slider);
      await tester.tapAt(Offset(sliderRect.right - 8, sliderRect.center.dy));
      await _settle(tester);
      await tester.ensureVisible(find.byKey(const Key('profile_cover_reset')));
      await tester.tap(find.byKey(const Key('profile_cover_reset')));
      await _settle(tester);

      expect(key.currentState!.debugZoom, 1);
      expect(key.currentState!.debugFocus.dy, closeTo(0.35, 0.001));
    });

    testWidgets('keeps the selected placement after upload failure and retries',
        (tester) async {
      final semantics = tester.ensureSemantics();
      _useTallPhoneSurface(tester);
      final key = GlobalKey<ProfileCoverPlacementScreenState>();
      var attempts = 0;
      final gate = Completer<bool>();
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfileCoverPlacementScreen(
          key: key,
          bytes: _smallPng(),
          fileName: 'wide.png',
          portraitBuilder: (_) => const SizedBox.expand(),
          onUseCover: (_, __, ___) {
            attempts++;
            if (attempts == 1) return gate.future;
            return Future<bool>.value(true);
          },
        ),
      )));
      await _settle(tester);
      final slider = find.byKey(const Key('profile_cover_zoom'));
      await tester.ensureVisible(slider);
      final sliderRect = tester.getRect(slider);
      await tester.tapAt(Offset(sliderRect.right - 8, sliderRect.center.dy));
      await _settle(tester);
      final focus = key.currentState!.debugFocus;
      final zoom = key.currentState!.debugZoom;

      await tester.ensureVisible(find.byKey(const Key('profile_cover_use')));
      await tester.tap(find.byKey(const Key('profile_cover_use')));
      await _settle(tester);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(ProfileCoverPlacementScreen)))!;
      final busyAction =
          find.bySemanticsLabel(l10n.profileCoverPlacementUseCover);
      expect(busyAction, findsOneWidget);
      var busyNode = tester.getSemantics(busyAction);
      final busyFlags = busyNode.getSemanticsData().flagsCollection;
      expect(busyFlags.isButton, isTrue);
      expect(busyFlags.isEnabled, Tristate.isFalse);
      expect(busyNode.label, l10n.profileCoverPlacementUseCover);
      expect(busyNode.value, l10n.commonLoading);
      await tester.tap(find.byKey(const Key('profile_cover_use')));
      expect(attempts, 1);
      gate.complete(false);
      await _settle(tester);
      expect(find.text('Cover image upload failed. Please try again.'),
          findsOneWidget);
      final restoredAction = find.bySemanticsLabel(l10n.commonRetry);
      expect(restoredAction, findsOneWidget);
      busyNode = tester.getSemantics(restoredAction);
      expect(busyNode.value, isEmpty,
          reason: 'loading is announced only while the upload is pending');
      expect(key.currentState!.debugFocus, focus);
      expect(key.currentState!.debugZoom, zoom);

      await tester.tap(find.byKey(const Key('profile_cover_retry')));
      await _settle(tester);
      expect(attempts, 2);
      semantics.dispose();
    });

    testWidgets('a permanently disabled square action has no loading value',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final theme = ThemeProvider();
      await tester.pumpWidget(MaterialApp(
        theme: theme.darkTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: KubusSquareButton(
            label: 'Disabled action',
            onPressed: null,
          ),
        ),
      ));

      final disabled =
          tester.getSemantics(find.bySemanticsLabel('Disabled action'));
      final flags = disabled.getSemanticsData().flagsCollection;
      expect(flags.isButton, isTrue);
      expect(flags.isEnabled, Tristate.isFalse);
      expect(disabled.value, isEmpty);
      semantics.dispose();
    });

    testWidgets('closes an idle placement when its account changes',
        (tester) async {
      _useTallPhoneSurface(tester);
      AccountSessionFixture.start(accountId: 'cover-account-a');
      addTearDown(AccountSessionFixture.end);
      AccountCacheStore.bindAccount('cover-account-a');
      addTearDown(() => AccountCacheStore.bindAccount(''));
      final profile = ProfileProvider()
        ..setCurrentUser(_profileForAccount('cover-account-a'));

      await tester.pumpWidget(_withIslandProviders(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const Key('open_cover_placement'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileCoverPlacementScreen(
                      bytes: _smallPng(),
                      fileName: 'wide.png',
                      portraitBuilder: (_) => const SizedBox.expand(),
                      onUseCover: (_, __, ___) async => true,
                    ),
                  ),
                ),
                child: const Text('Profile editor'),
              ),
            ),
          ),
        ),
        profile: profile,
      ));
      await tester.tap(find.byKey(const Key('open_cover_placement')));
      await _settle(tester);
      expect(find.byKey(const Key('profile_cover_view_phone')), findsOneWidget);

      AccountCacheStore.bindAccount('cover-account-b');
      AccountSessionFixture.start(accountId: 'cover-account-b');
      profile.setCurrentUser(_profileForAccount('cover-account-b'));
      await _settle(tester);

      expect(find.text('Profile editor'), findsOneWidget);
      expect(find.byKey(const Key('profile_cover_view_phone')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('closes during upload and drops the stale save result',
        (tester) async {
      _useTallPhoneSurface(tester);
      AccountSessionFixture.start(accountId: 'cover-account-a');
      addTearDown(AccountSessionFixture.end);
      AccountCacheStore.bindAccount('cover-account-a');
      addTearDown(() => AccountCacheStore.bindAccount(''));
      final profile = ProfileProvider()
        ..setCurrentUser(_profileForAccount('cover-account-a'));
      final entered = Completer<void>();
      final response = Completer<bool>();
      var saves = 0;
      await tester.pumpWidget(_withIslandProviders(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const Key('open_cover_placement'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileCoverPlacementScreen(
                      bytes: _smallPng(),
                      fileName: 'wide.png',
                      portraitBuilder: (_) => const SizedBox.expand(),
                      onUseCover: (_, __, routeIsCurrent) async {
                        entered.complete();
                        final saved = await response.future;
                        if (!saved || !routeIsCurrent()) return false;
                        saves++;
                        return true;
                      },
                    ),
                  ),
                ),
                child: const Text('Profile editor'),
              ),
            ),
          ),
        ),
        profile: profile,
      ));
      await tester.tap(find.byKey(const Key('open_cover_placement')));
      await _settle(tester);
      await tester.ensureVisible(find.byKey(const Key('profile_cover_use')));
      await tester.tap(find.byKey(const Key('profile_cover_use')));
      await _settle(tester);
      await tester
          .runAsync(() => entered.future.timeout(const Duration(seconds: 5)));

      AccountCacheStore.bindAccount('cover-account-b');
      AccountSessionFixture.start(accountId: 'cover-account-b');
      profile.setCurrentUser(_profileForAccount('cover-account-b'));
      response.complete(true);
      await _settle(tester);

      expect(find.text('Profile editor'), findsOneWidget);
      expect(find.byKey(const Key('profile_cover_view_phone')), findsNothing);
      expect(saves, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('failed picture read shows Retry and another picture can open',
        (tester) async {
      _useTallPhoneSurface(tester);
      _useTallPhoneSurface(tester);
      var selectedBytes = Uint8List.fromList([0, 1, 2, 3]);
      GlobalKey<ProfileCoverPlacementScreenState>? placementKey;
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const Key('choose_another_picture'),
              onPressed: () {
                placementKey = GlobalKey<ProfileCoverPlacementScreenState>();
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileCoverPlacementScreen(
                      key: placementKey,
                      bytes: selectedBytes,
                      fileName: 'selected.png',
                      portraitBuilder: (_) => const SizedBox.expand(),
                      onUseCover: (_, __, ___) async => true,
                    ),
                  ),
                );
              },
              child: const Text('Choose another picture'),
            ),
          ),
        ),
      )));
      await tester.tap(find.byKey(const Key('choose_another_picture')));
      await _settle(tester);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ProfileCoverPlacementScreen)),
      )!;
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      expect(find.text(l10n.profileEditPickImageFailedToast), findsNothing);
      expect(placementKey!.currentState!.debugInspectionAttempts, 1);
      final failedPicture = selectedBytes;

      await tester.tap(find.byKey(const Key('profile_cover_inspect_retry')));
      await _settle(tester);
      expect(placementKey!.currentState!.debugInspectionAttempts, 2);
      expect(
        identical(placementKey!.currentState!.widget.bytes, failedPicture),
        isTrue,
      );
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);

      selectedBytes = _smallPng();
      await tester.tap(find.byKey(const Key('page_back')));
      await _settle(tester);
      expect(find.byKey(const Key('choose_another_picture')), findsOneWidget);
      await tester.tap(find.byKey(const Key('choose_another_picture')));
      await _settle(tester);
      expect(find.text(l10n.commonDidNotLoad), findsNothing);
      expect(find.byKey(const Key('profile_cover_view_phone')), findsOneWidget);
    });

    testWidgets(
        'cover placement keeps one Back while loading, failed and ready',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      var selectedBytes = _widePng();
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const Key('open_cover_for_wide_review'),
              onPressed: () {
                final key = GlobalKey<ProfileCoverPlacementScreenState>();
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileCoverPlacementScreen(
                      key: key,
                      bytes: selectedBytes,
                      fileName: 'wide.png',
                      portraitBuilder: (_) => const SizedBox.expand(),
                      onUseCover: (_, __, ___) async => true,
                    ),
                  ),
                );
              },
              child: const Text('Open wide cover'),
            ),
          ),
        ),
      )));

      for (final state in <String>['loading', 'failed', 'ready']) {
        selectedBytes =
            state == 'failed' ? Uint8List.fromList([0, 1, 2]) : _widePng();
        await tester.tap(find.byKey(const Key('open_cover_for_wide_review')));
        await tester.pump();
        if (state != 'loading') await _settle(tester);
        if (state == 'loading') {
          expect(
            find.byKey(const Key('profile_cover_view_phone')),
            findsNothing,
            reason: 'the first frame is still inspecting the picture',
          );
        }
        for (final width in <double>[1023, 1024, 2000]) {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          await tester.pump();
          if (state != 'loading') await _settle(tester);
          expect(find.byTooltip('Back'), findsOneWidget,
              reason: '$state at $width');
          if (state == 'failed') {
            final l10n = AppLocalizations.of(
              tester.element(find.byType(ProfileCoverPlacementScreen)),
            )!;
            expect(find.text(l10n.commonDidNotLoad), findsOneWidget,
                reason: '$width');
          }
          if (state == 'ready' && width == 2000) {
            final view = find.byKey(const Key('profile_cover_view_desktop'));
            expect(view, findsOneWidget);
            await tester.drag(view, const Offset(-40, 0));
            await _settle(tester);
            await tester.tap(find.byTooltip('Back'));
            await _settle(tester);
            expect(find.text('Leave without saving?'), findsOneWidget);
            await tester.tap(find.text('Keep editing'));
            await _settle(tester);
            expect(find.byTooltip('Back'), findsOneWidget);
          }
        }
        await tester.tap(find.byKey(const Key('page_back')));
        await _settle(tester);
        // The moved picture is a change, so Back asks once more.
        if (state == 'ready') {
          await tester.tap(find.text('Leave'));
          await _settle(tester);
        }
        expect(find.byKey(const Key('open_cover_for_wide_review')),
            findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('asks before leaving a changed placement', (tester) async {
      _useTallPhoneSurface(tester);
      final key = GlobalKey<ProfileCoverPlacementScreenState>();
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => ProfileCoverPlacementScreen(
                    key: key,
                    bytes: _widePng(),
                    fileName: 'wide.png',
                    portraitBuilder: (_) => const SizedBox.expand(),
                    onUseCover: (_, __, ___) async => true,
                  ),
                ),
              ),
              child: const Text('Open placement'),
            ),
          ),
        ),
      )));
      await tester.tap(find.text('Open placement'));
      await _settle(tester);
      await tester.drag(
        find.byKey(const Key('profile_cover_view_phone')),
        const Offset(-40, 0),
      );
      await _settle(tester);
      expect(key.currentState!.debugFocus.dx, greaterThan(0.5));
      await tester.tap(find.byKey(const Key('page_back')));
      await _settle(tester);

      expect(find.text('Leave without saving?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await _settle(tester);
      expect(find.text('Cover picture'), findsOneWidget);
    });

    testWidgets(
        'has named adjustable views, keyboard movement, and no overflow at 320px with Slovene 200% text',
        (tester) async {
      final key = GlobalKey<ProfileCoverPlacementScreenState>();
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_withIslandProviders(MaterialApp(
        locale: const Locale('sl'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: ProfileCoverPlacementScreen(
            key: key,
            bytes: _widePng(),
            fileName: 'wide.png',
            portraitBuilder: (_) => const SizedBox.expand(),
            onUseCover: (_, __, ___) async => true,
          ),
        ),
      )));
      await _settle(tester);
      expect(find.text('Naslovna slika'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final views = tester.getSemantics(find.byKey(
        const Key('profile_cover_view_phone'),
      ));
      expect(views.label, contains('Telefon'));
      expect(views.value, '100%');

      await tester.tap(find.byKey(const Key('profile_cover_view_phone')));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(tester);
      // The key pushes the picture, as a drag does: pushed right, its left part shows.
      expect(key.currentState!.debugFocus.dx, lessThan(0.5));
      semantics.dispose();
    });
  });
}
