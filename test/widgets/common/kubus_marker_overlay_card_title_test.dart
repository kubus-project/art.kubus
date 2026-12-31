import 'package:art_kubus/features/map/shared/map_marker_overlay_presentation.dart';
import 'package:art_kubus/features/map/shared/marker_overlay_card_metrics.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/widgets/artwork_creator_byline.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/qa_font_loader.dart';

/// The name on the map's card, in the letters it is shown in.
void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  test('a one-line title does not reserve two title lines', () {
    expect(
      MarkerOverlayCardMetrics.titleLinesFor('Short', isCompactWidth: false),
      1,
    );
    expect(
      MarkerOverlayCardMetrics.titleLinesFor(
        'A marker title that wraps',
        isCompactWidth: false,
      ),
      2,
    );
    expect(
      MarkerOverlayCardMetrics.titleLinesFor(
        'A considerably longer marker title that needs a third line',
        isCompactWidth: false,
      ),
      MarkerOverlayCardMetrics.headerTitleLines,
    );
  });

  // A 360 px phone has a card of 318, a 390 px phone one of 348; the board
  // holds to a text scale of 1.05.
  for (final (width, scale) in const [
    (318.0, 1.0),
    (348.0, 1.0),
    (318.0, 1.05),
    (348.0, 1.05),
  ]) {
    for (final name in const [
      'Lala',
      'Light over water',
      'Light over waters',
      'Vodnikov spomenik',
      'Hercules Fountain',
      'Spomenik Primožu Trubarju',
      'Fountain of the Three Carniolan Rivers',
    ]) {
      // Three lines are the most a name gets.
      if (width < 348 && name.length > 34) continue;
      testWidgets('"$name" is whole on a card of $width at $scale',
          (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final marker = ArtMarker(
          id: 'marker-1',
          name: name,
          description: 'A quiet piece by the river.',
          position: const LatLng(46.0569, 14.5058),
          type: ArtMarkerType.artwork,
          createdAt: DateTime.utc(2026, 7, 1),
          createdBy: 'tester',
        );
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: 600,
              child: KubusMarkerOverlayCard(
                marker: marker,
                baseColor: Colors.teal,
                displayTitle: name,
                canPresentExhibition: false,
                description: marker.description,
                onClose: () {},
                onPrimaryAction: () {},
                primaryActionLabel: 'View details',
                actions: const <MarkerOverlayActionSpec>[],
                stackCount: 1,
                stackIndex: 0,
                maxWidth: width,
                maxHeight: 600,
              ),
            ),
          ),
        ));
        await tester.pump();
        final title = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.text(name), matching: find.byType(RichText)));
        expect(title.didExceedMaxLines, isFalse);
        final lines =
            (title.size.height / scale / MarkerOverlayCardMetrics.titleHeight)
                .round();
        expect(
            MarkerOverlayCardMetrics.titleLinesFor(name,
                isCompactWidth: false, cardWidth: width, textScale: scale),
            lines,
            reason: 'no line is kept free either');
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in const [318.0, 348.0]) {
    testWidgets('every credited maker is named on a card of $width',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final marker = ArtMarker(
        id: 'marker-3',
        name: 'Colour fields',
        description: '',
        position: const LatLng(46.0569, 14.5058),
        type: ArtMarkerType.artwork,
        createdAt: DateTime.utc(2026, 7, 1),
        createdBy: 'tester',
      );
      final artwork = Artwork(
        id: 'work',
        title: 'Colour fields',
        artist: '',
        description: '',
        position: const LatLng(46.0569, 14.5058),
        rewards: 0,
        createdAt: DateTime.utc(2026, 7, 1),
        metadata: const <String, dynamic>{
          'artist_name_byline': ['Marija Zupančič Kovač', 'Janez Novak Hribar'],
        },
      );
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: 700,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: marker.name,
              canPresentExhibition: false,
              description: 'Eleven painters and one long wall.',
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'View details',
              actions: const <MarkerOverlayActionSpec>[],
              stackCount: 1,
              stackIndex: 0,
              maxWidth: width,
              maxHeight: 700,
            ),
          ),
        ),
      ));
      await tester.pump();
      final names = tester.renderObject<RenderParagraph>(find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              widget.text.toPlainText() ==
                  'Marija Zupančič Kovač, Janez Novak Hribar'));
      expect(names.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  // A work that names its maker only by account: the card measures the name
  // the account answers with, before and after it is known.
  for (final width in const [318.0, 348.0]) {
    for (final known in const [false, true]) {
      testWidgets(
          'the name of an account is whole on a card of $width, '
          '${known ? 'known' : 'still being read'}', (tester) async {
        SharedPreferences.setMockInitialValues(const <String, Object>{});
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const account = '4kR8vN2mQ7xT5pL9wY3sH6dF1gJ8cB2zA7eU5iM9nK4r';
        const name = 'Društvo za sodobno umetnost Marija Zupančič Kovač';
        final marker = ArtMarker(
          id: 'marker-4',
          name: 'Colour fields',
          description: '',
          position: const LatLng(46.0569, 14.5058),
          type: ArtMarkerType.artwork,
          createdAt: DateTime.utc(2026, 7, 1),
          createdBy: 'tester',
        );
        final artwork = Artwork(
          id: 'work',
          title: 'Colour fields',
          artist: known ? '' : name,
          description: '',
          position: const LatLng(46.0569, 14.5058),
          rewards: 0,
          createdAt: DateTime.utc(2026, 7, 1),
          metadata: const <String, dynamic>{
            'artists': [
              {'walletAddress': account},
            ],
          },
        );
        Widget card() => MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Material(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    height: 700,
                    child: KubusMarkerOverlayCard(
                      marker: marker,
                      artwork: artwork,
                      baseColor: Colors.teal,
                      displayTitle: marker.name,
                      canPresentExhibition: false,
                      description: 'Eleven painters and one long wall.',
                      onClose: () {},
                      onPrimaryAction: () {},
                      primaryActionLabel: 'View details',
                      actions: const <MarkerOverlayActionSpec>[],
                      stackCount: 1,
                      stackIndex: 0,
                      maxWidth: width,
                      maxHeight: 700,
                    ),
                  ),
                ),
              ),
            );
        void remember() => UserService.setUsersInCacheAuthoritative(const [
              User(
                id: account,
                name: name,
                username: 'drustvo',
                bio: '',
                followersCount: 0,
                followingCount: 0,
                postsCount: 0,
                isFollowing: false,
                isVerified: false,
                joinedDate: '',
              ),
            ]);
        await tester.runAsync(UserService.clearCache);
        if (known) remember();
        final measured = artworkCreatorNames(artwork);
        expect(measured, name);
        remember();
        await tester.pumpWidget(card());
        await tester.pump();
        await tester.pump();
        final line = tester.renderObject<RenderParagraph>(
            find.byWidgetPredicate((widget) =>
                widget is RichText && widget.text.toPlainText() == name));
        expect(line.didExceedMaxLines, isFalse);
        final byline = tester
            .widget<ArtworkCreatorByline>(find.byType(ArtworkCreatorByline));
        expect(byline.maxLines, greaterThan(1));
        expect(tester.getSize(find.byType(ArtworkCreatorByline)).height,
            greaterThanOrEqualTo(line.size.height));
        expect(tester.takeException(), isNull);
        await tester.runAsync(UserService.clearCache);
      });
    }
  }

  // Under the name: the place and the dates of an exhibition, the maker, the
  // place of a museum.
  for (final (width, locale) in const [
    (318.0, 'en'),
    (318.0, 'sl'),
    (348.0, 'en'),
    (348.0, 'sl'),
  ]) {
    testWidgets('place and dates are whole on a card of $width in $locale',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final marker = ArtMarker(
        id: 'marker-2',
        name: 'Colour fields',
        description: '',
        position: const LatLng(46.0569, 14.5058),
        type: ArtMarkerType.exhibition,
        createdAt: DateTime.utc(2026, 7, 1),
        createdBy: 'tester',
        metadata: const <String, dynamic>{
          'artistName': 'Marija Zupančič Kovač',
          'subjectType': 'exhibition',
          'subjectId': 'show',
        },
      );
      final exhibition = Exhibition(
        id: 'show',
        title: 'Colour fields',
        locationName: 'Cukrarna, Ljubljana',
        startsAt: DateTime.utc(2026, 12, 12, 9),
        endsAt: DateTime.utc(2027, 2, 14, 17),
      );
      final linked = resolveMarkerOverlayPresentation(
        marker: marker,
        locale: locale,
        exhibition: exhibition,
      ).linkedSubject.subtitle!;
      final parts = MarkerOverlayCardMetrics.headerParts(linked);
      expect(parts, hasLength(2));
      expect(parts.first, 'Cukrarna, Ljubljana');
      expect(parts.last, contains('2027'));
      const place = 'Prešernov trg 1, Ljubljana';
      await tester.pumpWidget(MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: 700,
            child: KubusMarkerOverlayCard(
              marker: marker,
              baseColor: Colors.teal,
              displayTitle: marker.name,
              canPresentExhibition: false,
              description: 'Eleven painters and one long wall.',
              linkedSubjectSubtitle: linked,
              placeText: place,
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'View details',
              actions: const <MarkerOverlayActionSpec>[],
              stackCount: 1,
              stackIndex: 0,
              maxWidth: width,
              maxHeight: 700,
            ),
          ),
        ),
      ));
      await tester.pump();
      for (final words in [
        ...parts,
        marker.artistName!,
        place,
        'Eleven painters and one long wall.',
      ]) {
        final paragraph = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.text(words), matching: find.byType(RichText)));
        expect(paragraph.didExceedMaxLines, isFalse, reason: words);
      }
      final preview = tester
          .state<ScrollableState>(find.descendant(
              of: find.byKey(const ValueKey<String>('marker_overlay_preview')),
              matching: find.byType(Scrollable)))
          .position;
      expect(preview.maxScrollExtent, 0,
          reason: 'the height was reserved for every line');
      expect(tester.takeException(), isNull);
    });
  }
}
