import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_word.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../map_overlay_blocker.dart';
import 'kubus_island.dart';
import 'kubus_island_entries.dart';
import 'kubus_place.dart';

/// Opens the island: every place by name, with its unread number and its lock,
/// and the family under them. [selected] are the places the person is in.
///
/// It returns the chosen place, or null when it was closed or a member of the
/// family was chosen (that opens here). Escape, Back and a press beside it
/// close it, and the focus goes back where it was.
Future<KubusPlace?> showKubusIslandPanel(
  BuildContext context,
  Set<KubusPlace> selected,
) async {
  final l10n = AppLocalizations.of(context)!;
  final still = MediaQuery.disableAnimationsOf(context);
  final chosen = await showGeneralDialog<Object>(
    context: context,
    barrierDismissible: true,
    barrierLabel: l10n.commonClose,
    barrierColor: kubusIslandBarrier(context),
    transitionDuration:
        still ? Duration.zero : const Duration(milliseconds: 140),
    transitionBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, __, ___) => Material(
      type: MaterialType.transparency,
      child: _IslandPanelPage(selected),
    ),
  );
  if (chosen is KubusFamilyMember) unawaited(openKubusFamilyMember(chosen));
  return chosen is KubusPlace ? chosen : null;
}

/// What the page under the open island or the family header looks through: the
/// dark boards darken it more than the light ones.
Color kubusIslandBarrier(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xA6000000)
        : const Color(0x5911181B);

/// Opens a member's website. The app itself is where the person already is.
Future<void> openKubusFamilyMember(KubusFamilyMember member) async {
  if (member == KubusFamilyMember.app) return;
  await launchUrl(Uri.parse(member.url), mode: LaunchMode.externalApplication);
}

class _IslandPanelPage extends StatelessWidget {
  const _IslandPanelPage(this.selected);

  final Set<KubusPlace> selected;

  static const double _uprightWidth = 280;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final insets = MediaQuery.viewPaddingOf(context);
    final upright = size.width >= KubusIslandMetrics.uprightFrom;
    final bottom =
        upright ? KubusSpace.s21 : KubusIslandMetrics.bottomGap(context);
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
          top: insets.top + KubusSpace.s21,
          bottom: bottom,
          left: upright ? KubusIslandMetrics.uprightX(size.width) : 0,
          right: upright ? null : 0,
          child: Align(
            alignment: upright ? Alignment.center : Alignment.bottomCenter,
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

/// The open island itself.
class KubusIslandPanel extends StatelessWidget {
  const KubusIslandPanel({
    super.key,
    required this.entries,
    required this.upright,
  });

  final List<KubusIslandEntry> entries;

  /// Desktop: one column of 40 px rows, as on the board. A finger gets 44.
  final bool upright;

  @override
  Widget build(BuildContext context) {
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

    return Semantics(
      container: true,
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: l10n.islandEverything,
      child: MapOverlayBlocker(
        child: KubusOffsetBlock(
          color: colors.ink,
          child: FocusTraversalGroup(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, KubusSpace.s13),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final group in KubusPlaceGroup.values)
                    if (rows(group) case final own when own.isNotEmpty) ...[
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
                  const SizedBox(height: KubusSpace.s21),
                  _FamilyRow(semanticLabel: l10n.familyTitle),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaceRow extends StatefulWidget {
  static const double sidePadding = 12;
  static const double iconSize = 24;
  static const double labelInset = 2 * sidePadding + iconSize + KubusSpace.s13;

  const _PlaceRow({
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
                  flex: entry.detail == null ? 1 : 2,
                  child: Text(
                    entry.label,
                    style: type.rowTitle.copyWith(color: ink),
                  ),
                ),
                if (entry.detail case final detail?) ...[
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(
                    flex: 5,
                    child: Text(
                      detail,
                      textAlign: TextAlign.right,
                      style: type.small.copyWith(color: quiet),
                    ),
                  ),
                ],
                if (entry.unread > 0) ...[
                  const SizedBox(width: KubusSpace.s8),
                  KubusUnreadSquare(
                    ring: entry.selected ? colors.ground : colors.ink,
                  ),
                  const SizedBox(width: 4),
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
