import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/home/home_quick_action_models.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';

import 'package:shared_preferences/shared_preferences.dart';
import '../common/kubus_cube.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_square_title.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_rail_ground.dart';
import 'home_parts.dart';
import '../../widgets/kubus_snackbar.dart';
import '../common/kubus_ground.dart';

const _homeHeaderCompactIdentityWidth = 150.0;
const _homeHeaderSeparateIdentityWidth = 340.0;
const _homeTitleColumnSpan = 3;

class HomeHeader extends StatelessWidget {
  const HomeHeader(
      {super.key,
      required this.name,
      required this.greeting,
      this.photo,
      required this.unread,
      required this.account,
      required this.search,
      required this.notifications,
      required this.settings,
      this.role});
  final String name, greeting;
  final String? role;

  /// Null for a guest: no square stands where a portrait would.
  final Widget? photo;
  final int unread;
  final VoidCallback account, search, notifications, settings;

  /// The portrait knows its size here, and with it the size of its role sign.
  Widget? _photoIn(double size) => switch (photo) {
        final HomeIdentityPortrait portrait => portrait.withRadius(size / 2),
        final other => other,
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final grid = KubusGrid.of(context);
    final wide = grid.isDesktop;
    // The drawing of a corner control stands on the page's edge, not its 48 px
    // target (N319); a tablet's edge is wider than a phone's.
    final start = grid.gutter;
    final end = grid.toolGutter;
    final label = [
      if (greeting.isNotEmpty) l.homeBoardGreeting(greeting, name) else name,
      if (role != null) role
    ].join(', ');
    final identity = KubusPressable(
        label: label,
        tooltip: label,
        onPressed: account,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(children: [
              if (!wide && photo != null) ...[
                SizedBox.square(dimension: 34, child: _photoIn(34)),
                const SizedBox(width: KubusSpace.s13),
              ],
              Expanded(
                  child: Text(name,
                      style: type.rowTitle,
                      maxLines: wide ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: wide ? TextAlign.end : TextAlign.start)),
              if (wide && photo != null) ...[
                const SizedBox(width: KubusSpace.s13),
                SizedBox.square(dimension: 48, child: _photoIn(48))
              ]
            ])));
    final actions = [
      HomeSquare(KubusGlyph.bell, l.commonNotifications, notifications,
          unread: unread),
      HomeSquare(KubusGlyph.settings, l.settingsTitle, settings),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final innerWidth = (constraints.maxWidth - (wide ? 0 : start + end))
          .clamp(1.0, double.infinity)
          .toDouble();
      final photoWidth = !wide && photo != null ? 34 + KubusSpace.s13 : 0.0;
      final compactNameWidth = (innerWidth - 3 * 48 - photoWidth)
          .clamp(1.0, double.infinity)
          .toDouble();
      final fullNameWidth =
          (innerWidth - photoWidth).clamp(1.0, double.infinity).toDouble();
      TextPainter measure(double width, {int? maxLines}) => TextPainter(
            text: TextSpan(text: name, style: type.rowTitle),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: maxLines,
          )..layout(maxWidth: width);

      final compactMeasure = measure(compactNameWidth, maxLines: 2);
      final longestWord = name
          .split(RegExp(r'\s+'))
          .where((word) => word.isNotEmpty)
          .fold<double>(0, (widest, word) {
        final wordPainter = TextPainter(
          text: TextSpan(text: word, style: type.rowTitle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final wordWidth = wordPainter.width;
        wordPainter.dispose();
        return wordWidth > widest ? wordWidth : widest;
      });
      final separate = !wide &&
          (compactMeasure.didExceedMaxLines ||
              longestWord > compactNameWidth && longestWord <= fullNameWidth);
      compactMeasure.dispose();
      final wideIdentityMeasure = wide
          ? measure(
              _homeHeaderSeparateIdentityWidth - (photo == null ? 0 : 61),
              maxLines: 2,
            )
          : null;
      final wideSeparate = wideIdentityMeasure?.didExceedMaxLines ?? false;
      wideIdentityMeasure?.dispose();
      if (separate) {
        return Padding(
            padding:
                EdgeInsets.fromLTRB(start, KubusSpace.s8, end, KubusSpace.s8),
            child: Column(children: [
              identity,
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                HomeSquare(KubusGlyph.search, l.homeBoardSearch, search),
                ...actions
              ])
            ]));
      }
      return Padding(
          padding: wide
              ? const EdgeInsets.symmetric(vertical: KubusSpace.s8)
              : EdgeInsets.fromLTRB(start, KubusSpace.s8, end, KubusSpace.s8),
          child: Row(children: [
            if (wide) ...[
              Expanded(
                  child: KubusPressable(
                      label: l.homeBoardSearch,
                      onPressed: search,
                      child: KubusOffsetBlock(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: KubusSpace.s13),
                              child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 48),
                                  child: Row(children: [
                                    const KubusIcon(KubusGlyph.search),
                                    const SizedBox(width: KubusSpace.s13),
                                    Expanded(
                                        child: Text(l.homeBoardSearch,
                                            style: type.body))
                                  ])))))),
              const SizedBox(width: KubusSpace.s21)
            ] else ...[
              Expanded(child: identity),
              HomeSquare(KubusGlyph.search, l.homeBoardSearch, search)
            ],
            ...actions,
            if (wide)
              SizedBox(
                  width: wideSeparate
                      ? _homeHeaderSeparateIdentityWidth
                      : _homeHeaderCompactIdentityWidth,
                  child: identity)
          ]));
    });
  }
}

