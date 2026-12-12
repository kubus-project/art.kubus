// The parts of the family design beside the numbers of their boards.
//
// For developers only: nothing in lib/ imports this file, so it is never part
// of a release. The words on it are test data from the boards.
//
//   flutter run -d chrome -t tool/qa/family_parts_gallery_main.dart
//   KUBUS_FAMILY_PARTS_OUTPUT=<folder> flutter test \
//     test/qa/family_parts_visual_test.dart
import 'dart:math' as math;

import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';

/// The head of one board, rebuilt from the family parts at the board's size.
class FamilySpecimen {
  const FamilySpecimen({
    required this.id,
    required this.board,
    required this.word,
    required this.slant,
    required this.page,
    required this.height,
    required this.says,
    required this.build,
    this.top = 0,
    this.square,
  });

  /// The number and name of the board, as in `BOARDS.json`.
  final String id;
  final String board;
  final String word;
  final KubusSlant slant;
  final double? square;

  /// The width of the board's page: 390 or 1440.
  final double page;
  final double height;

  /// Where the title's box starts. The page frame sets this on a real screen.
  final double top;

  /// What the board's drawing code says.
  final String says;

  /// Fills a box as wide as the phone page, or as the first five columns of
  /// the desktop page.
  final Widget Function(BuildContext context) build;

  bool get isDesktop => page > 1000;
  double get width => isDesktop ? 560 : page;
}

void _noop() {}

Widget _control(BuildContext context, KubusGlyph glyph, String label) =>
    IconButton(
      tooltip: label,
      onPressed: _noop,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        foregroundColor: KubusFamilyColors.of(context).ink,
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: KubusIcon(glyph),
    );

Widget _controls(BuildContext context, List<(KubusGlyph, String)> items) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final (glyph, label) in items) _control(context, glyph, label),
      ],
    );

Widget _placeRow(BuildContext context, String name, String note) {
  final colors = KubusFamilyColors.of(context);
  final type = KubusFamilyType.of(context);
  return Row(
    children: <Widget>[
      ColoredBox(
          color: colors.photo, child: const SizedBox.square(dimension: 55)),
      const SizedBox(width: KubusSpace.s13),
      Flexible(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(name,
                style: type.rowTitle.copyWith(fontSize: 21, height: 25 / 21)),
            Text(note, style: type.small),
          ],
        ),
      ),
    ],
  );
}

Widget _amount(BuildContext context, String over, String value, String under) {
  final type = KubusFamilyType.of(context);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(over, style: type.small),
      Text(value, style: type.numeralLarge),
      Text(under, style: type.small),
    ],
  );
}

Widget _facts(BuildContext context, List<(String, String)> rows) {
  final type = KubusFamilyType.of(context);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (final (name, value) in rows) ...<Widget>[
        Text(name, style: type.small),
        Text(value, style: type.smallStrong),
      ],
    ],
  );
}

/// A line of content, to show where the next thing starts.
Widget _next(BuildContext context, String text, double left) => Padding(
      padding: EdgeInsets.only(left: left),
      child: Text(text, style: KubusFamilyType.of(context).subheading),
    );

const List<KubusCubeItem> _hubPlaces = <KubusCubeItem>[
  KubusCubeItem.place(
    label: 'Shows',
    glyph: KubusGlyph.exhibition,
    onPressed: _noop,
  ),
  KubusCubeItem.place(
    label: 'Events',
    glyph: KubusGlyph.event,
    onPressed: _noop,
    isNew: true,
    semanticLabel: 'Events, new',
  ),
  KubusCubeItem.place(
    label: 'Reach',
    glyph: KubusGlyph.chart,
    onPressed: _noop,
  ),
  KubusCubeItem.action(
    label: 'New',
    glyph: KubusGlyph.add,
    onPressed: _noop,
  ),
];

const List<KubusCubeItem> _people = <KubusCubeItem>[
  KubusCubeItem.person(label: 'Ana Kos', onPressed: _noop, isNew: true),
  KubusCubeItem.person(label: 'Cukrarna', onPressed: _noop),
  KubusCubeItem.person(label: 'Luka Kos', onPressed: _noop),
  KubusCubeItem.action(label: 'Find', glyph: KubusGlyph.add, onPressed: _noop),
];

