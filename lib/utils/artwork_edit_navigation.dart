import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/artwork_provider.dart';
import '../screens/art/artwork_edit_screen.dart';
import '../screens/desktop/desktop_shell.dart';

Future<void> openArtworkEditor(
  BuildContext context,
  String artworkId, {
  String? source,
  bool Function()? canOpen,
  void Function(Route<dynamic> route)? onRouteOpened,
  void Function(DesktopShellScope scope, Object identity)? onShellEntryOpened,
}) async {
  final id = artworkId.trim();
  if (id.isEmpty) return;

  final provider = context.read<ArtworkProvider>();
  final navigator = Navigator.of(context);
  final isDesktop = DesktopBreakpoints.isDesktop(context);
  final shellScope = isDesktop ? DesktopShellScope.of(context) : null;

  try {
    await provider.fetchArtworkIfNeeded(id);
  } catch (_) {
    // Ignore and let the editor surface load errors.
  }

  if (canOpen != null && !canOpen()) return;

  if (shellScope != null) {
    // One chrome owner. The editor's own DesktopCreatorShell header carries
    // back, the artwork's title and the subject actions, so it is pushed
    // bare: wrapping it in a DesktopSubScreen too is what produced two
    // titles and two back buttons.
    final screen = ArtworkEditScreen(
      artworkId: id,
      chrome: ArtworkEditChrome.workspace,
    );
    final identity = shellScope.pushScreenReturningIdentity?.call(screen);
    if (identity != null) {
      onShellEntryOpened?.call(shellScope, identity);
    } else {
      shellScope.pushScreen(screen);
    }
    return;
  }

  final route = MaterialPageRoute<void>(
    builder: (_) => ArtworkEditScreen(artworkId: id),
  );
  onRouteOpened?.call(route);
  await navigator.push(route);
}
