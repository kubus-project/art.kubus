import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/task.dart';
import 'package:art_kubus/services/task_service.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:art_kubus/widgets/common/marker_attribution_section.dart';
import 'package:art_kubus/widgets/map/cards/kubus_discovery_card.dart';
import 'package:art_kubus/widgets/map/map_desktop_chrome.dart';
import 'package:art_kubus/widgets/map/map_record_drawing.dart';
import 'package:art_kubus/widgets/map/panels/kubus_detail_panel.dart';
import 'package:art_kubus/widgets/map/panels/marker_info_detail_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../support/qa_font_loader.dart';

/// The map's surfaces on a flat ground that stands for the map. The panel is
/// built from the same parts as the desktop screen, with made-up records.
/// With `KUBUS_MAP_FRAMES` set to a folder it writes the pictures.
void main() {
  final folder = Platform.environment['KUBUS_MAP_FRAMES'];

  // A picture of a real map behind the surfaces, when one is given.
  final ground = Platform.environment['KUBUS_MAP_GROUND'];
  final groundImage =
      ground == null ? null : MemoryImage(File(ground).readAsBytesSync());

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  ArtMarker marker(String title, ArtMarkerType type) => ArtMarker(
        id: 'marker-7',
        name: title,
        description: 'A painted wall beside the river, made in two weeks by '
            'a group of six and repainted every spring since.',
        position: const LatLng(46.05, 14.5),
        type: type,
        createdAt: DateTime(2024),
        createdBy: 'tester',
        metadata: const {
          'subjectCategory': 'Mural',
          'imageAuthor': 'Ana Novak',
          'imageLicense': 'CC BY-SA 4.0',
          'sourceAttribution': 'OpenStreetMap contributors',
          'artistName': 'Ana Novak',
        },
      );

  Widget card(BuildContext context, double width, double height,
      {String? title, int stack = 3}) {
    final l = AppLocalizations.of(context)!;
    final name = title ?? 'Morning on the embankment wall';
    MarkerOverlayActionSpec action(
            String id, IconData icon, String label, String tooltip) =>
        MarkerOverlayActionSpec(
            id: id,
            icon: icon,
            label: label,
            tooltip: tooltip,
            isActive: id == 'marker_save',
            activeColor: Colors.teal,
            onTap: () {});
    return SizedBox(
      width: width,
      height: height,
      child: Align(
        alignment: Alignment.topCenter,
        child: KubusMarkerOverlayCard(
          marker: marker(name, ArtMarkerType.artwork),
          baseColor: KubusFamilyColors.of(context).artMember,
          displayTitle: name,
          canPresentExhibition: false,
          distanceText: '240 m',
          stackCount: stack,
          onNextStacked: () {},
          onPreviousStacked: () {},
          onClose: () {},
          onPrimaryAction: () {},
          primaryActionLabel: l.commonViewDetails,
          maxWidth: width - 6,
          maxHeight: height - 40,
          actions: [
            action('marker_like', Icons.favorite, '12', l.commonLikes),
            action('marker_comments', Icons.comment, '3', l.commonComments),
            action('marker_save', Icons.bookmark, '', l.commonSave),
            action('marker_share', Icons.share, '', l.commonShare),
            action('marker_directions', Icons.directions, '',
                l.commonGetDirections),
          ],
        ),
      ),
    );
  }

  Widget panel(BuildContext context, {double height = 860}) {
    final l = AppLocalizations.of(context)!;
    MarkerInfoDetailAction action(
            KubusGlyph glyph, String label, String tooltip,
            {bool on = false}) =>
        MarkerInfoDetailAction(
            icon: Icons.circle,
            glyph: glyph,
            label: label,
            tooltip: tooltip,
            isActive: on,
            onTap: () {});
    return SizedBox(
      width: 324,
      height: height,
      child: KubusDetailPanel(
        kind: DetailPanelKind.artwork,
        presentation: PanelPresentation.sidePanel,
        header: DetailHeader(
          height: 248,
          closeTooltip: l.commonClose,
          onClose: () {},
          fallback: const MapRecordDrawing(
              type: ArtMarkerType.artwork, recordId: 'work-7'),
        ),
        sections: [
          MapDetailContent(
            kindColor: KubusFamilyColors.of(context).artMember,
            kind: '${l.commonArtwork} · ${l.mapArReadyChipLabel}',
            title: 'Morning on the embankment wall, second state',
            byline: Text('Ana Novak', style: KubusFamilyType.of(context).body),
            facts: [
              (KubusGlyph.locate, '240 m'),
              (KubusGlyph.tag, l.markerWorkMural),
              (
                KubusGlyph.time,
                KubusDateFormat.range(DateTime(2024, 5, 12), null,
                    locale: l.localeName)!
              ),
              (KubusGlyph.eye, '118'),
            ],
            primaryLabel: l.commonViewDetails,
            onPrimary: () {},
            actions: [
              action(KubusGlyph.directions, '', l.commonGetDirections),
              action(KubusGlyph.ar, '', l.commonViewInAr),
              action(KubusGlyph.save, '', l.commonSave, on: true),
              action(KubusGlyph.like, '12', l.commonLikes),
              action(KubusGlyph.comment, '3', l.commonComments),
              action(KubusGlyph.share, '', l.commonShare),
            ],
            description: 'A painted wall beside the river, made in two weeks '
                'by a group of six and repainted every spring since.',
            children: const [
              MarkerAttributionSection(
                  imageAuthor: 'Ana Novak', imageLicense: 'CC BY-SA 4.0'),
            ],
          ),
        ],
      ),
    );
  }

  Widget discovery(BuildContext context, bool expanded) {
    final task = TaskService().getAllTasks().take(3).toList();
    return SizedBox(
      width: 324,
      child: KubusDiscoveryCard(
        overallProgress: 0.34,
        expanded: expanded,
        compactWhenCollapsed: true,
        compactProgressLabel: '18/52',
        onToggleExpanded: () {},
        titleStyle: KubusFamilyType.of(context).smallStrong,
        percentStyle: KubusFamilyType.of(context).small,
        taskRows: [
          for (final (i, t) in task.indexed)
            KubusMapTaskProgressRow.build(
                context: context,
                progress: TaskProgress(
                    taskId: t.id,
                    completed: i + 1,
                    total: 5,
                    isCompleted: false,
                    lastUpdated: DateTime(2024))),
        ],
      ),
    );
  }

  Future<void> shot(
    WidgetTester tester,
    String name,
    Size size,
    WidgetBuilder part, {
    Brightness brightness = Brightness.light,
    String locale = 'en',
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        key: ValueKey('$name-${brightness.name}-$locale'),
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: brightness),
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!),
        home: Scaffold(
          backgroundColor: brightness == Brightness.dark
              ? const Color(0xFF263238)
              : const Color(0xFFCFD8DC),
          body: Stack(fit: StackFit.expand, children: [
            if (groundImage != null)
              Image(
                  image: groundImage,
                  fit: BoxFit.cover,
                  // The only map picture at hand is light.
                  color: brightness == Brightness.dark
                      ? const Color(0xFF333D42)
                      : null,
                  colorBlendMode: BlendMode.multiply),
            Builder(builder: part),
          ]),
        ),
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    if (groundImage != null) {
      await tester
          .runAsync(() => precacheImage(groundImage, key.currentContext!));
      await tester.pump();
    }
    expect(tester.takeException(), isNull, reason: name);
    if (folder == null) return;
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('$folder/$name-${brightness.name}-$locale.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// The surfaces where the desktop screen puts them.
  Widget desktop(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final frame = MapDesktopFrame(size.width, 0);
    return Stack(children: [
      Positioned(
          left: frame.left,
          top: MapDesktopFrame.top,
          bottom: MapDesktopFrame.edge,
          width: frame.panelWidth,
          child: panel(context,
              height:
                  size.height - MapDesktopFrame.top - MapDesktopFrame.edge)),
      Positioned(
          left: frame.left + frame.panelWidth + 89,
          top: 89,
          child: card(context, 354, 560)),
      Positioned(
          right: MapDesktopFrame.edge,
          bottom: 95,
          width: 324,
          child: discovery(context, true)),
      Positioned(
          right: MapDesktopFrame.edge,
          bottom: MapDesktopFrame.edge,
          child: MapDesktopCredit(open: () {})),
    ]);
  }

  for (final brightness in Brightness.values) {
    for (final locale in ['en', 'sl']) {
      testWidgets('map surfaces, ${brightness.name}, $locale', (tester) async {
        await shot(tester, 'desk-1440', const Size(1440, 900), desktop,
            brightness: brightness, locale: locale);
        await shot(tester, 'desk-2400', const Size(2400, 1300), desktop,
            brightness: brightness, locale: locale);
        await shot(
            tester,
            'card-390',
            const Size(390, 620),
            (c) => Padding(
                padding: const EdgeInsets.all(13), child: card(c, 364, 580)),
            brightness: brightness,
            locale: locale);
      });
    }
    testWidgets('map surfaces, narrow and short, ${brightness.name}',
        (tester) async {
      await shot(
          tester,
          'panel-900',
          const Size(900, 700),
          (c) => Padding(
              padding: const EdgeInsets.all(21),
              child: Row(spacing: 34, children: [
                panel(c, height: 620),
                card(c, 354, 620),
              ])),
          brightness: brightness);
      await shot(
          tester,
          'panel-short',
          const Size(380, 280),
          (c) => Padding(
              padding: const EdgeInsets.all(21), child: panel(c, height: 232)),
          brightness: brightness);
      await shot(
          tester,
          'card-320-text2',
          const Size(320, 640),
          (c) => Padding(
              padding: const EdgeInsets.all(8),
              child: card(c, 304, 620,
                  title: 'An unusually long title of a painted wall by the '
                      'old river crossing')),
          brightness: brightness,
          textScale: 2);
      await shot(
          tester,
          'discovery-320-text2',
          const Size(320, 640),
          (c) => Padding(
              padding: const EdgeInsets.all(8), child: discovery(c, true)),
          brightness: brightness,
          locale: 'sl',
          textScale: 2);
    });
  }
}
