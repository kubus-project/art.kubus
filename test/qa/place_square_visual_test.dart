import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/detail/close_by_row.dart';
import 'package:art_kubus/widgets/detail/place_square.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../support/qa_font_loader.dart';

final _frameRoot = Platform.environment['KUBUS_PLACE_SQUARE_FRAMES'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  if (_frameRoot == null || _frameRoot!.trim().isEmpty) {
    test(
      'R77 place square fallback and Close by frames',
      () {},
      skip: 'Set KUBUS_PLACE_SQUARE_FRAMES to write the R77 frames.',
    );
    return;
  }

  testWidgets('R77 fallback and Close by row frame matrix', (tester) async {
    Directory(_frameRoot!).createSync(recursive: true);
    const sizes = [390.0, 900.0, 1440.0];
    for (final width in sizes) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        for (final locale in const [Locale('en'), Locale('sl')]) {
          await _capturePair(
            tester,
            width: width,
            brightness: brightness,
            locale: locale,
            textScale: 1,
          );
        }
      }
    }
    await _capturePair(
      tester,
      width: 320,
      brightness: Brightness.light,
      locale: const Locale('sl'),
      textScale: 2,
    );
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _capturePair(
  WidgetTester tester, {
  required double width,
  required Brightness brightness,
  required Locale locale,
  required double textScale,
}) async {
  tester.view.physicalSize = Size(width * 2, 1000 * 2);
  tester.view.devicePixelRatio = 2;
  final mode = brightness == Brightness.dark ? 'dark' : 'light';
  final language = locale.languageCode;
  final squareSize = width >= 600 ? 254.0 : 167.5;
  final rowWidth = width >= 1000 ? width : width - 42;

  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: brightness == Brightness.dark
          ? ThemeProvider().darkTheme
          : ThemeProvider().lightTheme,
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 1000),
            devicePixelRatio: 2,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RepaintBoundary(
                  key: const Key('place-square-frame'),
                  child: PlaceSquare(
                    marker: _marker('current-work', 14.5058),
                    size: squareSize,
                    onOpenMap: () {},
                    forceStaticFallback: true,
                  ),
                ),
                const SizedBox(height: 34),
                SizedBox(
                  width: rowWidth,
                  child: RepaintBoundary(
                    key: const Key('close-by-row-frame'),
                    child: CloseByRow(
                      artworkId: 'current-work',
                      place: const LatLng(46.0569, 14.5058),
                      onOpenWork: (_) {},
                      readNearby: (_) async => [
                        _marker('near-1', 14.5068),
                        _marker('near-2', 14.5082),
                        _marker('near-3', 14.5100),
                      ],
                      readBlockedAuthors: () async => <String>{},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(
    () => MarkerModelSheet.load(brightness == Brightness.dark),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump();

  await _writeFrame(
    tester,
    find.byKey(const Key('place-square-frame')),
    'place-square-${width.toInt()}-$mode-$language.png',
  );
  await _writeFrame(
    tester,
    find.byKey(const Key('close-by-row-frame')),
    'close-by-${width.toInt()}-$mode-$language.png',
  );
}

Future<void> _writeFrame(
  WidgetTester tester,
  Finder finder,
  String name,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(finder);
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Could not encode $name.');
      File('$_frameRoot/$name').writeAsBytesSync(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

ArtMarker _marker(String id, double longitude) => ArtMarker(
      id: 'marker-$id',
      name: id == 'current-work' ? 'Blue eye' : 'Mosaic work $id',
      description: '',
      position: LatLng(46.0569, longitude),
      artworkId: id,
      type: ArtMarkerType.artwork,
      category: 'Mosaic',
      createdAt: DateTime.utc(2026),
      createdBy: 'creator-1',
    );
