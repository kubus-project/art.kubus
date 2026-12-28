import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../core/public_entry_navigation.dart';
import 'kubus_snackbar.dart';

class MobileShellExitScope extends StatefulWidget {
  const MobileShellExitScope({
    super.key,
    required this.child,
    this.onBack,
  });

  /// Another place than the first one is open: Back returns to that one before
  /// it leaves the app.
  final VoidCallback? onBack;

  final Widget child;

  @override
  State<MobileShellExitScope> createState() => _MobileShellExitScopeState();
}

class _MobileShellExitScopeState extends State<MobileShellExitScope> {
  static const Duration _exitWindow = Duration(seconds: 2);

  Timer? _exitTimer;
  bool _allowExit = false;

  @override
  void dispose() {
    _exitTimer?.cancel();
    _exitTimer = null;
    super.dispose();
  }

  void _handleBlockedExit() {
    if (!mounted) return;
    // Something open on this page (the Home search) closes first.
    final route = ModalRoute.of(context);
    if (route?.willHandlePopInternally ?? false) {
      Navigator.of(context).pop();
      return;
    }
    // The map closes its own panel with this same Back.
    if (PublicEntryNavigation.instance.backIsTakenOn(route)) return;
    final onBack = widget.onBack;
    if (onBack != null) {
      // Every scope of this route hears the same Back: the place changes once
      // they have, or the map shown again would close its panel with it too.
      scheduleMicrotask(() {
        if (mounted) onBack();
      });
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;

    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(l10n.appExitConfirmBackHint),
        duration: _exitWindow,
      ),
    );

    _exitTimer?.cancel();
    setState(() {
      _allowExit = true;
    });
    _exitTimer = Timer(_exitWindow, () {
      if (!mounted) return;
      setState(() {
        _allowExit = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    // Only Android leaves the app on Back; the browser has its own steps.
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return PopScope(
      canPop: widget.onBack == null && (!android || _allowExit),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBlockedExit();
      },
      child: widget.child,
    );
  }
}
