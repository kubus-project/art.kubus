part of 'map_board_preview.dart';

/// Local tile substitute only. The 64-cell land mask comes from the approved
/// world board's geography. No labels, markers or controls are in the mask.
const _land = [
  '..............................#.................................',
  '...........................####.................................',
  '.......................#########...#####.#......................',
  '...................########..........######.....................',
  '................#########..............#####....................',
  '...............########................#######..................',
  '.............#########..................##########..............',
  '............##########..................###########.............',
  '...........###########...................############...........',
  '..........#####...##.##................###############..........',
  '.........#####......##...###............###############.........',
  '........#####.....###...#####...........###############.........',
  '.......######.###.##...######............###############........',
  '......###########....#######............#################.......',
  '......##########....#######.............##################......',
  '.....##########....#######...............##################.....',
  '.....#########.....####.................####################....',
  '.....#####..##....##..............#....#####################....',
  '....##...#..............#........####.#######################...',
  '........................##......####..#######################...',
  '...............................###.##########################...',
  '..............................###.############################..',
  '..............................###.############################..',
  '..........................#...###..###########################..',
  '..........................#....##.#############################.',
  '........................##....#...#############################.',
  '........................#.##..#################################.',
  '..........................##.################.#################.',
  '...........................##################..##############...',
  '#.........................###################.###############...',
  '#.........................############.#..####..#############..#',
  '#......................#..#####.######.....###..#############...',
  '#.....................######...#.#####..#####################...',
  '##....................####......#.###########################...',
  '##....................####.........#.####################.##....',
  '.#.................................#..#...############....###...',
  '.#....................#########...........######.##........##...',
  '.#...................#########............#######..#.......##...',
  '.##.................############......###.#######.###...........',
  '.##................######################.###########...........',
  '..#...............########################.#########............',
  '..#..............##########################.########............',
  '..##............###########################..######.............',
  '...#............############################..####..............',
  '...##...........#############################..##...............',
  '...##...........##############################.#.##.............',
  '....##...........#################################..............',
  '....###..........#################################..............',
  '.....###..........###############################...............',
  '......##...........##############################...............',
  '......#.............############################................',
  '.......#..................#####################.................',
  '.............................#################..................',
  '.............................#################..................',
  '.............................#################..................',
  '..............................################...#..............',
  '...............................###############..#...............',
  '...............................##############..##...............',
  '...............................#############...#................',
  '...............................############.....................',
  '...............................###########......................',
  '................................#########.......................',
  '.................................#####..........................',
  '................................................................',
];

class _Ground extends CustomPainter {
  const _Ground(this.colors);
  final KubusFamilyColors colors;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    canvas.translate(r, r);
    final disc = Rect.fromCircle(center: Offset.zero, radius: r);
    final brush = Paint()..color = colors.offset;
    canvas.save();
    canvas.clipPath(Path()..addOval(disc));
    final step = r / 32;
    for (int y = 0; y < 64; y++) {
      for (int x = 0; x < 64; x++) {
        if (_land[y][x] == '#') {
          canvas.drawRect(
              Rect.fromLTWH(x * step - r, y * step - r, step * .78, step * .78),
              brush);
        }
      }
    }
    brush
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = colors.secondary.withValues(alpha: .36);
    const tilt = .75;
    void line(bool parallel, int fixed) {
      final path = Path();
      var draw = false;
      for (int i = parallel ? -180 : -90; i <= (parallel ? 180 : 90); i += 2) {
        final lat = (parallel ? fixed : i) * math.pi / 180,
            lon = (parallel ? i : fixed) * math.pi / 180;
        final z = math.cos(lat) * math.cos(lon);
        if (math.sin(lat) * math.sin(tilt) + z * math.cos(tilt) < 0) {
          draw = false;
          continue;
        }
        final x = r * math.cos(lat) * math.sin(lon),
            y = r * (z * math.sin(tilt) - math.sin(lat) * math.cos(tilt));
        if (draw) {
          path.lineTo(x, y);
        } else {
          path.moveTo(x, y);
          draw = true;
        }
      }
      canvas.drawPath(path, brush);
    }

    for (int i = -180; i < 180; i += 30) {
      line(false, i);
    }
    for (int i = -60; i <= 60; i += 30) {
      line(true, i);
    }
    canvas.restore();
    canvas.drawOval(
        disc,
        brush
          ..color = colors.ink
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_Ground old) => old.colors != colors;
}

class _SampleStack extends CustomPainter {
  const _SampleStack(this.count, this.colors, this.dark);
  final int count;
  final List<Color> colors;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) => MapClusterStack.paint(canvas, size,
      count: count, colors: colors, dark: dark);
  @override
  bool shouldRepaint(_SampleStack old) =>
      old.count != count || old.dark != dark;
}

