import 'dart:async';

import 'package:flutter/widgets.dart';

import 'kubus_over_shell.dart';
import 'kubus_page.dart';
import 'kubus_place.dart';

/// A page of a route of its own, with the app's menu beside it where the
/// desktop app is under it: opened there over the app, or opened on an upright
/// tablet that has been turned since.
///
/// The page is built below the menu, so it knows that the rail has Back.
class KubusOpenedPage extends StatelessWidget {
  const KubusOpenedPage({
    super.key,
    this.enabled = true,
    required this.place,
    this.aware = true,
    required this.builder,
  });

  /// Off where a host has the page inside its own.
  final bool enabled;

  /// The place the menu marks.
  final KubusPlace place;

  /// See [KubusOverShell.aware].
  final bool aware;

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => KubusOverShell(
        enabled: enabled,
        place: place,
        aware: aware,
        onBack: () => unawaited(KubusPage.leave(Navigator.of(context))),
        child: Builder(builder: builder),
      );
}