final List<FamilySpecimen> familySpecimens = <FamilySpecimen>[
  FamilySpecimen(
    id: '030',
    board: 'Institution hub',
    word: 'Hub',
    slant: KubusSlant.rising,
    page: 390,
    top: 8,
    height: 552,
    says: '10 px squares. Back at 8, 8. Actions end at 382. Corner from x 165. '
        'Cubes 77 wide, 90 apart, each 52 higher. Content 34 under.',
    build: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        KubusSquareTitle(
          title: 'Hub',
          gutter: KubusGrid.of(context).gutter,
          overLowEnd: _control(context, KubusGlyph.back, 'Back'),
          besideHighEnd: _controls(context, const <(KubusGlyph, String)>[
            (KubusGlyph.community, 'Invites'),
            (KubusGlyph.settings, 'Hub settings'),
          ]),
          underHighEnd: _placeRow(context, 'Cukrarna', 'Approved institution'),
          stair: _hubPlaces,
        ),
        _next(context, 'Drafts from your feed', 21),
      ],
    ),
  ),
  FamilySpecimen(
    id: '034',
    board: 'Wallet, devnet',
    word: 'Wallet',
    slant: KubusSlant.rising,
    page: 390,
    top: 8,
    height: 620,
    says: '10 px squares, drop 132.8, lowest square 229.8 under the top. '
        'Cubes from x 21, 111, 202, 292.',
    build: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        KubusSquareTitle(
          title: 'Wallet',
          gutter: KubusGrid.of(context).gutter,
          overLowEnd: _control(context, KubusGlyph.back, 'Back'),
          besideHighEnd: _control(context, KubusGlyph.more, 'Wallet settings'),
          underHighEnd: _amount(
            context,
            'Test balance on devnet',
            '12.5',
            'No cash value',
          ),
          stair: const <KubusCubeItem>[
            KubusCubeItem.place(
              label: 'Send',
              glyph: KubusGlyph.share,
              onPressed: _noop,
            ),
            KubusCubeItem.place(
              label: 'Receive',
              glyph: KubusGlyph.add,
              onPressed: _noop,
            ),
            KubusCubeItem.place(
              label: 'Collected',
              glyph: KubusGlyph.artwork,
              onPressed: _noop,
            ),
            KubusCubeItem.action(
              label: 'Backup',
              glyph: KubusGlyph.lock,
              onPressed: _noop,
            ),
          ],
        ),
        _next(context, 'Editions and collectibles', 21),
      ],
    ),
  ),
  FamilySpecimen(
    id: '037',
    board: 'Settings',
    word: 'Settings',
    slant: KubusSlant.rising,
    page: 390,
    top: 8,
    height: 300,
    says: '8 px squares. Back at 8, 8 and search at 334, 8, both 48 px.',
    build: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        KubusSquareTitle(
          title: 'Settings',
          gutter: KubusGrid.of(context).gutter,
          overLowEnd: _control(context, KubusGlyph.back, 'Back'),
          besideHighEnd:
              _control(context, KubusGlyph.search, 'Search settings'),
        ),
        _next(context, 'Maja Novak', 21),
      ],
    ),
  ),
  FamilySpecimen(
    id: '022',
    board: 'An institution, its Visit section',
    word: 'Visit',
    slant: KubusSlant.falling,
    page: 390,
    height: 270,
    says: '10 px squares. Facts from x 202, 8 under the top. '
        'The control under the first letter keeps 13.',
    build: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        KubusSquareTitle(
          title: 'Visit',
          slant: KubusSlant.falling,
          headingLevel: 2,
          gutter: KubusGrid.of(context).gutter,
          overLowEnd: SizedBox(
            width: 168,
            child: _facts(context, const <(String, String)>[
              ('Today', '10:00 to 18:00'),
              ('Entry', 'Free'),
            ]),
          ),
          underHighEnd:
              Text('All hours', style: KubusFamilyType.of(context).link),
        ),
        _next(context, 'Poljanski nasip 40', 21),
      ],
    ),
  ),
  FamilySpecimen(
    id: '015',
    board: 'Create menu, a sheet',
    word: 'Create',
    slant: KubusSlant.rising,
    square: 8,
    page: 390,
    height: 480,
    says: '8 px squares in a sheet. Cubes 34 under the word on this board, '
        '21 on all the others; 21 is the rule. '
        'Offset block 6 right and down.',
    build: (context) => Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 6),
      child: KubusOffsetBlock(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            KubusSquareTitle(
              title: 'Create',
              square: 8,
              headingLevel: 2,
              gutter: KubusGrid.of(context).gutter,
              besideHighEnd: _control(context, KubusGlyph.close, 'Close'),
              stair: const <KubusCubeItem>[
                KubusCubeItem.place(
                  label: 'Post',
                  glyph: KubusGlyph.comment,
                  onPressed: _noop,
                ),
                KubusCubeItem.place(
                  label: 'In a group',
                  glyph: KubusGlyph.community,
                  onPressed: _noop,
                ),
                KubusCubeItem.place(
                  label: 'Share a work',
                  glyph: KubusGlyph.artwork,
                  onPressed: _noop,
                ),
                KubusCubeItem.place(
                  label: 'Review',
                  glyph: KubusGlyph.like,
                  onPressed: _noop,
                ),
              ],
            ),
            _next(context, 'New group', 21),
          ],
        ),
      ),
    ),
  ),
  FamilySpecimen(
    id: 'SL',
    board: 'No board: a long Slovene title',
    word: 'Nastavitve',
    slant: KubusSlant.rising,
    page: 390,
    top: 8,
    height: 330,
    says: 'Rule: 8 px squares, 13 free under the controls, content 34 under.',
    build: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        KubusSquareTitle(
          title: 'Nastavitve',
          gutter: KubusGrid.of(context).gutter,
          overLowEnd: _control(context, KubusGlyph.back, 'Nazaj'),
          besideHighEnd: _control(context, KubusGlyph.search, 'Išči'),
        ),
        _next(context, 'Maja Novak', 21),
      ],
    ),
  ),
  FamilySpecimen(
    id: 'SL',
    board: 'No board: a falling Slovene title with people',
    word: 'Sledim',
    slant: KubusSlant.falling,
    page: 390,
    top: 8,
    height: 490,
    says: 'Rule: every cube keeps 21 px from the slope; photo cubes, one new, '
        'one open.',
    build: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        KubusSquareTitle(
          title: 'Sledim',
          slant: KubusSlant.falling,
          gutter: KubusGrid.of(context).gutter,
          stair: _people,
        ),
        _next(context, 'Ana Kos', 21),
      ],
    ),
  ),
  FamilySpecimen(
    id: '112',
    board: 'Institution hub, desktop',
    word: 'Hub',
    slant: KubusSlant.rising,
    page: 1440,
    top: 19.4,
    height: 470,
    says: '13 px squares. Cubes 94 wide from x 155, 270, 385, each 66 higher, '
        '21 under the lowest square.',
    build: (context) => _DesktopTitleColumns(
      children: <Widget>[
        KubusSquareTitle(title: 'Hub', stair: _hubPlaces.sublist(0, 3)),
        Text('New event', style: KubusFamilyType.of(context).link),
      ],
    ),
  ),
  FamilySpecimen(
    id: '131',
    board: 'Settings, desktop',
    word: 'Settings',
    slant: KubusSlant.rising,
    page: 1440,
    top: 26,
    height: 340,
    says: '10 px squares in the title columns (345 wide, from x 155).',
    build: (context) => _DesktopTitleColumns(
      children: <Widget>[
        const KubusSquareTitle(title: 'Settings'),
        Text('Maja Novak', style: KubusFamilyType.of(context).subheading),
      ],
    ),
  ),
  FamilySpecimen(
    id: '080',
    board: 'Feed, desktop',
    word: 'Feed',
    slant: KubusSlant.falling,
    page: 1440,
    top: 40,
    height: 330,
    says: '13 px squares. Three 48 px controls end at x 479.',
    build: (context) => _DesktopTitleColumns(
      children: <Widget>[
        KubusSquareTitle(
          title: 'Feed',
          slant: KubusSlant.falling,
          overLowEnd: _controls(context, const <(KubusGlyph, String)>[
            (KubusGlyph.search, 'Search the community'),
            (KubusGlyph.comment, 'Messages'),
            (KubusGlyph.add, 'Create'),
          ]),
        ),
        Text('For you', style: KubusFamilyType.of(context).control),
      ],
    ),
  ),
  FamilySpecimen(
    id: '114',
    board: 'Messages, desktop',
    word: 'Messages',
    slant: KubusSlant.rising,
    page: 1440,
    top: 30.4,
    height: 320,
    says: '8 px squares: at 10 px the word would touch the reading column.',
    build: (context) => _DesktopTitleColumns(
      children: <Widget>[
        const KubusSquareTitle(title: 'Messages'),
        Text('All', style: KubusFamilyType.of(context).control),
      ],
    ),
  ),
];

