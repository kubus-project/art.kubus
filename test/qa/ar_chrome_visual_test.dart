import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/art/ar_blocked_page.dart';
import 'package:art_kubus/screens/art/ar_chrome.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/art/ar_sheets.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/qa_font_loader.dart';

const _frameRoot = String.fromEnvironment(
  'AR_CHROME_FRAMES',
  defaultValue:
      r'G:\WorkingDATA\art.kubus\output\release-0.8.9\ultracode\opus-20261221\frames\ar',
);

const _viewports = <String, Size>{
  '320': Size(320, 640),
  '390': Size(390, 844),
  '900': Size(900, 760),
  '1440': Size(1440, 900),
};

const _modeIds = <String>['scan', 'place', 'view', 'create'];

Future<void> _captureSheet(
  WidgetTester tester, {
  required String name,
  required Brightness brightness,
  required Locale locale,
  required String Function(AppLocalizations) title,
  Widget Function(AppLocalizations, BuildContext)? titleContent,
  required Widget Function(AppLocalizations, BuildContext) content,
}) async {
  const size = Size(390, 844);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final themeProvider = ThemeProvider();
  await tester.pumpWidget(
    ChangeNotifierProvider<ProfileProvider>(
      create: (_) => ProfileProvider(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark
            ? themeProvider.darkTheme
            : themeProvider.lightTheme,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            final l10n = AppLocalizations.of(context)!;
            return Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showAccountKubusSheet<void>(
                    context: context,
                    title: title(l10n),
                    titleContent: titleContent?.call(l10n, context) ??
                        ArSheetTitle(title: title(l10n)),
                    builder: (sheetContext) => content(l10n, sheetContext),
                  ),
                  child: const Text('Open sheet'),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open sheet'));
  await tester.pumpAndSettle();
  final image = await tester.runAsync(() async {
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    final frame = await layer.toImage(Offset.zero & size);
    final png = await frame.toByteData(format: ui.ImageByteFormat.png);
    frame.dispose();
    return png!.buffer.asUint8List();
  });
  File(
    '$_frameRoot/sheet-$name-390-${brightness.name}-${locale.languageCode}.png',
  ).writeAsBytesSync(image!);
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox.shrink());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final themeProvider = ThemeProvider();

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(_frameRoot).createSync(recursive: true);
  });

  Future<void> captureChrome(
    WidgetTester tester, {
    required Size size,
    required Brightness brightness,
    required Locale locale,
    required double textScale,
    required String modeId,
    bool placePreview = false,
    bool captureProgress = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = brightness == Brightness.dark
        ? themeProvider.darkTheme
        : themeProvider.lightTheme;

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            final l10n = AppLocalizations.of(context)!;
            final colors = KubusFamilyColors.of(context);
            final names = <String, String>{
              'scan': l10n.arModeScanName,
              'place': l10n.arModePlaceName,
              'view': l10n.arModeViewName,
              'create': l10n.arModeCreateName,
            };
            final icons = <String, IconData>{
              'scan': Icons.qr_code_scanner,
              'place': Icons.add_location,
              'view': Icons.layers,
              'create': Icons.camera_alt,
            };
            final mode = names[modeId]!;
            final guidance = captureProgress
                ? ArContextualGuidance(
                    key: const ValueKey<String>('capture'),
                    message: l10n.spatialCaptureGuideDetails,
                    capture: ArCaptureReadout(
                      coverage: 0.62,
                      detail: l10n.spatialCaptureTrackedViews(
                        18,
                        l10n.spatialCaptureRgbPose,
                      ),
                    ),
                    transfer: ArTransferReadout(
                      label: l10n.spatialTransferUploading(12, 40),
                      fraction: 0.3,
                    ),
                  )
                : ArContextualGuidance(
                    key: ValueKey<String>(modeId),
                    message: placePreview
                        ? l10n.arPlacementAdjustHint
                        : modeId == 'scan'
                            ? l10n.arStatusScanning
                            : l10n.arTrackingInitializing,
                    linkLabel: l10n.arPlacedLink(3),
                    onLink: () {},
                  );

            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: true,
              ),
              child: Material(
                color: colors.ground,
                child: ArScreenChrome(
                  cameraLabel: l10n.arCameraViewLabel,
                  cameraSurface: ColoredBox(
                    color: colors.ground,
                    child: Center(
                      child: Container(
                        width: size.width < 600 ? 144 : 260,
                        height: size.width < 600 ? 188 : 320,
                        decoration: BoxDecoration(
                          color: colors.secondary,
                          border: Border.all(color: colors.ink, width: 3),
                        ),
                      ),
                    ),
                  ),
                  header: ArStatusHeader(
                    statusLabel: modeId == 'scan'
                        ? l10n.arStatusScanning
                        : l10n.arStatusTracking,
                    statusAccent: colors.ink,
                    onBack: () {},
                    backTooltip: l10n.commonBack,
                    onOpenMore: () {},
                    moreTooltip: l10n.arMoreActions,
                    onToggleFlash: modeId == 'scan' ? () {} : null,
                    flashTooltip: l10n.arToggleFlash,
                  ),
                  guidance: () => guidance,
                  controls: ArControlsRegion(
                    primaryAction: modeId == 'view'
                        ? null
                        : ArPrimaryAction(
                            label: placePreview
                                ? l10n.arPlacementConfirm
                                : modeId == 'scan'
                                    ? l10n.arChooseWorkAction
                                    : mode,
                            icon: placePreview ? Icons.check : icons[modeId]!,
                            onPressed:
                                placePreview || modeId == 'scan' ? () {} : null,
                          ),
                    choices: modeId == 'view'
                        ? [
                            ArTextChoice(
                              label: '11/2026',
                              selected: true,
                              onSelected: () {},
                            ),
                            ArTextChoice(
                              label: '10/2026',
                              selected: false,
                              onSelected: () {},
                            ),
                          ]
                        : const [],
                    secondaryActions: placePreview
                        ? [
                            ArSecondaryAction(
                              label: l10n.commonCancel,
                              icon: Icons.close,
                              onPressed: () {},
                            ),
                            ArSecondaryAction(
                              label: l10n.arPlacementRotate,
                              icon: Icons.rotate_right,
                              onPressed: () {},
                            ),
                            ArSecondaryAction(
                              label: l10n.arPlacementScaleUp,
                              icon: Icons.add,
                              onPressed: () {},
                            ),
                            ArSecondaryAction(
                              label: l10n.arPlacementScaleDown,
                              icon: Icons.remove,
                              onPressed: () {},
                            ),
                          ]
                        : const [],
                  ),
                  modeDock: ArModeDock(
                    modes: [
                      for (final id in _modeIds)
                        ArModeOption(
                          id: id,
                          icon: icons[id]!,
                          label: names[id]!,
                        ),
                    ],
                    selectedModeId: modeId,
                    onSelect: (_) {},
                    onBackToMap: () {},
                    backToMapLabel: l10n.arBackToMap,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final image = await tester.runAsync(() async {
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final frame = await layer.toImage(Offset.zero & size);
      final png = await frame.toByteData(format: ui.ImageByteFormat.png);
      frame.dispose();
      return png!.buffer.asUint8List();
    });
    final suffix = [
      modeId,
      if (placePreview) 'preview',
      if (captureProgress) 'coverage-transfer',
      '${size.width.toInt()}',
      brightness == Brightness.dark ? 'dark' : 'light',
      locale.languageCode,
      if (textScale == 2) 'text2',
    ].join('-');
    File('$_frameRoot/$suffix.png').writeAsBytesSync(image!);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }

  for (final viewport in _viewports.entries) {
    for (final brightness in Brightness.values) {
      for (final locale in const [Locale('en'), Locale('sl')]) {
        for (final modeId in _modeIds) {
          final scale = viewport.key == '320' ? 2.0 : 1.0;
          testWidgets(
            'camera chrome $modeId ${viewport.key} ${brightness.name} ${locale.languageCode}',
            (tester) => captureChrome(
              tester,
              size: viewport.value,
              brightness: brightness,
              locale: locale,
              textScale: scale,
              modeId: modeId,
            ),
          );
        }
      }
    }
  }

  for (final viewport in const [Size(390, 844), Size(1440, 900)]) {
    for (final brightness in Brightness.values) {
      for (final locale in const [Locale('en'), Locale('sl')]) {
        testWidgets(
          'Place preview ${viewport.width.toInt()} ${brightness.name} ${locale.languageCode}',
          (tester) => captureChrome(
            tester,
            size: viewport,
            brightness: brightness,
            locale: locale,
            textScale: 1,
            modeId: 'place',
            placePreview: true,
          ),
        );
        testWidgets(
          'Capture coverage and transfer ${viewport.width.toInt()} ${brightness.name} ${locale.languageCode}',
          (tester) => captureChrome(
            tester,
            size: viewport,
            brightness: brightness,
            locale: locale,
            textScale: 1,
            modeId: 'create',
            captureProgress: true,
          ),
        );
      }
    }
  }

  for (final kind in ArBlockedKind.values) {
    for (final brightness in Brightness.values) {
      for (final locale in const [Locale('en'), Locale('sl')]) {
        testWidgets(
          'blocked ${kind.name} ${brightness.name} ${locale.languageCode}',
          (tester) async {
            const size = Size(390, 844);
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            await QaFontLoader.ensureLoaded();
            final themeProvider = ThemeProvider();
            final theme = brightness == Brightness.dark
                ? themeProvider.darkTheme
                : themeProvider.lightTheme;
            await tester.pumpWidget(
              MultiProvider(
                providers: [
                  ChangeNotifierProvider<ProfileProvider>(
                    create: (_) => ProfileProvider(),
                  ),
                  ChangeNotifierProvider<NotificationProvider>(
                    create: (_) => NotificationProvider(),
                  ),
                  ChangeNotifierProvider<CollabProvider>(
                    create: (_) => CollabProvider(),
                  ),
                ],
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: theme,
                  locale: locale,
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: ArBlockedPage(
                    kind: kind,
                    onAllowCamera: () {},
                    onOpenSettings: () {},
                    onRetry: () {},
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final image = await tester.runAsync(() async {
              final layer =
                  tester.binding.renderViews.first.debugLayer! as OffsetLayer;
              final frame = await layer.toImage(Offset.zero & size);
              final png =
                  await frame.toByteData(format: ui.ImageByteFormat.png);
              frame.dispose();
              return png!.buffer.asUint8List();
            });
            File(
              '$_frameRoot/${kind.name}-390-${brightness.name}-'
              '${locale.languageCode}-blocked.png',
            ).writeAsBytesSync(image!);
            expect(find.byType(ArModeDock), findsNothing);
            expect(find.byType(ArStatusHeader), findsNothing);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          },
        );
      }
    }
  }

  for (final brightness in Brightness.values) {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      testWidgets(
        'AR sheets ${brightness.name} ${locale.languageCode}',
        (tester) async {
          await _captureSheet(
            tester,
            name: 'more',
            brightness: brightness,
            locale: locale,
            title: (l10n) => l10n.arMoreActions,
            content: (l10n, _) => ArMoreActionsSheet(
              libraryLabel: l10n.spatialLibraryOpen,
              onOpenLibrary: () {},
              settingsLabel: l10n.arOpenArSettings,
              onOpenSettings: () {},
            ),
          );
          await _captureSheet(
            tester,
            name: 'settings',
            brightness: brightness,
            locale: locale,
            title: (l10n) => l10n.arSettingsTitle,
            content: (l10n, _) => ArSettingsSheet(
              flashLabel: l10n.arFlashControlTitle,
              flash: ValueNotifier<bool>(true),
              onToggleFlash: () {},
              markerAction: ArCreateArtworkLocationMarkerAction(
                onPressed: () {},
              ),
              clearAllLabel: l10n.arClearAllArtworksTitle,
              onClearAll: () {},
              resetLabel: l10n.arResetSessionTitle,
              onReset: () {},
            ),
          );
          await _captureSheet(
            tester,
            name: 'works',
            brightness: brightness,
            locale: locale,
            title: (l10n) => l10n.arWorksTitle,
            content: (l10n, _) => ArArtworkChoiceSheet(
              works: [
                ArArtworkChoice(
                  id: 'frame-work',
                  title: 'The quiet square',
                  artist: 'Nina Artist',
                  coverUrl: null,
                  onPressed: () {},
                ),
              ],
              emptyLabel: l10n.arNoWorksInAr,
              byArtist: l10n.commonByArtist,
            ),
          );
          await _captureSheet(
            tester,
            name: 'works-empty',
            brightness: brightness,
            locale: locale,
            title: (l10n) => l10n.arWorksTitle,
            content: (l10n, _) => ArArtworkChoiceSheet(
              works: const [],
              emptyLabel: l10n.arNoWorksInAr,
              byArtist: l10n.commonByArtist,
            ),
          );
          await _captureSheet(
            tester,
            name: 'works-failed',
            brightness: brightness,
            locale: locale,
            title: (l10n) => l10n.arWorksTitle,
            content: (l10n, _) => ArArtworkChoiceSheet(
              works: const [],
              emptyLabel: l10n.commonDidNotLoad,
              didNotLoad: true,
              retryLabel: l10n.commonRetry,
              onRetry: () {},
              byArtist: l10n.commonByArtist,
            ),
          );
          await _captureSheet(
            tester,
            name: 'placed',
            brightness: brightness,
            locale: locale,
            title: (l10n) => l10n.arPlacedArtworksTitle(1),
            titleContent: (l10n, _) {
              final title = l10n.arPlacedArtworksTitle(1);
              const count = '(1)';
              final countStart = title.lastIndexOf(count);
              final heading = countStart < 0
                  ? title
                  : title.substring(0, countStart).trimRight();
              return ArCountedSheetTitle(title: heading, count: 1);
            },
            content: (l10n, _) => ArPlacedArtworkRow(
              title: 'The quiet square',
              artist: l10n.commonByArtist('Nina Artist'),
              coverUrl: null,
              onOpen: () {},
              onRemove: () {},
              removeLabel: l10n.commonDelete,
            ),
          );
          await _captureSheet(
            tester,
            name: 'details',
            brightness: brightness,
            locale: locale,
            title: (_) => 'The quiet square',
            content: (l10n, _) => ArArtworkDetailsSheet(
              artist: l10n.commonByArtist('Nina Artist'),
              scaleLabel: l10n.arDetailScaleLabel,
              placedLabel: l10n.arDetailPlacedLabel,
              scale: '100%',
              placed: l10n.commonJustNow,
              shareLabel: l10n.arShareButtonLabel,
              likeLabel: l10n.arLikeButtonLabel,
              saveLabel: l10n.arSaveButtonLabel,
              liked: false,
              saved: false,
              onShare: () {},
              onLike: () {},
              onSave: () {},
            ),
          );
        },
      );
    }
  }
}
