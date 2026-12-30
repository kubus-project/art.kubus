import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/main_tab_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/collab_provider.dart';
import '../../utils/keyboard_inset_resolver.dart';
import 'kubus_island.dart';
import 'kubus_island_mount.dart';
import 'kubus_place.dart';

/// Adds the phone's shared island to a standalone, ordinary detail page.
///
/// Embedded pages and pages with their own island, editor, or result controls
/// should opt out of this frame.
class KubusPhoneDetailFrame extends StatelessWidget {
  const KubusPhoneDetailFrame({
    super.key,
    required this.child,
    required this.place,
    this.showIsland = true,
    this.bottomBar,
  });

  final Widget child;
  final KubusPlace place;
  final bool showIsland;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final isPhone =
        MediaQuery.sizeOf(context).width < KubusIslandMetrics.uprightFrom;
    final keyboardVisible = KeyboardInsetResolver.isKeyboardVisible(context);
    final hasIslandProviders = context.read<ProfileProvider?>() != null &&
        context.read<NotificationProvider?>() != null &&
        context.read<CollabProvider?>() != null;
    // Detached previews do not own a tab shell to return to.
    if (!isPhone ||
        (bottomBar == null &&
            (!showIsland ||
                context.read<MainTabProvider?>() == null ||
                !hasIslandProviders))) {
      return child;
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      // The page runs on beneath the island, as on every other phone page; its
      // last line keeps clear of it (KubusIslandMetrics.contentClearance).
      extendBody: true,
      body: child,
      bottomNavigationBar: keyboardVisible
          ? null
          : showIsland
              ? bottomBar ?? KubusPhoneIsland(current: place)
              : bottomBar,
    );
  }
}
