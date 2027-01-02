import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:art_kubus/core/place_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/utils/artwork_author_key.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/events/exhibition_creator_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/creator/creator_poap_section.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../support/qa_font_loader.dart';

class _Shows extends ExhibitionsProvider {
  int creates = 0, updates = 0, linkedWorks = 0, linkedEvents = 0;
  int badgeUpdates = 0;
  final badgePayloads = <Map<String, dynamic>>[];
  bool failSave = false, failLink = false, noAddress = false;
  String expectedExhibitionId = 'created-show';
  List<String> expectedArtworkIds = const ['mine'];
  List<String> expectedEventIds = const ['event-1'];
  final linkedArtworkIds = <List<String>>[];
  final linkedEventIds = <List<String>>[];
  Completer<void>? badgeUploadStarted;
  Completer<String?>? heldBadgeUpload;
  Completer<void>? badgeReadStarted;
  Completer<ExhibitionPoapStatus?>? heldBadgeRead;
  Object? badgeReadError;
  int badgeReadCount = 0;
  Map<String, dynamic>? payload;
  final program = <KubusEvent>[];

  @override
  Future<Exhibition?> createExhibition(Map<String, dynamic> fields) async {
    creates++;
    payload = Map.of(fields);
    if (failSave) return null;
    return Exhibition(
        id: 'created-show',
        title: fields['title'],
        myRole: 'owner',
        status: fields['status']);
  }

  @override
  Future<Exhibition?> updateExhibition(
      String id, Map<String, dynamic> fields) async {
    updates++;
    payload = Map.of(fields);
    return Exhibition(
        id: id,
        title: fields['title'],
        myRole: 'owner',
        status: fields['status']);
  }

  @override
  Future<void> linkExhibitionArtworks(
      String exhibitionId, List<String> artworkIds) async {
    expect(exhibitionId, expectedExhibitionId);
    expect(artworkIds, expectedArtworkIds);
    linkedArtworkIds.add(List.of(artworkIds));
    linkedWorks++;
    if (failLink) throw StateError('synthetic link outage');
  }

  @override
  Future<void> linkExhibitionEvents(String exhibitionId, List<String> eventIds,
      {String? relationType, int? sortOrder}) async {
    expect(eventIds, expectedEventIds);
    linkedEventIds.add(List.of(eventIds));
    linkedEvents++;
  }

  @override
  Future<String?> uploadExhibitionCover({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final held = heldBadgeUpload;
    if (held == null) {
      return noAddress ? null : '/uploads/exhibitions/badge.png';
    }
    badgeUploadStarted?.complete();
    return held.future;
  }

  @override
  Future<void> upsertExhibitionPoap(
    String exhibitionId,
    Map<String, dynamic> payload,
  ) async {
    badgeUpdates++;
    badgePayloads.add(Map.of(payload));
  }

  @override
  Future<void> loadExhibitions(
      {bool refresh = false,
      bool mine = false,
      String? eventId,
      String? from,
      String? to,
      double? lat,
      double? lng,
      double? radiusKm,
      int limit = 20,
      int offset = 0}) async {}
  @override
  Future<List<KubusEvent>> listExhibitionEvents(String id,
          {bool refresh = true, int limit = 50, int offset = 0}) async =>
      program;
  ExhibitionPoapStatus? badge;

  @override
  Future<ExhibitionPoapStatus?> fetchExhibitionPoap(String id,
      {bool force = false}) async {
    badgeReadCount++;
    final started = badgeReadStarted;
    if (started != null && !started.isCompleted) started.complete();
    final held = heldBadgeRead;
    if (held != null) return held.future;
    final error = badgeReadError;
    if (error != null) throw error;
    return badge;
  }
}

ExhibitionPoapStatus _configuredExhibitionBadge(
        {String? proofType = 'scan_proof'}) =>
    ExhibitionPoapStatus.fromJson({
      'exhibitionId': 'old-show',
      'exhibitionStatus': 'published',
      'claimed': false,
      'poap': <String, dynamic>{
        'id': 'badge-1',
        'code': 'exhibition_poap_old-show',
        'title': 'Opening badge',
        'rewardKub8': 0,
        'rarity': 'common',
        if (proofType != null) 'proofType': proofType,
        'isPoap': true,
      },
      'eligibility': <String, dynamic>{
        'proofType': 'marker_attendance',
        'state': 'needs_marker_attendance',
      },
    });

class _Picture extends FilePicker with MockPlatformInterfaceMixin {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult([
        PlatformFile(name: 'new.png', size: _onePixel.length, bytes: _onePixel)
      ]);
}

final _onePixel = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class _Events extends EventsProvider {
  List<KubusEvent> managed = const [
    KubusEvent(id: 'event-1', title: 'Opening', myRole: 'curator'),
  ];

  @override
  bool get initialized => true;

  @override
  ManagedEventsState get managedState => ManagedEventsState.ready;

  @override
  List<KubusEvent> get managedEvents => managed;

  @override
  Future<void> loadManaged({required String? accountId}) async {}

  @override
  List<KubusEvent> get events => const [
        KubusEvent(id: 'event-1', title: 'Opening', myRole: 'curator'),
        KubusEvent(id: 'event-2', title: 'Another organiser', myRole: 'viewer'),
      ];
}

class _Art extends ArtworkProvider {
  bool addLibraryOnlyOnAuthorRead = false;
  int authorReads = 0;
  final walletReads = <String>[];

