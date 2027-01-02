import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_word.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../map_overlay_blocker.dart';
import 'kubus_island_panel.dart';
import 'kubus_island.dart';

/// Pulls the family header down over the current screen. Escape, Back, a press
/// under it, its handle and a push upwards close it.
Future<void> showKubusFamilyHeader(BuildContext context) async {
  final still = MediaQuery.disableAnimationsOf(context);
  final app = Navigator.of(context, rootNavigator: true).context;
  final member = await Navigator.of(context, rootNavigator: true)
      .push(KubusShellDialog<KubusFamilyMember>(
    transitionDuration:
        still ? Duration.zero : const Duration(milliseconds: 210),
    transitionBuilder: (_, animation, __, child) => SlideTransition(
      position: Tween(begin: const Offset(0, -1), end: Offset.zero).animate(
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      ),
      child: child,
    ),
    pageBuilder: (dialogContext, _, __) => Stack(
      children: [
        Positioned.fill(
          child: ExcludeSemantics(
            child: MapOverlayBlocker(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dialogContext).maybePop(),
              ),
            ),
          ),
        ),
        const Align(
          alignment: Alignment.topCenter,
          child: Material(
            type: MaterialType.transparency,
            child: KubusFamilyHeader(),
          ),
        ),
      ],
    ),
  ));
  if (member != null && app.mounted) {
    unawaited(openKubusFamilyMember(app, member));
  }
}

/// The family: the four square words and the eyes of sentinel, each with one
/// line under it. This product's square keeps its colour.
class KubusFamilyHeader extends StatefulWidget {
  const KubusFamilyHeader({super.key});

  static String lineOf(AppLocalizations l10n, KubusFamilyMember member) =>
      switch (member) {
        KubusFamilyMember.kubus => l10n.familyOverviewLine,
        KubusFamilyMember.art => l10n.familyArtLine,
        KubusFamilyMember.node => l10n.familyNodeLine,
        KubusFamilyMember.app => l10n.familyAppLine,
        KubusFamilyMember.sentinel => l10n.familySentinelLine,
      };

  @override
  State<KubusFamilyHeader> createState() => _KubusFamilyHeaderState();
}

