import 'package:flutter/foundation.dart' show visibleForTesting;

import 'browser_privacy_signal_stub.dart'
    if (dart.library.js_interop) 'browser_privacy_signal_web.dart' as impl;

export 'browser_privacy_signal_stub.dart'
    if (dart.library.js_interop) 'browser_privacy_signal_web.dart';

@visibleForTesting
bool? browserPrivacySignalOverrideForTesting;

/// Reads the browser signal at the point of use so changes during a session
/// take effect before optional collection, queueing, sending, or header access.
bool isPrivacySignalActive() =>
    browserPrivacySignalOverrideForTesting ?? impl.browserPrivacySignal();
