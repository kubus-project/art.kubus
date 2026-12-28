import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/community_subject.dart';
import '../screens/art/collection_detail_screen.dart';
import '../screens/events/event_detail_screen.dart';
import '../screens/events/exhibition_detail_screen.dart';
import '../screens/desktop/desktop_shell.dart';
import 'artwork_navigation.dart';
import 'institution_navigation.dart';

class CommunitySubjectNavigation {
  CommunitySubjectNavigation._();

  static Future<void> open(
    BuildContext context, {
    required CommunitySubjectRef subject,
    String? titleOverride,
  }) async {
    final l10n = AppLocalizations.of(context);
    final normalizedType = subject.normalizedType;
    final isDesktop = DesktopBreakpoints.isDesktop(context);
    final shellScope = DesktopShellScope.of(context);

    String fallbackTitle() {
      if (l10n == null) return 'Subject';
      switch (normalizedType) {
        case 'artwork':
          return l10n.commonArtwork;
        case 'exhibition':
          return l10n.commonExhibition;
        case 'collection':
          return l10n.commonCollection;
        case 'institution':
          return l10n.commonInstitution;
        case 'event':
          return l10n.commonEvent;
        default:
          return l10n.commonDetails;
      }
    }

    if (normalizedType == 'artwork') {
      await openArtwork(context, subject.id, source: 'community_subject');
      return;
    }

    if (normalizedType == 'exhibition') {
      final screen = ExhibitionDetailScreen(exhibitionId: subject.id);
      if (isDesktop && shellScope != null) {
        shellScope.pushScreen(
          DesktopSubScreen(
            title: titleOverride ?? fallbackTitle(),
            child: screen,
          ),
        );
        return;
      }
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => screen));
      return;
    }

    if (normalizedType == 'collection') {
      final screen = CollectionDetailScreen(collectionId: subject.id);
      if (isDesktop && shellScope != null) {
        shellScope.pushScreen(
          DesktopSubScreen(
            title: titleOverride ?? fallbackTitle(),
            child: screen,
          ),
        );
        return;
      }
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => screen));
      return;
    }

    if (normalizedType == 'institution') {
      await InstitutionNavigation.open(
        context,
        institutionId: subject.id,
        title: titleOverride ?? fallbackTitle(),
      );
      return;
    }

    if (normalizedType == 'event') {
      final eventId = subject.id.trim();
      if (eventId.isEmpty) return;
      final screen = EventDetailScreen(eventId: eventId);
      if (isDesktop && shellScope != null) {
        shellScope.pushScreen(
          DesktopSubScreen(
            title: titleOverride ?? fallbackTitle(),
            child: screen,
          ),
        );
        return;
      }
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => screen));
    }
  }
}
