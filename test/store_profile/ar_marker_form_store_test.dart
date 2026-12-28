import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/screens/art/ar_marker_form.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import 'store_profile_test_helpers.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('sl')]) {
    storeProfileWidgetTest(
        '${locale.languageCode}: the AR marker form names no wallet, sale, '
        'token or promotion', (tester) async {
      const place = LatLng(46.05, 14.5);
      final artwork = Artwork(
        id: 'art-1',
        title: 'Garden',
        artist: 'Miron',
        description: 'A forest grows out of the plaster.',
        position: place,
        rewards: 0,
        createdAt: DateTime(2026, 12, 1),
      );
      await pumpProductSurface(
        tester,
        child: Scaffold(
          body: SingleChildScrollView(
            child: ArArtworkLocationMarkerForm(
              location: place,
              works: (
                artworks: [artwork],
                subjects: const [
                  MarkerSubjectOption(
                    type: MarkerSubjectType.artwork,
                    id: 'art-1',
                    title: 'Garden',
                    subtitle: 'A forest grows out of the plaster.',
                  ),
                ],
                failed: false,
              ),
              reload: () async => fail('nothing asked for another read'),
              createMarker: ({
                required artwork,
                required modelData,
                required filename,
                required scale,
                required isPublic,
                required metadata,
                required tags,
                required createdBy,
                required activationRadiusMeters,
                required rotation,
              }) async =>
                  null,
              walletAddress: () => null,
              onCreated: (_, __, ___) {},
            ),
          ),
        ),
        size: const Size(390, 1600),
        locale: locale,
        signedInProfile: qaOwner(),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ArArtworkLocationMarkerForm)),
      )!;
      // The form itself is there, down to its last action.
      expect(find.text(l10n.arCreateUploadAndCreateButton), findsOneWidget);
      final words = tester
          .widgetList<RichText>(
            find.descendant(
              of: find.byType(ArArtworkLocationMarkerForm),
              matching: find.byType(RichText),
            ),
          )
          .map((text) => text.text.toPlainText())
          .join(' ')
          .toLowerCase();
      for (final word in const [
        'wallet', 'denarnic', 'sale', 'sell', 'prodaj', //
        'token', 'žeton', 'nft', 'mint', 'promot', 'promocij',
      ]) {
        expect(words, isNot(contains(word)), reason: word);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
