import 'package:flutter/widgets.dart';
import '../../core/shell_registry.dart';

/// The desktop shell.
class DesktopShellRegistry extends ShellRegistry {
  DesktopShellRegistry._();

  static final DesktopShellRegistry instance = DesktopShellRegistry._();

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
}
