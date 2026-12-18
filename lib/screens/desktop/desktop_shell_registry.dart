import 'package:flutter/widgets.dart';

/// Stores a best-effort reference to an in-shell [BuildContext] so platform
/// deep-link handlers can route into the desktop shell while the app is running.
class DesktopShellRegistry {
  DesktopShellRegistry._();

  static final DesktopShellRegistry instance = DesktopShellRegistry._();

  BuildContext? _context;

  BuildContext? get context {
    final ctx = _context;
    if (ctx == null) return null;
    if (!ctx.mounted) {
      _context = null;
      return null;
    }
    return ctx;
  }

  void register(BuildContext context) {
    _context = context;
  }

  /// Runs [action] once a desktop shell has registered: at once when one is
  /// there or [expectsShell] says none will come (a phone-width window),
  /// otherwise after the frame that registers it. A shell that never arrives
  /// within [maxFrames] frames does not hold the action back for ever.
  void runWhenRegistered(
    VoidCallback action, {
    required bool Function() expectsShell,
    int maxFrames = 30,
  }) {
    if (context != null || maxFrames <= 0 || !expectsShell()) {
      action();
      return;
    }
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) => runWhenRegistered(
          action,
          expectsShell: expectsShell,
          maxFrames: maxFrames - 1,
        ));
    binding.scheduleFrame();
  }

  void unregister(BuildContext context) {
    if (identical(_context, context)) {
      _context = null;
    }
  }
}