Widget sampleWorld(BuildContext context, {bool desktop = false}) {
  final colors = KubusFamilyColors.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  final types = [
    ArtMarkerType.artwork,
    ArtMarkerType.streetArt,
    ArtMarkerType.institution,
    ArtMarkerType.event,
    ArtMarkerType.exhibition
  ];
  final palette = [
    for (final type in types)
      AppColorUtils.markerSubjectColor(
          markerType: type.name,
          scheme: Theme.of(context).colorScheme,
          roles: KubusColorRoles.of(context))
  ];
  final records = desktop
      ? [
          (6, 885, 672),
          (9, 703, 653),
          (15, 843, 531),
          (22, 804, 494),
          (75, 687, 476),
          (40, 824, 474),
          (48, 765, 452),
          (340, 719, 437),
          (64, 819, 422),
          (56, 752, 376),
          (11, 679, 334)
        ]
      : [
          (6, 258, 395),
          (9, 168, 386),
          (15, 237, 325),
          (40, 227, 298),
          (48, 199, 287),
          (56, 192, 249),
          (11, 156, 228)
        ];
  final diameter = desktop ? 640.0 : 316.0;
  return Stack(children: [
    Positioned(
        left: desktop ? 440 : 37,
        top: desktop ? 135 : 127,
        child:
            CustomPaint(size: Size.square(diameter), painter: _Ground(colors))),
    for (final (count, x, y) in records)
      Positioned(
          left: x - MapClusterStack.width(count) / 2,
          top: y - MapClusterStack.height(count),
          child: Transform.scale(
              alignment: Alignment.bottomCenter,
              scale: MapMarkerStyleConfig.stableFarScale,
              child: CustomPaint(
                  size: Size(MapClusterStack.width(count),
                      MapClusterStack.height(count)),
                  painter: _SampleStack(
                      count,
                      [
                        for (int i = 0; i < 3; i++)
                          palette[(i +
                                  const {
                                    6: 2,
                                    9: 0,
                                    11: 1,
                                    15: 1,
                                    22: 2,
                                    40: 0,
                                    48: 0,
                                    56: 0,
                                    64: 1,
                                    75: 1,
                                    340: 0
                                  }[count]!) %
                              palette.length]
                      ],
                      dark)))),
    if (desktop)
      const Positioned.fill(
          child: MapWorldPanel(
              anchor: Offset(765, 452),
              showNote: true,
              focus: MapWorldCard(
                  count: 48, name: 'Ljubljana', zoom: noop, desktop: true)))
    else ...[
      Positioned(
          left: 21,
          top: 21,
          right: 21,
          child: MapSearchRow(
              desktop: true,
              controller: search,
              focus: focus,
              filters: 2,
              toggle: noop)),
      Positioned(
          left: 21,
          right: 21,
          top: 72,
          child: KubusMapConstraintStrip(
              world: true,
              constraints: const [
                KubusMapConstraint.arOnly(),
                KubusMapConstraint.hiddenLayers(
                    [ArtMarkerType.artwork, ArtMarkerType.event])
              ],
              onClear: (_) {},
              onResetAll: noop)),
      Positioned(
          left: 21,
          right: 15,
          bottom: KubusIslandMetrics.slot(context),
          child: MapWorldPanel(
              showNote: true,
              focus:
                  const MapWorldCard(count: 48, name: 'Ljubljana', zoom: noop),
              tools: MapWorldTools(
                  controller: map,
                  locate: noop,
                  create: noop,
                  filters: noop,
                  more: noop),
              nearby: noop)),
    ]
  ]);
}

class SampleMarker extends StatefulWidget {
  const SampleMarker({super.key});
  @override
  State<SampleMarker> createState() => _SampleMarkerState();
}

class _SampleMarkerState extends State<SampleMarker> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController(text: 'Emonian Man');
  final description =
      TextEditingController(text: 'Painted wall on the river side.');
  final category = TextEditingController();
  final radius = TextEditingController(text: '30');
  @override
  void dispose() {
    for (final c in [title, description, category, radius]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    void toggle(bool _) {}
    return MarkerComposer(
        formKey: form,
        close: noop,
        pinnedHere: true,
        subject: MarkerSubjectType.streetArt,
        types: MarkerSubjectType.values.toSet(),
        changeSubject: (_) {},
        layer: ArtMarkerType.streetArt,
        layers: ArtMarkerType.values.toSet(),
        changeLayer: (_) {},
        title: title,
        description: description,
        category: category,
        radius: radius,
        link: MarkerDisclosure(
            label: l.mapMarkerLinkExisting,
            child: Text(l.mapMarkerDialogAttachHint)),
        cover: MarkerCover(
            bytes: base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNgYAAAAAMAASsJTYQAAAAASUVORK5CYII='),
            pick: noop,
            remove: noop),
        placement: ColoredBox(
            color: KubusFamilyColors.of(context).panel,
            child: const Center(
                child:
                    MarkerMiniature(MarkerSubjectType.streetArt, width: 48))),
        draggable: true,
        coordinates: '46.0511, 14.5051',
        flags: markerFlags(l,
            active: true,
            public: true,
            community: false,
            proximity: true,
            publish: toggle,
            visibility: toggle,
            collaborate: toggle,
            requireNearby: toggle),
        submitLabel: l.mapMarkerAdd,
        submit: noop);
  }
}