/// The title columns of the desktop grid: from the second column to the
/// reading column.
class _DesktopTitleColumns extends StatelessWidget {
  const _DesktopTitleColumns({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final grid = KubusGrid.of(context);
    return Padding(
      padding: EdgeInsets.only(left: grid.titleX),
      child: SizedBox(
        width: grid.span(3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

/// [specimen] at its board's size, on its board's grid.
class FamilySpecimenView extends StatelessWidget {
  const FamilySpecimenView(this.specimen, {super.key});

  final FamilySpecimen specimen;

  @override
  Widget build(BuildContext context) => _OnPage(
        width: specimen.page,
        child: ColoredBox(
          color: KubusFamilyColors.of(context).ground,
          child: SizedBox(
            width: specimen.width,
            height: specimen.height,
            child: ClipRect(
              child: Padding(
                padding: EdgeInsets.only(top: specimen.top),
                // The page goes on below; the specimen shows its head.
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Builder(builder: specimen.build),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Gives [child] the grid of a page [width] wide.
class _OnPage extends StatelessWidget {
  const _OnPage({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(size: Size(width, 900)),
        child: child,
      );
}

/// The gallery's pages.
enum FamilyGalleryPage { tokens, titles, icons, cubes }

/// One page of the gallery, [width] px wide and as high as its content.
class FamilyPartsGallery extends StatelessWidget {
  const FamilyPartsGallery({super.key, required this.page});

  final FamilyGalleryPage page;

  static const double width = 1440;

  @override
  Widget build(BuildContext context) => _OnPage(
        width: width,
        child: ColoredBox(
          color: KubusFamilyColors.of(context).ground,
          child: SizedBox(
            width: width,
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: switch (page) {
                FamilyGalleryPage.tokens => const _Tokens(),
                FamilyGalleryPage.titles => const _Titles(),
                FamilyGalleryPage.icons => const _Icons(),
                FamilyGalleryPage.cubes => const _Cubes(),
              },
            ),
          ),
        ),
      );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: KubusSpace.s55),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: KubusFamilyType.of(context).heading),
            const SizedBox(height: KubusSpace.s21),
            child,
          ],
        ),
      );
}

class _Tokens extends StatelessWidget {
  const _Tokens();

  static String _hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    Widget swatches(List<(String, Color)> items) => Wrap(
          spacing: 21,
          runSpacing: 21,
          children: <Widget>[
            for (final (name, color) in items)
              SizedBox(
                width: 130,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        border: name == 'ground'
                            ? Border.all(color: colors.secondary)
                            : null,
                      ),
                      child: const SizedBox(width: 130, height: 55),
                    ),
                    const SizedBox(height: KubusSpace.s8),
                    Text(name, style: type.smallStrong),
                    Text(_hex(color), style: type.machine),
                  ],
                ),
              ),
          ],
        );
    Widget styles(BuildContext context) {
      final type = KubusFamilyType.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final (name, style) in <(String, TextStyle)>[
            ('objectTitle', type.objectTitle),
            ('heading', type.heading),
            ('subheading', type.subheading),
            ('lede', type.lede),
            ('body', type.body),
            ('rowTitle', type.rowTitle),
            ('small', type.small),
            ('smallStrong', type.smallStrong),
            ('control', type.control),
            ('link', type.link),
            ('numeral', type.numeral),
            ('numeralLarge', type.numeralLarge),
            ('machine', type.machine),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s8),
              child: Text(
                '$name ${style.fontSize!.round()}/'
                '${(style.fontSize! * style.height!).round()} Čas 12:30',
                style: style,
                maxLines: 1,
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Section(
          'Colours',
          swatches(<(String, Color)>[
            ('ground', colors.ground),
            ('ink', colors.ink),
            ('secondary', colors.secondary),
            ('active', colors.active),
            ('offset', colors.offset),
            ('panel', colors.panel),
            ('photo', colors.photo),
            ('photoAlt', colors.photoAlt),
            ('islandRest', colors.islandRest),
            ('shellRule', colors.shellRule),
          ]),
        ),
        _Section(
          'Member squares',
          swatches(<(String, Color)>[
            ('kubus', colors.kubusMember),
            ('art', colors.artMember),
            ('node', colors.nodeMember),
            ('app, the stop', colors.appMember),
            ('sentinel', colors.sentinelMember),
          ]),
        ),
        _Section(
          'Spacing',
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              for (final space in const <double>[
                KubusSpace.s8,
                KubusSpace.s13,
                KubusSpace.s21,
                KubusSpace.s34,
                KubusSpace.s55,
                KubusSpace.s89,
                KubusSpace.s144,
              ])
                Padding(
                  padding: const EdgeInsets.only(right: KubusSpace.s21),
                  child: Column(
                    children: <Widget>[
                      ColoredBox(
                        color: colors.ink,
                        child: SizedBox.square(dimension: space),
                      ),
                      const SizedBox(height: KubusSpace.s8),
                      Text('${space.round()}', style: type.small),
                    ],
                  ),
                ),
            ],
          ),
        ),
        _Section(
          'Type on a phone and on desktop',
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _OnPage(width: 390, child: Builder(builder: styles)),
              ),
              Expanded(child: styles(context)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Titles extends StatelessWidget {
  const _Titles();

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 40,
        runSpacing: KubusSpace.s55,
        children: <Widget>[
          for (final specimen in familySpecimens)
            SizedBox(
              width: specimen.width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _Numbers(specimen),
                  const SizedBox(height: KubusSpace.s13),
                  DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: KubusFamilyColors.of(context).offset,
                      ),
                    ),
                    child: FamilySpecimenView(specimen),
                  ),
                ],
              ),
            ),
        ],
      );
}

