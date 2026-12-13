import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../config/config.dart';
import '../services/share/share_deep_link_parser.dart';

class DeepLinkProvider extends ChangeNotifier {
  ShareDeepLinkTarget? _pending;
  bool _notifyScheduled = false;

  ShareDeepLinkTarget? get pending => _pending;

  void setPending(ShareDeepLinkTarget? target) {
    if (target != null && !AppConfig.allowsDestination(target)) return;
    if (_signatureFor(_pending) == _signatureFor(target)) return;
    _pending = target;
    _notifySafely();
  }

  ShareDeepLinkTarget? consumePending() {
    final value = _pending;
    if (value == null) return null;
    _pending = null;
    _notifySafely();
    return value;
  }

  void _notifySafely() {
    // Avoid "setState called during build" when a deep link is seeded during
    // route generation / widget mounting on Flutter web.
    final SchedulerPhase phase;
    try {
      phase = SchedulerBinding.instance.schedulerPhase;
    } catch (_) {
      notifyListeners();
      return;
    }
    final inBuildPhase = phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (!inBuildPhase) {
      notifyListeners();
      return;
    }

    if (_notifyScheduled) return;
    _notifyScheduled = true;
    try {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _notifyScheduled = false;
        notifyListeners();
      });
    } catch (_) {
      _notifyScheduled = false;
      notifyListeners();
    }
  }

  String? _signatureFor(ShareDeepLinkTarget? target) {
    if (target == null) return null;
    final path = const ShareDeepLinkCodec()
        .canonicalPathForTarget(target, includeProofTokens: false);
    return '$path|${target.localeCode ?? ''}';
  }
}
