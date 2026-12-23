import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/keyboard_inset_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_cube.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_square_title.dart';
import 'kubus_family_header.dart';
import 'kubus_island.dart';
import 'kubus_island_mount.dart';
import 'kubus_place.dart';

/// The frame of a screen: the square title with its corners, Back, the content
/// on the grid, and the room for the island, the phone's own bars and the
/// keyboard.
///
/// * Phone, to 760: title over the content, both on the 21 px gutter.
/// * Tablet, to 1023: title over the content, content from one third across.
/// * Desktop: title in columns 2 to 4, content from column 5. They scroll as
///   one page.
///
/// A phone page opened over the tabs carries its own island. On desktop the
/// shell has it; a screen built on this frame `implements KubusIslandAware`, so
/// the shell gives it the whole window and puts Back where the family square is.
class KubusPage extends StatefulWidget {
  const KubusPage({
    super.key,
    required this.title,
    required this.place,
    required this.slivers,
    this.isTab = false,
    this.onBack,
    this.actions,
    this.underHighEnd,
    this.underHighAtEnd = false,
    this.contentGap = KubusSpace.s34,
    this.readingFromWindow = false,
    this.beside,
    this.stair = const [],
    this.side = const [],
    this.controller,
    this.onRefresh,
    this.cover,
    this.embedded = false,
    this.appBar,
    this.island = true,
  });

  /// A detail page can lead with media instead of a square word. The title
  /// labels that media and the slivers carry the object's full display name.
  final Widget? cover;

  /// An enclosing panel supplies its own navigation and back affordance.
  final bool embedded;
  final PreferredSizeWidget? appBar;

  /// Off where the page is shown without the providers the island reads.
  final bool island;

  /// The plain word. The square title adds the stop.
  final String title;

  /// The place this page belongs to: the one the island marks.
  final KubusPlace place;
  final List<Widget> slivers;

  /// One of the five places itself: no Back, and the title falls. Every other
  /// page is entered with Back and its title rises.
  final bool isTab;

  /// Defaults to leaving the page the way the system's Back does.
  final VoidCallback? onBack;

  /// The controls in the title's upper right corner.
  final Widget? actions;

  /// What stands under the title's high end: a count, a person, a control.
  final Widget? underHighEnd;

  /// See [KubusSquareTitle.underHighAtEnd].
  final bool underHighAtEnd;

  /// From the word's lowest square to the content under it.
  final double contentGap;

  /// On a tablet, content starts on the window's reading edge even where the
  /// upright island has taken room from the page (R53).
  final bool readingFromWindow;

  /// One piece of data level with the title.
  final Widget? beside;

  /// The section's cubes.
  final List<KubusCubeItem> stair;

  /// What belongs to the title: under it on desktop, between it and the content
  /// on a phone.
  final List<Widget> side;
  final ScrollController? controller;
  final Future<void> Function()? onRefresh;

  @override
  State<KubusPage> createState() => _KubusPageState();

  Widget _build(BuildContext context, BoxConstraints constraints,
      GlobalKey contentKey, GlobalKey sideKey) {
    final media = MediaQuery.of(context);
    final uprightInset = KubusIslandScope.maybeOf(context)?.uprightInset ?? 0;
    // A panel beside the page, or a small desktop window, can leave less than
    // twelve columns. The page then starts after the island.
    final wide = KubusGrid.forWidth(constraints.maxWidth).isDesktop;
    final left = wide && cover == null ? 0.0 : uprightInset;
    final grid = KubusGrid.forWidth(constraints.maxWidth - left);
    final phoneIsland = island &&
        !embedded &&
        media.size.width < KubusIslandMetrics.uprightFrom &&
        uprightInset == 0;
    final keyboard = KeyboardInsetResolver.isKeyboardVisible(context);

    void back() =>
        (onBack ?? () => unawaited(Navigator.of(context).maybePop()))();
    // The shell draws Back for a page inside it.
    final ownBack = !isTab &&
        !embedded &&
        appBar == null &&
        uprightInset == 0 &&
        (cover == null || onBack != null || Navigator.canPop(context));
    final backBeside = ownBack && grid.isDesktop && cover == null;

    Widget page = _scroll(
      context,
      grid,
      contentKey: contentKey,
      sideKey: sideKey,
      top: media.padding.top +
          (phoneIsland
              ? KubusSpace.s8 + (isTab ? 0 : KubusSpace.s13)
              : KubusFamilySquare.top),
      readingX: readingFromWindow && !grid.isDesktop
          ? math.max(
              grid.gutter,
              KubusGrid.forWidth(constraints.maxWidth).readingX - left,
            )
          : grid.readingX,
      bottom: keyboard
          ? KubusSpace.s21
          : phoneIsland
              ? KubusIslandMetrics.contentClearance(context)
              : media.padding.bottom + KubusSpace.s55,
      back: ownBack && !backBeside
          ? IconButton(
              key: const Key('page_back'),
              tooltip: AppLocalizations.of(context)!.commonBack,
              onPressed: back,
              icon: KubusIcon(
                KubusGlyph.back,
                color: KubusFamilyColors.of(context).ink,
              ),
            )
          : null,
    );
    if (onRefresh case final refresh?) {
      page = RefreshIndicator(onRefresh: refresh, child: page);
    }
    if (backBeside) {
      page = Stack(
        children: [
          Positioned.fill(child: page),
          Positioned(
            left: grid.gutter,
            top: media.padding.top + KubusFamilySquare.top,
            child: KubusBackSquare(onPressed: back),
          ),
        ],
      );
    }
    if (phoneIsland && !isTab) {
      page = KubusFamilyPull(map: place == KubusPlace.map, child: page);
    }

    return MediaQuery(
      data: media.copyWith(
        size: Size(constraints.maxWidth - left, media.size.height),
      ),
      child: Scaffold(
        appBar: appBar,
        backgroundColor: KubusFamilyColors.of(context).ground,
        extendBody: true,
        body: Padding(padding: EdgeInsets.only(left: left), child: page),
        bottomNavigationBar: phoneIsland && !isTab && !keyboard
            ? KubusPhoneIsland(current: place)
            : null,
      ),
    );
  }

