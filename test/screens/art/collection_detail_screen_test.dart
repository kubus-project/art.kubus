import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collection_record.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/artwork_cover_fallback.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_list.dart';
import 'package:art_kubus/widgets/creator/creator_kit.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'dart:async';

import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/account_session_fixture.dart';
import '../../support/island_harness.dart';

Finder get _more => find.byWidgetPredicate(
    (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.more);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('review 1', _review);

  testWidgets('public viewer sees collection actions without empty menu',
      (tester) async {
    final harness = _CollectionHarness();
    addTearDown(harness.dispose);

    await pumpWithIsland(
      tester,
      harness.app(const CollectionDetailScreen(collectionId: 'collection-1')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CreatorSubjectActionsButton), findsNothing);
    expect(_more, findsNothing);
    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byTooltip('Share'), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
  });

  testWidgets('public embedded collection hides the empty menu trigger',
      (tester) async {
    final harness = _CollectionHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const CollectionDetailScreen(
      collectionId: 'collection-1',
      embedded: true,
    )));
    await tester.pumpAndSettle();

    expect(_more, findsNothing);
    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byTooltip('Share'), findsOneWidget);
  });

  testWidgets('collection owner can open management actions', (tester) async {
    final harness = _CollectionHarness(owner: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const CollectionDetailScreen(
      collectionId: 'collection-1',
      embedded: true,
    )));
    await tester.pumpAndSettle();

    final menu = _more;
    expect(menu, findsOneWidget);
    await tester.tap(menu);
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('the phone cover stays on the content edge', (tester) async {
    final harness = _CollectionHarness();
    addTearDown(harness.dispose);
    _view(tester, const Size(390, 2000));

    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pumpAndSettle();

    final picture = tester.getRect(find.byType(HomePhoto));
    final name = tester.getRect(find.text('Public collection'));
    expect(picture.left, closeTo(21, .5));
    expect(picture.width, closeTo(348, .5));
    expect(picture.height, closeTo(196, .5));
    expect(name.top, greaterThan(picture.bottom));
    expect(name.left, picture.left);
    expect(tester.getRect(find.byTooltip('Save')).center.dx - 12,
        closeTo(picture.left, .5));
  });

  testWidgets('desktop collection opening and wall follow the drawing',
      (tester) async {
    final harness = _CollectionHarness(works: const [
      {'id': 'w1', 'title': 'First work'},
      {'id': 'w2', 'title': 'Second work'},
      {'id': 'w3', 'title': 'Third work'},
    ]);
    addTearDown(harness.dispose);
    _view(tester, const Size(1440, 1800));

    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pumpAndSettle();

    final picture = tester.getRect(
      find.byKey(const ValueKey<String>('record-opening-picture')),
    );
    final square = tester.getRect(
      find.byKey(const ValueKey<String>('record-opening-square')),
    );
    final save = tester.getRect(
      find.byKey(const ValueKey<String>('collection-save-action')),
    );
    final wall = tester.getRect(
      find.byKey(const ValueKey<String>('collection-artwork-wall')),
    );
    final worksTitle = tester.getRect(find.byWidgetPredicate(
      (widget) =>
          widget is KubusSquareTitle &&
          widget.title ==
              AppLocalizations.of(tester.element(find.byType(ArtworkWall)))!
                  .exhibitionCreatorWorksStep,
    ));
    expect(picture.left, closeTo(0, .01));
    expect(picture.top, closeTo(0, .01));
    expect(picture.width, closeTo(899, .01));
    expect(picture.height, closeTo(599, .01));
    expect(square.left, closeTo(144, .01));
    expect(square.top, closeTo(472, .01));
    expect(square.width, closeTo(254, .01));
    expect(square.height, closeTo(254, .01));
    expect(save.left, closeTo(920, .01));
    expect(save.width, closeTo(234, .01));
    expect(wall.left, closeTo(419, .01));
    expect(wall.top, closeTo(654, .01));
    expect(worksTitle.left, closeTo(144, .01));
    expect(worksTitle.top, closeTo(760, 1));
    expect(tester.getTopLeft(find.byTooltip('Share')).dy, closeTo(34, .01));
    expect(find.text('works'), findsOneWidget);
    // The number and its word stand on the square's left edge.
    expect(tester.getTopLeft(find.text('3')).dx, closeTo(165, 1));
    expect(tester.getTopLeft(find.text('works')).dx, closeTo(165, 1));
    // Equal 4:5 pictures, each column lower than the one before.
    final tiles = [
      for (final title in ['First work', 'Second work', 'Third work'])
        tester.getRect(find
            .ancestor(
                of: find.text(title), matching: find.byType(KubusPressable))
            .first),
    ];
    expect(tiles[1].width, closeTo(tiles[0].width, .5));
    expect(tiles[2].width, closeTo(tiles[0].width, .5));
    expect(tiles[1].top - tiles[0].top, closeTo(34, .5));
    expect(tiles[2].top - tiles[1].top, closeTo(34, .5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop collection scales at 1024 with large text',
      (tester) async {
    final harness = _CollectionHarness(works: const [
      {'id': 'w1', 'title': 'First work'},
    ]);
    addTearDown(harness.dispose);
    _view(tester, const Size(1024, 1500));

    await tester.pumpWidget(harness.app(MediaQuery(
      data: const MediaQueryData(
        size: Size(1024, 1500),
        textScaler: TextScaler.linear(2),
      ),
      child: const CollectionDetailScreen(collectionId: 'collection-1'),
    )));
    await tester.pumpAndSettle();

    final picture = tester.getRect(
      find.byKey(const ValueKey<String>('record-opening-picture')),
    );
    expect(picture.left, closeTo(0, .01));
    expect(picture.width, lessThan(899));
    expect(tester.takeException(), isNull);
  });

  testWidgets('works keep the record order, a missing picture keeps its place',
      (tester) async {
    final harness = _CollectionHarness(works: const [
      {'id': 'w1', 'title': 'River notes', 'artistName': 'Maja Novak'},
      {'id': '', 'title': 'No address'},
      {'id': 'w3', 'title': 'Passage'},
    ]);
    addTearDown(harness.dispose);
    _view(tester, const Size(390, 2000));

    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pumpAndSettle();

    final first = tester.getTopLeft(find.text('River notes'));
    final second = tester.getTopLeft(find.text('No address'));
    final third = tester.getTopLeft(find.text('Passage'));
    expect(first.dx, lessThan(second.dx));
    // The word falls: the left picture of a pair stands lower.
    expect(first.dy, greaterThan(second.dy));
    expect(third.dy, greaterThan(first.dy));
    expect(find.byType(ArtworkCoverFallback), findsNWidgets(4));
    expect(find.text('Maja Novak'), findsOneWidget);
    final inert = tester.widget<KubusPressable>(find.ancestor(
        of: find.text('No address'), matching: find.byType(KubusPressable)));
    expect(inert.onPressed, isNull);
  });

  testWidgets('nothing is named before the server has answered',
      (tester) async {
    final harness = _CollectionHarness(
        answer: Completer<Map<String, dynamic>>().future, seed: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(KubusSearchLoading), findsOneWidget);
    expect(find.text(l10n.userProfileCollectionFallbackTitle), findsNothing);
    expect(find.byTooltip('Save'), findsNothing);
  });

  testWidgets('another record under the asked id is unavailable, not shown',
      (tester) async {
    final harness = _CollectionHarness(
        answer: Future.value({'id': 'other', 'name': 'Somebody else'}),
        seed: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text('Somebody else'), findsNothing);
    expect(find.text(l10n.userProfileCollectionFallbackTitle), findsNothing);
    expect(find.text(l10n.commonRetry), findsOneWidget);
  });

  testWidgets('a remembered record stays up with a quiet warning',
      (tester) async {
    final harness = _CollectionHarness(
        loadError: const BackendApiRequestException(
            statusCode: 503, path: '/api/collections/collection-1'),
        seed: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text('Public collection'), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
  });

  testWidgets(
      'embedded under a sub-screen with the same title: the name appears once',
      (tester) async {
    final harness = _CollectionHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(
      DesktopShellScope(
        pushScreen: (_) {},
        popScreen: () {},
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: true,
        child: const DesktopSubScreen(
          title: 'Public collection',
          child: CollectionDetailScreen(
            collectionId: 'collection-1',
            embedded: true,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      find.text('Public collection'),
      findsOneWidget,
      reason: 'the embedded record heading owns the name',
    );
  });

  testWidgets(
      'a 404 for the collection is a not-found takeover, not a failed one',
      (tester) async {
    final harness = _CollectionHarness(
      loadError: const BackendApiRequestException(
        statusCode: 404,
        path: '/api/collections/collection-1',
      ),
    );
    addTearDown(harness.dispose);
    harness.takeover.seed(
      initialUri: Uri.parse('/en/collections/collection-1'),
      target: ShareDeepLinkTarget(
        type: ShareEntityType.collection,
        id: 'collection-1',
        localeCode: 'en',
      ),
    );

    await tester.pumpWidget(harness.app(
      const CollectionDetailScreen(collectionId: 'collection-1'),
    ));
    await tester.pumpAndSettle();

    expect(harness.takeover.isResolvedNotFound, isTrue);
    expect(harness.takeover.isFailed, isFalse);
    // A removed collection shows the owner's copy, not the failed-to-load text, and no retry (ruling 27).
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
    expect(find.text(l10n.collectionDetailLoadFailedMessage), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
  });

  testWidgets('another failure of the collection read is a failed takeover',
      (tester) async {
    final harness = _CollectionHarness(
      loadError: const BackendApiRequestException(
        statusCode: 500,
        path: '/api/collections/collection-1',
      ),
    );
    addTearDown(harness.dispose);
    harness.takeover.seed(
      initialUri: Uri.parse('/en/collections/collection-1'),
      target: ShareDeepLinkTarget(
        type: ShareEntityType.collection,
        id: 'collection-1',
        localeCode: 'en',
      ),
    );

    await tester.pumpWidget(harness.app(
      const CollectionDetailScreen(collectionId: 'collection-1'),
    ));
    await tester.pumpAndSettle();

    expect(harness.takeover.isFailed, isTrue);
    expect(harness.takeover.isResolvedNotFound, isFalse);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(PublicEntityNotFoundBody), findsNothing);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsWidgets);
  });
}

void _review() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  Map<String, dynamic> record({int count = 0, List<Object> works = const []}) =>
      {
        'id': 'collection-1',
        'name': 'Public collection',
        'artwork_count': count,
        'artworks': works,
      };
  Future<void> open(WidgetTester tester, _CollectionHarness harness,
      {Widget? child, Size size = const Size(390, 2000)}) async {
    addTearDown(harness.dispose);
    _view(tester, size);
    await tester.pumpWidget(harness.app(
        child ?? const CollectionDetailScreen(collectionId: 'collection-1')));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('3: no "No artworks yet" while the works are read',
      (tester) async {
    final harness = _CollectionHarness(
        answer: Completer<Map<String, dynamic>>().future, seed: false);
    harness.collections.seedPublicPresentation(const {
      'id': 'collection-1',
      'title': 'Public collection',
      'itemCount': 12,
    });
    await open(tester, harness);
    expect(find.text(l10n.collectionDetailNoArtworksYet), findsNothing);
    expect(find.byType(KubusSearchLoading), findsOneWidget);
  });

  for (final size in const [Size(390, 844), Size(1440, 1200)]) {
    testWidgets('a preview without a count claims no number (${size.width})',
        (tester) async {
      for (final fails in [false, true]) {
        final harness = _CollectionHarness(
            answer: fails ? null : Completer<Map<String, dynamic>>().future,
            loadError: fails
                ? const BackendApiRequestException(
                    statusCode: 503, path: '/api/collections/collection-1')
                : null,
            seed: false);
        harness.collections.seedPublicPresentation(const {
          'id': 'collection-1',
          'title': 'Public collection',
        });
        await open(tester, harness, size: size);
        expect(find.textContaining('Public collection'), findsWidgets);
        expect(find.text('0'), findsNothing);
        expect(find.text(l10n.homeBoardWorks(0)), findsNothing);
        expect(find.text(l10n.collectionDetailNoArtworksYet), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }

  testWidgets('3 and 12: after a failed read only the ruled line stands',
      (tester) async {
    final harness = _CollectionHarness(
        loadError: const BackendApiRequestException(
            statusCode: 503, path: '/api/collections/collection-1'),
        seed: false);
    harness.collections.seedPublicPresentation(const {
      'id': 'collection-1',
      'title': 'Public collection',
      'itemCount': 12,
    });
    await open(tester, harness);
    expect(find.text(l10n.collectionDetailNoArtworksYet), findsNothing);
    expect(find.text(l10n.exhibitionCreatorWorksStep), findsNothing);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
  });

  testWidgets('12: a failed read without a record', (tester) async {
    await open(
        tester,
        _CollectionHarness(
            loadError: const BackendApiRequestException(
                statusCode: 503, path: '/api/collections/collection-1')));
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.collectionDetailLoadFailedMessage), findsNothing);
  });

  testWidgets('5: a record cleared by signing in is read again',
      (tester) async {
    final harness = _CollectionHarness();
    await open(tester, harness);
    harness.collections.clearAccountScopedState();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Public collection'), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
  });

  testWidgets('16: a collection that is gone is not shown from cache',
      (tester) async {
    await open(
        tester,
        _CollectionHarness(
            loadError: const BackendApiRequestException(
                statusCode: 404, path: '/api/collections/collection-1'),
            seed: true));
    expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
    expect(find.text('Public collection'), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
  });

  for (final cached in [false, true]) {
    testWidgets('a private collection is gone, not retried (cached=$cached)',
        (tester) async {
      await open(
          tester,
          _CollectionHarness(
              loadError: const BackendApiRequestException(
                  statusCode: 403, path: '/api/collections/collection-1'),
              seed: cached));
      expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
      expect(find.text('Public collection'), findsNothing);
      expect(find.text(l10n.commonRetry), findsNothing);
      expect(find.text(l10n.commonDidNotLoad), findsNothing);
    });
  }

  for (final theme in [ThemeData.light(), ThemeData.dark()]) {
    testWidgets('delete is drawn destructive (${theme.brightness.name})',
        (tester) async {
      final harness = _CollectionHarness(owner: true);
      addTearDown(harness.dispose);
      await tester.pumpWidget(harness.app(
          const CollectionDetailScreen(collectionId: 'collection-1'),
          theme: theme));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CreatorSubjectActionsButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonDelete));
      await tester.pumpAndSettle();
      final button = find.widgetWithText(ElevatedButton, l10n.commonDelete);
      final roles = KubusColorRoles.of(tester.element(button));
      final style = tester.widget<ElevatedButton>(button).style!;
      final fill = style.backgroundColor!.resolve(<WidgetState>{})!;
      final word = style.foregroundColor?.resolve(<WidgetState>{});
      expect(fill, roles.destructive);
      expect(word, roles.onDestructive);
      expect(_contrast(fill, word!), greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('14: embedded on a wide page outside the shell keeps one Back',
      (tester) async {
    final harness =
        _CollectionHarness(answer: Future.value(record()), seed: false);
    addTearDown(harness.dispose);
    _view(tester, const Size(1440, 1200));
    await tester.pumpWidget(harness.app(Builder(
        builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const CollectionDetailScreen(
                    collectionId: 'collection-1', embedded: true))),
            child: const Text('open')))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back'), findsOneWidget);
  });

  testWidgets('17: the artist credit link is at least 48 high', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
            body: Align(
                child: CollectionArtworkCredit(
                    artwork: CollectionArtworkRecord(
                        id: 'w1',
                        title: 'River notes',
                        artistName: 'Maja Novak',
                        authorProfile: ArtworkAuthorProfile(
                            profileId: 'p1',
                            username: 'maja',
                            displayName: 'Maja Novak')))))));
    expect(
        tester.getSize(find.byType(InkWell)).height, greaterThanOrEqualTo(48));
  });
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void _view(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

class _CollectionHarness {
  _CollectionHarness({
    bool owner = false,
    Object? loadError,
    bool? seed,
    List<Map<String, dynamic>> works = const [],
    Future<Map<String, dynamic>>? answer,
  })  : collections = CollectionsProvider(
          api: _FakeBackendApiService(
              loadError: loadError, works: works, answer: answer),
        ),
        wallet = WalletProvider(deferInit: true),
        savedItems = SavedItemsProvider(),
        takeover = PublicEntityTakeoverProvider(),
        collab = CollabProvider(api: _FakeCollabApi()),
        profile = ProfileProvider() {
    // A collection that must be read from the API is not seeded: its load decides the outcome.
    if (seed ?? loadError == null) {
      collections.seedPublicPresentation(const <String, dynamic>{
        'id': 'collection-1',
        'title': 'Public collection',
        'itemCount': 0,
      });
    }
    if (owner) {
      wallet.setCurrentWalletAddressForTesting('owner-wallet');
      // The owner is the signed-in account behind a live session.
      AccountSessionFixture.start(
        accountId: 'owner-account',
        wallet: 'owner-wallet',
      );
      addTearDown(AccountSessionFixture.end);
      profile.setCurrentUser(UserProfile(
        id: 'owner-account',
        userId: 'owner-account',
        walletAddress: 'owner-wallet',
        username: 'owner',
        displayName: 'Owner',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ));
    }
  }

  final CollectionsProvider collections;
  final WalletProvider wallet;
  final SavedItemsProvider savedItems;
  final PublicEntityTakeoverProvider takeover;
  final CollabProvider collab;
  final ProfileProvider profile;

  Widget app(Widget child, {ThemeData? theme}) => MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionsProvider>.value(value: collections),
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ChangeNotifierProvider<SavedItemsProvider>.value(value: savedItems),
          ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
            value: takeover,
          ),
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          // The phone island of the page reads the unread count.
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: MaterialApp(
          theme: theme,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: child,
        ),
      );

  void dispose() {
    collections.dispose();
    wallet.dispose();
    savedItems.dispose();
    takeover.dispose();
    collab.dispose();
    profile.dispose();
  }
}

class _FakeBackendApiService implements BackendApiService {
  _FakeBackendApiService({this.loadError, this.works = const [], this.answer});

  final List<Map<String, dynamic>> works;
  final Future<Map<String, dynamic>>? answer;

  /// What the collection read fails with, when it is set.
  final Object? loadError;

  @override
  Future<Map<String, dynamic>> getCollection(String collectionId) async {
    final error = loadError;
    if (error != null) throw error;
    if (answer != null) return answer!;
    return <String, dynamic>{
      'id': collectionId,
      'name': 'Public collection',
      'wallet_address': 'owner-wallet',
      'is_public': true,
      'artwork_count': works.length,
      'artworks': works,
    };
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCollabApi implements CollabApi {
  @override
  Future<List<CollabMember>> listCollaborators(
    String entityType,
    String entityId,
  ) async =>
      <CollabMember>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
