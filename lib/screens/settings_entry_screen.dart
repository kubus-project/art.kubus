import 'package:flutter/material.dart';

import '../main_app.dart';
import 'desktop/desktop_settings_screen.dart';
import 'desktop/desktop_shell.dart';
import 'desktop/desktop_shell_registry.dart';
import 'settings_screen.dart';

/// The `/settings` address (every security mail links to it): the shell with
/// Settings opened in it, so Back returns to the shell.
class SettingsEntryScreen extends StatefulWidget {
  const SettingsEntryScreen({super.key, this.page});

  static const route = '/settings';
  static const securityRoute = '/settings/security';

  // The Node pages have addresses of their own.
  static const _nodeRoute = '/settings/availability-node';

  /// The settings page to open, null for the list.
  final String? page;

  /// The settings address [uri] names, or null.
  static String? routeFor(Uri? uri) {
    var path = uri?.path ?? '';
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path == route || path == securityRoute) return path;

    if (!path.startsWith('$route/') ||
        path == _nodeRoute ||
        path.startsWith('$_nodeRoute/')) {
      return null;
    }
    return route;
  }

  @override
  State<SettingsEntryScreen> createState() => _SettingsEntryScreenState();
}

class _SettingsEntryScreenState extends State<SettingsEntryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  void _open() {
    if (!mounted) return;
    final page = widget.page;
    if (DesktopBreakpoints.isDesktop(context)) {
      final registry = DesktopShellRegistry.instance;
      registry.runWhenRegistered(() {
        final shell = registry.context;
        if (!mounted || shell == null) return;
        DesktopShellScope.of(shell)?.pushScreen(
            DesktopSettingsScreen(embeddedInShell: true, initialPage: page));
      }, expectsShell: () => mounted);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(initialPage: page),
        settings: RouteSettings(
            name: page == null
                ? SettingsEntryScreen.route
                : SettingsEntryScreen.securityRoute)));
  }

  @override
  Widget build(BuildContext context) => const MainApp();
}