class HomeWallet extends StatelessWidget {
  const HomeWallet(this.address, this.network, this.copy, {super.key});
  final String address, network;
  final VoidCallback copy;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final l = AppLocalizations.of(context)!;
    final label = [
      l.navigationScreenWallet,
      network.isEmpty ? address : l.homeBoardWallet(address, network)
    ].join(' · ');
    return Align(
        alignment: Alignment.centerLeft,
        child: KubusPressable(
            label: [MaterialLocalizations.of(context).copyButtonLabel, label]
                .join(' '),
            onPressed: copy,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                      child: Text(label,
                          style: type.small
                              .copyWith(fontWeight: FontWeight.w800))),
                  const SizedBox(width: KubusSpace.s8),
                  KubusIcon(KubusGlyph.copy,
                      size: 16, color: KubusFamilyColors.of(context).secondary),
                ]))));
  }
}

class HomeChapter extends StatelessWidget {
  const HomeChapter(this.title, this.child,
      {super.key,
      this.falls = false,
      this.stair = const [],
      this.link,
      this.columns = 8,
      this.opens = false,
      this.headingFocusNode});
  final int columns;

  /// The first word under the page's head.
  final bool opens;
  final String title;
  final Widget child;
  final bool falls;
  final List<KubusCubeItem> stair;
  final Widget? link;
  final FocusNode? headingFocusNode;

