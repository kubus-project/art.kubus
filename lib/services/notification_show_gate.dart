/// Runs the web notification display fallbacks with a fresh device-setting
/// check after every asynchronous preparation step and immediately before each
/// display call.
Future<void> showWebNotificationWithRechecks<T>({
  required Future<bool> Function() isEnabled,
  required Future<bool> Function() ensurePermission,
  required Future<T> Function() register,
  required Future<void> Function(T registration) showRegistered,
  required Future<void> Function() showWithOptions,
  required Future<void> Function() showTitleOnly,
}) async {
  if (!await isEnabled()) return;
  if (!await ensurePermission()) return;

  try {
    final registration = await register();
    if (!await isEnabled()) return;
    await showRegistered(registration);
    return;
  } catch (_) {
    // Fall back to an in-page notification when service workers are unavailable.
  }

  if (!await isEnabled()) return;
  try {
    await showWithOptions();
    return;
  } catch (_) {
    // Fall back to title-only notifications when options are unsupported.
  }

  if (!await isEnabled()) return;
  try {
    await showTitleOnly();
  } catch (_) {}
}