  @override
  Future<void> loadArtworksForAuthor(
    ArtworkAuthorKey key, {
    bool force = false,
    bool includePrivateForWallet = true,
  }) async {
    expect(key.accountId, 'account-fixture');
    authorReads++;
  }

  @override
  Future<void> loadArtworksForWallet(
    String walletAddress, {
    bool force = false,
    bool includePrivateForWallet = true,
  }) async {
    expect(includePrivateForWallet, isFalse,
        reason: 'only the public works of somebody else are read');
    walletReads.add(walletAddress);
  }

  @override
  List<Artwork> get artworks => [
        for (final wallet in walletReads)
          Artwork.fromMap({
            'id': 'shared-$wallet',
            'title': 'Work of the co-curator',
            'metadata': {'walletAddress': wallet}
          }),
        for (final id in ['mine', 'theirs'])
          Artwork.fromMap({
            'id': id,
            'title': id == 'mine' ? 'Owned work' : 'Unrelated work',
            'metadata': {
              'creatorId': id == 'mine' ? 'account-fixture' : 'other-fixture'
            }
          }),
        if (addLibraryOnlyOnAuthorRead && authorReads > 0)
          Artwork.fromMap({
            'id': 'library-only',
            'title': 'Owner library work',
            'metadata': {'creatorId': 'account-fixture'}
          })
      ];
}

class _Profile extends ProfileProvider {
  @override
  UserProfile get currentUser => UserProfile(
      id: 'profile-fixture',
      userId: 'account-fixture',
      walletAddress: '',
      username: 'fixture',
      displayName: 'Fixture',
      bio: '',
      avatar: '',
      createdAt: DateTime(2020),
      updatedAt: DateTime(2020));
}

class _Collab extends CollabProvider {
  _Collab([this.members = const []]);
  final List<CollabMember> members;

  @override
  List<CollabMember> collaboratorsFor(String entityType, String entityId) =>
      members;

  @override
  Future<List<CollabMember>> loadCollaborators(
          String entityType, String entityId,
          {bool refresh = true, bool showLoadingIndicator = true}) async =>
      [];
}

Future<void> _pump(WidgetTester tester, _Shows provider,
    {double width = 390,
    bool dark = false,
    String locale = 'en',
    Exhibition? initial,
    _Events? events,
    _Art? art,
    _Collab? collab}) async {
  // The page asks the window for its width, not only its own box.
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  if (!kIsWeb) await tester.runAsync(QaFontLoader.ensureLoaded);
  final themes = ThemeProvider();
  await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider),
        ChangeNotifierProvider<EventsProvider>.value(
            value: events ?? _Events()),
        ChangeNotifierProvider<ArtworkProvider>.value(value: art ?? _Art()),
        ChangeNotifierProvider<ProfileProvider>(create: (_) => _Profile()),
        ChangeNotifierProvider<CollabProvider>(
            create: (_) => collab ?? _Collab()),
        ChangeNotifierProvider<ThemeProvider>.value(value: themes),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
        ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
        ChangeNotifierProvider(create: (_) => MainTabProvider()),
        ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
      ],
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: Locale(locale),
          theme: (dark ? themes.darkTheme : themes.lightTheme)
              .copyWith(splashFactory: InkSplash.splashFactory),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
              body: ExhibitionCreatorScreen(initialExhibition: initial)))));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  // In the middle, clear of the island at the bottom of the phone page.
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