  /// How far the highest square of the word stands under the chapter's top.
  /// Zero under a stair, whose cubes are the top of the title.
  double _wordInkTop(BuildContext context, KubusGrid grid) {
    if (stair.isNotEmpty) return 0;
    final slant = falls ? KubusSlant.falling : KubusSlant.rising;
    final ramp = KubusSquareTitle.rampOf(context, title,
        slant: slant, room: grid.span(_homeTitleColumnSpan));
    if (ramp == null) return 0;
    final word = TextPainter(
      text: TextSpan(
          text: title,
          style: TextStyle(
              fontFamily: 'kubus squares',
              fontSize: ramp.fontSize,
              height: 104 / 96,
              leadingDistribution: TextLeadingDistribution.even,
              letterSpacing: 0)),
      textScaler: TextScaler.noScaling,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    var top = double.infinity;
    for (var i = 0; i < title.length; i++) {
      for (final box in word.getBoxesForSelection(
          TextSelection(baseOffset: i, extentOffset: i + 1))) {
        // Each letter is highest at the side nearer the word's high end. The
        // last square of a letter's box is empty.
        final x = falls ? box.left : box.right - ramp.square;
        final fall = KubusTitleRamp.slope * x.clamp(0, ramp.end);
        final y = ramp.letterTop(title[i]) + (falls ? fall : ramp.drop - fall);
        if (y < top) top = y;
      }
    }
    word.dispose();
    return top.isFinite ? math.max(0, ramp.overshoot + top) : 0;
  }

  @override
  Widget build(BuildContext context) {
    final grid = KubusGrid.of(context);
    final separateLink =
        !grid.isDesktop && MediaQuery.textScalerOf(context).scale(17) > 22;
    final word = KubusSquareTitle(
        title: title,
        slant: falls ? KubusSlant.falling : KubusSlant.rising,
        stair: stair,
        underHighEnd: grid.isDesktop || separateLink ? null : link,
        startsAtInk: opens && !grid.isDesktop,
        contentGap: grid.isDesktop ? homeNoSpacing : KubusSpace.s34,
        gutter: grid.isDesktop ? homeNoSpacing : grid.gutter,
        headingFocusNode: headingFocusNode);
    if (grid.isDesktop) {
      return Padding(
          padding: EdgeInsets.only(left: grid.titleX, right: grid.gutter),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: grid.span(_homeTitleColumnSpan),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [word, if (link != null) link!])),
            SizedBox(width: grid.gap),
            Expanded(
                child: Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                        // The words never stand higher than their title.
                        padding:
                            EdgeInsets.only(top: _wordInkTop(context, grid)),
                        child: ConstrainedBox(
                            constraints:
                                BoxConstraints(maxWidth: grid.span(columns)),
                            child: child))))
          ]));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      word,
      if (separateLink && link != null)
        HomeReading(Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s21),
            child: Align(alignment: Alignment.centerLeft, child: link!))),
      HomeReading(child),
    ]);
  }
}

class HomeReading extends StatelessWidget {
  const HomeReading(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final grid = KubusGrid.of(context);
    return Padding(
        padding: EdgeInsets.only(left: grid.readingX, right: grid.gutter),
        child: child);
  }
}

class HomeTabs extends StatefulWidget {
  const HomeTabs({super.key, required this.stats, required this.feed});
  final Widget stats, feed;
  @override
  State<HomeTabs> createState() => _HomeTabsState();
}

class _HomeTabsState extends State<HomeTabs> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HomeChoices([l.gallerySectionStats, l.commonFeed], tab,
          (i) => setState(() => tab = i)),
      const SizedBox(height: KubusSpace.s21),
      if (tab == 0) widget.stats else widget.feed
    ]);
  }
}

typedef HomeSection = ({String id, String label, Widget child});

class HomeSectionFocusController {
  Object? _owner;
  Future<bool> Function(HomeSectionFocusTarget)? _focus;

  void attach(
    Object owner,
    Future<bool> Function(HomeSectionFocusTarget) focus,
  ) {
    _owner = owner;
    _focus = focus;
  }

  void detach(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _focus = null;
  }

  Future<bool> focus(HomeSectionFocusTarget section) async =>
      _focus?.call(section) ?? false;
}

/// Whether the desktop opening is really on the page. It needs more room than
/// the desktop Home itself, so what it carries must stand elsewhere without it.
class HomeOpeningShown extends InheritedWidget {
  const HomeOpeningShown(
      {super.key, required this.shown, required super.child});

  final bool shown;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeOpeningShown>()?.shown ??
      false;

  @override
  bool updateShouldNotify(HomeOpeningShown old) => old.shown != shown;
}

class HomeFlow extends StatefulWidget {
  const HomeFlow(
      {super.key,
      required this.header,
      required this.sections,
      required this.shortcuts,
      required this.owner,
      required this.slot,
      required this.shortcutsTitle,
      this.opening,
      this.phoneOpeningBuilder,
      this.openingPending = false,
      this.desktopRailInset,
      this.sectionFocusController,
      this.programmeHeadingFocusNode,
      this.onRefresh});

