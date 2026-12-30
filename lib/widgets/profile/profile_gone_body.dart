import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/place_navigation.dart';
import '../../l10n/app_localizations.dart';
import '../../screens/desktop/desktop_shell_registry.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../navigation/kubus_place.dart';
import '../public_entity_not_found_body.dart';

/// A profile that is missing, private or deleted (R60.2): the slanted "Oops."
/// page with the way to the map. No Retry. The page around it has the one Back.
///
/// MERGE: the shared parts lane draws this page as `PublicEntityNotFoundBody`;
/// then [build] is that one widget, with this sentence and [_openMap].
class ProfileGoneBody extends StatelessWidget {
  const ProfileGoneBody({super.key, this.scrolls = true});

  final bool scrolls;

  void _openMap(BuildContext context) {
    final shell = DesktopShellScope.of(context)?.openPlace;
    if (shell != null) return shell(KubusPlace.map);
    // An overlay or a page over the shell stands outside its scope.
    final under = DesktopShellRegistry.instance.context;
    if (under != null && DesktopShellScope.of(under)?.openPlace != null) {
      unawaited(_openMapInShell(under));
      return;
    }
    unawaited(openPlaceOnPhone(context, KubusPlace.map));
  }

  static Future<void> _openMapInShell(BuildContext shell) async {
    final left =
        await leavePagesOver(shell, () => unawaited(_openMapInShell(shell)));
    if (!left || !shell.mounted) return;
    DesktopShellScope.of(shell)?.openPlace?.call(KubusPlace.map);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PublicEntityNotFoundBody(
      sentence: l10n.activationActionTargetUnavailableToast,
      showBack: false,
      scrolls: scrolls,
      onOpenMap: () => _openMap(context),
    );
  }
}
