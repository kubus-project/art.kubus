import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/screens/art/ar_marker_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../support/product_surface_harness.dart';

void main() {
  final l10n = AppLocalizationsEn();
  const ArMarkerArtworks failed = (
    artworks: <Artwork>[],
    subjects: <MarkerSubjectOption>[],
    failed: true,
  );
  const ArMarkerArtworks none = (
    artworks: <Artwork>[],
    subjects: <MarkerSubjectOption>[],
    failed: false,
  );

  Future<void> open(
    WidgetTester tester,
    ArMarkerArtworks works,
    Future<ArMarkerArtworks> Function() reload,
  ) =>
      pumpProductSurface(
        tester,
        child: Scaffold(
          body: SingleChildScrollView(
            child: ArArtworkLocationMarkerForm(
              location: const LatLng(46.05, 14.5),
              works: works,
              reload: reload,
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
      );

  final noWorks = l10n.arCreateNoSubjectsAvailable(
    l10n.mapMarkerSubjectTypeArtwork.toLowerCase(),
  );

  testWidgets('a failed read is said, and Retry brings the works',
      (tester) async {
    final answers = <ArMarkerArtworks>[
      failed,
      (
        artworks: const <Artwork>[],
        subjects: const <MarkerSubjectOption>[
          MarkerSubjectOption(
            type: MarkerSubjectType.artwork,
            id: 'art-1',
            title: 'Garden',
            subtitle: 'A forest grows out of the plaster.',
          ),
        ],
        failed: false,
      ),
    ];
    await open(tester, failed, () async => answers.removeAt(0));
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(noWorks), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text(l10n.arCreateUploadAndCreateButton), findsNothing);

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.pump();
    expect(answers, isEmpty);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      'Garden',
    );
    expect(find.text(l10n.arCreateUploadAndCreateButton), findsOneWidget);
  });

  testWidgets('a failed refresh keeps the works and what was filled in',
      (tester) async {
    ArMarkerArtworks garden({required bool failed}) => (
          artworks: const <Artwork>[],
          subjects: const <MarkerSubjectOption>[
            MarkerSubjectOption(
              type: MarkerSubjectType.artwork,
              id: 'art-0',
              title: 'Another',
              subtitle: 'First in the list.',
            ),
            MarkerSubjectOption(
              type: MarkerSubjectType.artwork,
              id: 'art-1',
              title: 'Garden',
              subtitle: 'A forest grows out of the plaster.',
            ),
          ],
          failed: failed,
        );
    final answers = <ArMarkerArtworks>[
      failed,
      garden(failed: true),
      garden(failed: false),
    ];
    await open(
      tester,
      garden(failed: true),
      () async => answers.removeAt(0),
    );
    String title() => tester
        .widget<TextFormField>(find.byType(TextFormField).first)
        .controller!
        .text;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.arCreateUploadAndCreateButton), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'My own title');
    await tester.pump();
    for (var left = 2; left >= 0; left--) {
      await tester.ensureVisible(find.text(l10n.commonRetry));
      await tester.pump();
      await tester.tap(find.text(l10n.commonRetry));
      await tester.pump();
      await tester.pump();
      expect(answers, hasLength(left));
      expect(title(), 'My own title');
      expect(
        find.text(l10n.commonDidNotLoad),
        left == 0 ? findsNothing : findsOneWidget,
      );
      expect(find.text(l10n.arCreateUploadAndCreateButton), findsOneWidget);
    }
  });

  testWidgets('no recorded artwork leaves only that sentence', (tester) async {
    await open(tester, none, () async => fail('nothing failed'));
    expect(find.text(noWorks), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(find.text(l10n.arCreateUploadAndCreateButton), findsNothing);
  });
}