  /// Null on the phone route, zero where the host already keeps the rail clear.
  final double? desktopRailInset;

  /// Pulling the page down reads it again.
  final RefreshCallback? onRefresh;
  final Widget header;
  final Widget? opening;
  final Widget Function(
    bool Function() canSettleImageAspect,
    String firstSectionId,
  )? phoneOpeningBuilder;

  /// What opens the page is still being read. Nothing below the head is shown
  /// on a phone or tablet yet, so that nothing is ever pushed down later.
  final bool openingPending;
  final List<HomeSection> sections, shortcuts;
  final String owner, shortcutsTitle;
  final String slot;
  final HomeSectionFocusController? sectionFocusController;
  final FocusNode? programmeHeadingFocusNode;
  @override
  State<HomeFlow> createState() => _HomeFlowState();
}

class _HomeFlowState extends State<HomeFlow> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _programmeTargetKey = GlobalKey();
  final GlobalKey _phoneOpeningKey = GlobalKey();

  /// Screens laid out beyond the visible one while the page looks for a
  /// chapter. Null in ordinary use.
  int? _reach;
  Future<bool>? _journey;
  bool _visitorScrolled = false;
  bool _visitorTouched = false;
  List<String> order = [], actions = [];
  bool _arranging = false;
  List<HomeSection>? _draftSections, _draftShortcuts;
  // The shell's rail, where the desktop arrange view puts its Back.
  void Function(Object, VoidCallback?)? _setRailStep;
  bool _railStepShown = false, _visible = true;
  String get prefix => 'home.${widget.owner}';
  @override
  void initState() {
    super.initState();
    widget.sectionFocusController?.attach(this, _focusSection);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final report = KubusIslandScope.maybeOf(context)?.setRailStep;
    if (report != null) _setRailStep = report;
    // Behind another place Home is kept but not shown.
    _visible = TickerMode.valuesOf(context).enabled;
    _syncRailStep();
  }

  void _syncRailStep() {
    bool wanted() => _arranging && _visible;
    if (_setRailStep == null || wanted() == _railStepShown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || wanted() == _railStepShown) return;
      _railStepShown = wanted();
      _setRailStep!(this, _railStepShown ? _cancelDesktopArrange : null);
    });
  }

  @override
  void dispose() {
    if (_railStepShown) {
      final report = _setRailStep;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => report?.call(this, null));
    }
    widget.sectionFocusController?.detach(this);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(HomeFlow old) {
    super.didUpdateWidget(old);
    if (old.sectionFocusController != widget.sectionFocusController) {
      old.sectionFocusController?.detach(this);
      widget.sectionFocusController?.attach(this, _focusSection);
    }
    if (old.owner != widget.owner) {
      order = [];
      actions = [];
      _arranging = false;
      _draftSections = null;
      _draftShortcuts = null;
      _load();
    }
    if (old.phoneOpeningBuilder != null && widget.phoneOpeningBuilder == null) {
      _keepVisibleChapterPositionAfterOpeningLeaves();
    }
  }

  void _keepVisibleChapterPositionAfterOpeningLeaves() {
    if (!_scrollController.hasClients) return;
    final render = _phoneOpeningKey.currentContext?.findRenderObject();
    final height = render is RenderBox ? render.size.height : 0.0;
    final position = _scrollController.position;
    if (position.pixels <= 0 || height <= 0) return;
    // The opening leaves with the 21 that stood under it.
    final target = (position.pixels - height - KubusSpace.s21)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.jumpTo(target
            .clamp(
              _scrollController.position.minScrollExtent,
              _scrollController.position.maxScrollExtent,
            )
            .toDouble());
      }
    });
  }

  /// A second tap joins the movement that is already under way.
  Future<bool> _focusSection(HomeSectionFocusTarget target) =>
      _journey ??= _travelTo(target).whenComplete(() => _journey = null);

  Future<bool> _travelTo(HomeSectionFocusTarget target) async {
    if (!sorted(widget.sections, order)
            .any((section) => section.id == target.name) ||
        !_scrollController.hasClients) {
      return false;
    }
    _visitorScrolled = false;
    try {
      // Something on the way may grow or change place: then settle again.
      for (var pass = 0; pass < 4; pass++) {
        final goal = await _findProgramme();
        // The visitor took hold of the page: it is theirs, focus included.
        if (_visitorScrolled) return true;
        if (goal == null || !mounted || !_scrollController.hasClients) {
          return false;
        }
        final position = _scrollController.position;
        final distance = (goal - position.pixels).abs();
        if (distance <= 1) break;
        if (pass == 3 || MediaQuery.disableAnimationsOf(context)) {
          position.jumpTo(goal);
          continue;
        }
        final pages = distance / position.viewportDimension;
        _visitorTouched = false;
        await position.animateTo(
          goal,
          duration: Duration(
              milliseconds: (240 + 120 * pages).clamp(240, 720).round()),
          curve: Curves.easeInOutCubic,
        );
        if (!mounted || !_scrollController.hasClients) return false;
        // Stopped short under a finger: the page stays there. Without one it
        // became shorter on the way and is measured again.
        final short = (_scrollController.position.pixels - goal).abs() > 1;
        if (short && _visitorTouched) return true;
      }
      if (_visitorScrolled) return true;
      widget.programmeHeadingFocusNode?.requestFocus();
      return true;
    } finally {
      if (mounted && _reach != null) setState(() => _reach = null);
    }
  }

  /// A far section is not laid out, so its place is unknown. Look one screen
  /// further each frame, only until it is found: one movement follows, never
  /// a series. One screen more is laid out below it, because the end of the
  /// page is only an estimate until then and the page would spring back.
  Future<double?> _findProgramme() async {
    var offset = _programmeOffset();
    var below = _reach != null && offset != null;
    for (var reach = _reach ?? 0; (offset == null || !below) && reach < 60;) {
      below = offset != null;
      reach++;
      setState(() => _reach = reach);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scrollController.hasClients || _visitorScrolled) {
        return null;
      }
      offset = _programmeOffset();
    }
    return offset;
  }

  /// Where the page must stand to show the programme, or null while the list
  /// has not laid it out.
  double? _programmeOffset() {
    final target = _programmeTargetKey.currentContext?.findRenderObject();
    if (target == null || !target.attached) return null;
    for (RenderObject? node = target; node != null; node = node.parent) {
      final data = node.parentData;
      // A visited chapter that left the screen is kept, but its place is old.
      if (data is SliverMultiBoxAdaptorParentData && data.keptAlive) {
        return null;
      }
      if (node is RenderAbstractViewport) break;
    }
    final position = _scrollController.position;
    return RenderAbstractViewport.of(target)
        .getOffsetToReveal(target, 0)
        .offset
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
  }

  Future<void> _load() async {
    final key = prefix;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || prefix != key) return;
    setState(() {
      order = prefs.getStringList('$key.sections') ?? [];
      actions = prefs.getStringList('$key.actions') ?? [];
    });
  }

  List<HomeSection> sorted(List<HomeSection> rows, List<String> ids) {
    final map = {for (final row in rows) row.id: row};
    return [
      for (final id in ids)
        if (map.containsKey(id)) map.remove(id)!,
      ...map.values
    ];
  }

  Future<void> arrange(
      List<HomeSection> sections, List<HomeSection> shortcuts) async {
    final key = prefix;
    final l = AppLocalizations.of(context)!;
    if (widget.desktopRailInset != null) {
      setState(() {
        _draftSections = List<HomeSection>.of(sections);
        _draftShortcuts = List<HomeSection>.of(shortcuts);
        _arranging = true;
      });
      return;
    }
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => _Arrange(sections, shortcuts, widget.shortcutsTitle)));
    if (!mounted || saved != true || prefix != key) return;
    await _saveArrangement(key, sections, shortcuts, l);
  }

  Future<void> _saveArrangement(String key, List<HomeSection> sections,
      List<HomeSection> shortcuts, AppLocalizations l) async {
    if (!mounted || prefix != key) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || prefix != key) return;
    setState(() {
      order = sections.map((e) => e.id).toList();
      actions = shortcuts.map((e) => e.id).toList();
    });
    final ok = await Future.wait([
      prefs.setStringList('$key.sections', order),
      prefs.setStringList('$key.actions', actions)
    ]);
    if (mounted && ok.contains(false)) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l.commonSomethingWentWrong)));
    }
  }

  void _cancelDesktopArrange() {
    if (!_arranging) return;
    setState(() {
      _arranging = false;
      _draftSections = null;
      _draftShortcuts = null;
    });
  }

  Future<void> _saveDesktopArrange() async {
    final sections = _draftSections;
    final shortcuts = _draftShortcuts;
    if (!_arranging || sections == null || shortcuts == null) return;
    final key = prefix;
    final l = AppLocalizations.of(context)!;
    setState(() {
      _arranging = false;
      _draftSections = null;
      _draftShortcuts = null;
    });
    await _saveArrangement(key, sections, shortcuts, l);
  }

  Widget _refreshable(Widget list) {
    final refresh = widget.onRefresh;
    return refresh == null
        ? list
        : RefreshIndicator(onRefresh: refresh, child: list);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        _syncRailStep();
        final grid = KubusGrid.forWidth(box.maxWidth);
        final wide = grid.isDesktop;
        final sections = sorted(widget.sections, order);
        final shortcuts = sorted(widget.shortcuts, actions)
            .where((shortcut) =>
                shortcut.id != 'events' ||
                sections.any((section) => section.id == 'programme'))
            .toList();
        final l = AppLocalizations.of(context)!;
        double sectionGap(int index, String id) {
          if (!wide && index == 0 && widget.phoneOpeningBuilder != null) {
            return KubusSpace.s21;
          }
          // The panels bring their own air, and none when nothing is in them.
          if (id == 'panels') {
            return wide ? KubusSpace.s55 : homeNoSpacing;
          }
          if (wide) return KubusSpace.s55;
          if (index == 0) return KubusSpace.s13;
          return id == 'labs' ? KubusSpace.s34 : KubusSpace.s55;
        }

        // These lists come without a margin: this page sets it, once, around
        // one list or around the grid neighbouring lists share.
        const directoryIds = <String>{
          'profile',
          'institution',
          'exhibition',
          'event',
          'artwork',
        };
        final content = <Widget>[
          if (wide && widget.opening != null)
            widget.opening!
          else if (wide)
            HomeReading(widget.header)
          else
            widget.header,
        ];
        if (!wide && widget.phoneOpeningBuilder != null) {
          final buildOpening = widget.phoneOpeningBuilder!;
          content
            ..add(const SizedBox(height: KubusSpace.s13))
            ..add(KeyedSubtree(
              key: _phoneOpeningKey,
              child: buildOpening(
                () => !_visitorTouched && !_visitorScrolled,
                sections.isEmpty ? '' : sections.first.id,
              ),
            ));
        }
        final waiting = !wide && widget.openingPending;
        if (waiting) {
          content
            ..add(const SizedBox(height: KubusSpace.s13))
            ..add(HomeReading(HomeMessage(l.commonLoading)));
        }
        var index = waiting ? sections.length : 0;
        while (index < sections.length) {
          final section = sections[index];
          content.add(SizedBox(height: sectionGap(index, section.id)));
          if (wide && directoryIds.contains(section.id)) {
            var end = index + 1;
            while (end < sections.length &&
                directoryIds.contains(sections[end].id)) {
              end++;
            }
            final directory = sections.sublist(index, end);
            final children = [
              for (final item in directory)
                KeyedSubtree(key: ValueKey(item.id), child: item.child),
            ];
            content.add(children.length == 1
                ? HomeReading(children.single)
                : HomeReading(HomeGrid(children,
                    count: 2,
                    minimum: 340,
                    gap: KubusSpace.s21,
                    rowGap: KubusSpace.s34)));
            index = end;
            continue;
          }
          content.add(KeyedSubtree(
              key: ValueKey(section.id),
              child: section.id == widget.slot
                  ? HomeReading(Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          HomeHeading(widget.shortcutsTitle),
                          for (final action in shortcuts) action.child,
                        ]))
                  : directoryIds.contains(section.id)
                      ? HomeReading(section.child)
                      : section.id == 'programme'
                          ? KeyedSubtree(
                              key: _programmeTargetKey,
                              child: section.child,
                            )
                          : section.child));
          index++;
        }
        if (!waiting) {
          content
            ..add(const SizedBox(height: KubusSpace.s34))
            ..add(HomeReading(KubusPressable(
                key: const ValueKey<String>('home-arrange'),
                label: l.homeBoardArrange,
                onPressed: () => arrange(sections, shortcuts),
                child: CustomPaint(
                    painter: _ArrangeOutline(
                        KubusFamilyColors.of(context).secondary),
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 55),
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const KubusIcon(KubusGlyph.edit),
                              const SizedBox(width: KubusSpace.s8),
                              Flexible(
                                  child: Text(l.homeBoardArrange,
                                      style:
                                          KubusFamilyType.of(context).control))
                            ]))))));
        }

        final openingShown = wide && widget.opening != null;
        return HomeRetryStyle(
            retryInk: !openingShown,
            child: HomeOpeningShown(
                shown: openingShown,
                child: KubusGround(
                    child: MediaQuery(
                        data: MediaQuery.of(context)
                            .copyWith(size: Size(box.maxWidth, box.maxHeight)),
                        child: _underClock(Stack(children: [
                          Listener(
                              onPointerDown: (_) => _visitorTouched = true,
                              child: NotificationListener<
                                      UserScrollNotification>(
                                  onNotification: (moved) {
                                    if (moved.depth == 0 &&
                                        moved.direction !=
                                            ScrollDirection.idle) {
                                      _visitorScrolled = true;
                                    }
                                    return false;
                                  },
                                  child: _refreshable(ListView(
                                      controller: _scrollController,
                                      scrollCacheExtent: _reach == null
                                          ? null
                                          : ScrollCacheExtent.viewport(
                                              _reach!.toDouble()),
                                      padding: EdgeInsets.only(
                                          // The opening's picture runs under
                                          // the clock.
                                          top: openingShown
                                              ? homeNoSpacing
                                              : MediaQuery.paddingOf(context)
                                                      .top +
                                                  (wide
                                                      ? KubusSpace.s34
                                                      : homeNoSpacing),
                                          bottom: wide
                                              ? KubusSpace.s89
                                              : KubusIslandMetrics
                                                  .contentClearance(context)),
                                      children: [
                                        for (final section in content)
                                          _HomeSectionLifetime(
                                              key: section.key == null
                                                  ? null
                                                  : ValueKey(section.key),
                                              child: section),
                                      ])))),
                          if (_arranging &&
                              _draftSections != null &&
                              _draftShortcuts != null)
                            Positioned.fill(
                                child: Focus(
                                    autofocus: true,
                                    onKeyEvent: (_, event) {
                                      if (event is KeyDownEvent &&
                                          event.logicalKey ==
                                              LogicalKeyboardKey.escape) {
                                        _cancelDesktopArrange();
                                        return KeyEventResult.handled;
                                      }
                                      return KeyEventResult.ignored;
                                    },
                                    child: _Arrange(
                                      _draftSections!,
                                      _draftShortcuts!,
                                      railBack: _setRailStep != null,
                                      widget.shortcutsTitle,
                                      railInset: widget.desktopRailInset ??
                                          homeNoSpacing,
                                      onCancel: _cancelDesktopArrange,
                                      onDone: _saveDesktopArrange,
                                    ))),
                        ]))))));
      });

  /// Beside the menu the rows scroll away under a clock; a phone's Home has
  /// its own head there.
  Widget _underClock(Widget page) =>
      widget.desktopRailInset == null ? page : KubusStatusGround(child: page);
}

