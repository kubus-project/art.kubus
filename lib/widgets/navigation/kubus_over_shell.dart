import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/place_navigation.dart';
import '../../screens/desktop/desktop_shell_registry.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../profile/family_page_measure.dart';
import 'kubus_island.dart';
import 'kubus_island_panel.dart';
import 'kubus_place.dart';
import 'kubus_rail_ground.dart';
import 'kubus_upright_islands.dart';

/// The app's upright menu beside a page that was opened over the whole desktop
/// app, such as Edit profile or Receive, as a phone page keeps its island.
///
/// Inside the shell, which has the menu itself, on a phone, and with no shell
/// under the page it adds nothing. The page keeps its state when it does.
class KubusOverShell extends StatefulWidget {
  const KubusOverShell({
    super.key,
    this.enabled = true,
    this.place,
    this.onBack,
    this.aware = true,
    required this.child,
  });

  /// Off for a focused task without a menu, such as signing in.
  final bool enabled;

  /// The place the page belongs to: the one the menu marks, if any.
  final KubusPlace? place;

  /// Leaves the page: Back then stands over the menu. Null while it cannot be
  /// left.
  final VoidCallback? onBack;

  /// The page composes itself around the menu. Any other is moved clear of it.
  final bool aware;

  final Widget child;

  @override
  State<KubusOverShell> createState() => _KubusOverShellState();
}

class _KubusOverShellState extends State<KubusOverShell> {
  final KubusRailGround _ground = KubusRailGround();
  final GlobalKey _page = GlobalKey();
  bool _over = false;

  bool _standsOver() {
    if (!widget.enabled ||
        MediaQuery.sizeOf(context).width < KubusIslandMetrics.uprightFrom ||
        KubusIslandScope.maybeOf(context) != null ||
        DesktopShellScope.of(context) != null ||
        ModalRoute.of(context) is! PageRoute ||
        // Its host centres it: it has no part in the window's edge.
        context.findAncestorWidgetOfExactType<FamilyPageMeasure>() != null) {
      return false;
    }
    final shell = DesktopShellRegistry.instance.context;
    return shell != null &&
        Navigator.maybeOf(shell) == Navigator.maybeOf(context);
  }

  void _look() {
    _over = _standsOver();
    if (_over || !widget.enabled) return;
    // A window made wider builds the shell under this page in the same frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _standsOver()) setState(() => _over = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(KubusOverShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) _look();
  }

  @override
  void dispose() {
    _ground.dispose();
    super.dispose();
  }

  void _go(KubusPlace place) => unawaited(openPlaceOverShell(context, place));

  Future<void> _open() async {
    final place = await showKubusIslandPanel(
      context,
      KubusPlace.lit(widget.place),
      desktopShell: true,
    );
    if (place != null && mounted) _go(place);
  }

  Widget _ordered(double order, Widget child) =>
      FocusTraversalOrder(order: NumericFocusOrder(order), child: child);

  @override
  Widget build(BuildContext context) {
    final page = KeyedSubtree(key: _page, child: widget.child);
    if (!_over) return page;
    _ground.lookAgain();
    final width = MediaQuery.sizeOf(context).width;
    final inset = KubusIslandMetrics.uprightInset(width);
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _ordered(
            2,
            KubusIslandScope(
              uprightInset: widget.aware ? inset : 0,
              railHasBack: widget.onBack != null,
              railGround: _ground,
              openPlaces: () => unawaited(_open()),
              child: Padding(
                padding: EdgeInsets.only(left: widget.aware ? 0 : inset),
                child: page,
              ),
            ),
          ),
          Positioned(
            left: KubusIslandMetrics.uprightRailLeft(width),
            top: 0,
            bottom: 0,
            width: KubusIslandMetrics.thickness,
            child: _ordered(
              1,
              ListenableBuilder(
                listenable: _ground,
                builder: (_, __) => KubusUprightIslands(
                  selected: KubusPlace.lit(widget.place),
                  onPressed: _go,
                  onOpen: () => unawaited(_open()),
                  onBack: widget.onBack,
                  onPicture: _ground.isPicture,
                  squareKey: _ground.square,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
