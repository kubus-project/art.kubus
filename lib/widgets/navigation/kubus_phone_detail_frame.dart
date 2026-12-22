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
/// Canonical public entries and pages embedded in another shell should opt
/// out. Pages with their own island, editor, or result controls should not use
/// this frame.
class KubusPhoneDetailFrame extends StatelessWidget {
  const KubusPhoneDetailFrame({
    super.key,
    required this.child,
    required this.place,
    this.showIsland = true,
  });

  final Widget child;
  final KubusPlace place;
  final bool showIsland;

  @override
  Widget build(BuildContext context) {
    final isPhone =
        MediaQuery.sizeOf(context).width < KubusIslandMetrics.uprightFrom;
    final keyboardVisible = KeyboardInsetResolver.isKeyboardVisible(context);
    final hasIslandProviders = context.read<ProfileProvider?>() != null &&
        context.read<NotificationProvider?>() != null &&
        context.read<CollabProvider?>() != null;
    // Detached previews do not own a tab shell to return to.
    if (!showIsland ||
        !isPhone ||
        context.read<MainTabProvider?>() == null ||
        !hasIslandProviders) {
      return child;
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: child,
      bottomNavigationBar:
          keyboardVisible ? null : KubusPhoneIsland(current: place),
    );
  }
}
