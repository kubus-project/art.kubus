import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';

const Duration secretClipboardLife = Duration(seconds: 60);
const MethodChannel _channel = MethodChannel('art.kubus/clipboard');
Timer? _clear;
AppLifecycleListener? _onReturn;

/// Copies a setup key or recovery codes: marked sensitive where the platform
/// can (Android), and taken off the clipboard after a minute if still there.
Future<void> copySecret(String value) async {
  var marked = false;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      await _channel.invokeMethod<void>('copySensitive', value);
      marked = true;
    } on MissingPluginException {
      // An older shell: copy without the mark.
    } on PlatformException {
      // The same.
    }
  }
  if (!marked) await Clipboard.setData(ClipboardData(text: value));
  _clear?.cancel();
  _onReturn?.dispose();
  _onReturn = null;
  if (!_clearsClipboard) return;
  _clear = Timer(secretClipboardLife, () => unawaited(_clearIfHolds(value)));
}

/// A browser does not let a page read the clipboard without asking, and iOS
/// shows its paste question when another app has written there since.
bool get _clearsClipboard =>
    !kIsWeb && defaultTargetPlatform != TargetPlatform.iOS;

Future<void> _clearIfHolds(String value) async {
  // The key is usually pasted into another app: a phone does not let an app
  // behind it read the clipboard, so look again when this one is back.
  final state = WidgetsBinding.instance.lifecycleState;
  if (state != null && state != AppLifecycleState.resumed) {
    _onReturn = AppLifecycleListener(onResume: () {
      _onReturn?.dispose();
      _onReturn = null;
      unawaited(_clearIfHolds(value));
    });
    return;
  }
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text == value) {
      await Clipboard.setData(const ClipboardData(text: ''));
    }
  } on PlatformException {
    // Not readable just now: what is there may be something else.
  }
}

/// The line under a copy button.
String secretClipboardNote(AppLocalizations l) =>
    _clearsClipboard ? l.twoStepClipboardNote : l.twoStepClipboardNoteWeb;
