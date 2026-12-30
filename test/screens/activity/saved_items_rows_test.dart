import 'dart:async';

import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

final _savedAt = DateTime(2026, 12, 18, 14, 30);

/// Nine kinds, of which two have more on the server.
class _DesktopKinds extends _Kinds {
  _DesktopKinds() : super(SavedItemType.values);
  final List<SavedItemType> asked = [];
  @override
  bool get isInitialized => true;
  @override
  bool get syncFailed => false;
  @override
  List<SavedItemRecord> getSavedItems({SavedItemType? type}) => [
        for (final kind in SavedItemType.values)
          if (type == null || type == kind) ..._of(kind),
      ];
  @override
  bool hasMore(SavedItemType type) =>
      type == SavedItemType.artwork || type == SavedItemType.event;
  @override
  Future<bool> loadMore(SavedItemType type) async {
    asked.add(type);
    return true;
  }
}

class _Kinds extends SavedItemsProvider {
  _Kinds(this.types);
  final List<SavedItemType> types;
  List<SavedItemRecord> _of(SavedItemType type) => [
        if (types.contains(type))
          SavedItemRecord(
              type: type,
              id: '${type.name}-1',
              savedAt: _savedAt,
              title: '${type.name} record'),
      ];
  @override
  List<SavedItemRecord> get savedArtworkItems => _of(SavedItemType.artwork);
  @override
  int get savedArtworksCount => savedArtworkItems.length;
  @override
  List<SavedItemRecord> get savedEventItems => _of(SavedItemType.event);
  @override
  int get savedEventsCount => savedEventItems.length;
  @override
  List<SavedItemRecord> get savedCollectionItems =>
      _of(SavedItemType.collection);
  @override
  int get savedCollectionsCount => savedCollectionItems.length;
  @override
  List<SavedItemRecord> get savedExhibitionItems =>
      _of(SavedItemType.exhibition);
  @override
  int get savedExhibitionsCount => savedExhibitionItems.length;
  @override
  List<SavedItemRecord> get savedPostItems => _of(SavedItemType.communityPost);
  @override
  int get savedPostsCount => savedPostItems.length;
  @override
  List<SavedItemRecord> get savedArtistItems => _of(SavedItemType.artist);
  @override
  int get savedArtistsCount => savedArtistItems.length;
  @override
  List<SavedItemRecord> get savedInstitutionItems =>
      _of(SavedItemType.institution);
  @override
  int get savedInstitutionsCount => savedInstitutionItems.length;
  @override
  List<SavedItemRecord> get savedGroupItems => _of(SavedItemType.group);
  @override
  int get savedGroupsCount => savedGroupItems.length;
  @override
  List<SavedItemRecord> get savedMarkerItems => _of(SavedItemType.marker);
  @override
  int get savedMarkersCount => savedMarkerItems.length;
  @override
  int get totalSavedCount => types.length;
  @override
  DateTime? get mostRecentSave => _savedAt;
}

class _PosterlessFilmPost extends _Kinds {
  _PosterlessFilmPost() : super([SavedItemType.communityPost]);

  @override
  List<SavedItemRecord> get savedPostItems => [
        SavedItemRecord(
          type: SavedItemType.communityPost,
          id: 'film-post',
          savedAt: _savedAt,
          title: 'Short film',
          imageUrl: 'https://example.test/clip.mp4',
        ),
      ];
}

enum _Lookup { pending, gone, broken, found }

class _Events extends EventsProvider {
  _Events(this.lookup, {this.until});
  final _Lookup lookup;
  final DateTime? until;
  KubusEvent? _record;
  @override
  KubusEvent? eventById(String id) => _record;
  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async {
    switch (lookup) {
      case _Lookup.pending:
        return Completer<KubusEvent?>().future;
      // Gone is only what the server answered 404 or 410 (review 1).
      case _Lookup.gone:
        throw Exception('Request failed: 404');
      case _Lookup.broken:
        throw Exception('Request failed: 503');
      case _Lookup.found:
        _record = until == null
            ? KubusEvent(id: id, title: 'Evening walk')
            : KubusEvent(
                id: id,
                title: 'Evening walk',
                startsAt: DateTime(2026, 12, 19, 18),
                endsAt: until);
        notifyListeners();
        return _record;
    }
  }
}

class _Shows extends ExhibitionsProvider {
  _Shows(this.until);

  final DateTime until;

  Exhibition? _record;

  @override
  Exhibition? exhibitionById(String id) => _record;

  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) async {
    _record = Exhibition(
      id: id,
      title: 'Opening rooms',
      startsAt: DateTime(2026, 12, 19, 18),
      endsAt: until,
    );
    notifyListeners();
    return _record;
  }
}

