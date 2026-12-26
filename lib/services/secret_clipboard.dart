import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_navigator.dart';
import '../l10n/app_localizations.dart';
import '../widgets/kubus_snackbar.dart';
import 'account_identity.dart';
import 'backend_api_service.dart';

const Duration secretClipboardLife = Duration(seconds: 60);
const MethodChannel _channel = MethodChannel('art.kubus/clipboard');
Timer? _clear;
AppLifecycleListener? _onReturn;
VoidCallback? _onAccountChange;

bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Nothing was put on the clipboard; the person has been told.
class SecretNotCopied implements Exception {
  const SecretNotCopied();
}

/// Copies a setup key or recovery codes: marked sensitive where the platform
/// can (Android), kept on this device and given a minute's life on iOS, and
/// taken off the clipboard after that minute, or when the account leaves, if it
/// is still there. Leaving the page keeps it: that is when it is pasted.
///
/// An iPhone that cannot take the protected copy gets none at all, since a
/// plain one would stay: this says so and throws [SecretNotCopied].
Future<void> copySecret(String value, {bool expireOnWeb = false}) async {
  final owner = BackendApiService().pendingAuthAccountKey;
  var marked = false;
  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || _ios)) {
    try {
      await _channel.invokeMethod<void>('copySensitive', value);
      marked = true;
    } on MissingPluginException {
      // An older shell: copy without the mark.
    } on PlatformException {
      // The same.
    }
  }
  if (!marked) {
    if (_ios) {
      _sayNotCopied();
      throw const SecretNotCopied();
    }
    await Clipboard.setData(ClipboardData(text: value));
  }
  _forget();
  // A browser does not let a page read the clipboard without asking.
  if (kIsWeb && !expireOnWeb) return;
  void accountChanged() {
    if (BackendApiService().pendingAuthAccountKey == owner) return;
    _forget();
    unawaited(_clearIfHolds(value));
  }

  AccountIdentity.addListener(_onAccountChange = accountChanged);
  // iOS expires the item itself.
  if (!_ios) {
    _clear = Timer(secretClipboardLife, () {
      _forget();
      unawaited(_clearIfHolds(value));
    });
  }
  // It may have left while the copy was being written.
  accountChanged();
}

void _sayNotCopied() {
  final context = appNavigatorKey.currentContext;
  if (context == null) return;
  ScaffoldMessenger.maybeOf(context)?.showKubusSnackBar(SnackBar(
      content:
          Text(AppLocalizations.of(context)!.twoStepClipboardUnavailable)));
}

void _forget() {
  _clear?.cancel();
  _clear = null;
  _onReturn?.dispose();
  _onReturn = null;
  final listener = _onAccountChange;
  if (listener != null) AccountIdentity.removeListener(listener);
  _onAccountChange = null;
}

Future<void> _clearIfHolds(String value) async {
  if (_ios) {
    // Reading would show the paste question: the shell knows by itself whether
    // the pasteboard has changed since it wrote there.
    try {
      await _channel.invokeMethod<void>('clearSensitive');
    } on MissingPluginException {
      // An older shell wrote without it.
    } on PlatformException {
      // The same.
    }
    return;
  }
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
  } catch (_) {
    // Clipboard access may be refused. Never clear an unreadable value.
  }
}

/// The line under a copy button: only what the platform really does.
String secretClipboardNote(AppLocalizations l) => kIsWeb
    ? l.twoStepClipboardNoteWeb
    : _ios
        ? l.twoStepClipboardNote
        : l.twoStepClipboardNoteWhileOpen;
