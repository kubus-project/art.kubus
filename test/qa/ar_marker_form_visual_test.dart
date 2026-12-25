import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/art/ar_marker_form.dart';
import 'package:art_kubus/screens/art/ar_sheets.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../support/qa_font_loader.dart';

final _frameRoot = Platform.environment['KUBUS_AR_FORM_FRAMES'];
const _viewports = <String, (Size, double)>{
  '320-text2': (Size(320, 760), 2),
  '390': (Size(390, 844), 1),
  '1440': (Size(1440, 960), 1),
};
const _states = <String>['empty', 'filled', 'problem', 'saving'];

final _artwork = Artwork(
  id: 'art-1',
  title: 'Garden on the wall',
  artist: 'Miron',
  description: 'A forest grows out of the plaster.',
  position: const LatLng(46.05, 14.5),
  category: 'Mural',
  rewards: 0,
  createdAt: DateTime(2026, 12, 1),
);

class _PickedModel extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult(<PlatformFile>[
        PlatformFile(
          name: 'garden.glb',
          size: 4,
          bytes: Uint8List.fromList(<int>[0x67, 0x6c, 0x62, 0]),
        ),
      ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (_frameRoot == null || _frameRoot!.isEmpty) {
    test(
      'AR marker form frames',
      () {},
      skip: 'Set KUBUS_AR_FORM_FRAMES to write the form frame matrix.',
    );
    return;
  }

  setUpAll(() async {
    Directory(_frameRoot!).createSync(recursive: true);
    await QaFontLoader.ensureLoaded();
  });

  for (final viewport in _viewports.entries) {
    for (final brightness in Brightness.values) {
      for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
        for (final state in _states) {
          testWidgets(
            'AR marker form $state ${viewport.key} ${brightness.name} ${locale.languageCode}',
            (tester) async {
              final oldDebugPaintSizeEnabled = debugPaintSizeEnabled;
              final oldDebugPaintBaselinesEnabled = debugPaintBaselinesEnabled;
              final oldDebugPaintLayerBordersEnabled =
                  debugPaintLayerBordersEnabled;
              final oldDebugRepaintRainbowEnabled = debugRepaintRainbowEnabled;
              debugPaintSizeEnabled = false;
              debugPaintBaselinesEnabled = false;
              debugPaintLayerBordersEnabled = false;
              debugRepaintRainbowEnabled = false;
              addTearDown(() {
                debugPaintSizeEnabled = oldDebugPaintSizeEnabled;
                debugPaintBaselinesEnabled = oldDebugPaintBaselinesEnabled;
                debugPaintLayerBordersEnabled =
                    oldDebugPaintLayerBordersEnabled;
                debugRepaintRainbowEnabled = oldDebugRepaintRainbowEnabled;
              });

              final size = viewport.value.$1;
              final textScale = viewport.value.$2;
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);
              FilePicker.platform = _PickedModel();

              final themeProvider = ThemeProvider();
              final pending = Completer<ArtMarker?>();
              addTearDown(() {
                if (!pending.isCompleted) pending.complete(null);
              });
              final title = locale.languageCode == 'sl'
                  ? 'Vrt na steni'
                  : 'Garden on the wall';
              final description = locale.languageCode == 'sl'
                  ? 'Gozd raste iz ometa.'
                  : 'A forest grows out of the plaster.';
              final subject = MarkerSubjectOption(
                type: MarkerSubjectType.artwork,
                id: 'art-1',
                title: title,
                subtitle: description,
                metadata: const <String, dynamic>{
                  'artist': 'Miron',
                  'arEnabled': false,
                },
              );
              await tester.pumpWidget(
                ChangeNotifierProvider<ProfileProvider>(
                  create: (_) => ProfileProvider(),
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    locale: locale,
                    localizationsDelegates:
                        AppLocalizations.localizationsDelegates,
                    supportedLocales: AppLocalizations.supportedLocales,
                    theme: themeProvider.lightTheme,
                    darkTheme: themeProvider.darkTheme,
                    themeMode: brightness == Brightness.dark
                        ? ThemeMode.dark
                        : ThemeMode.light,
                    home: MediaQuery(
                      data: MediaQueryData(
                        size: size,
                        textScaler: TextScaler.linear(textScale),
                      ),
                      child: Builder(
                        builder: (context) => Scaffold(
                          body: Center(
                            child: TextButton(
                              onPressed: () {
                                final l10n = AppLocalizations.of(context)!;
                                showAccountKubusSheet<void>(
                                  context: context,
                                  title: l10n.arCreateUploadTitle,
                                  builder: (_) => ArArtworkLocationMarkerForm(
                                    location: const LatLng(46.05, 14.5),
                                    works: (
                                      artworks: <Artwork>[_artwork],
                                      subjects: <MarkerSubjectOption>[subject],
                                      failed: false,
                                    ),
                                    reload: () async =>
                                        fail('nothing asked for another read'),
                                    createMarker: ({
                                      required artwork,
                                      required modelData,
                                      required filename,
                                      required scale,
                                      required isPublic,
                                      required metadata,
                                      required tags,
                                      required createdBy,
                                      required activationRadiusMeters,
                                      required rotation,
                                    }) async {
                                      if (state == 'saving') {
                                        return pending.future;
                                      }
                                      return null;
                                    },
                                    walletAddress: () => null,
                                    onCreated: (_, __, ___) {},
                                  ),
                                );
                              },
                              child: const Text('Open form'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await tester.tap(find.text('Open form'));
              await tester.pumpAndSettle();
              final l10n = AppLocalizations.of(
                tester.element(find.byType(ArArtworkLocationMarkerForm)),
              )!;

              if (state != 'empty') {
                final pick = find.text(l10n.arCreateSelectModelButton);
                await tester.ensureVisible(pick.first);
                await tester.tap(pick.first);
                await tester.pumpAndSettle();
              }
              if (state == 'filled') {
                await tester.enterText(
                  find.byType(TextFormField).first,
                  locale.languageCode == 'sl'
                      ? 'Označevalec vrta'
                      : 'Garden marker',
                );
              }
              if (state == 'problem' || state == 'saving') {
                final submit = find.text(l10n.arCreateUploadAndCreateButton);
                await tester.ensureVisible(submit.first);
                await tester.tap(submit.first);
                await tester.pump(const Duration(milliseconds: 200));
                if (state == 'problem') {
                  await tester.pump(const Duration(milliseconds: 100));
                }
              }

              final image = await tester.runAsync(() async {
                final layer =
                    tester.binding.renderViews.first.debugLayer! as OffsetLayer;
                final frame = await layer.toImage(Offset.zero & size);
                final png = await frame.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                frame.dispose();
                return png!.buffer.asUint8List();
              });
              final suffix = [
                state,
                viewport.key,
                brightness.name,
                locale.languageCode,
              ].join('-');
              File('$_frameRoot/$suffix.png').writeAsBytesSync(image!);
              expect(tester.takeException(), isNull);
              await tester.pumpWidget(const SizedBox.shrink());
            },
          );
        }
      }
    }
  }
}