Future<void> _pump(WidgetTester tester, List<SavedItemType> types,
    {String lang = 'en',
    Size size = const Size(390, 2400),
    double scale = 1,
    _Lookup lookup = _Lookup.pending,
    DateTime? until,
    DateTime? exhibitionUntil}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(tester,
      child: const SavedItemsScreen(),
      size: size,
      locale: Locale(lang),
      textScale: scale,
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => _Kinds(types)),
        ChangeNotifierProvider<EventsProvider>(
            create: (_) => _Events(lookup, until: until)),
        ChangeNotifierProvider<ExhibitionsProvider>(
            create: (_) =>
                _Shows(exhibitionUntil ?? DateTime(2026, 12, 19, 20))),
      ]);
  FlutterError.onError = previous;
  await tester.pump(const Duration(seconds: 1));
  expect(errors, isEmpty);
}

void main() {
  const headings = {
    'en': [
      'Artworks',
      'Events',
      'Collections',
      'Exhibitions',
      'Posts',
      'Artists',
      'Institutions',
      'Groups',
      'Markers'
    ],
    'sl': [
      'Umetnine',
      'Dogodki',
      'Zbirke',
      'Razstave',
      'Objave',
      'Umetniki',
      'Institucije',
      'Skupine',
      'Označevalci'
    ],
  };
  for (final entry in headings.entries) {
    testWidgets('every heading is only the kind (${entry.key})',
        (tester) async {
      await _pump(tester, SavedItemType.values,
          lang: entry.key, size: const Size(390, 6000));
      for (final heading in entry.value) {
        expect(find.text(heading), findsOneWidget, reason: heading);
      }
      expect(find.textContaining('Shranjeni'), findsNothing);
      expect(find.textContaining('Shranjene'), findsNothing);
      expect(find.textContaining('Saved artworks'), findsNothing);
    });
  }

  testWidgets('a saved posterless post uses the film glyph, not its video URL',
      (tester) async {
    final provider = _PosterlessFilmPost();
    addTearDown(provider.dispose);
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(390, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.video,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((widget) {
        if (widget is! Image) return false;
        final image = widget.image;
        return image is NetworkImage && image.url.endsWith('.mp4');
      }),
      findsNothing,
    );
  });

  testWidgets('the desktop wall has one Load more for every kind',
      (tester) async {
    final provider = _DesktopKinds();
    addTearDown(provider.dispose);
    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(1440, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previousOnError;
    expect(find.text('All 9'), findsOneWidget);
    final more = find.text('Load more');
    expect(more, findsOneWidget);
    expect(find.textContaining('Load more '), findsNothing);
    await tester.ensureVisible(more);
    await tester.pump();
    await tester.tap(more);
    await tester.pump();
    expect(provider.asked, [SavedItemType.artwork, SavedItemType.event]);
  });

  testWidgets('populated saved items scroll once from both wide margins',
      (tester) async {
    final provider = _DesktopKinds();
    addTearDown(provider.dispose);
    await pumpProductSurface(
      tester,
      child: DesktopShellFrame(
        child: DesktopSubScreen(
          title: 'Saved',
          child: const SavedItemsScreen(embedded: true),
        ),
      ),
      size: const Size(2560, 800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('All 9'), findsOneWidget);
    final savedPage = find.byType(SavedItemsScreen);
    final list = find.descendant(
      of: savedPage,
      matching: find.byType(ListView),
    );
    expect(list, findsOneWidget);
    final scrollable = find.descendant(
      of: list,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable.first).position;
    expect(position.maxScrollExtent, greaterThan(0));

    for (final x in [4.0, 2556.0]) {
      final before = position.pixels;
      await tester.sendEventToBinding(PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: Offset(x, 400),
        scrollDelta: const Offset(0, 180),
      ));
      await tester.pump();
      expect(position.pixels - before, 180,
          reason: 'edge x=$x applies one wheel step');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('a saved work names its kind in words, never the raw key',
      (tester) async {
    final provider = _DesktopKinds();
    final artworks = ArtworkProvider()
      ..addOrUpdateArtwork(Artwork(
        id: 'artwork-1',
        title: 'Robba Fountain',
        artist: 'Francesco Robba',
        description: '',
        position: const LatLng(46.05, 14.5),
        rewards: 0,
        createdAt: DateTime(2026),
        category: 'public_art',
      ));
    addTearDown(provider.dispose);
    addTearDown(artworks.dispose);
    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(1440, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
        ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
      ],
    );
    FlutterError.onError = previousOnError;
    expect(find.text('Robba Fountain'), findsOneWidget);
    expect(find.text('Artwork'), findsOneWidget);
    expect(find.textContaining('public_art'), findsNothing);
  });

  testWidgets('a saved place without a photograph shows its own drawing',
      (tester) async {
    final provider = _DesktopKinds();
    addTearDown(provider.dispose);
    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(1440, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previousOnError;
    final drawing = find.byWidgetPredicate((widget) =>
        widget is AvatarWidget &&
        widget.isInstitution == true &&
        widget.subjectId == 'institution-1');
    expect(drawing, findsOneWidget);
    expect(
        find.byWidgetPredicate((widget) =>
            widget is KubusIcon && widget.glyph == KubusGlyph.institution),
        findsNothing);
  });

  testWidgets('dates carry no clock time', (tester) async {
    await _pump(tester, [SavedItemType.artist]);
    expect(find.textContaining('Saved 18 Dec 2026'), findsOneWidget);
    expect(find.textContaining('2:30'), findsNothing);
    expect(find.textContaining('14:30'), findsNothing);
  });

  testWidgets('at 320 and 2x text the words stand under the picture',
      (tester) async {
    await _pump(tester, [SavedItemType.artist],
        size: const Size(320, 2400), scale: 2);
    final title = tester.getRect(find.text('artist record'));
    final remove = tester.getRect(find.byTooltip('Remove'));
    final heading = tester.getRect(find.text('Artists'));
    expect(find.byType(KubusSearchResultRow), findsNothing);
    expect(title.left, heading.left);
    expect(title.top, greaterThanOrEqualTo(remove.bottom));
    expect(title.width, greaterThan(200));
  });

  testWidgets('a saved event is loaded by id', (tester) async {
    await _pump(tester, [SavedItemType.event], lookup: _Lookup.found);
    expect(find.text('Evening walk'), findsOneWidget);
    expect(find.text('No longer available.'), findsNothing);
  });

  for (final (until, days) in [
    (DateTime(2026, 12, 19, 20), '19 Dec 2026'),
    (DateTime(2026, 12, 21, 20), '19 Dec 2026 \u2192 21 Dec 2026'),
  ]) {
    for (final type in [SavedItemType.event, SavedItemType.exhibition]) {
      testWidgets('a saved ${type.name} names its days once ($days)',
          (tester) async {
        await _pump(tester, [type],
            lookup: _Lookup.found, until: until, exhibitionUntil: until);
        expect(find.text(days), findsOneWidget);
        expect(find.textContaining('19 Dec 2026'), findsOneWidget);
      });
    }
  }

  testWidgets('a saved event says it is loading, quietly', (tester) async {
    await _pump(tester, [SavedItemType.event]);
    expect(find.text('event record'), findsOneWidget);
    expect(find.text('Loading'), findsOneWidget);
    expect(find.textContaining('details'), findsNothing);
  });

  for (final (lang, words) in [
    ('en', 'No longer available.'),
    ('sl', 'Ni več na voljo.')
  ]) {
    testWidgets('a saved event that is gone says so ($lang)', (tester) async {
      await _pump(tester, [SavedItemType.event],
          lang: lang, lookup: _Lookup.gone);
      expect(find.text(words), findsOneWidget);
      expect(
          find.byTooltip(lang == 'en' ? 'Remove' : 'Odstrani'), findsOneWidget);
    });
  }

  testWidgets('a lookup that failed is not called gone', (tester) async {
    await _pump(tester, [SavedItemType.event], lookup: _Lookup.broken);
    // Lead's repair 3: the row keeps title and date; one line above the list.
    expect(find.text('Not available'), findsNothing);
    expect(find.text('No longer available.'), findsNothing);
    expect(find.text('event record'), findsOneWidget);
    expect(find.textContaining('Saved 18 Dec 2026'), findsWidgets);
    final line = find.text('This did not load.');
    expect(line, findsOneWidget);
    expect(tester.getTopLeft(line).dy,
        lessThan(tester.getTopLeft(find.text('Events')).dy));
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(seconds: 1));
    expect(line, findsOneWidget);
  });

  testWidgets('a saved thing shows the bookmark in the active blue',
      (tester) async {
    await _pump(tester, [SavedItemType.artist]);
    final icon = find.descendant(
        of: find.byTooltip('Remove'), matching: find.byType(KubusIcon));
    expect(tester.widget<KubusIcon>(icon).color,
        KubusFamilyColors.of(tester.element(icon)).active);
  });

  testWidgets('the end of the list scrolls 34 px clear of the island',
      (tester) async {
    await _pump(tester, SavedItemType.values, size: const Size(390, 844));
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
      await tester.pump(const Duration(seconds: 1));
    }
    // The last heading is the markers'; its one row ends the list.
    final last = tester.getRect(find.byTooltip('Remove').last).bottom;
    final words =
        tester.getRect(find.textContaining('Saved 18 Dec').last).bottom;
    final island = tester.getRect(find.byType(KubusPhoneIsland));
    final plate = island.bottom -
        KubusIslandMetrics.bottomGap(
            tester.element(find.byType(KubusPhoneIsland))) -
        KubusIslandMetrics.thickness;
    expect(plate - (words > last ? words : last), greaterThanOrEqualTo(34));
  });

  testWidgets('a post without a snapshot line never stays loading',
      (tester) async {
    await _pump(tester, [SavedItemType.communityPost]);
    expect(find.textContaining('Loading'), findsNothing);
  });
}
