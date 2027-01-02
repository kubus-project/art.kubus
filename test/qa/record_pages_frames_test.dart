import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/utils/programme_schedule.dart';
import 'package:art_kubus/widgets/detail/record_date_square.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:art_kubus/widgets/map/map_record_drawing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/profile_image_http_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final frameRoot = Platform.environment['KUBUS_RECORD_FRAMES'];
  if (frameRoot == null || frameRoot.isEmpty) {
    test(
      'record opening frames are opt-in',
      () {},
      skip: 'Set KUBUS_RECORD_FRAMES to write record opening screenshots.',
    );
    return;
  }

  final output = Directory(frameRoot);
  late ProfileImageHttpFixture pictures;

  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('sl');
    output.createSync(recursive: true);
    pictures = ProfileImageHttpFixture();
    final wide = await pictures.imageBytes(width: 960, height: 540);
    pictures.registerImage('cover.png', wide);
  });

  testWidgets('writes institution, event and exhibition opening frames', (
    tester,
  ) async {
    final previousImageClient = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => pictures.createHttpClient(null);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cases = <String>['institution', 'event', 'exhibition'];
    const sizes = <Size>[Size(390, 844), Size(1440, 900)];
    const appearances = <({Brightness brightness, Locale locale})>[
      (brightness: Brightness.light, locale: Locale('en')),
      (brightness: Brightness.dark, locale: Locale('sl')),
    ];
    for (final kind in cases) {
      for (final hasPhoto in [false, true]) {
        for (final size in sizes) {
          for (final appearance in appearances) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            final projection = ProgrammeScheduleProjection.forEvent(
              KubusEvent(
                id: 'record-frame-event',
                title: 'Record opening frame',
                startsAt: DateTime(2026, 12, 31, 18),
                endsAt: DateTime(2027, 1, 2, 20),
              ),
              locale: appearance.locale.languageCode,
              now: DateTime(2026, 12, 26),
              use24HourFormat: true,
              formatTime: (_, {required use24HourFormat}) => '18:00',
              words: const ProgrammeRangeWords(
                fromDay: _same,
                untilDay: _same,
                untilTime: _same,
              ),
            );
            final square = kind == 'institution'
                ? const MapRecordDrawing(
                    type: ArtMarkerType.institution,
                    recordId: 'record-frame-institution',
                  )
                : RecordDateSquare(
                    projection: projection,
                    exhibition: kind == 'exhibition',
                  );
            final label = switch (kind) {
              'institution' => appearance.locale.languageCode == 'sl'
                  ? 'Institucija'
                  : 'Institution',
              'event' =>
                appearance.locale.languageCode == 'sl' ? 'Dogodek' : 'Event',
              _ => appearance.locale.languageCode == 'sl'
                  ? 'Razstava'
                  : 'Exhibition',
            };
            const boundaryKey = ValueKey<String>('record-frame');
            await tester.pumpWidget(
              MaterialApp(
                locale: appearance.locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                theme: ThemeData(
                  brightness: appearance.brightness,
                  useMaterial3: true,
                ),
                home: Scaffold(
                  body: RepaintBoundary(
                    key: boundaryKey,
                    child: RecordOpening(
                      picture: hasPhoto
                          ? const RecordOpeningPicture(
                              url: 'https://example.test/cover.png',
                              semanticLabel: 'Record opening photograph',
                            )
                          : null,
                      square: square,
                      kindLine: Text(label),
                      name: kind == 'institution'
                          ? 'Muzej sodobne umetnosti Metelkova'
                          : 'A long record name across two lines',
                      actions: [
                        OutlinedButton(
                          onPressed: () {},
                          child: const Text('Save'),
                        ),
                      ],
                      description: const Text('A record opening frame.'),
                      phoneTextBesideSquare: const Text(
                        'Ljubljana · Open on map',
                      ),
                      facts: const <Widget>[Text('Admission information')],
                    ),
                  ),
                ),
              ),
            );
            for (var frame = 0; frame < 5; frame++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            if (hasPhoto) {
              for (var frame = 0; frame < 8; frame++) {
                await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 25)),
                );
                await tester.pump(const Duration(milliseconds: 100));
              }
            }
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(boundaryKey),
            );
            // Encoding and writing need real time.
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 1);
              final data =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              await File(
                '${output.path}${Platform.pathSeparator}$kind-'
                '${hasPhoto ? 'photo' : 'drawing'}-'
                '${size.width.toInt()}-'
                '${appearance.brightness.name}-'
                '${appearance.locale.languageCode}.png',
              ).writeAsBytes(data!.buffer.asUint8List());
              image.dispose();
            });
          }
        }
      }
    }
    debugNetworkImageHttpClientProvider = previousImageClient;
    expect(tester.takeException(), isNull);
  });
}

String _same(String value) => value;
