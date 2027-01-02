import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../config/config.dart';
import '../services/share/share_deep_link_parser.dart';

abstract class PendingTarget<T> extends ChangeNotifier {
  T? _pending;
  bool _notifyScheduled = false;
  bool _disposed = false;

  T? get pending => _pending;

  @protected
  void setPendingTarget(T? target) {
    _pending = target;
    _notifySafely();
  }

  T? consumePending() {
    final value = _pending;
    if (value == null) return null;
    _pending = null;
    _notifySafely();
    return value;
  }

  void _notifySafely() {
    if (_disposed) return;
    // Avoid "setState called during build" when a deep link is seeded during
    // route generation / widget mounting on Flutter web.
    final SchedulerPhase phase;
    try {
      phase = SchedulerBinding.instance.schedulerPhase;
    } catch (_) {
      // The scheduler is unavailable before binding setup; notify immediately.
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
        if (_disposed || !_notifyScheduled) return;
        _notifyScheduled = false;
        notifyListeners();
      });
    } catch (_) {
      // Post-frame scheduling failed, so deliver the pending notification now.
      _notifyScheduled = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _notifyScheduled = false;
    super.dispose();
  }
}

class DeepLinkProvider extends PendingTarget<ShareDeepLinkTarget> {
  void setPending(ShareDeepLinkTarget? target) {
    if (target != null && !AppConfig.allowsDestination(target)) return;
    if (_signatureFor(pending) == _signatureFor(target)) return;
    setPendingTarget(target);
  }

  String? _signatureFor(ShareDeepLinkTarget? target) {
    if (target == null) return null;
    final path = const ShareDeepLinkCodec().canonicalPathForTarget(target);
    return '$path|${target.localeCode ?? ''}';
  }
}