/// What the board says, and what the title measures here.
class _Numbers extends StatelessWidget {
  const _Numbers(this.specimen);

  final FamilySpecimen specimen;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return _OnPage(
      width: specimen.page,
      child: Builder(
        builder: (context) {
          final grid = KubusGrid.of(context);
          final ramp = KubusSquareTitle.rampOf(
            context,
            specimen.word,
            slant: specimen.slant,
            square: specimen.square,
            room: grid.isDesktop ? grid.span(3) : grid.titleWidth,
          )!;
          return SizedBox(
            height: 160,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${specimen.id} ${specimen.board}',
                  style: type.rowTitle,
                  maxLines: 1,
                ),
                Text('Board: ${specimen.says}', style: type.small),
                Text(
                  'Here: ${ramp.square.toStringAsFixed(0)} px squares, '
                  'ink ${ramp.end.toStringAsFixed(0)} wide, '
                  'drop ${ramp.drop.toStringAsFixed(1)}, '
                  'lowest ${ramp.lowest.toStringAsFixed(1)}.',
                  style: type.small.copyWith(
                    color: KubusFamilyColors.of(context).ink,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Icons extends StatelessWidget {
  const _Icons();

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Wrap(
      spacing: 21,
      runSpacing: KubusSpace.s34,
      children: <Widget>[
        for (final (glyph, direction) in <(KubusGlyph, AxisDirection?)>[
          for (final glyph in KubusGlyph.values) (glyph, null),
          for (final direction in [
            AxisDirection.up,
            AxisDirection.right,
            AxisDirection.down,
          ])
            (KubusGlyph.back, direction),
        ])
          SizedBox(
            width: 209,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    for (final size in const <double>[16, 20, 24, 32, 40])
                      Padding(
                        padding: const EdgeInsets.only(right: KubusSpace.s13),
                        child: direction == null
                            ? KubusIcon(glyph, size: size)
                            : KubusIcon.arrow(direction, size: size),
                      ),
                  ],
                ),
                const SizedBox(height: KubusSpace.s8),
                Text(direction?.name ?? glyph.name, style: type.small),
              ],
            ),
          ),
      ],
    );
  }
}

class _Cubes extends StatelessWidget {
  const _Cubes();

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    const face = KubusCubeItem.place(
      label: 'Shows',
      glyph: KubusGlyph.exhibition,
      onPressed: _noop,
      isNew: true,
    );
    const person = KubusCubeItem.person(label: 'Ana Kos', onPressed: _noop);
    const open = KubusCubeItem.action(
      label: 'New event',
      glyph: KubusGlyph.add,
      onPressed: _noop,
    );
    final photo = KubusCubeItem.person(
      label: 'Cukrarna',
      onPressed: _noop,
      photo: CustomPaint(
        size: Size.infinite,
        painter: _PhotoPainter(colors),
      ),
    );
    Widget row(KubusSlant slant, double width, double edge, String note) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '$note Board: column ${width.toStringAsFixed(2)}, '
              'edge ${edge.toStringAsFixed(1)}. '
              'Here: edge ${KubusCube.edgeFor(width).toStringAsFixed(1)}.',
              style: type.small,
            ),
            const SizedBox(height: KubusSpace.s21),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final item in <KubusCubeItem>[face, person, photo, open])
                  Padding(
                    padding: const EdgeInsets.only(right: KubusSpace.s34),
                    child: KubusCube(item: item, width: width, slant: slant),
                  ),
              ],
            ),
          ],
        );
    Widget block(double depth, double width, String note) => SizedBox(
          width: width + KubusSpace.s55,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(note, style: type.small),
              const SizedBox(height: KubusSpace.s13),
              KubusOffsetBlock(
                depth: depth,
                child: SizedBox(
                  width: width,
                  height: 89,
                  child: const Center(child: KubusIcon(KubusGlyph.layers)),
                ),
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Section(
          'Cubes: icon with the new square, person, photo, open',
          Wrap(
            spacing: KubusSpace.s55,
            runSpacing: KubusSpace.s34,
            children: <Widget>[
              row(KubusSlant.falling, 77.25, 44.6, 'Phone, falling.'),
              row(KubusSlant.rising, 77.25, 44.6, 'Phone, rising.'),
              row(KubusSlant.falling, 94.08, 54.3, 'Desktop, falling.'),
              row(KubusSlant.rising, 94.08, 54.3, 'Desktop, rising.'),
            ],
          ),
        ),
        _Section(
          'Stairs on their own',
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final slant in KubusSlant.values)
                Padding(
                  padding: const EdgeInsets.only(right: KubusSpace.s89),
                  child: _OnPage(
                    width: 390,
                    child: SizedBox(
                      width: 348,
                      child: KubusCubeStair(items: _hubPlaces, slant: slant),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _Section(
          'Offset block',
          Row(
            children: <Widget>[
              block(6, 144, 'Phone: 6 right, 6 down'),
              block(8, 144, 'Desktop: 8 right, 8 down'),
            ],
          ),
        ),
      ],
    );
  }
}

/// A drawn picture with a border and a cross, so that a wrong fit on a cube's
/// face shows. No real photo is needed here.
class _PhotoPainter extends CustomPainter {
  const _PhotoPainter(this.colors);

  final KubusFamilyColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = colors.ink
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final area = Offset.zero & size;
    canvas
      ..drawRect(area, Paint()..color = colors.photo)
      ..drawRect(area.deflate(1), line)
      ..drawCircle(area.center, math.min(size.width, size.height) / 4, line);
  }

  @override
  bool shouldRepaint(_PhotoPainter old) => old.colors != colors;
}