class _KubusFamilyHeaderState extends State<KubusFamilyHeader> {
  final _keys = {
    for (final member in KubusFamilyMember.values) member: GlobalKey()
  };
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final grid = KubusGrid.of(context);
    final insets = MediaQuery.viewPaddingOf(context);
    final links = [
      for (final member in KubusFamilyMember.values)
        KubusFamilyLink(
          member,
          cell: 4,
          key: _keys[member],
          line: KubusFamilyHeader.lineOf(l10n, member),
          onPressed: () => Navigator.of(context).pop(member),
        ),
    ];
    return Semantics(
      container: true,
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: l10n.familyTitle,
      child: MapOverlayBlocker(
        child: _PullStrip(
          upwards: true,
          onPull: () => Navigator.of(context).maybePop(),
          child: KubusOffsetBlock(
            child: SizedBox(
              width: double.infinity,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: (MediaQuery.sizeOf(context).height -
                          MediaQuery.viewInsetsOf(context).bottom -
                          KubusSpace.s34)
                      .clamp(44.0, double.infinity),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          grid.gutter,
                          insets.top + KubusSpace.s34,
                          grid.gutter,
                          KubusSpace.s8,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: grid.isPhone
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final (i, link) in links.indexed) ...[
                                      if (i > 0)
                                        const SizedBox(height: KubusSpace.s21),
                                      link,
                                    ],
                                  ],
                                )
                              : Wrap(
                                  spacing: KubusSpace.s55,
                                  runSpacing: KubusSpace.s21,
                                  crossAxisAlignment: WrapCrossAlignment.end,
                                  children: links,
                                ),
                        ),
                      ),
                    ),
                    KubusPressable(
                      label: l10n.commonClose,
                      tooltip: l10n.commonClose,
                      onPressed: () => Navigator.of(context).maybePop(),
                      focusGap: -4,
                      child: const SizedBox(
                        width: KubusSpace.s89,
                        height: 44,
                        child: Center(child: KubusPullHandle()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The small bar that says a thing can be pulled.
class KubusPullHandle extends StatelessWidget {
  const KubusPullHandle({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KubusFamilyColors.of(context).secondary,
        child: const SizedBox(width: 34, height: 4),
      );
}

/// Puts the visible handle of the family header on a phone screen, and lets the
/// top edge of the screen be pulled down. The handle can also be pressed, and
/// the open island lists the family too.
class KubusFamilyPull extends StatefulWidget {
  const KubusFamilyPull({super.key, required this.child, this.map = false});

  final Widget child;
  final bool map;

  /// How far the top edge can be pulled from, under the phone's own status bar.
  static const double _strip = KubusSpace.s13;

  /// The handle over [context]'s page, for the guide that explains it.
  static GlobalKey? handleKeyOf(BuildContext context) =>
      context.findAncestorStateOfType<_KubusFamilyPullState>()?._handleKey;

  @override
  State<KubusFamilyPull> createState() => _KubusFamilyPullState();
}

class _KubusFamilyPullState extends State<KubusFamilyPull> {
  final GlobalKey _handleKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    const strip = KubusFamilyPull._strip;
    final l10n = AppLocalizations.of(context)!;
    final media = MediaQuery.of(context);
    final top = media.viewPadding.top;
    void open() => unawaited(showKubusFamilyHeader(context));
    return _PullStack(
      children: [
        // Full-bleed backgrounds can reach the edge. SafeArea content such
        // as the profile name must start below the handle and status inset.
        Positioned.fill(
          child: MediaQuery(
            data: media.copyWith(
              padding: media.padding.copyWith(top: top + strip),
              viewPadding: media.viewPadding.copyWith(top: top + strip),
            ),
            child: widget.child,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top + strip,
          child: IgnorePointer(
            child: ColoredBox(
              key: const Key('family_ground'),
              color: widget.map
                  ? Colors.transparent
                  : KubusFamilyColors.of(context).ground,
            ),
          ),
        ),
        Positioned(
          top: top,
          left: 0,
          right: 0,
          child: Align(
            alignment: Alignment.topCenter,
            child: MapOverlayBlocker(
              child: _PullStrip(
                onPull: open,
                child: KubusPressable(
                  key: const Key('family_handle'),
                  label: l10n.familyTitle,
                  tooltip: l10n.familyTitle,
                  onPressed: open,
                  focusGap: -2,
                  child: SizedBox(
                    key: _handleKey,
                    width: KubusSpace.s89,
                    height: 44,
                    child: const Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: EdgeInsets.only(top: 5),
                        child: KubusPullHandle(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top + strip,
          child: _PullStrip(onPull: open),
        ),
      ],
    );
  }
}

// Paint the handle last, but enter the gesture arena after the screen.
// A search field or header action gets first refusal, even inside the 89×44
// target. An opaque Scaffold alone must not swallow a tap in empty space.
class _PullStack extends Stack {
  const _PullStack({required super.children});

  @override
  RenderStack createRenderObject(BuildContext context) => _RenderPullStack(
        textDirection: Directionality.of(context),
      );
}

class _RenderPullStack extends RenderStack {
  _RenderPullStack({required super.textDirection});

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    var hit = false;
    for (final child in getChildrenAsList()) {
      final offset = (child.parentData! as StackParentData).offset;
      hit = result.addWithPaintOffset(
            offset: offset,
            position: position,
            hitTest: (result, point) => child.hitTest(result, position: point),
          ) ||
          hit;
    }
    return hit;
  }
}

/// Takes a pull downwards and leaves every press to what lies under it.
class _PullStrip extends StatefulWidget {
  const _PullStrip({required this.onPull, this.child, this.upwards = false});

  final VoidCallback onPull;
  final Widget? child;
  final bool upwards;

  @override
  State<_PullStrip> createState() => _PullStripState();
}

class _PullStripState extends State<_PullStrip> {
  double _travel = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.mouse,
        },
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: (_) => _travel = 0,
        onVerticalDragUpdate: (details) => _travel += details.delta.dy,
        onVerticalDragEnd: (details) {
          final direction = widget.upwards ? -1 : 1;
          if (_travel * direction >= KubusSpace.s34 ||
              (details.primaryVelocity ?? 0) * direction > 0) {
            widget.onPull();
          }
        },
        child: widget.child,
      );
}

/// Back on desktop: the arrow where the family square stands.
class KubusBackSquare extends StatelessWidget {
  const KubusBackSquare({
    super.key,
    required this.onPressed,
    this.size = KubusFamilySquare.size,
    this.depth,
    this.block = false,
  });

  final VoidCallback onPressed;
  final Size size;
  final double? depth;

  /// True over a photograph or the map. Elsewhere the plate is the ground it
  /// stands on and only the offset would show.
  final bool block;

  @override
  Widget build(BuildContext context) {
    // Inside the desktop shell the rail has the one Back (R65).
    if (KubusIslandScope.railHasBackOf(context)) return const SizedBox.shrink();
    final label = AppLocalizations.of(context)?.commonBack ??
        MaterialLocalizations.of(context).backButtonTooltip;
    final face = SizedBox.fromSize(
      size: size,
      child: const Center(child: KubusIcon(KubusGlyph.back)),
    );
    return MapOverlayBlocker(
      child: KubusPressable(
        key: const Key('page_back'),
        label: label,
        tooltip: label,
        onPressed: onPressed,
        child: block ? KubusOffsetBlock(depth: depth, child: face) : face,
      ),
    );
  }
}

/// The family square, top left on desktop: four small squares in the family's
/// colours that open the family header.
class KubusFamilySquare extends StatelessWidget {
  const KubusFamilySquare({super.key, this.squareSize, this.block = true});

  static const Size size = Size(56, 48);
  static const double top = 40;
  final Size? squareSize;

  /// False on plain ground, where only the offset would show.
  final bool block;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    Widget square(Color color) =>
        ColoredBox(color: color, child: const SizedBox.square(dimension: 8));
    final sign = SizedBox.fromSize(
      size: squareSize ?? size,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                square(colors.kubusMember),
                square(colors.artMember),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                square(colors.nodeMember),
                square(colors.appMember),
              ],
            ),
          ],
        ),
      ),
    );
    return MapOverlayBlocker(
      child: KubusPressable(
        key: const Key('family_square'),
        label: l10n.familyTitle,
        tooltip: l10n.familyTitle,
        onPressed: () => unawaited(showKubusFamilyHeader(context)),
        child: block ? KubusOffsetBlock(child: sign) : sign,
      ),
    );
  }
}