final _next = find.byKey(const ValueKey('show-creator-next'));
final _title = find.descendant(
    of: find.byKey(const ValueKey('show-field-title')),
    matching: find.byType(TextField));

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('standalone creator fields keep the capped page width',
      (tester) async {
    final first = _Shows();
    await _pump(tester, first, width: 1440);
    final normal =
        tester.getRect(find.byKey(const ValueKey('show-field-title')));
    await tester.pumpWidget(const SizedBox.shrink());

    final wide = _Shows();
    await _pump(tester, wide, width: 2560);
    final centred =
        tester.getRect(find.byKey(const ValueKey('show-field-title')));
    expect(centred.left, closeTo(normal.left + 560, .6));
    expect(centred.width, closeTo(normal.width, .6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing linked works and readiness use family words and rows',
      (tester) async {
    await _pump(
      tester,
      _Shows(),
      initial: const Exhibition(
        id: 'old-show',
        title: 'Existing exhibition',
        myRole: 'owner',
        artworkIds: ['missing-work'],
      ),
    );
    await _tap(tester, _next);
    await _tap(tester, _next);
    final firstL10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    expect(find.text(firstL10n.commonUntitled), findsOneWidget);
    expect(find.text('missing-work'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, _Shows());
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    await tester.enterText(_title, 'Readiness check');
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);

    final readiness = find.text(l10n.exhibitionCreatorReadinessTitle);
    expect(readiness, findsOneWidget);
    await _tap(tester, readiness);
    expect(
      find.text(
        '${l10n.exhibitionCreatorSummaryVisibilityLabel}: ${l10n.commonPrivate}',
      ),
      findsOneWidget,
    );
    expect(find.byType(ExpansionTile), findsNothing);
  });

  testWidgets(
      'four steps validate, retain edits and retry without a duplicate exhibition',
      (tester) async {
    final shows = _Shows();
    // A finished save leaves the form for the record's page.
    final page = find.byType(ExhibitionDetailScreen);
    await _pump(tester, shows);
    expect(find.text('1 of 4 · Basics'), findsOneWidget);
    // On the first step Back leaves the form: no second way beside it.
    expect(find.byTooltip('Close'), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);
    await _tap(tester, _next);
    expect(find.text('Please enter a title.'), findsOneWidget);
    await tester.enterText(_title, 'Rooms for listening');
    await _tap(tester, _next);
    expect(find.text('2 of 4 · When'), findsOneWidget);
    expect(find.text('Rooms for listening'), findsOneWidget);
    await _tap(tester, find.text('Link an event'));
    expect(find.text('Another organiser'), findsNothing);
    await _tap(tester, find.text('Opening'));
    await _tap(tester, find.text('Link'));
    await _tap(tester, _next);
    expect(find.text('3 of 4 · Works'), findsOneWidget);
    await _tap(tester, find.text('Link artworks'));
    expect(find.text('Unrelated work'), findsNothing);
    await _tap(tester, find.text('Owned work'));
    await _tap(tester, find.text('Link'));
    await _tap(tester, find.text('Back'));
    expect(find.text('Opening'), findsOneWidget);
    await _tap(tester, _next);
    expect(find.text('Owned work'), findsOneWidget);
    await _tap(tester, _next);
    expect(find.text('4 of 4 · Publish'), findsOneWidget);
    shows.failSave = true;
    await _tap(tester, _next);
    expect(shows.creates, 1);
    expect(find.text('Failed to create exhibition.'), findsOneWidget);
    expect(page, findsNothing);
    shows.failSave = false;
    shows.failLink = true;
    await _tap(tester, _next);
    expect(shows.creates, 2);
    expect(shows.linkedWorks, 1);
    expect(shows.linkedEvents, 1);
    expect(page, findsNothing);
    shows.failLink = false;
    await _tap(tester, _next);
    expect(shows.creates, 2);
    expect(shows.updates, 1);
    expect(shows.linkedWorks, 2);
    expect(shows.linkedEvents, 1);
    expect(page, findsOneWidget);
    expect(shows.payload, containsPair('status', 'draft'));
  });

  testWidgets('exhibition program picker submits an event from managed events',
      (tester) async {
    final shows = _Shows()..expectedEventIds = const ['managed-only'];
    final events = _Events()
      ..managed = const [
        KubusEvent(id: 'managed-only', title: 'Managed only', myRole: 'owner')
      ];
    await _pump(tester, shows, events: events);
    await tester.enterText(_title, 'Managed programme');
    await _tap(tester, _next);
    await _tap(tester, find.text('Link an event'));
    expect(find.text('Managed only'), findsOneWidget);
    expect(find.text('Opening'), findsNothing);
    await _tap(tester, find.text('Managed only'));
    await _tap(tester, find.text('Link'));
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);
    expect(shows.linkedEventIds, [
      <String>['managed-only']
    ]);
  });

  testWidgets(
      'existing exhibition loads the owner library and submits its work',
      (tester) async {
    final shows = _Shows()
      ..expectedArtworkIds = const ['library-only']
      ..expectedExhibitionId = 'old-show';
    final art = _Art()..addLibraryOnlyOnAuthorRead = true;
    await _pump(
      tester,
      shows,
      art: art,
      initial: const Exhibition(
          id: 'old-show', title: 'Existing exhibition', myRole: 'owner'),
    );
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, find.text('Link artworks'));
    expect(art.authorReads, greaterThan(0));
    expect(find.text('Owner library work'), findsOneWidget);
    expect(find.text('Unrelated work'), findsNothing);
    await _tap(tester, find.text('Owner library work'));
    await _tap(tester, find.text('Link'));
    await _tap(tester, _next);
    await _tap(tester, _next);
    expect(shows.linkedArtworkIds, [
      <String>['library-only']
    ]);
  });

  testWidgets('the window offers the works of the people who share the show',
      (tester) async {
    const wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
    final shows = _Shows();
    final art = _Art();
    await _pump(
      tester,
      shows,
      art: art,
      collab: _Collab(const [
        CollabMember(
            userId: 'co-curator',
            role: 'editor',
            user: UserSummaryDto(id: 'co-curator', walletAddress: wallet)),
      ]),
      initial: const Exhibition(
          id: 'old-show', title: 'Existing exhibition', myRole: 'owner'),
    );
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, find.text('Link artworks'));
    expect(art.walletReads, [wallet]);
    expect(find.text('Work of the co-curator'), findsOneWidget);
    expect(find.text('Owned work'), findsOneWidget);
    expect(find.text('Unrelated work'), findsNothing);
  });
  testWidgets(
      'a phone system back returns to the previous step with entered fields retained',
      (tester) async {
    final shows = _Shows();
    await _pump(tester, shows);
    await tester.enterText(_title, 'Preserved title');
    await _tap(tester, _next);
    expect(find.text('2 of 4 · When'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 of 4 · Basics'), findsOneWidget);
    expect(find.text('Preserved title'), findsOneWidget);
    expect(shows.creates, 0);
  });

  testWidgets('Close on a later step asks before typed input is lost',
      (tester) async {
    final shows = _Shows();
    await _pump(tester, shows);
    await tester.enterText(_title, 'Preserved title');
    await _tap(tester, _next);
    await _tap(tester, find.byTooltip('Close'));
    expect(find.text('Leave without saving?'), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));
    expect(find.text('2 of 4 \u00b7 When'), findsOneWidget);
    expect(shows.creates, 0);
  });

  testWidgets('Close asks when only the picture of the badge was changed',
      (tester) async {
    final shows = _Shows()
      ..badge = ExhibitionPoapStatus.fromJson(const {
        'exhibitionId': 'show',
        'poap': {
          'id': 'badge',
          'code': 'show-badge',
          'title': 'The badge',
          'rarity': 'common',
        },
      });
    await _pump(tester, shows,
        initial: const Exhibition(id: 'show', title: 'A show'));
    for (var i = 0; i < 3; i++) {
      await _tap(tester, _next);
    }
    FilePicker.platform = _Picture();
    tester
        .widget<CreatorPoapSection>(find.byType(CreatorPoapSection))
        .onPickIcon();
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Close'));
    expect(find.text('Leave without saving?'), findsOneWidget);
  });

  testWidgets(
      'badge upload answer after an account change cannot send exhibition badge settings',
      (tester) async {
    AccountIdentity.resetForTesting();
    addTearDown(AccountIdentity.resetForTesting);
    AccountIdentity.setAccountKey('exhibition-account-a');
    AccountIdentity.notifyListenersChanged();
    final shows = _Shows()
      ..badgeUploadStarted = Completer<void>()
      ..heldBadgeUpload = Completer<String?>();
    await _pump(tester, shows);
    await tester.enterText(_title, 'Rooms for listening');
    for (var i = 0; i < 3; i++) {
      await _tap(tester, _next);
    }
    final badge = tester.widget<CreatorPoapSection>(
      find.byType(CreatorPoapSection),
    );
    badge
      ..config.enabled = true
      ..config.titleController.text = 'A badge'
      ..config.iconBytes = _onePixel
      ..config.iconFileName = 'badge.png'
      ..onChanged();
    await tester.pump();
    // The button turns while the picture is on its way: nothing settles here.
    await Scrollable.ensureVisible(tester.element(_next), alignment: .5);
    await tester.pump();
    await tester.tap(_next);
    for (var i = 0; i < 30 && !shows.badgeUploadStarted!.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(shows.badgeUploadStarted!.isCompleted, isTrue);

    AccountIdentity.setAccountKey('exhibition-account-b');
    AccountIdentity.notifyListenersChanged();
    shows.heldBadgeUpload!.complete('/uploads/exhibitions/badge.png');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(shows.creates, 1);
    expect(shows.badgeUpdates, 0);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a badge picture that got no address is kept and sent again',
      (tester) async {
    final shows = _Shows()..noAddress = true;
    await _pump(tester, shows);
    await tester.enterText(_title, 'Rooms for listening');
    for (var i = 0; i < 3; i++) {
      await _tap(tester, _next);
    }
    tester.widget<CreatorPoapSection>(find.byType(CreatorPoapSection))
      ..config.enabled = true
      ..config.titleController.text = 'A badge'
      ..config.iconBytes = _onePixel
      ..config.iconFileName = 'badge.png'
      ..onChanged();
    await tester.pump();
    await _tap(tester, _next);
    final l10n = AppLocalizations.of(
        tester.element(find.byType(ExhibitionCreatorScreen)))!;
    expect(find.text(l10n.creatorRelationSyncFailedWarning), findsOneWidget);
    expect(shows.badgeUpdates, 0);

    shows.noAddress = false;
    await _tap(tester, _next);
    expect(shows.creates, 1);
    expect(shows.badgePayloads.single['iconUrl'],
        '/uploads/exhibitions/badge.png');
  });

  testWidgets('the editor shows the record page days and sends only changes',
      (tester) async {
    final shows = _Shows();
    // A day without an instant, and an instant that is a day later where the
    // exhibition is than in UTC.
    final initial = Exhibition.fromJson(const {
      'id': 'old-show',
      'title': 'Saved show',
      'myRole': 'owner',
      'status': 'published',
      'startsOn': '2026-07-01',
      'startPrecision': 'date',
      'endsAt': '2026-07-09T00:30:00+02:00',
      'timeZone': 'Europe/Ljubljana',
    });
    await _pump(tester, shows, initial: initial);
    await tester.enterText(_title, 'Renamed show');
    await _tap(tester, _next);
    for (final (field, day) in [
      ('show-opens', 'Wed 1 July'),
      ('show-closes', 'Thu 9 July'),
    ]) {
      expect(
          find.descendant(
              of: find.byKey(ValueKey(field)),
              matching: find.textContaining(day)),
          findsOneWidget);
    }
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);
    expect(shows.updates, 1);
    expect(shows.payload!.containsKey('startsAt'), isFalse);
    expect(shows.payload!.containsKey('endsAt'), isFalse);
  });

  testWidgets('an exhibition of one day can close on the day it opens',
      (tester) async {
    final shows = _Shows();
    final today = DateUtils.dateOnly(DateTime.now());
    // The stored opening keeps its hour, a chosen closing day has none.
    await _pump(tester, shows,
        initial: Exhibition(
            id: 'old-show',
            title: 'Saved show',
            myRole: 'owner',
            status: 'published',
            startsAt: today.add(const Duration(hours: 12))));
    await _tap(tester, _next);
    await _tap(tester, find.byKey(const ValueKey('show-closes')));
    await _tap(tester, find.text('OK'));
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);
    expect(find.text('End date must be after start date.'), findsNothing);
    expect(shows.updates, 1);
    expect(shows.payload, containsPair('endsAt', today.toIso8601String()));
    expect(shows.payload!.containsKey('startsAt'), isFalse);
  });

  testWidgets('after Keep editing, the phone Back steps back again, each time',
      (tester) async {
    final shows = _Shows();
    await _pump(tester, shows);
    // Over a page, so that Leave has somewhere to go.
    unawaited(tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: ExhibitionCreatorScreen()))));
    await tester.pumpAndSettle();
    await tester.enterText(_title, 'Preserved title');
    for (var round = 0; round < 2; round++) {
      await _tap(tester, _next);
      await _tap(tester, _next);
      for (var asked = 0; asked < 2; asked++) {
        await _tap(tester, find.byTooltip('Close'));
        await _tap(tester, find.text('Keep editing'));
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsNothing);
      expect(find.text('2 of 4 \u00b7 When'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('1 of 4 \u00b7 Basics'), findsOneWidget);
    }
    // And Leave still leaves from a later step.
    await _tap(tester, _next);
    await _tap(tester, find.byTooltip('Close'));
    await _tap(tester, find.text('Keep editing'));
    await _tap(tester, find.byTooltip('Close'));
    await _tap(tester, find.text('Leave'));
    expect(find.text('Preserved title'), findsNothing);
    expect(find.text('1 of 4 \u00b7 Basics'), findsOneWidget);
    expect(shows.creates, 0);
  });

  testWidgets('a place of the menu leaves the form from a later step',
      (tester) async {
    final shows = _Shows();
    await _pump(tester, shows);
    final shell = tester.element(find.byType(ExhibitionCreatorScreen));
    var arrived = 0;
    Future<void> go() async {
      if (await leavePagesOver(shell, () => unawaited(go()))) arrived++;
    }

    Future<void> open() async {
      unawaited(Navigator.of(shell).push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: ExhibitionCreatorScreen()))));
      await tester.pumpAndSettle();
    }

    // Typed words are asked about, and staying keeps the step.
    await open();
    await tester.enterText(_title, 'Preserved title');
    await _tap(tester, _next);
    unawaited(go());
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));
    expect(find.text('2 of 4 \u00b7 When'), findsOneWidget);
    expect(arrived, 0);
    unawaited(go());
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Leave'));
    expect(arrived, 1);
    expect(find.text('Preserved title'), findsNothing);
  });

  testWidgets('system Back on the first step asks when something was typed',
      (tester) async {
    await _pump(tester, _Shows());
    await tester.enterText(_title, 'Preserved title');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
  });

  testWidgets('the browser Back asks on a later step too', (tester) async {
    await _pump(tester, _Shows());
    await tester.enterText(_title, 'Preserved title');
    await _tap(tester, _next);
    final asked = CreatorUnsavedGuard.confirmLeave();
    expect(asked, isNotNull);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Keep editing'));
    expect(await asked, isFalse);
    // The phone's Back still takes one step back.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 of 4 \u00b7 Basics'), findsOneWidget);
    expect(find.text('Leave without saving?'), findsNothing);
  });

  testWidgets(
      'editing clears a stored opening date and omits the already absent closing date',
      (tester) async {
    final shows = _Shows();
    final initial = Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'editor',
        status: 'published',
        startsAt: DateTime(2026, 1, 1));
    await _pump(tester, shows, initial: initial);
    await _tap(tester, _next);
    await _tap(
        tester,
        find.descendant(
            of: find.byKey(const ValueKey('show-opens')),
            matching: find.byTooltip('Clear')));
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);
    expect(shows.updates, 1);
    expect(shows.payload, containsPair('startsAt', null));
    expect(shows.payload!.containsKey('endsAt'), isFalse);
    expect(shows.payload!.containsKey('status'), isFalse);
  });

  testWidgets('a title-only save leaves the stored badge untouched',
      (tester) async {
    final shows = _Shows()..badge = _configuredExhibitionBadge(proofType: null);
    await _pump(
      tester,
      shows,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    await tester.enterText(_title, 'Renamed show');
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);

    expect(
      find.byWidgetPredicate((widget) => widget is CreatorChoice),
      findsOneWidget,
      reason: 'N434: an exhibition has no proof choice beside rarity',
    );
    await _tap(tester, _next);

    expect(shows.updates, 1);
    expect(shows.badgeUpdates, 0,
        reason: 'a title-only exhibition save does not rewrite the badge');
  });

  testWidgets('N434: exhibitions use attendance proof and save it once',
      (tester) async {
    final shows = _Shows()..badge = _configuredExhibitionBadge();
    await _pump(
      tester,
      shows,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    await tester.enterText(_title, 'Renamed show');
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    expect(
      find.byWidgetPredicate((widget) => widget is CreatorChoice),
      findsOneWidget,
      reason: 'N434: rarity is the only remaining badge choice',
    );
    expect(find.text(l10n.exhibitionDetailPoapProofTypeMarkerAttendance),
        findsOneWidget,
        reason: 'N434: the preview says a confirmed visit to the place counts');
    final titleField = find.descendant(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel,
      ),
      matching: find.byType(EditableText),
    );
    await tester.enterText(titleField, 'Updated attendance badge');
    await tester.pump();
    await _tap(tester, _next);

    expect(shows.badgeUpdates, 1);
    expect(shows.badgePayloads.single['enabled'], isTrue);
    expect(shows.badgePayloads.single['proofType'], 'marker_attendance');
  });

  testWidgets(
      'N435: title edits preserve an exhibition badge amount without KUB8',
      (tester) async {
    final shows = _Shows()
      ..badge = ExhibitionPoapStatus.fromJson({
        'exhibitionId': 'old-show',
        'poap': {
          'id': 'badge-1',
          'title': 'Opening badge',
          'rewardKub8': 24,
          'rarity': 'common',
        },
      });
    await _pump(
      tester,
      shows,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    await tester.enterText(_title, 'Renamed show');
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    expect(find.textContaining('KUB8'), findsNothing,
        reason: 'N435: the editor hides badge amounts');
    final titleField = find.descendant(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel,
      ),
      matching: find.byType(EditableText),
    );
    await tester.enterText(titleField, 'Updated attendance badge');
    await tester.pump();
    expect(find.textContaining('KUB8'), findsNothing,
        reason: 'N435: the preview hides badge amounts');
    await _tap(tester, _next);

    expect(shows.badgeUpdates, 1);
    expect(shows.badgePayloads.single['title'], 'Updated attendance badge');
    expect(shows.badgePayloads.single['rewardKub8'], 24,
        reason: 'N435: the stored amount is sent back unchanged');
  });

  testWidgets(
      'N436: an existing exhibition badge stays closed during a held read',
      (tester) async {
    final shows = _Shows()
      ..badgeReadStarted = Completer<void>()
      ..heldBadgeRead = Completer<ExhibitionPoapStatus?>();
    await _pump(
      tester,
      shows,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    await tester.runAsync(() async => shows.badgeReadStarted!.future);
    for (var i = 0; i < 3; i++) {
      await _tap(tester, _next);
    }
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    await _tap(tester, find.text(l10n.exhibitionCreatorAttendanceBadge));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel),
        findsNothing,
        reason: 'N436: the saved configuration is unknown until read ends');

    shows.heldBadgeRead!.complete(_configuredExhibitionBadge(proofType: null));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        find.descendant(
            of: find.byWidgetPredicate((widget) =>
                widget is CreatorTextBox &&
                widget.controller.text == 'Opening badge'),
            matching: find.byType(EditableText)),
        findsOneWidget,
        reason: 'N436: the stored badge opens after a successful read');
  });

  testWidgets('N436: a new exhibition badge opens without a server read',
      (tester) async {
    final shows = _Shows();
    await _pump(tester, shows);
    await tester.enterText(_title, 'New show');
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await _tap(tester, _next);
    }
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    await _tap(tester, find.text(l10n.exhibitionCreatorAttendanceBadge));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel),
        findsOneWidget,
        reason: 'N436: a new exhibition starts with an open badge row');
    expect(shows.badgeReadCount, 0);
  });

  testWidgets(
      'N436: a failed exhibition badge read stays closed until Retry reads',
      (tester) async {
    final shows = _Shows()..badgeReadError = Exception('Request failed: 503');
    await _pump(
      tester,
      shows,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    for (var i = 0; i < 3; i++) {
      await _tap(tester, _next);
    }
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget,
        reason: 'N436: an outage is not an empty badge');
    await _tap(tester, find.text(l10n.exhibitionCreatorAttendanceBadge));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel),
        findsNothing,
        reason: 'N436: an unread badge cannot be switched on');

    shows.badgeReadError = null;
    await _tap(tester, find.text(l10n.commonRetry));
    expect(shows.badgeReadCount, 2, reason: 'N436: Retry repeats the read');
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    await _tap(tester, find.text(l10n.exhibitionCreatorAttendanceBadge));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel),
        findsOneWidget,
        reason: 'N436: an empty successful answer opens the badge form');
  });

  testWidgets('N436: a 404 opens an empty exhibition badge form',
      (tester) async {
    final missing = _Shows()..badgeReadError = Exception('Request failed: 404');
    await _pump(
      tester,
      missing,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    for (var i = 0; i < 3; i++) {
      await _tap(tester, _next);
    }
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    expect(find.text(l10n.commonDidNotLoad), findsNothing,
        reason: 'N436: an explicit 404 means no badge exists');
    await _tap(tester, find.text(l10n.exhibitionCreatorAttendanceBadge));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel),
        findsOneWidget,
        reason: 'N436: a 404 opens an empty badge form');
  });

  testWidgets(
      'N436: an exhibition title save after a failed badge read writes no badge',
      (tester) async {
    final shows = _Shows()..badgeReadError = Exception('Request failed: 503');
    await _pump(
      tester,
      shows,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    await tester.enterText(_title, 'Renamed show');
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await _tap(tester, _next);
    }

    expect(shows.updates, 1);
    expect(shows.badgeUpdates, 0,
        reason: 'N436: unread badge state must not be overwritten');
  });

  testWidgets(
      'N436: disabling a long-titled exhibition badge omits its title and warning',
      (tester) async {
    const family = '\u{1f468}\u200d\u{1f469}\u200d\u{1f467}\u200d\u{1f466}';
    final title = '${List<String>.filled(94, 'a').join()}$family';
    final shows = _Shows()
      ..badge = ExhibitionPoapStatus.fromJson({
        'exhibitionId': 'old-show',
        'poap': {
          'id': 'badge-1',
          'title': title,
          'rarity': 'common',
        },
      });
    await _pump(
      tester,
      shows,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    for (var i = 0; i < 3; i++) {
      await _tap(tester, _next);
    }
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    await _tap(tester, find.text(l10n.exhibitionCreatorAttendanceBadge));
    expect(find.text(l10n.creatorPoapTitleTooLong), findsNothing,
        reason: 'N436: a disabled title is not validated');
    expect(find.text(l10n.creatorPoapTitleRequired), findsNothing,
        reason: 'N436: a disabled title does not show a required warning');
    await _tap(tester, _next);

    expect(shows.badgeUpdates, 1);
    expect(shows.badgePayloads.single['enabled'], isFalse);
    expect(shows.badgePayloads.single, isNot(contains('title')),
        reason: 'N436: disabling preserves the stored server title');
  });

  testWidgets('disabling a stored badge writes the disabled state once',
      (tester) async {
    final shows = _Shows()..badge = _configuredExhibitionBadge();
    await _pump(
      tester,
      shows,
      initial: const Exhibition(
        id: 'old-show',
        title: 'Saved show',
        myRole: 'owner',
        status: 'published',
      ),
    );
    await tester.enterText(_title, 'Renamed show');
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _next);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    await _tap(tester, find.text(l10n.exhibitionCreatorAttendanceBadge));
    await _tap(tester, _next);

    expect(shows.badgeUpdates, 1);
    expect(shows.badgePayloads.single['enabled'], isFalse);
  });

  for (final (locale, thisYear, nextYear) in [
    ('en', RegExp(r'^[A-Z][a-z]{2} 5 March$'), 'March 9'),
    ('sl', RegExp(r'^[a-z\u010d]{3}\., 5\. marec$'), 'marec 9'),
  ]) {
    testWidgets('a day of another year says its year, $locale', (tester) async {
      final year = DateTime.now().year;
      await _pump(tester, _Shows(),
          locale: locale,
          initial: Exhibition(
              id: 'old-show',
              title: 'Saved show',
              myRole: 'editor',
              status: 'published',
              startsAt: DateTime(year, 3, 5),
              endsAt: DateTime(9026, 3, 5)));
      await _tap(tester, _next);
      String day(String key) => tester
          .widgetList<Text>(find.descendant(
              of: find.byKey(ValueKey(key)), matching: find.byType(Text)))
          .last
          .data!;
      expect(day('show-opens'), matches(thisYear));
      expect(day('show-closes'), endsWith('${nextYear}026'));
    });
  }
  for (final (width, dark, locale) in [
    (390.0, false, 'en'),
    (390.0, true, 'sl'),
    (1440.0, false, 'en'),
    (1440.0, true, 'sl')
  ]) {
    testWidgets(
        'step two geometry and navigation at ${width}px, $locale, dark=$dark',
        (tester) async {
      final shows = _Shows()
        ..program.add(KubusEvent(
            id: 'opening',
            title: 'Opening',
            startsAt: DateTime(2026, 12, 12, 19)));
      final initial = Exhibition(
          id: 'old-show',
          title: 'Rooms for listening',
          myRole: 'editor',
          status: 'published',
          locationName: 'Cukrarna',
          description: 'Eight works that ask what a room sounds like.',
          startsAt: DateTime(2026, 12, 12),
          endsAt: DateTime(2027, 1, 20));
      await _pump(tester, shows,
          width: width, dark: dark, locale: locale, initial: initial);
      await _tap(tester, _next);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(ExhibitionCreatorScreen)))!;
      expect(
          find.text(
              l10n.creatorStepCount(2, 4, l10n.exhibitionCreatorScheduleTitle)),
          findsOneWidget);
      final title =
          tester.getTopLeft(find.text(l10n.exhibitionCreatorTitleLabel));
      final opens =
          tester.getTopLeft(find.text(l10n.exhibitionCreatorStartsLabel));
      final closes =
          tester.getTopLeft(find.text(l10n.exhibitionCreatorEndsLabel));
      expect(title.dx, closeTo(width == 390 ? 21 : 500, .5));
      // On the phone the fields begin under the rising word.
      if (width == 390) {
        expect(title.dy, inInclusiveRange(270, 300));
      } else {
        expect(title.dy, 40);
      }
      expect(opens.dy - title.dy, closeTo(98, .5));
      expect(closes.dy - title.dy, closeTo(width == 390 ? 196 : 98, .5));
      // One way back on the first step's page head and one close from here on.
      expect(find.byTooltip(l10n.commonClose), findsOneWidget);
      final toggle = tester.widget<TextButton>(
          find.widgetWithText(TextButton, l10n.exhibitionCreatorPublishDraft));
      expect(toggle.onPressed, isNull);
      const capture = String.fromEnvironment('SHOWS_CAPTURE_DIR');
      if (capture.isNotEmpty && !kIsWeb) {
        final root = tester.binding.rootElement!.renderObject!;
        await tester.runAsync(() async {
          final image =
              await (root.debugLayer! as OffsetLayer).toImage(root.paintBounds);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final dir = Directory(capture)..createSync(recursive: true);
          File('${dir.path}/creator-${width.toInt()}-$locale-${dark ? 'dark' : 'light'}.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
        });
      }
      expect(tester.takeException(), isNull);
    });
  }
}
