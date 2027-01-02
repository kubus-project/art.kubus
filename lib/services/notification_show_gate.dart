import 'package:flutter/foundation.dart';

/// Serializes platform displays with account-change cleanup and rejects a
/// display whose account generation is no longer current.
class NotificationShowGate {
  int _generation = 0;

  /// The call the next one waits for; null when nothing was started yet.
  Future<void>? _tail;

  int capture() => _generation;

  bool isCurrent(int generation) => generation == _generation;

  int invalidate() => ++_generation;

  /// A call left pending by an earlier test must not hold up the next one.
  @visibleForTesting
  void resetForTesting() => _tail = null;

  Future<void> show(int generation, Future<void> Function() display) {
    return _next(() async {
      if (!isCurrent(generation)) return;
      await display();
    });
  }

  Future<void> afterPending(Future<void> Function() cleanup) => _next(cleanup);

  Future<void> _next(Future<void> Function() call) {
    final before = _tail;
    final operation = before == null ? call() : before.then((_) => call());
    _tail = operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }
}

final NotificationShowGate notificationShowGate = NotificationShowGate();

/// Runs the web notification display fallbacks with fresh account and device
/// checks after every asynchronous preparation step.
Future<void> showWebNotificationWithRechecks<T>({
  required Future<bool> Function() isEnabled,
  bool Function()? isCurrent,
  required Future<bool> Function() ensurePermission,
  required Future<T> Function() register,
  required Future<void> Function(T registration) showRegistered,
  required Future<void> Function() showWithOptions,
  required Future<void> Function() showTitleOnly,
}) async {
  bool current() => isCurrent?.call() ?? true;
  if (!current() || !await isEnabled() || !current()) return;
  if (!await ensurePermission() || !current()) return;

  try {
    final registration = await register();
    if (!current() || !await isEnabled() || !current()) return;
    await showRegistered(registration);
    return;
  } catch (_) {
    // Fall back to an in-page notification when service workers are unavailable.
  }

  if (!current() || !await isEnabled() || !current()) return;
  try {
    await showWithOptions();
    return;
  } catch (_) {
    // Fall back to title-only notifications when options are unsupported.
  }

  if (!current() || !await isEnabled() || !current()) return;
  try {
    await showTitleOnly();
  } catch (_) {
    // Notification display failure does not block the rest of the gate.
  }
}

/// Closes every notification belonging to a service-worker registration.
Future<void> closeRegisteredNotifications<Registration, Notification>({
  required Future<Registration?> Function() getRegistration,
  required Future<Iterable<Notification>> Function(Registration registration)
      getNotifications,
  required void Function(Notification notification) close,
}) async {
  try {
    final registration = await getRegistration();
    if (registration == null) return;
    final notifications = await getNotifications(registration);
    for (final notification in notifications) {
      try {
        close(notification);
      } catch (_) {
        // A dismissed browser notification needs no further cleanup.
      }
    }
  } catch (_) {
    // Browser notification enumeration is best effort.
  }
}
