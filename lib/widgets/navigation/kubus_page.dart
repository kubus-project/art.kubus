import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/shell_routes.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/keyboard_inset_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/restoring_scroll_controller.dart';
import '../common/kubus_cube.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_margin_scroll.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_square_title.dart';
import '../detail/record_columns.dart';
import '../detail/record_opening.dart' show RecordOpeningGeometry;
import 'kubus_family_header.dart';
import 'kubus_island.dart';
import 'kubus_island_mount.dart';
import 'kubus_over_shell.dart';
import 'kubus_place.dart';
import 'kubus_rail_ground.dart';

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
/// A page opened over the whole desktop app carries the upright menu itself
/// ([KubusOverShell]).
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
    this.headTop,
    this.headAtWindowEdge = false,
    this.readingFromWindow = false,
    this.beside,
    this.stair = const [],
    this.side = const [],
    this.sideReads = false,
    this.controller,
    this.onRefresh,
    this.cover,
    this.coverHasPhoto = true,
    this.coverBeside = false,
    this.coverFullWidth = false,
    this.embedded = false,
    this.appBar,
    this.holdSide = false,
    this.contentReach = 0,
    this.island = true,
    this.showBack = true,
    this.backHeld = false,
    this.titleMaxWidth,
    this.evenStair = false,
    this.splitFrom,
    this.shellMenu = false,
    this.slant,
    this.showTitle = true,
    this.titleFocusNode,
    this.stopColor,
    this.familyHandle = true,
    this.rememberedAs,
  });

  /// The name its place is kept under while the title is still to come from the
  /// record. Without one the title is the name.
  final String? rememberedAs;

  /// Whether this context is below a page whose sliver places contents on
  /// the page's reading edge.
  static bool contains(BuildContext context) {
    var found = false;
    context.visitAncestorElements((element) {
      if (element.widget is KubusPage) {
        found = true;
        return false;
      }
      return true;
    });
    return found;
  }

  /// See [KubusSquareTitle.evenStair].
  final bool evenStair;

  /// A narrower title than its columns allow, where content hangs beside it.
  final double? titleMaxWidth;

  /// The desktop shell owns its island and Back even at a narrow width.
  final bool shellMenu;

  /// From this width the title column stands beside content below desktop.
  final double? splitFrom;

  /// The phone's handle to the family over the page. The open island lists the
  /// family too, so a page drawn without the handle loses nothing.
  final bool familyHandle;

  /// A pushed page whose word falls all the same; Back then stands over it.
  final KubusSlant? slant;

  /// Hides the square title when an adjacent editor owns the page heading.
  final bool showTitle;

  final FocusNode? titleFocusNode;

  /// The title's stop, for the one moment it blinks.
  final Color? stopColor;

  /// A detail page can lead with media instead of a square word. The title
  /// labels that media and the slivers carry the object's full display name.
  final Widget? cover;

  /// Whether this cover currently has a photograph behind its opening square.
  /// A drawing keeps Back as a plain glyph.
  final bool coverHasPhoto;

  /// A complete opening that owns its own columns, such as a record page.
  /// Unlike the older picture-and-side-panel frame, it spans the page width.
  final bool coverFullWidth;

  /// The cover is a drawing, not a photograph: on a tablet it stands beside the
  /// head in the left third, as on the desktop.
  final bool coverBeside;

  /// An enclosing panel supplies its own navigation and, unless it hands over
  /// [onBack], its own Back.
  final bool embedded;
  final PreferredSizeWidget? appBar;

  /// On desktop the title and [side] keep their place while the content
  /// scrolls: for a page that shows the chosen item beside its list.
  final bool holdSide;

  /// The content starts this far left of its column, for rows whose own
  /// targets reach out of it (a flat post's action row). The page's other
  /// parts then step back in by the same amount.
  final double contentReach;

  /// Off for a focused task (account entry), where a phone then has Back
  /// alone, and where the providers the island reads are missing.
  final bool island;

  /// False while leaving is not possible, so that no dead Back stands.
  final bool showBack;

  /// Back stands but does nothing: a request is out.
  final bool backHeld;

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

  /// The page head's top from the safe-area edge. Most pages inherit the
  /// family shell position; a drawing-matched flow may pin its own head.
  final double? headTop;

  /// Draws the first sliver from the window edge, behind the status area and
  /// rail. Its own controls must respect [MediaQuery.paddingOf] separately.
  final bool headAtWindowEdge;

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

  /// Below desktop [side] is words and figures that stand on the reading
  /// column's edge, not a stair that belongs to the title.
  final bool sideReads;
  final ScrollController? controller;
  final Future<void> Function()? onRefresh;

  @override
  State<KubusPage> createState() => _KubusPageState();

  void _goBack(BuildContext context) =>
      (onBack ?? () => unawaited(leave(Navigator.of(context))))();

  /// A page may stand alone, as after a sign-in or a restored address: with
  /// nothing beneath it, Back leads into the app.
  static Future<void> leave(NavigatorState navigator) async {
    if (await navigator.maybePop() || !navigator.mounted) return;
    unawaited(
        navigator.pushNamedAndRemoveUntil(ShellRoutes.main, (_) => false));
  }

  Widget _build(
    BuildContext context,
    BoxConstraints constraints,
    GlobalKey pageKey,
    GlobalKey contentKey,
    GlobalKey sideKey,
    ScrollController? controller,
  ) {
    final media = MediaQuery.of(context);
    final uprightInset = KubusIslandScope.maybeOf(context)?.uprightInset ?? 0;
    // A panel beside the page, or a small desktop window, can leave less than
    // twelve columns. The page then starts after the island.
    final wide = KubusGrid.forWidth(constraints.maxWidth).isDesktop;
    // A picture runs behind the rail; only its words keep clear of it.
    final left = wide || cover != null ? 0.0 : uprightInset;
    final grid = KubusGrid.forWidth(constraints.maxWidth - left);
    // Phone and tablet: the head stands at one height, with the island at the
    // bottom or without it.
    final phonePage = !embedded &&
        !shellMenu &&
        media.size.width < KubusIslandMetrics.uprightFrom &&
        uprightInset == 0;
    final phoneIsland = island && phonePage;
    final keyboard = KeyboardInsetResolver.isKeyboardVisible(context);

    void back() => _goBack(context);
    // The shell draws Back for a page inside it.
    final ownBack = showBack &&
        !isTab &&
        !shellMenu &&
        !KubusIslandScope.railHasBackOf(context) &&
        appBar == null &&
        uprightInset == 0 &&
        (onBack != null ||
            !embedded && (cover == null || Navigator.canPop(context)));
    final backBeside = ownBack && grid.isDesktop && cover == null;

    Widget page = _scroll(
      context,
      grid,
      contentKey: contentKey,
      sideKey: sideKey,
      controller: controller,
      top: (headAtWindowEdge ? 0 : media.padding.top) +
          (headTop ??
              (headAtWindowEdge
                  ? 0
                  : phonePage
                      ? KubusSpace.s8 + (isTab ? 0 : KubusSpace.s13)
                      : KubusFamilySquare.top)),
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
      back: !ownBack || backBeside
          ? null
          : cover != null
              ? ValueListenableBuilder<bool>(
                  valueListenable: RecordColumns.pictureFailedOf(context) ??
                      const AlwaysStoppedAnimation<bool>(false),
                  builder: (context, pictureFailed, _) => KubusBackSquare(
                    onPressed: back,
                    block: coverHasPhoto &&
                        !pictureFailed &&
                        !(coverBeside && grid.isPhone),
                    size: Size(grid.isDesktop ? 56 : 48, 48),
                  ),
                )
              : IconButton(
                  key: const Key('page_back'),
                  tooltip: AppLocalizations.of(context)!.commonBack,
                  onPressed: backHeld ? null : back,
                  icon: KubusIcon(
                    KubusGlyph.back,
                    color: backHeld
                        ? KubusFamilyColors.of(context).secondary
                        : KubusFamilyColors.of(context).ink,
                  ),
                ),
    );
    if (onRefresh case final refresh?) {
      page = RefreshIndicator(onRefresh: refresh, child: page);
    }
    // Always the same tree: a Stack that came and went at 1024 built the scroll
    // view again, back at the top.
    // The key carries it in and out of the phone's pull when a phone is turned.
    page = Stack(
      key: pageKey,
      children: [
        Positioned.fill(child: page),
        if (backBeside)
          Positioned(
            left: grid.gutter,
            top: media.padding.top + KubusFamilySquare.top,
            child: KubusBackSquare(onPressed: backHeld ? () {} : back),
          ),
      ],
    );
    page = KubusStatusGround(child: page);
    // A picture starts at the top edge, so there is no room above it for the
    // family's handle.
    if (phoneIsland && !isTab && cover == null && familyHandle) {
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
        body: Padding(
          padding: EdgeInsets.only(left: left),
          child: page,
        ),
        // The shell leaves the island of the AR tab to its page: the camera
        // has none, a page in its place does.
        bottomNavigationBar:
            phoneIsland && (!isTab || place == KubusPlace.ar) && !keyboard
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
    required ScrollController? controller,
    required double top,
    required double readingX,
    required double bottom,
    required Widget? back,
  }) {
    if (cover case final media?) {
      final beside =
          !coverFullWidth && (grid.isDesktop || coverBeside && !grid.isPhone);
      // One place for Back on every page that opens with a picture.
      final narrowRecord =
          coverFullWidth && grid.width < RecordOpeningGeometry.desktopFrom;
      final toolX = narrowRecord ? KubusSpace.s21 : grid.gutter;
      final drawnY =
          narrowRecord || grid.isPhone ? KubusSpace.s34 : grid.gutter;
      // The photograph runs under the clock.
      final toEdge = coverFullWidth && !headAtWindowEdge;
      final toolY = toEdge ? KubusStatusGround.clear(context, drawnY) : drawnY;
      final hero = SliverToBoxAdapter(
        key: sideKey,
        child: Stack(
          children: [
            if (coverFullWidth)
              media
            else
              Semantics(label: title, image: true, child: media),
            if (back != null)
              PositionedDirectional(
                start: toolX,
                top: toolY,
                child: back,
              ),
            if (actions != null)
              PositionedDirectional(
                end: toolX,
                top: toolY,
                // Over a drawing on the phone the control has no block.
                child: coverBeside && grid.isPhone
                    ? actions!
                    : KubusOffsetBlock(child: actions!),
              ),
          ],
        ),
      );
      // A record page's content keeps its opening's columns.
      final record = coverFullWidth ? RecordColumns.maybeOf(context) : null;
      final details = SliverPadding(
        padding: EdgeInsetsDirectional.fromSTEB(
          record != null
              ? record.wordLeft
              : beside
                  ? grid.gap
                  : grid.isPhone
                      ? grid.gutter
                      : grid.readingX,
          KubusSpace.s34,
          record?.end ?? grid.gutter,
          0,
        ),
        sliver: SliverMainAxisGroup(key: contentKey, slivers: slivers),
      );
      return SafeArea(
        top: !headAtWindowEdge && !toEdge,
        bottom: false,
        child: CustomScrollView(
          controller: controller,
          slivers: [
            if (beside)
              SliverCrossAxisGroup(
                slivers: [
                  SliverConstrainedCrossAxis(
                    maxExtent: grid.readingX - grid.gap,
                    sliver: hero,
                  ),
                  SliverCrossAxisExpanded(flex: 1, sliver: details),
                ],
              )
            else ...[
              hero,
              details,
            ],
            SliverToBoxAdapter(child: SizedBox(height: bottom)),
          ],
        ),
      );
    }
    final rising = slant != null ? slant == KubusSlant.rising : !isTab;
    // On desktop a 48 px target over the word starts 12 px before it, so that
    // its drawing stands on the word's edge (R42.2).
    final hasHeadContent = showTitle ||
        beside != null ||
        side.isNotEmpty ||
        actions != null ||
        underHighEnd != null;
    final split = hasHeadContent &&
        (grid.isDesktop || (splitFrom != null && grid.width >= splitFrom!));
    // Keep HEAD's desktop overlap; below it the split uses the creator grid.
    final hang = grid.isDesktop ? KubusGrid.toolInset : 0.0;
    final heading = !showTitle
        ? const SizedBox.shrink()
        : KubusSquareTitle(
            title: title,
            maxWidth: titleMaxWidth,
            evenStair: evenStair,
            slant: rising ? KubusSlant.rising : KubusSlant.falling,
            gutter: grid.isDesktop
                ? hang
                : split
                    ? 0
                    : grid.gutter,
            overLowEnd: rising ? (back ?? (split ? actions : null)) : actions,
            besideHighEnd: rising && (back != null || !split) ? actions : null,
            underHighEnd: underHighEnd,
            underHighAtEnd: underHighAtEnd,
            contentGap: contentGap,
            beside: beside,
            stair: stair,
            headingFocusNode: titleFocusNode,
            stopColor: stopColor,
          );
    // Over a falling word the corner is the count's; Back has its own line.
    // So it has on a page that draws no word.
    final backOver = back != null && (!rising || !showTitle) && !grid.isDesktop
        ? Padding(
            // The arrow, not its 48 px target, stands on the gutter.
            padding: EdgeInsets.only(left: grid.gutter - 12),
            child: Align(alignment: Alignment.centerLeft, child: back),
          )
        : null;
    // Only the one-column page can draw its head across the window. The split
    // page keeps it in the reading column, set back like every other part.
    final edgeHead =
        headAtWindowEdge && !split && slivers.isNotEmpty ? slivers.first : null;
    final visibleSlivers = edgeHead != null
        ? slivers.skip(1).toList(growable: false)
        : headAtWindowEdge && slivers.isNotEmpty
            ? <Widget>[
                SliverPadding(
                  padding: EdgeInsetsDirectional.only(start: contentReach),
                  sliver: slivers.first,
                ),
                ...slivers.skip(1),
              ]
            : slivers;
    final recordEdge = RecordColumns.readingEdgeOf(context, width: grid.width);
    final content = SliverPadding(
      padding: EdgeInsets.only(
          left: recordEdge != null
              ? math.max(0, recordEdge - contentReach)
              : split
                  ? 0
                  : math.max(0, readingX - contentReach),
          right: grid.gutter),
      sliver: SliverMainAxisGroup(
        key: contentKey,
        slivers: visibleSlivers,
      ),
    );
    final room = SliverToBoxAdapter(child: SizedBox(height: bottom));
    // A page that reads again on a pull can be pulled while it is short.
    final physics =
        onRefresh == null ? null : const AlwaysScrollableScrollPhysics();
    final sideColumn = Column(
      key: sideKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          split ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
      children: side,
    );

    final sideBlock = Padding(
      padding: EdgeInsets.only(
        left: grid.titleX - hang,
        right: math.max(0, grid.gap - hang - contentReach),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heading,
          if (side.isNotEmpty)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hang),
              child: sideColumn,
            ),
        ],
      ),
    );
    if (grid.isDesktop && holdSide && hasHeadContent) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: grid.readingX - contentReach,
            child: SingleChildScrollView(
              padding: EdgeInsets.only(top: top, bottom: bottom),
              child: sideBlock,
            ),
          ),
          Expanded(
            child: CustomScrollView(
              controller: controller,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: SizedBox(height: top)),
                content,
                room,
              ],
            ),
          ),
        ],
      );
    }
    if (split) {
      return CustomScrollView(
        controller: controller,
        physics: physics,
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: top)),
          SliverCrossAxisGroup(
            slivers: [
              SliverConstrainedCrossAxis(
                maxExtent: grid.readingX - contentReach,
                sliver: SliverToBoxAdapter(child: sideBlock),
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
      physics: physics,
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: top)),
        if (backOver != null) SliverToBoxAdapter(child: backOver),
        SliverToBoxAdapter(child: heading),
        if (edgeHead != null) edgeHead,
        if (side.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.only(
                left: sideReads ? readingX : grid.gutter, right: grid.gutter),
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
  final _frame = GlobalKey();
  final _content = GlobalKey();
  final _side = GlobalKey();

  /// Only for a page the wide shell builds again on Back: it returns to where
  /// it stood, also when its content arrives late.
  RestoringScrollController? _kept;

  @override
  void dispose() {
    _kept?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kept = widget.controller == null &&
            RestoringScrollController.isNeededAt(context)
        ? _kept ??= RestoringScrollController(
            'page:${widget.rememberedAs ?? widget.title}')
        : null;
    return _page(context, widget.controller ?? kept);
  }

  Widget _page(BuildContext context, ScrollController? controller) =>
      KubusOverShell(
        enabled: !widget.embedded &&
            widget.appBar == null &&
            (widget.island || widget.shellMenu),
        place: widget.place,
        onBack: !widget.showBack || widget.isTab
            ? null
            : widget.backHeld
                ? () {}
                : () => widget._goBack(context),
        child: LayoutBuilder(
          builder: (context, constraints) {
            Widget page(BoxConstraints box) => widget._build(
                context, box, _frame, _content, _side, controller);
            // A page with a picture centres its own columns.
            if (constraints.maxWidth <= KubusGrid.widest ||
                widget.cover != null) {
              return page(constraints);
            }
            final centred = ColoredBox(
              color: KubusFamilyColors.of(context).ground,
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: KubusGrid.widest,
                  child: page(constraints.copyWith(
                      minWidth: KubusGrid.widest, maxWidth: KubusGrid.widest)),
                ),
              ),
            );
            return KubusMarginScroll.hasAncestor(context)
                ? centred
                : KubusMarginScroll(child: centred);
          },
        ),
      );
}
