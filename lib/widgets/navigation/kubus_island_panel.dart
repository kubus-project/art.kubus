import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_word.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../map_overlay_blocker.dart';
import 'kubus_family_header.dart';
import 'kubus_island.dart';
import 'kubus_island_entries.dart';
import 'kubus_place.dart';
import '../../utils/external_link_opener.dart';

/// Resolve the scrim and its spoken action again when the navigator's
/// inherited theme or locale changes, even while the sheet remains open.
class KubusShellDialog<T> extends RawDialogRoute<T> {
  KubusShellDialog({
    required super.pageBuilder,
    required super.transitionBuilder,
    required super.transitionDuration,
  });

  @override
  String? get barrierLabel => navigator == null
      ? null
      : AppLocalizations.of(navigator!.context)!.commonClose;

  @override
  Color? get barrierColor =>
      navigator == null ? null : kubusIslandBarrier(navigator!.context);
}

/// Opens the island: every place by name, with its unread number and its lock,
/// and the family under them. [selected] are the places the person is in.
///
/// It returns the chosen place, or null when it was closed or a member of the
/// family was chosen (that opens here). Escape, Back and a press beside it
/// close it, and the focus goes back where it was.
Future<KubusPlace?> showKubusIslandPanel(
  BuildContext context,
  Set<KubusPlace> selected, {
  bool? desktopShell,
}) async {
  final focus = FocusManager.instance.primaryFocus;
  if (MediaQuery.viewInsetsOf(context).bottom > 0 ||
      focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
    focus?.unfocus();
  }
  final still = MediaQuery.disableAnimationsOf(context);
  // Stays when the page under the panel is rebuilt.
  final app = Navigator.of(context, rootNavigator: true).context;
  final chosen = await Navigator.of(context, rootNavigator: true)
      .push(KubusShellDialog<Object>(
    transitionDuration:
        still ? Duration.zero : const Duration(milliseconds: 140),
    transitionBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, __, ___) => Material(
      type: MaterialType.transparency,
      child: _IslandPanelPage(selected, desktopShell),
    ),
  ));
  if (chosen is KubusFamilyMember && app.mounted) {
    unawaited(openKubusFamilyMember(app, chosen));
  }
  return chosen is KubusPlace ? chosen : null;
}

/// What the page under the open island or the family header looks through: the
/// dark boards darken it more than the light ones.
Color kubusIslandBarrier(BuildContext context) {
  final colors = KubusFamilyColors.of(context);
  return Theme.of(context).brightness == Brightness.dark
      ? colors.ground.withAlpha(166)
      : colors.ink.withAlpha(89);
}

/// Opens a member's website. The app itself is where the person already is.
Future<void> openKubusFamilyMember(
    BuildContext context, KubusFamilyMember member) async {
  if (member == KubusFamilyMember.app) return;
  await openExternalLink(context, Uri.parse(member.url));
}

class _IslandPanelPage extends StatelessWidget {
  const _IslandPanelPage(this.selected, this.desktopShell);

  // Only standalone pages can keep the menu when MainApp changes shells.
  final bool? desktopShell;

  final Set<KubusPlace> selected;