  Widget _scroll(
    BuildContext context,
    KubusGrid grid, {
    required GlobalKey contentKey,
    required GlobalKey sideKey,
    required double top,
    required double readingX,
    required double bottom,
    required Widget? back,
  }) {
    if (cover case final media?) {
      final wide = grid.width >= KubusIslandMetrics.uprightFrom;
      final hero = SliverToBoxAdapter(
        key: sideKey,
        child: Stack(children: [
          Semantics(label: title, image: true, child: media),
          if (back != null)
            PositionedDirectional(
              start: grid.gap,
              top: grid.gap,
              child: ColoredBox(
                  color: KubusFamilyColors.of(context).ground, child: back),
            ),
          if (actions != null)
            PositionedDirectional(
              end: grid.gap,
              top: grid.gap,
              child: ColoredBox(
                  color: KubusFamilyColors.of(context).ground, child: actions!),
            ),
        ]),
      );
      final details = SliverPadding(
        padding: EdgeInsetsDirectional.fromSTEB(wide ? grid.gap : grid.gutter,
            wide ? KubusSpace.s34 : KubusSpace.s21, grid.gutter, 0),
        sliver: SliverMainAxisGroup(key: contentKey, slivers: slivers),
      );
      return SafeArea(
        bottom: false,
        child: CustomScrollView(
          controller: controller,
          slivers: [
            if (wide)
              SliverCrossAxisGroup(slivers: [
                SliverCrossAxisExpanded(flex: 1, sliver: hero),
                SliverCrossAxisExpanded(flex: 2, sliver: details),
              ])
            else ...[hero, details],
            SliverToBoxAdapter(child: SizedBox(height: bottom)),
          ],
        ),
      );
    }
    final rising = !isTab;
    final heading = KubusSquareTitle(
      title: title,
      slant: rising ? KubusSlant.rising : KubusSlant.falling,
      gutter: grid.isDesktop ? 0 : grid.gutter,
      overLowEnd:
          rising ? (back ?? (grid.isDesktop ? actions : null)) : actions,
      besideHighEnd:
          rising && (back != null || !grid.isDesktop) ? actions : null,
      underHighEnd: underHighEnd,
      underHighAtEnd: underHighAtEnd,
      contentGap: contentGap,
      beside: beside,
      stair: stair,
    );
    final content = SliverPadding(
      padding: EdgeInsets.only(
        left: grid.isDesktop ? 0 : readingX,
        right: grid.gutter,
      ),
      sliver: SliverMainAxisGroup(key: contentKey, slivers: slivers),
    );
    final room = SliverToBoxAdapter(child: SizedBox(height: bottom));
    final sideColumn = Column(
      key: sideKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: grid.isDesktop
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.stretch,
      children: side,
    );

    if (grid.isDesktop) {
      return CustomScrollView(
        controller: controller,
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: top)),
          SliverCrossAxisGroup(
            slivers: [
              SliverConstrainedCrossAxis(
                maxExtent: grid.readingX,
                sliver: SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: grid.titleX,
                      right: grid.gap,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [heading, if (side.isNotEmpty) sideColumn],
                    ),
                  ),
                ),
              ),
              SliverCrossAxisExpanded(flex: 1, sliver: content),
            ],
          ),
          room,
        ],
      );
    }
    return CustomScrollView(
      controller: controller,
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: top)),
        SliverToBoxAdapter(child: heading),
        if (side.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: grid.gutter),
            sliver: SliverToBoxAdapter(child: sideColumn),
          ),
        content,
        room,
      ],
    );
  }
}

class _KubusPageState extends State<KubusPage> {
  // The reading column moves into a different sliver group at 1024.
  final _content = GlobalKey();
  final _side = GlobalKey();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) =>
            widget._build(context, constraints, _content, _side),
      );
}