// ListView still builds the board lazily. Returning to a visited chapter
// should not reset its already resolved futures, paging or selected day.
class _HomeSectionLifetime extends StatefulWidget {
  const _HomeSectionLifetime({super.key, required this.child});
  final Widget child;

  @override
  State<_HomeSectionLifetime> createState() => _HomeSectionLifetimeState();
}

class _HomeSectionLifetimeState extends State<_HomeSectionLifetime>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _Arrange extends StatefulWidget {
  const _Arrange(this.sections, this.shortcuts, this.title,
      {this.onCancel,
      this.onDone,
      this.railInset = homeNoSpacing,
      this.railBack = false});

  /// The shell's rail carries the Back, so none is drawn beside the title.
  final bool railBack;
  final double railInset;
  final List<HomeSection> sections, shortcuts;
  final String title;
  final VoidCallback? onCancel, onDone;
  @override
  State<_Arrange> createState() => _ArrangeState();
}

class _ArrangeState extends State<_Arrange> {
  Widget list(List<HomeSection> items) => ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: items.length,
      onReorderItem: (a, b) =>
          setState(() => items.insert(b, items.removeAt(a))),
      itemBuilder: (_, i) => ReorderableDragStartListener(
          key: ValueKey(items[i].id),
          index: i,
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(children: [
                const KubusIcon(KubusGlyph.drag),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                    child: Text(items[i].label,
                        style: KubusFamilyType.of(context).rowTitle))
              ]))));
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    // The arrow, not its 48 px target, stands on the page's edge.
    final hang = widget.railBack ? homeNoSpacing : KubusGrid.toolInset;
    return Scaffold(
        backgroundColor: KubusFamilyColors.of(context).ground,
        body: SafeArea(
            child: ListView(
                padding: EdgeInsets.fromLTRB(
                    KubusSpace.s21 + widget.railInset - hang,
                    KubusSpace.s21,
                    KubusSpace.s21,
                    KubusSpace.s21),
                children: [
              Row(children: [
                if (!widget.railBack)
                  HomeSquare(KubusGlyph.back, l.commonBack,
                      widget.onCancel ?? () => Navigator.pop(context)),
                Expanded(child: HomeHeading(l.homeBoardArrange))
              ]),
              for (final part in <Widget>[
                list(widget.sections),
                if (widget.sections.isEmpty ||
                    widget.title != widget.sections.last.label) ...[
                  const SizedBox(height: KubusSpace.s34),
                  HomeHeading(widget.title),
                  list(widget.shortcuts),
                ] else
                  Semantics(
                    container: true,
                    explicitChildNodes: true,
                    label: widget.title,
                    child: list(widget.shortcuts),
                  ),
                HomeLink(l.commonDone,
                    widget.onDone ?? () => Navigator.pop(context, true),
                    ink: true)
              ])
                Padding(padding: EdgeInsets.only(left: hang), child: part),
            ])));
  }
}

class PhoneHomeSummary extends StatelessWidget {
  const PhoneHomeSummary(
      {super.key, this.wallet, required this.activity, required this.metrics});
  final Widget? wallet;

  /// Null with no activity: the block is left out with its gap.
  final Widget? activity;
  final Widget metrics;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (wallet != null) ...[
          wallet!,
          const SizedBox(height: KubusSpace.s55)
        ],
        if (activity != null) ...[
          activity!,
          const SizedBox(height: KubusSpace.s21)
        ],
        metrics
      ]);
}

class _ArrangeOutline extends CustomPainter {
  const _ArrangeOutline(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final edge = (Path()..addRect(Offset.zero & size)).computeMetrics().first;
    for (double i = 0; i < edge.length; i += 10) {
      canvas.drawPath(edge.extractPath(i, i + 6), pen);
    }
  }

  @override
  bool shouldRepaint(_ArrangeOutline old) => old.color != color;
}
