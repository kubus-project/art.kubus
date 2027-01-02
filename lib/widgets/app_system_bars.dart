import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/kubus_color_roles.dart';

/// The phone's status and navigation bars, in the app's own light or dark.
///
/// It stands around every route, signed in or not. The bars are clear and the
/// page shows under them. Android 9 and earlier would lay a page behind the
/// navigation keys without a readable ground, so there the keys keep the
/// ground of the page.
class AppSystemBars extends StatefulWidget {
  const AppSystemBars({super.key, required this.child});

  final Widget child;

  @visibleForTesting
  static const MethodChannel channel = MethodChannel('art.kubus/system_ui');

  /// Android 10, the first version that draws an app behind the keys well.
  @visibleForTesting
  static const int clearKeysFrom = 29;

  @override
  State<AppSystemBars> createState() => _AppSystemBarsState();
}

class _AppSystemBarsState extends State<AppSystemBars> {
  bool _clearKeys = defaultTargetPlatform != TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && !_clearKeys) unawaited(_readAndroidVersion());
  }

  Future<void> _readAndroidVersion() async {
    try {
      final level =
          await AppSystemBars.channel.invokeMethod<int>('androidSdkLevel');
      if (!mounted || (level ?? 0) < AppSystemBars.clearKeysFrom) return;
      setState(() => _clearKeys = true);
    } on PlatformException {
      // The keys keep the page's ground, which is readable everywhere.
    } on MissingPluginException {
      // As above.
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final icons =
        brightness == Brightness.light ? Brightness.dark : Brightness.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        // iPhone reads the ground, Android the colour of the icons.
        statusBarBrightness: brightness,
        statusBarIconBrightness: icons,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: _clearKeys
            ? Colors.transparent
            : KubusColorRoles.of(context).ground,
        systemNavigationBarIconBrightness: icons,
        systemNavigationBarContrastEnforced: false,
      ),
      child: widget.child,
    );
  }
}
