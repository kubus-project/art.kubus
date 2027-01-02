import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

final _savedAt = DateTime(2026, 12, 18, 14, 30);

/// Nine kinds, of which two have more on the server.
class _DesktopKinds extends _Kinds {
  _DesktopKinds([super.types = SavedItemType.values]);
  final List<SavedItemType> asked = [];
  final Set<SavedItemType> failNextLoad = <SavedItemType>{};
  final Set<SavedItemType> failedLoads = <SavedItemType>{};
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
    if (failNextLoad.remove(type)) {
      failedLoads.add(type);
      notifyListeners();
      return false;
    }
    failedLoads.remove(type);
    notifyListeners();
    return true;
  }

  @override
  bool loadMoreFailed(SavedItemType type) => failedLoads.contains(type);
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

class _OneSavedPost extends SavedItemsProvider {
  _OneSavedPost(this.record);

  final SavedItemRecord record;

  @override
  bool get isInitialized => true;
  @override
  bool get syncFailed => false;
  @override
  int get totalSavedCount => 1;
  @override
  List<SavedItemRecord> get savedPostItems => [record];
  @override
  int get savedPostsCount => 1;
  @override
  List<SavedItemRecord> getSavedItems({SavedItemType? type}) =>
      type == null || type == SavedItemType.communityPost ? [record] : [];
  @override
  bool hasMore(SavedItemType type) => false;
  @override
  Future<void> reloadFromDisk() async {}
}

class _MultiSavedItems extends SavedItemsProvider {
  _MultiSavedItems(
    this._records, {
    this.visibleAccount,
  });

  final List<SavedItemRecord> _records;
  final String? visibleAccount;
  final List<(SavedItemType, String)> removed = <(SavedItemType, String)>[];

  List<SavedItemRecord> get _visibleRecords =>
      visibleAccount == null || AccountIdentity.accountKey == visibleAccount
          ? _records
          : const <SavedItemRecord>[];

  List<SavedItemRecord> _of(SavedItemType type) => _visibleRecords
      .where((record) => record.type == type)
      .toList(growable: false);

  @override
  bool get isInitialized => true;
  @override
  bool get syncFailed => false;
  @override
  int get totalSavedCount => _visibleRecords.length;
  @override
  DateTime? get mostRecentSave => _visibleRecords.isEmpty
      ? null
      : _visibleRecords.map((record) => record.savedAt).reduce(
            (left, right) => left.isAfter(right) ? left : right,
          );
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
  List<SavedItemRecord> getSavedItems({SavedItemType? type}) =>
      type == null ? List<SavedItemRecord>.of(_visibleRecords) : _of(type);
  @override
  bool hasMore(SavedItemType type) => false;
  @override
  Future<void> reloadFromDisk() async {}
  @override
  Future<void> removeItem(SavedItemType type, String id) async {
    removed.add((type, id));
    _records.removeWhere((record) => record.type == type && record.id == id);
    notifyListeners();
  }

  void notifyIdentityChanged() => notifyListeners();
}

const _postAuthorId = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';

SavedItemRecord _postRecord({String? title, String? imageUrl}) =>
    SavedItemRecord(
      type: SavedItemType.communityPost,
      id: 'post-1',
      savedAt: _savedAt,
      title: title,
      imageUrl: imageUrl,
    );

Map<String, Object?> _postPayload({
  String id = 'post-1',
  String content = 'Saved post text',
  String authorName = 'Post Author',
  String authorId = _postAuthorId,
  String postType = 'post',
  List<String> mediaUrls = const <String>[],
  String? imageUrl,
  Map<String, Object?>? artwork,
  Map<String, Object?>? location,
  Map<String, Object?>? originalPost,
}) =>
    <String, Object?>{
      'id': id,
      'content': content,
      'postType': postType,
      if (originalPost != null) 'originalPost': originalPost,
      'createdAt': '2026-12-19T10:00:00.000Z',
      'userId': authorId,
      'imageUrl': imageUrl,
      'mediaUrls': mediaUrls,
      'location': location,
      'artwork': artwork,
      'author': <String, Object?>{
        'userId': authorId,
        'walletAddress': null,
        'displayName': authorName,
        'username': 'post_author',
        'avatarUrl': null,
        'roles': <String, bool>{'artist': false, 'institution': false},
      },
      'stats': <String, int>{
        'likes': 0,
        'comments': 0,
        'shares': 0,
        'views': 0,
      },
    };

http.Response _postResponse(Map<String, Object?> post) => http.Response(
      jsonEncode(<String, Object?>{'data': post}),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

void _usePostApi(Future<http.Response> Function(http.Request) readPost) {
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.url.path == '/api/blocks') {
      return http.Response('{"data":[],"hasMore":false}', 200);
    }
    return readPost(request);
  }));
}

enum _Lookup { pending, gone, broken, found }

class _WallEvents extends EventsProvider {
  _WallEvents(this.records);

  final Map<String, KubusEvent> records;

  @override
  KubusEvent? eventById(String id) => records[id];

  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async =>
      records[id];
}

class _WallExhibitions extends ExhibitionsProvider {
  _WallExhibitions(this.records);

  final Map<String, Exhibition> records;

  @override
  Exhibition? exhibitionById(String id) => records[id];

  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) async =>
      records[id];
}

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

/// The address of a picture, sized for its place or not.
String? _addressOf(ImageProvider<Object> image) => switch (image) {
      NetworkImage(:final url) => url,
      ResizeImage(:final imageProvider) => _addressOf(imageProvider),
      _ => null,
    };

/// The page by itself. The harness leaves `FlutterError.onError` replaced, and
/// then the next failure stops the whole file.
Future<List<String>> _page(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  List<SingleChildWidget> extraProviders = const <SingleChildWidget>[],
}) async {
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: const SavedItemsScreen(),
    size: size,
    locale: locale,
    textScale: textScale,
    brightness: brightness,
    extraProviders: extraProviders,
  );
  FlutterError.onError = previous;
  return errors;
}