  static const double _uprightWidth = 280;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final insets = MediaQuery.viewPaddingOf(context);
    final upright = size.width >= KubusIslandMetrics.uprightFrom;
    if (desktopShell != null && desktopShell != upright) {
      final route = ModalRoute.of(context)!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator!.removeRoute(route);
      });
      return const SizedBox.shrink();
    }
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final bottom = math.max(
        keyboard,
        upright
            ? math.max(insets.bottom, KubusSpace.s21)
            : KubusIslandMetrics.bottomGap(context));
    final compact = size.height - insets.top - bottom < 3 * 44 + KubusSpace.s21;
    return Stack(
      children: [
        // A map drawn by the browser would take these presses itself.
        Positioned.fill(
          child: ExcludeSemantics(
            child: MapOverlayBlocker(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ),
        Positioned(
          top: insets.top + (compact ? 0 : KubusSpace.s21),
          bottom: bottom,
          left: upright ? KubusIslandMetrics.uprightRailLeft(size.width) : 0,
          right: upright ? null : 0,
          width: upright ? _uprightWidth : null,
          child: CustomSingleChildLayout(
            delegate: _PanelPlace(
              upright: upright,
              squareTop: KubusFamilySquare.top - (compact ? 0 : KubusSpace.s21),
            ),
            child: SizedBox(
              width: upright
                  ? _uprightWidth
                  : math.min(328, size.width - 2 * KubusSpace.s13),
              child: KubusIslandPanel(
                entries: watchKubusIslandEntries(
                  context,
                  selected: selected,
                  desktop: upright,
                ),
                upright: upright,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Where the open list stands: at the bottom on a phone, in the middle of a
/// wide window. There it never begins on the family's square, of which a strip
/// would look out above it: it begins at the square's own top then.
class _PanelPlace extends SingleChildLayoutDelegate {
  const _PanelPlace({required this.upright, required this.squareTop});

  final bool upright;
  final double squareTop;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final free = size.height - childSize.height;
    if (!upright) return Offset((size.width - childSize.width) / 2, free);
    final middle = free / 2;
    final covers = middle > squareTop &&
        middle < squareTop + KubusFamilySquare.size.height + KubusSpace.s21;
    return Offset(0, covers ? squareTop : middle);
  }

  @override
  bool shouldRelayout(_PanelPlace oldDelegate) =>
      oldDelegate.upright != upright || oldDelegate.squareTop != squareTop;
}

/// The open island itself.
class KubusIslandPanel extends StatefulWidget {
  const KubusIslandPanel({
    super.key,
    required this.entries,
    required this.upright,
  });

  final List<KubusIslandEntry> entries;

  /// Desktop: one column of 40 px rows, as on the board. A finger gets 44.
  final bool upright;

  @override
  State<KubusIslandPanel> createState() => _KubusIslandPanelState();
}

class _KubusIslandPanelState extends State<KubusIslandPanel> {
  final _keys = <KubusPlace, GlobalKey>{};
  final _scroll = ScrollController();
  final _familyKey = GlobalKey();
  double _trim = 0;
  double _pinHeight = double.infinity;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // Measure the real localized rows, including wraps. At rest an overflowing
  // list ends halfway through a place, never in the gap between groups.
  void _measure(bool pinned) {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final room = position.viewportDimension + _trim;
    final viewport =
        position.context.storageContext.findRenderObject()! as RenderBox;
    final origin = viewport.localToGlobal(Offset.zero).dy;
    final rows = <double, double>{};
    for (final key in _keys.values) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      final middle = box.localToGlobal(box.size.center(Offset.zero)).dy -
          origin +
          position.pixels;
      // The two places in a paired row share their centre.
      rows[middle] = math.max(rows[middle] ?? 0, box.size.height / 2);
    }
    final centres = rows.keys.toList()..sort();
    if (centres.isEmpty) return;
    final third = centres[math.min(2, centres.length - 1)];
    final minimum = third + rows[third]!;
    final footer = _familyKey.currentContext!.size!.height;
    final pinHeight = minimum + footer;
    var trim = 0.0;
    if (position.maxScrollExtent > _trim) {
      for (final middle in centres.reversed) {
        if (middle <= room && middle >= (pinned ? minimum : 88)) {
          trim = room - middle;
          break;
        }
      }
    }
    if ((trim - _trim).abs() > .5 || (pinHeight - _pinHeight).abs() > .5) {
      setState(() {
        _trim = trim;
        _pinHeight = pinHeight;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final upright = widget.upright;
    MediaQuery.of(context);
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final fingers = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    final rowHeight = upright && !fingers ? 40.0 : 44.0;
    final selected = entries.where((entry) => entry.selected).firstOrNull;
    final first = selected ?? entries.firstOrNull;

    List<Widget> rows(KubusPlaceGroup group) {
      final own = [
        for (final entry in entries)
          if (entry.place.group == group)
            _PlaceRow(
              key: _keys.putIfAbsent(entry.place, () => GlobalKey()),
              entry: entry,
              height: rowHeight,
              autofocus: identical(entry, first),
            ),
      ];
      if (upright ||
          group != KubusPlaceGroup.places ||
          entries.any((e) => e.place.group == group && e.unread > 0) ||
          MediaQuery.textScalerOf(context).scale(17) > 17) {
        return own;
      }
      // Use the same single-column fallback if a localized name would
      // split mid-word. Measure inside the panel's four-pixel rim.
      return [
        LayoutBuilder(builder: (context, bounds) {
          final room = bounds.maxWidth / 2 - _PlaceRow.labelInset;
          final fits = own.every((row) =>
              TextPainter.computeWidth(
                text: TextSpan(text: row.entry.label, style: type.rowTitle),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
              ).ceil() <=
              room);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: fits
                ? [
                    for (var i = 0; i < own.length; i += 2)
                      Row(
                        children: [
                          Expanded(child: own[i]),
                          Expanded(
                            child: i + 1 < own.length
                                ? own[i + 1]
                                : const SizedBox(),
                          ),
                        ],
                      ),
                  ]
                : own,
          );
        }),
      ];
    }

    return LayoutBuilder(builder: (context, constraints) {
      // Measure translated, wrapped rows before separating the footer.
      final pinned = constraints.maxHeight >= _pinHeight;
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure(pinned));
      final family = Padding(
        key: _familyKey,
        padding: EdgeInsets.fromLTRB(
            pinned ? 4 : 0, KubusSpace.s21, pinned ? 4 : 0, KubusSpace.s13),
        child: _FamilyRow(semanticLabel: l10n.familyTitle),
      );
      return Semantics(
        container: true,
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: l10n.islandEverything,
        child: Padding(
            padding: EdgeInsets.only(top: _trim),
            child: MapOverlayBlocker(
              child: KubusOffsetBlock(
                color: colors.ink,
                child: FocusTraversalGroup(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                        child: SingleChildScrollView(
                      controller: _scroll,
                      padding: EdgeInsets.fromLTRB(
                        KubusIslandMetrics.edge,
                        KubusIslandMetrics.edge,
                        KubusIslandMetrics.edge,
                        0,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final group in KubusPlaceGroup.values)
                            if (rows(group) case final own
                                when own.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  KubusSpace.s13,
                                  KubusSpace.s13,
                                  KubusSpace.s13,
                                  KubusSpace.s8,
                                ),
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    group.label(l10n),
                                    style: type.smallStrong
                                        .copyWith(color: colors.islandRest),
                                  ),
                                ),
                              ),
                              ...own,
                            ],
                          if (!pinned) family,
                        ],
                      ),
                    )),
                    if (pinned) family,
                  ]),
                ),
              ),
            )),
      );
    });
  }
}

