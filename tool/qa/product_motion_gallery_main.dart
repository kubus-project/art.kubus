// PRODUCT motion acceptance gallery.
//
// Renders the PRODUCT action tile at fixed, known coordinates so `scripts/qa/product_motion_acceptance.mjs` can drive a real browser
// pointer over it and measure the painted lift, float and shadow.
//
//   flutter build web --release -t tool/qa/product_motion_gallery_main.dart \
//     --output build/motion-gallery
//   node scripts/qa/product_motion_acceptance.mjs
//
// Query: ?theme=light|dark. Viewport: 1440x900. The case list below and
// `CASES` in the script must stay in step (same ids, same rectangles).
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_action_tile.dart';
import 'package:flutter/material.dart';

class _Case {
  const _Case(
      this.id, this.left, this.top, this.width, this.height, this.build);

  final String id;
  final double left;
  final double top;
  final double width;
  final double height;
  final Widget Function(Color accent) build;
}

void _noop() {}

final List<_Case> _cases = <_Case>[
  _Case(
    'action-compact',
    700,
    60,
    320,
    64,
    (accent) => KubusActionTile(
      title: 'Security',
      subtitle: 'Backup, recovery and sign-in',
      icon: Icons.shield_outlined,
      accent: accent,
      onTap: _noop,
    ),
  ),
];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final dark = Uri.base.queryParameters['theme'] == 'dark';
  final theme = ThemeProvider();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme.lightTheme,
      darkTheme: theme.darkTheme,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Builder(
        builder: (context) {
          final roles = KubusColorRoles.of(context);
          return Scaffold(
            backgroundColor: roles.ground,
            body: Stack(
              children: [
                for (final c in _cases)
                  Positioned(
                    left: c.left,
                    top: c.top,
                    width: c.width,
                    height: c.height,
                    child: c.build(roles.active),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
