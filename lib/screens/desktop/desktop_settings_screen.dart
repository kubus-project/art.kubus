import 'desktop_shell_scope.dart';
import 'package:flutter/material.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../settings_screen.dart';

class DesktopSettingsScreen extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DesktopSettingsScreen({super.key, this.embeddedInShell = false});
  final bool embeddedInShell;
  @override
  Widget build(BuildContext context) =>
      SettingsScreen(desktop: true, embeddedInShell: embeddedInShell);
}