void main() {
  setUp(() {
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(
        MockClient((_) async => http.Response('not found', 404)));
    BlockListService().setReadAccountSetOverrideForTesting(
      (_) async => <String>{},
    );
  });

  tearDown(() {
    AccountIdentity.resetForTesting();
    BlockListService().setReadAccountSetOverrideForTesting(null);
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(http.Client());
  });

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
    _usePostApi((request) async {
      expect(request.url.path, '/api/community/posts/film-post');
      return _postResponse(_postPayload(
        id: 'film-post',
        content: 'A short film',
        mediaUrls: const <String>['https://example.test/clip.mp4'],
      ));
    });
    final provider = _PosterlessFilmPost();
    addTearDown(provider.dispose);
    await _page(
      tester,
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

  testWidgets('Saved dates keep each event and exhibition place day',
      (tester) async {
    final event = KubusEvent.fromJson(const {
      'id': 'venue-event',
      'title': 'Ljubljana late event',
      'startsAt': '2027-05-01T22:30:00.000Z',
      'timeZone': 'Europe/Ljubljana',
    });
    final dateOnlyEvent = KubusEvent.fromJson(const {
      'id': 'date-only-event',
      'title': 'Date only event',
      'startsAt': '2027-05-01',
    });
    final exhibition = Exhibition.fromJson(const {
      'id': 'zoned-exhibition',
      'title': 'Zoned exhibition',
      'startsAt': '2027-05-01',
      'startPrecision': 'date',
      'endsAt': '2027-06-01T02:00:00.000Z',
      'endTimeZone': 'America/New_York',
    });
    final startOnlyExhibition = Exhibition.fromJson(const {
      'id': 'start-only-exhibition',
      'title': 'Start only exhibition',
      'startsAt': '2027-05-01T22:30:00.000Z',
      'timeZone': 'Europe/Ljubljana',
    });
    expect(event.startWall, DateTime.utc(2027, 5, 2, 0, 30));
    expect(dateOnlyEvent.startWall, DateTime.utc(2027, 5, 1));
    expect(exhibition.startWall, DateTime.utc(2027, 5, 1));
    expect(exhibition.endWall, DateTime.utc(2027, 5, 31, 22));
    expect(startOnlyExhibition.startWall, DateTime.utc(2027, 5, 2, 0, 30));

    final records = <SavedItemRecord>[
      SavedItemRecord(
        type: SavedItemType.event,
        id: event.id,
        savedAt: _savedAt,
      ),
      SavedItemRecord(
        type: SavedItemType.event,
        id: dateOnlyEvent.id,
        savedAt: _savedAt,
      ),
      SavedItemRecord(
        type: SavedItemType.exhibition,
        id: exhibition.id,
        savedAt: _savedAt,
      ),
      SavedItemRecord(
        type: SavedItemType.exhibition,
        id: startOnlyExhibition.id,
        savedAt: _savedAt,
      ),
    ];
    for (final size in const [Size(390, 1600), Size(1440, 1600)]) {
      final saved = _MultiSavedItems(List.of(records));
      final events =
          _WallEvents({event.id: event, dateOnlyEvent.id: dateOnlyEvent});
      final exhibitions = _WallExhibitions({
        exhibition.id: exhibition,
        startOnlyExhibition.id: startOnlyExhibition,
      });
      addTearDown(saved.dispose);
      addTearDown(events.dispose);
      addTearDown(exhibitions.dispose);
      await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
          ChangeNotifierProvider<EventsProvider>.value(value: events),
          ChangeNotifierProvider<ExhibitionsProvider>.value(value: exhibitions),
        ],
      );

      final eventDay = KubusDateFormat.dMMMM('en').format(event.startWall!);
      final dateOnly =
          KubusDateFormat.dMMMM('en').format(dateOnlyEvent.startWall!);
      final exhibitionEnd =
          KubusDateFormat.dayMonth(exhibition.endWall!, locale: 'en');
      expect(find.textContaining(eventDay), findsWidgets, reason: '$size');
      expect(find.textContaining(dateOnly), findsWidgets, reason: '$size');
      expect(find.textContaining(exhibitionEnd), findsOneWidget,
          reason: '$size');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('collections and posts have counted tabs and filter the wall',
      (tester) async {
    var postReads = 0;
    _usePostApi((request) async {
      if (request.url.path.startsWith('/api/community/posts/')) {
        postReads++;
        return _postResponse(_postPayload(
          id: request.url.path.split('/').last,
        ));
      }
      return http.Response('unexpected', 404);
    });
    final provider = _DesktopKinds();
    addTearDown(provider.dispose);
    final errors = await _page(
      tester,
      size: const Size(1440, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Collections 1'), findsOneWidget);
    expect(find.text('Posts 1'), findsOneWidget);
    expect(postReads, 1, reason: 'one id is read once on this page');

    await tester.tap(find.text('Collections 1'));
    await tester.pump();
    expect(find.text('collection record'), findsOneWidget);
    expect(find.text('Saved post text'), findsNothing);

    await tester.tap(find.text('Posts 1'));
    await tester.pump();
    expect(find.text('Saved post text'), findsOneWidget);
    expect(find.text('Post Author'), findsOneWidget);
    expect(find.textContaining('Post · 19 Dec 2026'), findsOneWidget);
  });

  testWidgets('a read post picture fills its desktop preview and names author',
      (tester) async {
    const picture = 'https://example.test/post-picture.jpg';
    _usePostApi((request) async => _postResponse(_postPayload(
          content: 'Picture post text',
          mediaUrls: const <String>[picture],
        )));
    final errors = await _page(
      tester,
      size: const Size(1440, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(
          value: _OneSavedPost(_postRecord()),
        ),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Picture post text'), findsOneWidget);
    expect(find.textContaining('Post · Post Author'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
          (widget) => widget is Image && _addressOf(widget.image) == picture),
      findsOneWidget,
    );
  });

  testWidgets('the picture of a saved thing opens it, like its words',
      (tester) async {
    final errors = await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => _DesktopKinds()),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    final pictures = find.ancestor(
        of: find.byType(HomePhoto), matching: find.byType(KubusPressable));
    expect(pictures, findsWidgets);
    final all =
        tester.widgetList<KubusPressable>(find.byType(KubusPressable)).toList();
    for (final picture in tester.widgetList<KubusPressable>(pictures)) {
      final words = all.where((other) =>
          !identical(other, picture) && other.label == picture.label);
      expect(words, hasLength(1), reason: picture.label);
      expect(words.single.onPressed, same(picture.onPressed),
          reason: picture.label);
    }
  });

  testWidgets('a phone post row uses its picture, text and author line',
      (tester) async {
    const picture = 'https://example.test/phone-post.jpg';
    _usePostApi((request) async => _postResponse(_postPayload(
          content: 'Phone post text',
          authorName: 'Phone Author',
          mediaUrls: const <String>[picture],
        )));
    final provider = _OneSavedPost(_postRecord());
    addTearDown(provider.dispose);
    final errors = await _page(
      tester,
      size: const Size(390, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Phone post text'), findsOneWidget);
    expect(find.textContaining('Post · Phone Author'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
          (widget) => widget is Image && _addressOf(widget.image) == picture),
      findsOneWidget,
    );
  });

  testWidgets('Saved shared posts keep linked title, author and sharer apart',
      (tester) async {
    const picture = 'https://example.test/shared-picture.jpg';
    Map<String, Object?> source({
      required String id,
      required String title,
      String content = '',
      List<String> mediaUrls = const <String>[],
    }) =>
        _postPayload(
          id: id,
          content: content,
          authorName: 'Ana Novak',
          authorId: 'ana-author',
          artwork: <String, Object?>{'id': 'art-$id', 'title': title},
          mediaUrls: mediaUrls,
        );
    final posts = <String, Map<String, Object?>>{
      'share-blue': _postPayload(
        id: 'share-blue',
        content: '',
        authorName: 'Roko',
        authorId: 'roko-sharer',
        postType: 'repost',
        originalPost: source(id: 'source-blue', title: 'Blue Room'),
      ),
      'share-red': _postPayload(
        id: 'share-red',
        content: '',
        authorName: 'Roko',
        authorId: 'roko-sharer',
        postType: 'repost',
        originalPost: source(id: 'source-red', title: 'Red Courtyard'),
      ),
      'share-photo': _postPayload(
        id: 'share-photo',
        content: '',
        authorName: 'Roko',
        authorId: 'roko-sharer',
        postType: 'repost',
        originalPost: source(
          id: 'source-photo',
          title: 'Glass Stair',
          content: 'Steps across the glass stair',
          mediaUrls: const <String>[picture],
        ),
      ),
      'unknown-author': _postPayload(
        id: 'unknown-author',
        content: '',
        authorName: 'Unknown author',
      ),
    };
    _usePostApi((request) async {
      if (request.url.path.startsWith('/api/community/posts/')) {
        final id = request.url.path.split('/').last;
        if (request.url.path == '/api/community/posts/$id') {
          final payload = posts[id];
          if (payload != null) return _postResponse(payload);
        }
      }
      return http.Response('not found', 404);
    });
    final records = <SavedItemRecord>[
      for (final id in posts.keys)
        SavedItemRecord(
          type: SavedItemType.communityPost,
          id: id,
          savedAt: _savedAt,
        ),
    ];

    for (final size in const [Size(390, 1800), Size(1440, 1800)]) {
      final saved = _MultiSavedItems(List.of(records));
      addTearDown(saved.dispose);
      final errors = await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Blue Room'), findsWidgets, reason: '$size');
      expect(find.text('Red Courtyard'), findsWidgets, reason: '$size');
      expect(find.text('Steps across the glass stair'), findsWidgets,
          reason: '$size');
      expect(find.text('by Ana Novak · Shared by Roko'), findsNWidgets(3),
          reason: '$size');
      expect(find.textContaining('Unknown author'), findsNothing,
          reason: '$size');
      expect(
        find.byWidgetPredicate(
            (widget) => widget is Image && _addressOf(widget.image) == picture),
        findsOneWidget,
        reason: '$size',
      );

      await tester.tap(find.text('Blue Room').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final detail = find.byType(PostDetailScreen);
      expect(detail, findsOneWidget, reason: '$size');
      expect(
        tester.widget<PostDetailScreen>(detail).postId,
        'share-blue',
        reason: '$size opens the saved share rather than its source post',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a text post uses its text tile, author and post day',
      (tester) async {
    const postText =
        'kubus stays styled\nA second line with @mention and emoji ✨';
    _usePostApi((request) async => _postResponse(_postPayload(
          content: postText,
          authorName: 'Ana Kovač',
        )));
    final errors = await _page(
      tester,
      size: const Size(1440, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(
          value: _OneSavedPost(_postRecord()),
        ),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));

    final preview =
        find.byKey(const ValueKey<String>('saved-post-text-preview'));
    expect(preview, findsOneWidget);
    expect(
      find.descendant(of: preview, matching: find.byType(KubusFamilyBrandText)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: preview,
        matching: find.byWidgetPredicate((widget) =>
            widget is KubusIcon && widget.glyph == KubusGlyph.community),
      ),
      findsNothing,
    );
    expect(find.text('Ana Kovač'), findsOneWidget);
    expect(find.textContaining('Post · 19 Dec 2026'), findsOneWidget);
    // The words in the picture's place are spoken too, in the one stop.
    expect(
      tester
          .widgetList<KubusPressable>(find.byWidgetPredicate(
              (w) => w is KubusPressable && w.label.startsWith('Ana Kovač')))
          .every((w) =>
              w.label.contains('kubus stays styled') &&
              w.label.contains('19 Dec 2026')),
      isTrue,
    );
  });

  testWidgets('a saved post with no readable answer hides saved preview data',
      (tester) async {
    _usePostApi((request) async => http.Response('missing', 404));
    final errors = await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(
          value: _OneSavedPost(_postRecord(
            title: 'Private saved text',
            imageUrl: 'https://example.test/private.jpg',
          )),
        ),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Private saved text'), findsNothing);
    expect(find.text('Saved post text'), findsNothing);
    expect(find.text('No longer available.'), findsOneWidget);
    expect(
      find.byWidgetPredicate((widget) =>
          widget is Image &&
          (_addressOf(widget.image)?.endsWith('private.jpg') ?? false)),
      findsNothing,
    );
  });

  testWidgets('a failed post read is counted and Retry reads it again',
      (tester) async {
    var postReads = 0;
    var offline = true;
    _usePostApi((request) async {
      if (request.url.path != '/api/community/posts/post-1') {
        return http.Response('unexpected', 404);
      }
      postReads++;
      if (offline) return http.Response('offline', 503);
      return _postResponse(_postPayload(content: 'Loaded after retry'));
    });
    final errors = await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(
          value: _OneSavedPost(_postRecord()),
        ),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Loaded after retry'), findsNothing);

    offline = false;
    final before = postReads;
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(seconds: 1));

    expect(postReads, before + 1);
    expect(find.text('Loaded after retry'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
  });

  testWidgets('post reads do not pass from one account to another',
      (tester) async {
    AccountIdentity.setAccountKey('saved-account-a');
    var postReads = 0;
    final secondRead = Completer<http.Response>();
    _usePostApi((request) {
      if (request.url.path != '/api/community/posts/post-1') {
        return Future<http.Response>.value(
          http.Response('{"data":[],"hasMore":false}', 200),
        );
      }
      postReads++;
      if (postReads == 1) {
        return Future<http.Response>.value(
          _postResponse(_postPayload(content: 'Account A post')),
        );
      }
      return secondRead.future;
    });
    final provider = _OneSavedPost(_postRecord());
    addTearDown(provider.dispose);
    final errors = await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(
          value: provider,
        )
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Account A post'), findsOneWidget);

    AccountIdentity.setAccountKey('saved-account-b');
    AccountIdentity.notifyListenersChanged();
    provider.notifyListeners();
    await tester.pump();
    await tester.pump();
    expect(find.text('Account A post'), findsNothing);
    expect(postReads, 2);

    secondRead.complete(_postResponse(
      _postPayload(content: 'Account B post', authorName: 'B Author'),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Account B post'), findsOneWidget);
    expect(find.text('Account A post'), findsNothing);
  });

  testWidgets('N412 stale exceptions cannot remove another account records',
      (tester) async {
    AccountIdentity.setAccountKey('saved-account-a');
    final oldReplies = <String, Completer<http.Response>>{
      '/api/community/posts/post-1': Completer<http.Response>(),
      '/api/profiles/artist-1': Completer<http.Response>(),
      '/api/art-markers/marker-1': Completer<http.Response>(),
    };
    final reads = <String, int>{};
    _usePostApi((request) {
      final path = request.url.path;
      final count = reads.update(path, (value) => value + 1, ifAbsent: () => 1);
      if (count == 1) return oldReplies[path]!.future;
      return switch (path) {
        '/api/community/posts/post-1' => Future<http.Response>.value(
            _postResponse(_postPayload(
              id: 'post-1',
              content: 'Account B post',
              authorName: 'B Author',
            )),
          ),
        '/api/profiles/artist-1' => Future<http.Response>.value(
            http.Response(
              jsonEncode(<String, Object?>{
                'success': true,
                'data': <String, Object?>{
                  'id': 'artist-1',
                  'profileId': 'artist-1',
                  'userId': 'account-b-artist',
                  'username': 'bartist',
                  'displayName': 'B Artist',
                },
              }),
              200,
            ),
          ),
        '/api/art-markers/marker-1' => Future<http.Response>.value(
            http.Response(
              jsonEncode(<String, Object?>{
                'success': true,
                'data': <String, Object?>{
                  'id': 'marker-1',
                  'name': 'B Place',
                  'type': 'artwork',
                  'latitude': 46.05,
                  'longitude': 14.5,
                  'isPublic': true,
                  'isActive': true,
                },
              }),
              200,
            ),
          ),
        _ => Future<http.Response>.value(http.Response('missing', 404)),
      };
    });
    final provider = _MultiSavedItems(<SavedItemRecord>[
      _postRecord(),
      SavedItemRecord(
        type: SavedItemType.artist,
        id: 'artist-1',
        savedAt: _savedAt,
      ),
      SavedItemRecord(
        type: SavedItemType.marker,
        id: 'marker-1',
        savedAt: _savedAt,
      ),
    ]);
    addTearDown(provider.dispose);
    final errors = await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));

    expect(reads.values, everyElement(1), reason: 'N412 A reads are held');
    AccountIdentity.setAccountKey('saved-account-b');
    AccountIdentity.notifyListenersChanged();
    provider.notifyIdentityChanged();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Account B post'), findsOneWidget, reason: 'N412');
    expect(find.text('B Artist'), findsOneWidget, reason: 'N412');
    expect(find.text('B Place'), findsOneWidget, reason: 'N412');

    for (final reply in oldReplies.values) {
      reply.completeError(StateError('account A read failed'));
    }
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Account B post'), findsOneWidget, reason: 'N412');
    expect(find.text('B Artist'), findsOneWidget, reason: 'N412');
    expect(find.text('B Place'), findsOneWidget, reason: 'N412');
    expect(find.text('No longer available.'), findsNothing, reason: 'N412');
    expect(find.text('This did not load.'), findsNothing, reason: 'N412');
  });

  testWidgets('a blocked post is unavailable without showing its text or image',
      (tester) async {
    AccountIdentity.setAccountKey('saved-account-a');
    BlockListService().setReadAccountSetOverrideForTesting(
      (_) async => <String>{_postAuthorId},
    );
    const picture = 'https://example.test/blocked.jpg';
    _usePostApi((request) async => _postResponse(_postPayload(
          content: 'Blocked post must stay hidden',
          mediaUrls: const <String>[picture],
        )));
    final errors = await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(
          value: _OneSavedPost(_postRecord()),
        ),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Blocked post must stay hidden'), findsNothing);
    expect(find.text('No longer available.'), findsNothing, reason: 'N412');
    expect(
      find.byWidgetPredicate(
          (widget) => widget is Image && _addressOf(widget.image) == picture),
      findsNothing,
    );
  });

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    testWidgets('a blocked original stays out of a saved repost on $layout',
        (tester) async {
      AccountIdentity.setAccountKey('saved-account-a');
      final blocks = BlockListService();
      var blocked = <String>{_postAuthorId};
      blocks.setReadAccountSetOverrideForTesting((_) async => blocked);
      addTearDown(() => blocks.setReadAccountSetOverrideForTesting(null));
      const sourceWords = 'Y wrote these words before the repost';
      const picture = 'https://example.test/blocked-repost-source.jpg';
      _usePostApi((request) async => _postResponse(_postPayload(
            content: '',
            authorId: 'reposter-x',
            authorName: 'X',
            postType: 'repost',
            originalPost: _postPayload(
              id: 'source-by-y',
              content: sourceWords,
              authorId: _postAuthorId,
              authorName: 'Y',
              mediaUrls: const <String>[picture],
            ),
          )));
      final saved = _MultiSavedItems(<SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.communityPost,
          id: 'post-1',
          savedAt: _savedAt,
        ),
      ]);
      addTearDown(saved.dispose);
      final errors = await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SavedItemsScreen)),
      )!;
      final removeLabel = l10n.savedItemsRemoveNamed(sourceWords);
      final semantics = tester.ensureSemantics();

      expect(find.text(sourceWords), findsNothing);
      expect(find.text('Y'), findsNothing);
      expect(find.byTooltip(removeLabel), findsNothing);
      // An icon button is named by its tooltip, which is not a label.
      expect(find.semantics.byPredicate((node) => node.tooltip == removeLabel),
          findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Image && _addressOf(widget.image) == picture,
        ),
        findsNothing,
      );

      blocked = <String>{};
      blocks.setReadAccountSetOverrideForTesting((_) async => blocked);
      await blocks.readBlockedWallets();
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      blocks.notifyListeners();
      await tester.pump();

      final remove = find.byTooltip(removeLabel);
      expect(find.text(sourceWords), findsOneWidget);
      expect(remove, findsOneWidget);
      expect(tester.getSemantics(remove).tooltip, removeLabel);
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pump();
      expect(saved.removed, <(SavedItemType, String)>[
        (SavedItemType.communityPost, 'post-1'),
      ]);
      semantics.dispose();
    });
  }

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    testWidgets(
        'N419 stored post details stay private through failure and blocked answer ($layout)',
        (tester) async {
      final semantics = tester.ensureSemantics();
      AccountIdentity.setAccountKey('saved-account-a');
      BlockListService().setReadAccountSetOverrideForTesting(
        (_) async => <String>{_postAuthorId},
      );
      const savedWords = 'Blocked Author private saved words';
      const answerWords = 'Blocked Author private answer words';
      const picture = 'https://example.test/n419-private.jpg';
      final firstAnswer = Completer<http.Response>();
      final blockedAnswer = Completer<http.Response>();
      final blockedRefreshAnswer = Completer<http.Response>();
      var postReads = 0;
      _usePostApi((request) {
        if (request.url.path == '/api/community/posts/post-1') {
          postReads++;
          return switch (postReads) {
            1 => firstAnswer.future,
            2 => blockedAnswer.future,
            _ => blockedRefreshAnswer.future,
          };
        }
        return Future<http.Response>.value(
          http.Response('{"data":[],"hasMore":false}', 200),
        );
      });
      final provider = _OneSavedPost(_postRecord(
        title: savedWords,
        imageUrl: picture,
      ));
      addTearDown(provider.dispose);
      final errors = await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SavedItemsScreen)),
      )!;

      void expectGenericPost(String phase) {
        final genericRemove =
            find.byTooltip(l10n.savedItemsRemoveNamed(l10n.commonPost));
        final genericRow = find.bySemanticsLabel(
          RegExp('^${RegExp.escape(l10n.commonPost)}(?:,|\$)'),
        );
        expect(find.text(l10n.commonPost), findsOneWidget,
            reason: 'N419 $phase keeps the plain post name');
        expect(genericRow, findsOneWidget,
            reason: 'N419 $phase speaks the generic post name');
        final spokenRow =
            tester.getSemantics(genericRow).getSemanticsData().label;
        expect(spokenRow, isNot(contains(savedWords)),
            reason: 'N419 $phase does not speak the saved title');
        expect(spokenRow, isNot(contains(answerWords)),
            reason: 'N419 $phase does not speak answer words');
        expect(spokenRow, isNot(contains('Blocked Author')),
            reason: 'N419 $phase does not speak the blocked author');
        expect(find.text(savedWords), findsNothing,
            reason: 'N419 $phase hides the saved title and words');
        expect(find.text(answerWords), findsNothing,
            reason: 'N419 $phase hides answer words');
        expect(find.text('Blocked Author'), findsNothing,
            reason: 'N419 $phase hides the blocked author');
        expect(find.bySemanticsLabel(savedWords), findsNothing,
            reason: 'N419 $phase does not speak the saved title');
        expect(find.bySemanticsLabel('Blocked Author'), findsNothing,
            reason: 'N419 $phase does not speak the blocked author');
        expect(genericRemove, findsOneWidget,
            reason: 'N419 $phase gives Remove only the generic post name');
        expect(
          tester.getSemantics(genericRemove).getSemanticsData().tooltip,
          l10n.savedItemsRemoveNamed(l10n.commonPost),
          reason: 'N419 $phase speaks the generic name on Remove',
        );
        expect(
          find.byTooltip(l10n.savedItemsRemoveNamed(savedWords)),
          findsNothing,
          reason: 'N419 $phase does not put stored words on Remove',
        );
        expect(
          find.byWidgetPredicate(
            (widget) => widget is Image && _addressOf(widget.image) == picture,
          ),
          findsNothing,
          reason: 'N419 $phase hides the stored picture',
        );
      }

      expectGenericPost('before answer');
      firstAnswer.complete(http.Response('temporary failure', 400));
      await tester.pump(const Duration(seconds: 1));
      expectGenericPost('after failed read');
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget,
          reason: 'N419 a failed read keeps today’s failure message');

      final refresh = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh;
      final refreshing = refresh();
      await tester.pump(const Duration(milliseconds: 100));
      expect(postReads, 2, reason: 'N419 refresh asks again');
      expectGenericPost('during refresh');
      blockedAnswer.complete(_postResponse(_postPayload(
        content: answerWords,
        authorName: 'Blocked Author',
        mediaUrls: const <String>[picture],
      )));
      await refreshing;
      await tester.pump(const Duration(seconds: 1));
      expectGenericPost('after blocked answer');

      final hiddenRefresh = refresh();
      await tester.pump(const Duration(milliseconds: 100));
      expect(postReads, 3, reason: 'N419 hidden post is re-read');
      expectGenericPost('while known-hidden post refreshes');
      expect(find.text(l10n.commonLoading), findsNothing,
          reason: 'N419 a hidden post stays hidden during the refresh');
      blockedRefreshAnswer.complete(_postResponse(_postPayload(
        content: answerWords,
        authorName: 'Blocked Author',
        mediaUrls: const <String>[picture],
      )));
      await hiddenRefresh;
      await tester.pump(const Duration(seconds: 1));
      expectGenericPost('after known-hidden refresh');
      semantics.dispose();
    });
  }

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    testWidgets(
        'N412 blocked saved post hides saved preview until unblocked ($layout)',
        (tester) async {
      AccountIdentity.setAccountKey('saved-account-a');
      final blocks = BlockListService();
      var blocked = <String>{_postAuthorId};
      blocks.setReadAccountSetOverrideForTesting((_) async => blocked);
      const picture = 'https://example.test/blocked-saved.jpg';
      final answer = Completer<http.Response>();
      _usePostApi((request) => request.url.path == '/api/community/posts/post-1'
          ? answer.future
          : Future<http.Response>.value(
              http.Response('{"data":[],"hasMore":false}', 200),
            ));
      final provider = _OneSavedPost(_postRecord(
        title: 'Private saved words',
        imageUrl: picture,
      ));
      addTearDown(provider.dispose);
      final errors = await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump();

      expect(find.text('Private saved words'), findsNothing, reason: 'N412');
      expect(find.text('Blocked post must stay hidden'), findsNothing,
          reason: 'N412');
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Image && _addressOf(widget.image) == picture,
        ),
        findsNothing,
        reason: 'N412',
      );

      answer.complete(_postResponse(_postPayload(
        content: 'Blocked post must stay hidden',
        mediaUrls: const <String>[picture],
      )));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Private saved words'), findsNothing, reason: 'N412');
      expect(find.text('Blocked post must stay hidden'), findsNothing,
          reason: 'N412');
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Image && _addressOf(widget.image) == picture,
        ),
        findsNothing,
        reason: 'N412',
      );

      blocked = <String>{};
      blocks.setReadAccountSetOverrideForTesting((_) async => blocked);
      await blocks.readBlockedWallets();
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      blocks.notifyListeners();
      await tester.pump();
      expect(find.text('Blocked post must stay hidden'), findsOneWidget,
          reason: 'N412');
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Image && _addressOf(widget.image) == picture,
        ),
        findsOneWidget,
        reason: 'N412',
      );
    });
  }

  testWidgets('a saved post comes back when the block is taken back',
      (tester) async {
    AccountIdentity.setAccountKey('saved-account-a');
    final blocks = BlockListService();
    var blocked = <String>{};
    blocks.setReadAccountSetOverrideForTesting((_) async => blocked);
    _usePostApi((request) async => _postResponse(_postPayload(
          content: 'A post by somebody',
        )));
    await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(
          value: _OneSavedPost(_postRecord()),
        ),
      ],
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('A post by somebody'), findsOneWidget);

    for (final (set, count) in <(Set<String>, int)>[
      (<String>{_postAuthorId}, 0),
      (<String>{}, 1),
    ]) {
      blocked = set;
      blocks.setReadAccountSetOverrideForTesting((_) async => blocked);
      await blocks.readBlockedWallets();
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      blocks.notifyListeners();
      await tester.pump();
      expect(find.text('A post by somebody'), findsNWidgets(count));
      expect(find.text('No longer available.'), findsNothing, reason: 'N412');
    }
  });

  testWidgets('the saved choices stand in Slovene at 1024 px', (tester) async {
    _usePostApi((request) async => _postResponse(_postPayload(
          id: request.url.path.split('/').last,
        )));
    final provider = _DesktopKinds();
    addTearDown(provider.dispose);
    final errors = await _page(
      tester,
      size: const Size(1024, 1200),
      locale: const Locale('sl'),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    await tester.pump(const Duration(seconds: 1));

    expect(errors, isEmpty);
    expect(find.textContaining('Zbirke 1'), findsOneWidget);
    expect(find.textContaining('Objave 1'), findsOneWidget);
    expect(find.text('Počisti vse'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a text post stays inside its tile at 200 percent',
      (tester) async {
    final postText = List<String>.filled(
      15,
      'kubus z dolgo vsebino \u05e9\u05dc\u05d5\u05dd 😀 @mention',
    ).join('\n');
    _usePostApi((request) async => _postResponse(_postPayload(
          content: postText,
          authorName: 'Ana Kovač',
        )));
    final errors = await _page(
      tester,
      size: const Size(1024, 1200),
      locale: const Locale('sl'),
      textScale: 2,
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(
          value: _OneSavedPost(_postRecord()),
        ),
      ],
    );
    await tester.pump(const Duration(seconds: 1));

    expect(errors, isEmpty);
    expect(
      find.byKey(const ValueKey<String>('saved-post-text-preview')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('pulling Saved refreshes held posts and removes a gone post',
      (tester) async {
    final provider = _OneSavedPost(_postRecord());
    var postReads = 0;
    final heldRefresh = Completer<http.Response>();
    _usePostApi((request) async {
      postReads++;
      if (postReads == 3) return http.Response('{"error":"not found"}', 404);
      if (postReads == 2) return heldRefresh.future;
      return _postResponse(_postPayload(
        content: 'First saved version',
      ));
    });
    addTearDown(provider.dispose);
    await _page(
      tester,
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    await tester.pump(const Duration(seconds: 1));

    expect(postReads, 1);
    expect(find.text('First saved version'), findsOneWidget);
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh;

    final refreshAnswer = refresh();
    await tester.pump(const Duration(milliseconds: 100));
    expect(postReads, 2);
    expect(find.text('First saved version'), findsOneWidget,
        reason: 'N419 an ordinary post keeps its words while refresh waits');
    heldRefresh.complete(
      _postResponse(_postPayload(content: 'Edited saved version')),
    );
    await refreshAnswer;
    await tester.pump();
    expect(find.text('Edited saved version'), findsOneWidget);
    expect(find.text('First saved version'), findsNothing);

    await refresh();
    await tester.pump();
    expect(postReads, 3);
    expect(find.text('Edited saved version'), findsNothing);
    expect(find.text('No longer available.'), findsOneWidget);
  });

  testWidgets('N412 a pull during the opening read waits for one forced pass',
      (tester) async {
    final provider = _MultiSavedItems(<SavedItemRecord>[
      _postRecord(),
      SavedItemRecord(
        type: SavedItemType.communityPost,
        id: 'post-2',
        savedAt: _savedAt,
      ),
    ]);
    addTearDown(provider.dispose);
    final heldSecondInitialRead = Completer<http.Response>();
    final heldForcedPostRead = Completer<http.Response>();
    final reads = <String, int>{};
    _usePostApi((request) {
      final id = request.url.pathSegments.last;
      final count = reads.update(id, (value) => value + 1, ifAbsent: () => 1);
      if (id == 'post-1' && count == 1) {
        return Future<http.Response>.value(
          _postResponse(_postPayload(
            id: 'post-1',
            content: 'First saved version',
          )),
        );
      }
      if (id == 'post-1' && count == 2) return heldForcedPostRead.future;
      if (id == 'post-2' && count == 1) {
        return heldSecondInitialRead.future;
      }
      if (id == 'post-2' && count == 2) {
        return Future<http.Response>.value(
          _postResponse(_postPayload(
            id: 'post-2',
            content: 'Second saved version',
          )),
        );
      }
      return Future<http.Response>.value(http.Response('unexpected', 404));
    });
    final errors = await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));

    expect(reads, <String, int>{'post-1': 1, 'post-2': 1}, reason: 'N412');
    expect(find.text('First saved version'), findsOneWidget, reason: 'N412');
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh;
    var firstPullDone = false;
    var secondPullDone = false;
    final firstPull = refresh().then((_) => firstPullDone = true);
    final secondPull = refresh().then((_) => secondPullDone = true);
    await tester.pump();
    expect(firstPullDone, isFalse, reason: 'N412');
    expect(secondPullDone, isFalse, reason: 'N412');

    heldSecondInitialRead.complete(
      _postResponse(_postPayload(id: 'post-2', content: 'Second saved v1')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(reads, <String, int>{'post-1': 2, 'post-2': 2}, reason: 'N412');
    expect(find.text('First saved version'), findsOneWidget, reason: 'N412');
    expect(firstPullDone, isFalse, reason: 'N412 forced answer is still held');
    expect(secondPullDone, isFalse, reason: 'N412 pulls share the pass');

    heldForcedPostRead.complete(
      _postResponse(
          _postPayload(id: 'post-1', content: 'Edited saved version')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await firstPull;
    await secondPull;
    expect(firstPullDone, isTrue, reason: 'N412');
    expect(secondPullDone, isTrue, reason: 'N412');
    expect(reads, <String, int>{'post-1': 2, 'post-2': 2}, reason: 'N412');
    expect(find.text('Edited saved version'), findsOneWidget, reason: 'N412');
    expect(find.text('First saved version'), findsNothing, reason: 'N412');
  });

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    testWidgets('$layout Saved keeps post lookups to three at a time',
        (tester) async {
      const account = 'saved-queue-account-a';
      AccountIdentity.setAccountKey(account);
      final provider = _MultiSavedItems(
        List<SavedItemRecord>.generate(
          50,
          (index) => SavedItemRecord(
            type: SavedItemType.communityPost,
            id: 'queued-post-$index',
            savedAt: _savedAt,
            title: 'Queued post $index',
          ),
        ),
        visibleAccount: account,
      );
      final answers = <Completer<http.Response>>[];
      final startedIds = <String>[];
      final firstWave = Completer<void>();
      final fourthStarted = Completer<void>();
      var active = 0;
      var peak = 0;
      _usePostApi((request) async {
        final id = request.url.pathSegments.last;
        final answer = Completer<http.Response>();
        answers.add(answer);
        startedIds.add(id);
        active++;
        if (active > peak) peak = active;
        if (startedIds.length == 3 && !firstWave.isCompleted) {
          firstWave.complete();
        }
        if (startedIds.length == 4 && !fourthStarted.isCompleted) {
          fourthStarted.complete();
        }
        final response = await answer.future;
        active--;
        return response;
      });
      addTearDown(provider.dispose);
      await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
        ],
      );
      await tester.pump();
      await firstWave.future;

      expect(startedIds, hasLength(3));
      expect(peak, 3);
      answers.first.complete(
        _postResponse(_postPayload(id: startedIds.first)),
      );
      await fourthStarted.future;
      expect(startedIds, hasLength(4));
      expect(peak, 3, reason: 'one released slot starts exactly one next read');

      AccountIdentity.setAccountKey('saved-queue-account-b');
      provider.notifyIdentityChanged();
      await tester.pump();
      for (var index = 1; index < answers.length; index++) {
        final answer = answers[index];
        if (!answer.isCompleted) {
          answer.complete(
            _postResponse(_postPayload(id: startedIds[index])),
          );
        }
      }
      await tester.pump(const Duration(seconds: 1));

      expect(startedIds, hasLength(4), reason: 'old account queue is dropped');
      expect(tester.takeException(), isNull);
    });
  }

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    for (final locale in <String>['en', 'sl']) {
      testWidgets(
          'N25 Saved removal names each post words on $layout in $locale',
          (tester) async {
        const firstWords = 'Rain crosses the small courtyard';
        const secondWords = 'Blue rooms open toward the river';
        const longWords =
            'This is a very long post whose removal name should end at a complete word after roughly sixty letters.';
        final provider = _MultiSavedItems(<SavedItemRecord>[
          for (final (id, title) in <(String, String)>[
            ('ana-first', 'Old author title'),
            ('ana-second', 'Old author title'),
            ('ana-long', 'Old author title'),
          ])
            SavedItemRecord(
              type: SavedItemType.communityPost,
              id: id,
              savedAt: _savedAt,
              title: title,
            ),
          SavedItemRecord(
            type: SavedItemType.communityPost,
            id: 'ana-empty',
            savedAt: _savedAt,
          ),
        ]);
        final content = <String, String>{
          'ana-first': firstWords,
          'ana-second': secondWords,
          'ana-long': longWords,
          'ana-empty': '',
        };
        _usePostApi((request) async {
          final id = request.url.pathSegments.last;
          final words = content[id];
          if (words == null) return http.Response('missing', 404);
          return _postResponse(_postPayload(
            id: id,
            content: words,
            authorName: 'Ana Novak',
          ));
        });
        addTearDown(provider.dispose);
        final errors = await _page(
          tester,
          size: size,
          locale: Locale(locale),
          extraProviders: [
            ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
          ],
        );
        expect(errors, isEmpty);
        await tester.pump(const Duration(seconds: 1));
        final l10n = AppLocalizations.of(
          tester.element(find.byType(SavedItemsScreen)),
        )!;
        final firstButton =
            find.byTooltip(l10n.savedItemsRemoveNamed(firstWords));
        final secondButton =
            find.byTooltip(l10n.savedItemsRemoveNamed(secondWords));
        const longName =
            'This is a very long post whose removal name should end at a…';
        final longButton = find.byTooltip(l10n.savedItemsRemoveNamed(longName));
        final emptyButton =
            find.byTooltip(l10n.savedItemsRemoveNamed('Ana Novak'));
        expect(firstButton, findsOneWidget, reason: 'N25 same author');
        expect(secondButton, findsOneWidget, reason: 'N25 same author');
        expect(longButton, findsOneWidget, reason: 'N25 word boundary');
        expect(emptyButton, findsOneWidget,
            reason: 'N25 a post without words is named as its row shows it');

        await tester.ensureVisible(secondButton);
        await tester.tap(secondButton);
        await tester.pump();
        expect(
            provider.removed,
            <(SavedItemType, String)>[
              (SavedItemType.communityPost, 'ana-second'),
            ],
            reason: 'N25 selected label removes its matching record');
      });
    }
  }

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    for (final locale in <String>['en', 'sl']) {
      testWidgets('$layout Saved names each bookmark in $locale',
          (tester) async {
        final provider = _MultiSavedItems(<SavedItemRecord>[
          SavedItemRecord(
            type: SavedItemType.artwork,
            id: 'rain-window',
            savedAt: _savedAt,
            title: 'Rain Window',
          ),
          SavedItemRecord(
            type: SavedItemType.artwork,
            id: 'blue-room',
            savedAt: _savedAt,
            title: 'Blue Room',
          ),
          SavedItemRecord(
            type: SavedItemType.event,
            id: 'night-walk',
            savedAt: _savedAt,
            title: 'Night Walk',
          ),
        ]);
        addTearDown(provider.dispose);
        await _page(
          tester,
          size: size,
          locale: Locale(locale),
          extraProviders: [
            ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
          ],
        );
        await tester.pump(const Duration(seconds: 1));

        final removeRain = locale == 'en'
            ? 'Remove Rain Window from Saved'
            : 'Odstrani Rain Window iz shranjenih';
        final removeBlue = locale == 'en'
            ? 'Remove Blue Room from Saved'
            : 'Odstrani Blue Room iz shranjenih';
        final removeEvent = locale == 'en'
            ? 'Remove Night Walk from Saved'
            : 'Odstrani Night Walk iz shranjenih';
        expect(find.byTooltip(removeRain), findsOneWidget);
        final blueButton = find.byTooltip(removeBlue);
        expect(blueButton, findsOneWidget);
        expect(find.byTooltip(removeEvent), findsOneWidget);

        await tester.ensureVisible(blueButton);
        await tester.tap(blueButton);
        await tester.pump();
        expect(provider.removed, <(SavedItemType, String)>[
          (SavedItemType.artwork, 'blue-room'),
        ]);
      });
    }
  }

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    testWidgets('$layout Saved removal follows the loaded record name',
        (tester) async {
      final saved = _MultiSavedItems(<SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.event,
          id: 'blue-window',
          savedAt: _savedAt,
          title: 'Rain Window',
        ),
      ]);
      final events = _WallEvents(<String, KubusEvent>{
        'blue-window': KubusEvent(id: 'blue-window', title: 'Blue Window'),
      });
      addTearDown(saved.dispose);
      addTearDown(events.dispose);
      final errors = await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
          ChangeNotifierProvider<EventsProvider>.value(value: events),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SavedItemsScreen)),
      )!;
      final removalName = l10n.savedItemsRemoveNamed('Blue Window');
      final semantics = tester.ensureSemantics();

      expect(find.text('Blue Window'), findsOneWidget);
      expect(find.byTooltip(removalName), findsOneWidget);
      expect(tester.getSemantics(find.byTooltip(removalName)).tooltip,
          removalName);
      await tester.tap(find.byTooltip(removalName));
      await tester.pump();
      expect(saved.removed, <(SavedItemType, String)>[
        (SavedItemType.event, 'blue-window'),
      ]);
      semantics.dispose();
    });
  }

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    testWidgets('$layout Saved keeps a real title that equals a status line',
        (tester) async {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final saved = _MultiSavedItems(<SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.event,
          id: 'loading-event',
          savedAt: _savedAt,
        ),
      ]);
      final events = _WallEvents(<String, KubusEvent>{
        'loading-event':
            KubusEvent(id: 'loading-event', title: l10n.commonLoading),
      });
      addTearDown(saved.dispose);
      addTearDown(events.dispose);
      final errors = await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
          ChangeNotifierProvider<EventsProvider>.value(value: events),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.byTooltip(l10n.savedItemsRemoveNamed(l10n.commonLoading)),
        findsOneWidget,
      );
    });
  }

  for (final (layout, size) in <(String, Size)>[
    ('phone', const Size(390, 844)),
    ('wide', const Size(1440, 1200)),
  ]) {
    testWidgets('$layout Saved names a read person and a failed unnamed person',
        (tester) async {
      const readId = 'saved-person-without-kept-name';
      const failedId = 'saved-person-read-failed';
      _usePostApi((request) async {
        if (request.url.path == '/api/profiles/$readId') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'id': readId,
                'profileId': readId,
                'userId': 'saved-person-account',
                'username': 'blueartist',
                'displayName': 'Blue Artist',
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/profiles/$failedId') {
          return http.Response('temporarily unavailable', 503);
        }
        return http.Response('not found', 404);
      });
      final saved = _MultiSavedItems(<SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.artist,
          id: readId,
          savedAt: _savedAt,
        ),
        SavedItemRecord(
          type: SavedItemType.artist,
          id: failedId,
          savedAt: _savedAt,
        ),
      ]);
      addTearDown(saved.dispose);
      final errors = await _page(
        tester,
        size: size,
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SavedItemsScreen)),
      )!;
      final namedRemoval = l10n.savedItemsRemoveNamed('Blue Artist');
      final kindRemoval = l10n.savedItemsRemoveNamed(l10n.peopleRoleArtist);
      final semantics = tester.ensureSemantics();

      expect(find.text('Blue Artist'), findsOneWidget);
      expect(find.byTooltip(namedRemoval), findsOneWidget);
      expect(tester.getSemantics(find.byTooltip(namedRemoval)).tooltip,
          namedRemoval);
      // The row without a name, and the page's own line above with Retry.
      expect(find.text(l10n.commonDidNotLoad), findsNWidgets(2));
      expect(find.byTooltip(kindRemoval), findsOneWidget);
      expect(find.byTooltip(l10n.savedItemsRemoveNamed(l10n.commonDidNotLoad)),
          findsNothing);

      await tester.tap(find.byTooltip(namedRemoval));
      await tester.pump();
      expect(saved.removed, <(SavedItemType, String)>[
        (SavedItemType.artist, readId),
      ]);
      semantics.dispose();
    });
  }

  testWidgets('the desktop wall has one Load more for every kind',
      (tester) async {
    final provider = _DesktopKinds();
    addTearDown(provider.dispose);
    final previousOnError = FlutterError.onError;
    await _page(
      tester,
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

  testWidgets('a failed phone page shows Retry and retries only its kind',
      (tester) async {
    final provider = _DesktopKinds([SavedItemType.artwork])
      ..failNextLoad.add(SavedItemType.artwork);
    addTearDown(provider.dispose);
    await _page(
      tester,
      size: const Size(390, 844),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );

    final more = find.text('Load more');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pump();
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(provider.asked, <SavedItemType>[
      SavedItemType.artwork,
      SavedItemType.artwork,
    ]);
    expect(find.text('This did not load.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the wide wall retries only failed kinds after a sibling succeeds',
      (tester) async {
    final provider = _DesktopKinds()..failNextLoad.add(SavedItemType.artwork);
    addTearDown(provider.dispose);
    await _page(
      tester,
      size: const Size(1440, 1800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );

    final more = find.text('Load more');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pump();
    expect(provider.asked, <SavedItemType>[
      SavedItemType.artwork,
      SavedItemType.event,
    ]);
    expect(find.text('This did not load.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(provider.asked, <SavedItemType>[
      SavedItemType.artwork,
      SavedItemType.event,
      SavedItemType.artwork,
    ]);
    expect(find.text('This did not load.'), findsNothing);
    expect(tester.takeException(), isNull);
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
    await _page(
      tester,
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
    await _page(
      tester,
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
    final remove =
        tester.getRect(find.byTooltip('Remove artist record from Saved'));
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
          find.byTooltip(lang == 'en'
              ? 'Remove event record from Saved'
              : 'Odstrani event record iz shranjenih'),
          findsOneWidget);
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

  for (final (type, category, subject, word) in [
    ('artwork', 'street_art', null, 'Ulična umetnost'),
    ('institution', null, 'museum', 'Muzej'),
    ('institution', 'General', null, 'Institucija'),
  ]) {
    testWidgets(
        'a saved place on the map names its kind in words '
        '($type, $category, $subject)', (tester) async {
      _usePostApi(
          (request) async => request.url.path == '/api/art-markers/marker-1'
              ? http.Response(
                  jsonEncode(<String, Object?>{
                    'success': true,
                    'data': <String, Object?>{
                      'id': 'marker-1',
                      'name': 'By the station',
                      'type': type,
                      if (category != null) 'category': category,
                      if (subject != null)
                        'metadata': <String, Object?>{
                          'subjectCategory': subject,
                        },
                      'latitude': 46.05,
                      'longitude': 14.5,
                      'isPublic': true,
                      'isActive': true,
                    },
                  }),
                  200)
              : http.Response('not found', 404));
      final errors = await _page(
        tester,
        size: const Size(1440, 1200),
        locale: const Locale('sl'),
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => _DesktopKinds([SavedItemType.marker]),
          ),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('By the station'), findsOneWidget);
      expect(find.text(word), findsOneWidget);
      for (final raw in ['street_art', 'museum', 'General']) {
        expect(find.text(raw), findsNothing);
      }
    });
  }

  for (final width in const [390.0, 1440.0]) {
    testWidgets('a saved person and place open, a group does not ($width)',
        (tester) async {
      const types = [
        SavedItemType.artist,
        SavedItemType.group,
        SavedItemType.marker,
      ];
      // Records saved before a title was kept.
      final saved = _MultiSavedItems([
        for (final type in types)
          SavedItemRecord(
              type: type, id: '${type.name}-old', savedAt: _savedAt),
      ]);
      final intents = MapDeepLinkProvider();
      addTearDown(saved.dispose);
      addTearDown(intents.dispose);
      final errors = await _page(
        tester,
        size: Size(width, 2000),
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
          ChangeNotifierProvider<MapDeepLinkProvider>.value(value: intents),
        ],
      );
      expect(errors, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SavedItemsScreen)),
      )!;
      final semantics = tester.ensureSemantics();
      // Every group node is words only; nothing on it opens.
      final group = find
          .bySemanticsLabel(RegExp('^${l10n.commonGroup}(, |\$)'))
          .evaluate()
          .map((element) => tester
              .getSemantics(find.byElementPredicate((e) => e == element))
              .getSemanticsData())
          .toList();
      expect(group, isNotEmpty);
      for (final data in group) {
        expect(data.hasAction(SemanticsAction.tap), isFalse);
        if (width < 900) expect(data.flagsCollection.isButton, isFalse);
      }

      // The words stand beside Remove and are what opens the record.
      Finder remove(String kind) =>
          find.byTooltip(l10n.savedItemsRemoveNamed(kind));
      Future<void> tapWords(String kind) async {
        final button = tester.getRect(remove(kind));
        await tester.tapAt(Offset(button.left - 60, button.center.dy));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      Finder profile() => find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == 'UserProfileScreen');

      await tapWords(l10n.commonGroup);
      expect(profile(), findsNothing);
      expect(intents.pendingCount, 0);

      await tapWords(l10n.spatialLibraryMarkerLabel);
      expect(intents.pending?.markerId, 'marker-old');

      await tapWords(l10n.peopleRoleArtist);
      expect((tester.widget(profile()) as dynamic).userId, 'artist-old');
      Navigator.of(tester.element(profile())).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      for (final kind in [
        l10n.commonGroup,
        l10n.spatialLibraryMarkerLabel,
        l10n.peopleRoleArtist,
      ]) {
        await tester.tap(remove(kind));
        await tester.pump(const Duration(seconds: 1));
      }
      expect(saved.removed, [
        for (final type in [
          SavedItemType.group,
          SavedItemType.marker,
          SavedItemType.artist,
        ])
          (type, '${type.name}-old'),
      ]);
      semantics.dispose();
    });
  }

  testWidgets('a place on the map is not called gone while kubus is out',
      (tester) async {
    final fallback = PublicFallbackService();
    await fallback.resetForTesting();
    for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i++) {
      fallback.recordBackendFailure(notify: false);
    }
    expect(fallback.isIpfsFallbackMode, isTrue);

    final errors = await _page(
      tester,
      size: const Size(1440, 1200),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>(
          create: (_) => _DesktopKinds([SavedItemType.marker]),
        ),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('marker record'), findsOneWidget);
    expect(find.text('No longer available.'), findsNothing);
    expect(find.text('This did not load.'), findsOneWidget);

    // Once kubus answers again, it can say that the place is gone.
    await fallback.resetForTesting();
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('No longer available.'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
    await fallback.resetForTesting();
  });

  testWidgets('a saved thing shows the bookmark in the active blue',
      (tester) async {
    await _pump(tester, [SavedItemType.artist]);
    final icon = find.descendant(
        of: find.byTooltip('Remove artist record from Saved'),
        matching: find.byType(KubusIcon));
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
    final last = tester
        .getRect(find.byTooltip('Remove marker record from Saved'))
        .bottom;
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
