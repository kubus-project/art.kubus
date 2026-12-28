import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

// The browser can handle clipboard shortcuts without a Flutter action.
// While the modal is open use its filtered Flutter selection toolbar.
void Function() guardMnemonicExport(bool Function() focused) {
  final restore = BrowserContextMenu.enabled;
  final disabled = restore ? BrowserContextMenu.disableContextMenu() : null;
  final deny = ((web.Event event) {
    if (focused()) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }).toJS;
  web.document.addEventListener('copy', deny, true.toJS);
  web.document.addEventListener('cut', deny, true.toJS);
  return () {
    web.document.removeEventListener('copy', deny, true.toJS);
    web.document.removeEventListener('cut', deny, true.toJS);
    disabled?.then((_) => BrowserContextMenu.enableContextMenu()).ignore();
  };
}
