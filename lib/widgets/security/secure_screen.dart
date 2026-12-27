import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const MethodChannel _channel = MethodChannel('art.kubus/secure_screen');
int _holders = 0;

Future<void> _set(bool secure) async {
  if (kIsWeb) return;
  try {
    await _channel.invokeMethod<void>('setSecure', secure);
  } on MissingPluginException {
    // No such protection on this platform or in an older shell.
  } on PlatformException {
    // The same.
  }
}

/// While [active], a page with a key or codes on it: no screenshots on Android,
/// covered in the app switcher on iOS.
class SecureScreen extends StatefulWidget {
  const SecureScreen({super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<SecureScreen> createState() => _SecureScreenState();
}

class _SecureScreenState extends State<SecureScreen> {
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    _hold(widget.active);
  }

  @override
  void didUpdateWidget(SecureScreen old) {
    super.didUpdateWidget(old);
    _hold(widget.active);
  }

  @override
  void dispose() {
    _hold(false);
    super.dispose();
  }

  void _hold(bool hold) {
    if (hold == _holding) return;
    _holding = hold;
    _holders += hold ? 1 : -1;
    if (_holders == (hold ? 1 : 0)) unawaited(_set(hold));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
