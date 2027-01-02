import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/exhibition.dart';
import '../models/event.dart';
import '../features/web3/web3_entry_gate.dart';
import '../providers/artwork_drafts_provider.dart';
import '../screens/art/collection_detail_screen.dart';
import '../screens/art/collection_settings_screen.dart';
import '../screens/desktop/desktop_shell.dart';
import '../screens/events/exhibition_creator_screen.dart';
import '../screens/events/exhibition_detail_screen.dart';
import '../screens/events/event_detail_screen.dart';
import '../screens/map_markers/manage_markers_screen.dart';
import '../screens/support_center_screen.dart';
import '../screens/web3/artist/artwork_creator.dart';
import '../screens/web3/artist/collection_creator.dart';
import '../screens/web3/institution/event_creator.dart';

class CreatorShellNavigation {
  CreatorShellNavigation._();

  static void openHelp(BuildContext context) {
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(const SupportCenterScreen());
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const SupportCenterScreen()),
    );
  }

  static Future<void> openArtworkCreatorWorkspace(
    BuildContext context, {
    bool overShell = false,
  }) async {
    // Over the shell the page behind stays mounted and keeps what was typed.
    final shellScope = overShell ? null : DesktopShellScope.of(context);
    final draftId = context.read<ArtworkDraftsProvider>().createDraft();
    final screen = ArtworkCreator(draftId: draftId);

    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  static Future<void> openCollectionCreatorWorkspace(
    BuildContext context, {
    void Function(String collectionId)? onCreated,
  }) async {
    if (!Web3EntryGate.canOpenRoute('/collection/create')) return;
    final shellScope = DesktopShellScope.of(context);
    final isDesktop =
        shellScope != null || DesktopBreakpoints.isDesktop(context);
    final screen = CollectionCreator(
      onCreated: onCreated,
      embedded: isDesktop,
    );

    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  static Future<void> openCollectionSettingsWorkspace(
    BuildContext context, {
    required String collectionId,
    required String collectionName,
    int collectionIndex = -1,
  }) async {
    final shellScope = DesktopShellScope.of(context);
    final screen = CollectionSettingsScreen(
      collectionId: collectionId,
      collectionIndex: collectionIndex,
      collectionName: collectionName,
    );

    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  static Future<void> openExhibitionCreatorWorkspace(
    BuildContext context, {
    Exhibition? initialExhibition,
    String? eventId,
    bool overShell = false,
  }) async {
    // Over the shell the page behind stays mounted and keeps what was typed.
    final shellScope = overShell ? null : DesktopShellScope.of(context);
    final isDesktop = !overShell &&
        (shellScope != null || DesktopBreakpoints.isDesktop(context));
    final screen = ExhibitionCreatorScreen(
      initialExhibition: initialExhibition,
      eventId: eventId,
      embedded: isDesktop,
    );

    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  static Future<void> openExhibitionDetailWorkspace(
    BuildContext context, {
    required String exhibitionId,
    Exhibition? initialExhibition,
    String? titleOverride,
    bool replace = false,
  }) async {
    final shellScope = DesktopShellScope.of(context);
    final l10n = AppLocalizations.of(context);
    final title = _textOrFallback(
      titleOverride ?? initialExhibition?.title,
      l10n?.commonViewDetails ?? l10n?.commonExhibition ?? 'Exhibition',
    );
    final screen = ExhibitionDetailScreen(
      // Preserve detail state while openInShell swaps the desktop and phone
      // wrappers.
      key: GlobalKey(),
      exhibitionId: exhibitionId,
      initialExhibition: initialExhibition,
      embedded: shellScope != null,
    );

    await openInShell(
      context,
      page: screen,
      title: title,
      replace: replace,
    );
  }

  static Future<void> openEventDetailWorkspace(
    BuildContext context, {
    required String eventId,
    KubusEvent? initialEvent,
    String? titleOverride,
    bool programmePresentation = false,
    bool overShell = false,
  }) async {
    if (overShell) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => EventDetailScreen(
            eventId: eventId,
            initialEvent: initialEvent,
            programmePresentation: programmePresentation,
          ),
        ),
      );
      return;
    }
    final l10n = AppLocalizations.of(context);
    final title = _textOrFallback(
      titleOverride ?? initialEvent?.title,
      l10n?.commonViewDetails ?? l10n?.commonEvent ?? 'Event',
    );
    await openInShell(
      context,
      page: EventDetailScreen(
        // One visit even when the shell changes layout during a resize.
        key: GlobalKey(),
        eventId: eventId,
        initialEvent: initialEvent,
        programmePresentation: programmePresentation,
      ),
      title: title,
    );
  }

  static Future<void> openCollectionDetailWorkspace(
    BuildContext context, {
    required String collectionId,
    String? collectionName,
  }) async {
    final shellScope = DesktopShellScope.of(context);
    final isDesktop =
        shellScope != null || DesktopBreakpoints.isDesktop(context);
    final l10n = AppLocalizations.of(context);
    final title = _textOrFallback(
      collectionName,
      l10n?.commonViewDetails ?? l10n?.commonCollection ?? 'Collection',
    );
    final screen = CollectionDetailScreen(
      collectionId: collectionId,
      embedded: isDesktop,
    );

    if (shellScope != null) {
      shellScope.pushScreen(
        DesktopSubScreen(title: title, child: screen),
      );
      return;
    }

    if (isDesktop) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DesktopSubScreen(
            title: title,
            child: screen,
          ),
        ),
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  static Future<void> openEventCreatorWorkspace(
    BuildContext context, {
    KubusEvent? initialEvent,
    bool overShell = false,
  }) async {
    // Over the shell the page behind stays mounted and keeps what was typed.
    final shellScope = overShell ? null : DesktopShellScope.of(context);
    final isDesktop = !overShell &&
        (shellScope != null || DesktopBreakpoints.isDesktop(context));
    final screen = EventCreator(
      initialEvent: initialEvent,
      embedded: isDesktop,
    );

    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  static Future<void> openManageMarkersWorkspace(
    BuildContext context,
  ) async {
    final l10n = AppLocalizations.of(context);
    final shellScope = DesktopShellScope.of(context);
    final isDesktop =
        shellScope != null || DesktopBreakpoints.isDesktop(context);
    final screen = ManageMarkersScreen(embedded: isDesktop);
    final title = l10n?.manageMarkersTitle ?? 'Markers';

    if (shellScope != null) {
      shellScope.pushScreen(
        DesktopSubScreen(title: title, child: screen),
      );
      return;
    }

    if (isDesktop) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DesktopSubScreen(title: title, child: screen),
        ),
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ManageMarkersScreen()),
    );
  }

  static String _textOrFallback(String? value, String fallback) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return fallback;
    return text;
  }
}
