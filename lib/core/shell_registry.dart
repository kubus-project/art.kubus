import 'package:flutter/widgets.dart';

/// Best-effort reference to an in-shell [BuildContext], so that platform deep
/// links can route into the shell that is already mounted.
class ShellRegistry {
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

  void unregister(BuildContext context) {
    if (identical(_context, context)) {
      _context = null;
    }
  }
}
