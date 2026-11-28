import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/widgets/spatial/artwork_spatial_archive_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

void main() {
  for (final size in const [Size(390, 844), Size(1280, 900)]) {
    testWidgets(
      'spatial archive CTA and history count render at ${size.width}px',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final provider = ArtworkProvider();
        provider.seedSpatialHistoryForTesting('art-1', _history());
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: MaterialApp(
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ArtworkSpatialArchiveSection(artwork: _artwork()),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Spatial archive'), findsOneWidget);
        expect(find.text('2 spatial captures'), findsOneWidget);
        expect(find.text('View in 3D'), findsOneWidget);
        expect(find.textContaining('Aug'), findsOneWidget);
      },
    );
  }

  // The upload entry is checked for the live account. While another account's
  // switch is pending the live token is still the old account's, so the check
  // must not run for it: a check keyed on the old account would keep the entry
  // visible for the switch, and the same key is never checked again. The check
  // reruns for the account that is stored, once the switch is over.
  group('uploadCheckFor', () {
    (String, String)? check({
      bool signedIn = true,
      bool switchPending = false,
      String live = 'owner',
    }) =>
        uploadCheckFor(
          artworkId: 'art-1',
          signedIn: signedIn,
          switchPending: switchPending,
          liveAccountKey: live,
        );

    test('checks the live account when no switch is pending', () {
      expect(check(), ('art-1', 'owner'));
    });

    test('runs no check while another account\'s switch is pending', () {
      expect(check(switchPending: true), isNull,
          reason: 'the live token is not the account the switch is for');
    });

    test('runs no check for a guest', () {
      expect(check(signedIn: false), isNull);
    });
  });

  testWidgets('empty archive state is explicit without inventing a record',
      (tester) async {
    final provider = ArtworkProvider();
    provider.seedSpatialHistoryForTesting(
      'art-1',
      const ArtworkSpatialHistory(history: []),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ArtworkSpatialArchiveSection(
                artwork: _artwork().copyWith(spatialCaptureCount: 0),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Spatial archive'), findsOneWidget);
    expect(find.text('No spatial record yet.'), findsOneWidget);
    expect(find.text('Capture spatial data'), findsNothing);
  });
}

Artwork _artwork() => Artwork(
      id: 'art-1',
      title: 'Layered wall',
      artist: 'Artist',
      description: 'Description',
      position: const LatLng(46.0569, 14.5058),
      rewards: 0,
      createdAt: DateTime.utc(2026, 1, 1),
      category: 'Mural',
      spatialCaptureCount: 2,
    );

ArtworkSpatialHistory _history() => ArtworkSpatialHistory(
      history: [
        ArtworkSpatialCapture(
          id: 'capture-current',
          artworkId: 'art-1',
          capturedAt: DateTime.utc(2026, 8, 11),
          publishedAt: DateTime.utc(2026, 8, 11),
          version: 1,
          variants: const [],
          isCurrent: true,
        ),
        ArtworkSpatialCapture(
          id: 'capture-old',
          artworkId: 'art-1',
          capturedAt: DateTime.utc(2026, 4, 4),
          publishedAt: DateTime.utc(2026, 4, 4),
          version: 1,
          variants: const [],
          isCurrent: false,
        ),
      ],
    );
