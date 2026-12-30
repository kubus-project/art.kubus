import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        'round 2 artwork copy matches both locales: ${locale.languageCode}',
        (tester) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (context) {
          l10n = AppLocalizations.of(context)!;
          return const SizedBox.shrink();
        }),
      ));

      if (locale.languageCode == 'en') {
        expect(l10n.artDetailLoadFailedMessage,
            'We couldn\u2019t load this artwork.');
        expect(l10n.artistGalleryDeleteConfirmBody('Oak'),
            'Delete “Oak”? You can\u2019t undo this.');
        expect(l10n.artistGalleryDeletedToast('Oak'), '“Oak” deleted.');
        expect(l10n.artworkPublishHeldWithdrawn,
            'An editor withdrew this artwork. Only the editorial team can restore it.');
        expect(l10n.artworkPublishHeldInReview,
            'This artwork is awaiting review. You can publish it once it\u2019s approved.');
        expect(l10n.artworkPublishHeldGeneric,
            'You can\u2019t publish this work until the editorial team lifts the hold.');
        expect(
            l10n.pushArchiveObjectCreatingTitle, 'Creating digital edition…');
        expect(l10n.workShareUnavailable,
            'This work is not public, so it has no link to share.');
        expect(l10n.workCollaborator, 'Collaborator');
        expect(l10n.workRemoveUnnamed, 'This person will lose access.');
        expect(
            l10n.collabPanelRemoveConfirmBody('Ari'), 'Ari will lose access.');
        expect(l10n.workDirectionsTitle('Oak'), 'Directions to Oak');
        expect(l10n.artDetailNavigateToTitle('Oak'), 'Navigate to Oak');
        expect(
          l10n.walkingNavigationPreviewNotice(5),
          'Walking directions cover destinations up to 5 km away in a straight line. Routes may be incomplete. Stay aware of your surroundings.',
        );
        expect(l10n.publicLinksMoreByArtist, 'More by this artist');
        expect(l10n.spatialCaptureCount(5), '5 spatial captures');
        expect(l10n.spatialArtworkDraftsSubtitle,
            'Private to this device until you publish.');
      } else {
        expect(l10n.artDetailLoadFailedMessage,
            'Umetnine ni bilo mogoče naložiti.');
        expect(l10n.artistGalleryDeleteConfirmBody('Hrast'),
            'Želiš izbrisati delo »Hrast«? Tega dejanja ne moreš razveljaviti.');
        expect(l10n.artistGalleryDeletedToast('Hrast'),
            'Delo »Hrast« je izbrisano.');
        expect(l10n.artworkPublishHeldWithdrawn,
            'Uredništvo je umaknilo to delo. Le uredništvo ga lahko znova objavi.');
        expect(l10n.artworkPublishHeldInReview,
            'Delo čaka na uredniški pregled. Ko ga uredništvo odobri, ga lahko objaviš.');
        expect(l10n.artworkPublishHeldGeneric,
            'Delo lahko objaviš, ko uredništvo odpravi omejitev.');
        expect(l10n.pushArchiveObjectCreatingTitle,
            'Ustvarjam digitalno izdajo …');
        expect(l10n.workShareUnavailable,
            'To delo ni javno, zato nima povezave za deljenje.');
        expect(l10n.workCollaborator, 'Sodelujoča oseba');
        expect(l10n.workRemoveUnnamed, 'Ta oseba ne bo več imela dostopa.');
        expect(l10n.collabPanelRemoveConfirmBody('Ari'),
            'Oseba Ari bo izgubila dostop.');
        expect(l10n.workDirectionsTitle('Hrast'), 'Pot do dela »Hrast«');
        expect(l10n.artDetailNavigateToTitle('Hrast'), 'Navigiraj do Hrast');
        expect(
          l10n.walkingNavigationPreviewNotice(5),
          'Navodila za hojo so na voljo za cilje do 5 km zračne razdalje. Poti so lahko nepopolne. Pazi na okolico.',
        );
        expect(l10n.publicLinksMoreByArtist, 'Druga dela istega avtorja');
        expect(l10n.spatialCaptureCount(5), '5 prostorskih zajemov');
        expect(l10n.spatialArtworkDraftsSubtitle,
            'Osnutki ostanejo zasebni na tej napravi, dokler jih ne objaviš.');
      }
    });
  }

  test('counts in plurals are numbers, never the bare placeholder sign', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      for (final count in [0, 1, 2, 3, 5, 101]) {
        for (final text in [
          l.desktopMapDiscoveriesCount(count),
          l.spatialCaptureCount(count),
          l.workPhotoCount(count),
        ]) {
          expect(text, startsWith('$count '), reason: '$locale $count');
        }
      }
    }
  });
}