class _PlaceRow extends StatefulWidget {
  static const double sidePadding = 12;
  static const double iconSize = 24;
  static const double labelInset = 2 * sidePadding + iconSize + KubusSpace.s13;

  const _PlaceRow({
    super.key,
    required this.entry,
    required this.height,
    required this.autofocus,
  });

  final KubusIslandEntry entry;
  final double height;
  final bool autofocus;

  @override
  State<_PlaceRow> createState() => _PlaceRowState();
}

class _PlaceRowState extends State<_PlaceRow> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();

    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;

    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final ink = entry.selected ? colors.ink : colors.ground;
    final quiet = entry.selected ? colors.secondary : colors.islandRest;
    return KubusPressable(
      key: Key('island_open_${entry.place.name}'),
      focusNode: _focus,
      label: entry.semanticLabel,
      selected: entry.selected,
      onPressed: () => Navigator.of(context).pop<Object>(entry.place),
      focusGap: -4,
      focusColor: entry.selected ? null : colors.ground,
      child: ColoredBox(
        color: entry.selected ? colors.ground : colors.ink,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.height),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: _PlaceRow.sidePadding),
            child: Row(
              children: [
                KubusIcon(entry.place.glyph,
                    color: ink, size: _PlaceRow.iconSize),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                    child: Wrap(
                  spacing: KubusSpace.s13,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(entry.label,
                        style: type.rowTitle.copyWith(color: ink)),
                    if (entry.detail case final detail?)
                      Padding(
                          padding: const EdgeInsets.only(
                            right: KubusIslandMetrics.detailTrailingInset,
                          ),
                          child: Text(detail,
                              style: type.small.copyWith(color: quiet))),
                  ],
                )),
                if (entry.unread > 0) ...[
                  const SizedBox(width: KubusSpace.s8),
                  KubusUnreadSquare(
                    ring: entry.selected ? colors.ground : colors.ink,
                  ),
                  const SizedBox(width: KubusIslandMetrics.edge),
                  Text(
                    entry.unread > 99 ? '99+' : '${entry.unread}',
                    style: type.smallStrong.copyWith(color: ink),
                  ),
                ],
                if (entry.locked) ...[
                  const SizedBox(width: KubusSpace.s8),
                  KubusIcon(KubusGlyph.lock, size: 16, color: quiet),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The five members in a row at the foot of the open island.
class _FamilyRow extends StatelessWidget {
  const _FamilyRow({required this.semanticLabel});

  final String semanticLabel;

  static const double _cell = 2.4;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: semanticLabel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final member in KubusFamilyMember.values)
                KubusFamilyLink(
                  member,
                  cell: _cell,
                  onInk: true,
                  onPressed: () => Navigator.of(context).pop<Object>(member),
                ),
            ],
          ),
        ),
      );
}

/// One word of the family that opens that member, at least 44 px each way.
class KubusFamilyLink extends StatefulWidget {
  const KubusFamilyLink(
    this.member, {
    super.key,
    required this.cell,
    required this.onPressed,
    this.onInk = false,
    this.line,
  });

  final KubusFamilyMember member;
  final double cell;
  final VoidCallback onPressed;

  /// The word stands on the island's plate.
  final bool onInk;

  /// What the member is, written under the word.
  final String? line;

  @override
  State<KubusFamilyLink> createState() => _KubusFamilyLinkState();
}

class _KubusFamilyLinkState extends State<KubusFamilyLink> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _focus
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);

    final current = widget.member == KubusFamilyMember.app;
    final line = widget.line;
    return KubusPressable(
      key: Key('family_${widget.member.name}'),
      focusNode: _focus,
      label:
          line == null ? widget.member.label : '${widget.member.label}, $line',
      tooltip: line == null ? widget.member.label : null,
      selected: current,
      onPressed: widget.onPressed,
      focusGap: widget.onInk ? 0 : KubusPressable.defaultFocusGap,
      focusColor: widget.onInk ? colors.ground : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: line == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            KubusFamilyWord(
              widget.member,
              cell: widget.cell,
              current: current,
              focused: _focus.hasFocus &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional,
              ink: widget.onInk ? colors.ground : null,
              quiet: widget.onInk ? colors.islandRest : null,
              onInk: widget.onInk,
            ),
            if (line != null) ...[
              const SizedBox(height: KubusSpace.s8),
              Text(line, style: KubusFamilyType.of(context).small),
            ],
          ],
        ),
      ),
    );
  }
}
