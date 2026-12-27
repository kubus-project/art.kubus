import 'desktop_shell_scope.dart';
import 'package:flutter/material.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../settings_screen.dart';

class DesktopSettingsScreen extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DesktopSettingsScreen(
      {super.key, this.embeddedInShell = false, this.initialPage});
  final String? initialPage;
  final bool embeddedInShell;

  /// The page clears the rail with its own columns, so the shell hosts it
  /// across the whole width and keeps Back on the rail.
  @override
  bool get ownsDesktopBack => true;

  @override
  Widget build(BuildContext context) => SettingsScreen(
      desktop: true,
      embeddedInShell: embeddedInShell,
      initialPage: initialPage);
}
