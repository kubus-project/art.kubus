import 'dart:async';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/widgets/artwork_detail/artwork_detail_page.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/artwork_comment.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/artwork_ar_config_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_session_fixture.dart';

const captureKey = Key('artwork-capture');
const artworkKey = 'work-2';
const marker = 'aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const longName = 'The garden on the wall beneath the last lamp in the old city';
String photo(int i) => 'https://example.test/work-$i.jpg';

class ArtworkPageViewer extends ProfileProvider {
  ArtworkPageViewer(this.owner, {bool? signedIn})
      : signedIn = signedIn ?? owner;
  bool owner;
  bool signedIn;

  /// The session is there, its profile is still being read.
  bool arriving = false;

  @override
  bool get isAccountProfileHydrationPending => arriving;

  @override
  void signOut() {
    owner = false;
    signedIn = false;
    notifyListeners();
  }

  @override
  bool get isSignedIn => signedIn;
  @override
  bool isCurrentAccount(String? id) =>
      signedIn && owner && id == 'fixture-owner';
}

class _Place extends PublicEntityTakeoverProvider {
  _Place(this.place);
  final String? place;
  @override
  String? publicPlaceLabelForCanonicalPath(
          {required String type,
          required String id,
          required String pathname}) =>
      place;
}

class _Saved extends SavedItemsProvider {
  _Saved(this.answer);
  final Future<void>? answer;

  @override
  Future<void> hydrateSavedStatus(
      {required SavedItemType type, required Iterable<String> ids}) async {
    await answer;
  }
}

class _Wallet extends WalletProvider {
  _Wallet(this.network, {this.signerReady = false}) : super(deferInit: true);
  final String network;
  final bool signerReady;

  @override
  String get currentSolanaNetwork => network;

  @override
  String? get currentWalletAddress =>
      signerReady ? 'fixture-owner' : super.currentWalletAddress;

  @override
  WalletAuthoritySnapshot get authority => signerReady
      ? const WalletAuthoritySnapshot(
          state: WalletAuthorityState.localSignerReady,
          signerSource: WalletSignerSource.local,
          walletAddress: 'fixture-owner',
          hasLocalSigner: true,
          hasExternalSigner: false,
          externalWalletConnected: false,
          externalWalletName: null,
          hasEncryptedBackup: false,
          encryptedBackupStatusKnown: true,
          hasPasskeyProtection: false,
          mnemonicBackupRequired: false,
          recoveryNeeded: false,
        )
      : super.authority;
}

class VisitProviderFake extends AttendanceProvider {
  VisitProviderFake(this.calls);
  final List<String> calls;
  Completer<void>? confirmBarrier;
  @override
  Future<AttendanceConfirmDto?> confirmAttendance(String markerId) async {
    calls.add('visit:$markerId');
    await confirmBarrier?.future;
    return null;
  }
}

class _People extends CollabProvider {
  _People(this.calls, {this.members = const <CollabMember>[]});
  final List<String> calls;
  final List<CollabMember> members;

  @override
  List<CollabMember> collaboratorsFor(String entityType, String entityId) =>
      members;

  @override
  Future<List<CollabMember>> loadCollaborators(
    String entityType,
    String entityId, {
    bool refresh = true,
    bool showLoadingIndicator = true,
  }) async {
    calls.add('members:$entityType:$entityId');
    return members;
  }
}

// Inspect the destination widget at the Navigator boundary. Unrelated feature
// screens own their own providers and tests.
class _RouteProbe extends NavigatorObserver {
  _RouteProbe(this.pages);
  final List<Widget> pages;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null || route is! MaterialPageRoute) return;
    pages.add(route.builder(navigator!.context));
    scheduleMicrotask(() {
      if (route.isActive) navigator!.removeRoute(route);
    });
  }
}

class SampleProvider extends ArtworkProvider {
  late ArtworkPageViewer viewer;
  late VisitProviderFake visit;
  Completer<void>? postBarrier;
  Completer<void>? likeBarrier;
  List<CollabMember> collaborators = const <CollabMember>[];
  final destinations = <Widget>[];
  Completer<void>? readBarrier;
  bool offline = false,
      failStaleReadOnAccountChange = false,
      threadFailed = false;
  Completer<void>? publishBarrier;
  Completer<void>? saveBarrier;
  int publishCallCount = 0;
  @override
  Future<Artwork?> publishArtwork(String artworkId) async {
    publishCallCount++;
    calls.add('publish:$artworkId');
    await publishBarrier?.future;
    final current = getArtworkById(artworkId);
    if (current == null) return null;
    final published = current.copyWith(isPublic: true);
    addOrUpdateArtwork(published);
    return published;
  }

  /// The made-up server keeps no 3D records, unless a test puts some in.
  @override
  Future<ArtworkSpatialHistory> loadSpatialHistory(String artworkId,
          {bool refresh = false}) async =>
      spatialHistoryFor(artworkId) ?? const ArtworkSpatialHistory(history: []);

  @override
  String? commentLoadError(String artworkId) =>
      threadFailed ? 'unavailable' : null;
  final map = MapDeepLinkProvider();
  final calls = <String>[];
  List<ArtworkComment> discussion = [];
  @override
  Future<void> loadComments(String artworkId, {bool force = false}) async {
    calls.add(force ? 'refresh' : 'read');
    if (droppedReads > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
      droppedReads--;
      notifyListeners();
    }
    if (force && threadFailed) {
      threadFailed = false;
      notifyListeners();
    }
  }

  /// Reads whose answer is thrown away, as after an account change.
  int droppedReads = 0;
  @override
  bool commentsKnown(String artworkId) =>
      droppedReads == 0 && calls.any((c) => c == 'read' || c == 'refresh');
  @override
  List<ArtworkComment> getComments(String artworkId) =>
      droppedReads > 0 ? const [] : discussion;
  @override
  Future<void> incrementViewCount(String artworkId) async {
    calls.add('view');
  }

  @override
  Future<Artwork?> refreshArtworkDetailMetadata(String artworkId) async {
    final wasSignedIn = viewer.isSignedIn;
    await readBarrier?.future;
    if (failStaleReadOnAccountChange && wasSignedIn && !viewer.isSignedIn) {
      throw Exception('Connection refused after account switch');
    }
    if (offline) throw Exception('Connection refused');
    return getArtworkById(artworkId);
  }

  @override
  Future<void> toggleLike(String artworkId) async {
    calls.add('like:$artworkId');
    await likeBarrier?.future;
  }

  @override
  Future<void> toggleArtworkSaved(String artworkId) async {
    calls.add('save:$artworkId');
    await saveBarrier?.future;
  }

  bool failReact = false;
  @override
  Future<void> toggleCommentLike(String artworkId, String commentId) async {
    calls.add('react:$commentId');
    if (failReact) throw StateError('not sent');
  }

  @override
  Future<void> editArtworkComment(
      {required String artworkId,
      required String commentId,
      required String content}) async {
    calls.add('edit:$commentId:$content');
  }

  @override
  Future<bool> deleteArtworkComment(
      {required String artworkId, required String commentId}) async {
    calls.add('delete:$commentId');
    return true;
  }

  bool failPost = false;
  @override
  Future<void> addComment(
      {required String artworkId,
      required String content,
      String? parentCommentId}) async {
    calls.add('post:$parentCommentId:$content');
    await postBarrier?.future;
    if (failPost) throw Exception('Connection refused');
  }
}

Future<SampleProvider> showWork(WidgetTester tester, Size size,
    {bool sl = false,
    bool sparse = false,
    SampleProvider? sample,
    ValueListenable<Object>? screenIdentity,
    ValueListenable<bool>? coveredPage,
    ActivationPromptProvider? activationPromptProvider,
    PendingActionProvider? pendingActionProvider,
    bool remountDetailPages = false,
    UserProfile? initialProfile,
    String accountId = 'fixture-owner',
    bool duplicateDetailPages = false,
    bool inspectRoutes = false,
    bool arDraft = false,
    String? description,
    String network = 'devnet',
    bool dark = false,
    bool long = false,
    double scale = 1,
    bool chrome = false,
    List<ui.Image>? images,
    int extras = 3,
    bool unknownFacts = false,
    bool fail = false,
    String? name,
    bool edited = false,
    String? recordedPlace,
    bool signerReady = false,
    List<ArtMarker>? nearby,
    bool noPosition = false,
    bool noPhoto = false,
    bool? viewerOwns,
    bool? viewerSignedIn,
    bool walletlessOwner = false,
    bool viewerArriving = false,
    Future<void>? savedAnswer,
    int spatialCaptureCount = 0,
    List<ArtworkComment>? thread,
    String? category,
    String? year}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  SharedPreferences.setMockInitialValues({});
  // "Close by" reads nothing unless a test gives it works.
  ArtworkDetailPage.closeByReaderForTesting =
      (center) async => nearby ?? const <ArtMarker>[];
  ArtworkDetailPage.closeByBlockedForTesting = () async => <String>{};
  addTearDown(() {
    ArtworkDetailPage.closeByReaderForTesting = null;
    ArtworkDetailPage.closeByBlockedForTesting = null;
  });
  if (!sparse) {
    AccountSessionFixture.start(accountId: accountId);
    addTearDown(AccountSessionFixture.end);
  }
  final desktop = size.width >= 1024;
  final profile = ArtworkPageViewer(
    !walletlessOwner && (viewerOwns ?? !sparse),
    signedIn: walletlessOwner ? true : viewerSignedIn,
  )..arriving = viewerArriving;
  if (initialProfile != null) profile.setCurrentUser(initialProfile);
  final provider = sample ?? SampleProvider();
  provider.viewer = profile;
  Widget buildShell(Widget child, Object identity, bool covered) =>
      DesktopShellScope(
        currentScreenIdentity: identity,
        pushScreen: provider.destinations.add,
        pushScreenReturningIdentity: (screen) {
          provider.destinations.add(screen);
          return screen;
        },
        removeScreen: (identity) {
          final index = provider.destinations
              .indexWhere((screen) => identical(screen, identity));
          if (index < 0) return false;
          provider.destinations.removeAt(index);
          return true;
        },
        popScreen: () => provider.calls.add('back'),
        navigateToRoute: (route) => provider.calls.add(route),
        openNotifications: () {},
        openFunctionsPanel: (_, {content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: true,
        pagesAbove: covered ? 1 : 0,
        child: KeyedSubtree(key: ObjectKey(identity), child: child),
      );
  Widget shell(Widget child, Object identity) {
    final coverage = coveredPage;
    if (coverage == null) return buildShell(child, identity, false);
    return ValueListenableBuilder<bool>(
      valueListenable: coverage,
      builder: (context, covered, _) => buildShell(child, identity, covered),
    );
  }

  final attendance = VisitProviderFake(provider.calls)
    ..bindAuthContext(identityOwner: profile, walletAddress: 'fixture-owner')
    ..updateProximity(
        markerId: marker,
        lat: 46.051,
        lng: 14.5088,
        distanceMeters: 10,
        activationRadiusMeters: 50,
        requiresProximity: true,
        timestampMs: DateTime.now().millisecondsSinceEpoch);
  provider.visit = attendance;
  attendance.stateFor(marker).challenge = AttendanceChallengeDto(
      alreadyAttended: false,
      challengeToken: 'fake',
      expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 1)));
  final date = DateTime(2026, 12, 12);
  if (!sparse) {
    for (var i = 0; i <= extras; i++) {
      final key = NetworkImage(photo(i));
      imageCache.evict(key);
      if (fail) continue;
      final image = images?[i].clone() ??
          await tester.runAsync(() async {
            final recorder = ui.PictureRecorder();
            Canvas(recorder);
            return recorder.endRecording().toImage(4, 6);
          });
      imageCache.putIfAbsent(
          key,
          () => OneFrameImageStreamCompleter(
              Future.value(ImageInfo(image: image!))));
    }
    provider.discussion = [
      ArtworkComment(
          id: 'first',
          artworkId: artworkKey,
          userId: edited ? 'fixture-owner' : '',
          userName: 'Neža',
          content: sl
              ? 'Šele z druge strani trga sem videla ves gozd.'
              : 'I had to step back to see the whole forest.',
          createdAt: DateTime.now().subtract(const Duration(days: 2)),
          likesCount: 3,
          isEdited: edited,
          originalContent: edited ? 'Earlier observation' : null),
      ArtworkComment(
          id: 'second',
          artworkId: artworkKey,
          userId: '',
          userName: 'Lan',
          content: sl
              ? 'Vedno znova opazim ovinek na poti.'
              : 'I keep coming back to the bend in the path.',
          createdAt: DateTime.now().subtract(const Duration(days: 5)))
    ];
  }
  if (thread != null) provider.discussion = thread;
  provider.seedArtworksForTesting([
    Artwork(
        id: artworkKey,
        title: name ??
            (sparse
                ? ''
                : long
                    ? longName
                    : 'Vrt na zidu'),
        artist: sparse ? '' : 'Miron Milić',
        authorProfile: sparse
            ? null
            : const ArtworkAuthorProfile(
                profileId: 'maker', username: '', displayName: 'Miron Milić'),
        walletAddress: walletlessOwner ? null : 'fixture-owner',
        viewerIsOwner: walletlessOwner ? true : null,
        description: description ??
            (sparse
                ? ''
                : sl
                    ? 'Poglej, kam vodi pot. Na obeh straneh svetilke iz ometa raste gozd.'
                    : 'Look closely at the path. On either side of the lamp, a forest grows out of the plaster.'),
        imageUrl: sparse || noPhoto ? null : photo(0),
        galleryUrls: [
          if (!sparse)
            for (int i = 1; i <= extras; i++) photo(i)
        ],
        galleryMeta: [
          if (!sparse)
            for (int i = 1; i <= extras; i++)
              {
                'url': photo(i),
                'caption': (sl
                    ? ['Streha', 'Listje', 'Podpis']
                    : ['Roofline', 'Leaves', 'Signature'])[i - 1],
                'author': 'Mique Multipraktik',
                'sourceUrl': 'StreetArtNews'
              }
        ],
        metadata: sparse
            ? null
            : {
                'imageAuthor': 'Mique Multipraktik',
                'imageSourceUrl': 'StreetArtNews',
                if (recordedPlace != null) 'locationName': recordedPlace,
                if (year != null) 'year': year
              },
        position: sparse || noPosition
            ? const LatLng(0, 0)
            : const LatLng(46.051, 14.5088),
        rewards: 0,
        createdAt: date,
        hasCreatedAt: !unknownFacts,
        category: category ??
            (sparse
                ? 'General'
                : sl
                    ? 'Stenska poslikava · 2017 · SAMPLE'
                    : 'Mural · 2017 · SAMPLE'),
        viewsCount: unknownFacts
            ? null
            : sparse
                ? 6
                : 412,
        discoveryCount: unknownFacts
            ? null
            : sparse
                ? 0
                : 31,
        likesCount: unknownFacts
            ? null
            : sparse
                ? 0
                : 18,
        commentsCount: unknownFacts ? null : provider.discussion.length,
        spatialCaptureCount: spatialCaptureCount,
        arEnabled: !sparse,
        arStatus: (inspectRoutes || arDraft)
            ? ArtworkArStatus.draft
            : ArtworkArStatus.ready,
        averageRating: unknownFacts
            ? null
            : sparse
                ? null
                : 4.8,
        ratingsCount: unknownFacts
            ? null
            : sparse
                ? 0
                : 12,
        tags: sparse ? [] : ['drevo', 'Ljubljana'])
  ]);
  final page = desktop
      ? const DesktopArtworkDetailScreen(
          artworkId: artworkKey, attendanceMarkerId: marker)
      : const ArtDetailScreen(
          artworkId: artworkKey, attendanceMarkerId: marker);
  final secondPage = desktop
      ? const DesktopArtworkDetailScreen(
          artworkId: artworkKey, attendanceMarkerId: marker)
      : const ArtDetailScreen(
          artworkId: artworkKey, attendanceMarkerId: marker);
  await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider<CollabProvider>(
            create: (_) =>
                _People(provider.calls, members: provider.collaborators)),
        ChangeNotifierProvider<MapDeepLinkProvider>.value(value: provider.map),
        ChangeNotifierProvider<ArtworkProvider>.value(value: provider),
        ChangeNotifierProvider<ArtworkArConfigProvider>(
            create: (_) => ArtworkArConfigProvider()),
        ChangeNotifierProvider<AttendanceProvider>.value(value: attendance),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        if (pendingActionProvider != null)
          ChangeNotifierProvider<PendingActionProvider>.value(
              value: pendingActionProvider),
        ChangeNotifierProvider<NotificationProvider>(
            create: (_) => NotificationProvider()),
        ChangeNotifierProvider<MainTabProvider>(
            create: (_) => MainTabProvider()),
        if (activationPromptProvider != null)
          ChangeNotifierProvider<ActivationPromptProvider>.value(
              value: activationPromptProvider),
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => _Wallet(network, signerReady: signerReady)),
        ChangeNotifierProvider<PublicEntityTakeoverProvider>(
            create: (_) => _Place(sparse || recordedPlace != null
                ? null
                : sl
                    ? 'Vodnikov trg, Ljubljana'
                    : 'Vodnik Square, Ljubljana')),
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => _Saved(savedAnswer))
      ],
      child: MaterialApp(
          navigatorObservers: [
            if (inspectRoutes) _RouteProbe(provider.destinations)
          ],
          locale: Locale(sl ? 'sl' : 'en'),
          theme: ThemeData(
              // The app's own text face: a machine without Roboto would
              // otherwise measure placeholder boxes.
              fontFamily: 'Sofia Sans',
              brightness: dark ? Brightness.dark : Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routes: {
            '/ar': (_) => const Scaffold(body: Text('scanner destination'))
          },
          home: Builder(builder: (context) {
            final l = AppLocalizations.of(context)!;
            Widget plate(List<KubusPlace> places) => KubusIsland(
                key: Key(places.first == KubusPlace.map
                    ? 'work-nav'
                    : 'work-secondary'),
                entries: [
                  for (final p in places)
                    KubusIslandEntry(
                        place: p,
                        label: p.label(l),
                        selected: p == KubusPlace.map)
                ],
                onPressed: (_) {},
                onOpen: () {},
                semanticLabel: 'places',
                axis: desktop ? Axis.vertical : Axis.horizontal);
            return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                    textScaler: TextScaler.linear(scale)),
                child: RepaintBoundary(
                    key: captureKey,
                    child: Material(
                        child: Stack(children: [
                      if (screenIdentity == null)
                        shell(
                          DesktopSubScreen(
                            title: 'Vrt na zidu',
                            child: duplicateDetailPages
                                ? _ArtworkDetailPageSwitcher(
                                    first: page,
                                    second: secondPage,
                                    remount: remountDetailPages,
                                  )
                                : page,
                          ),
                          provider,
                        )
                      else
                        ValueListenableBuilder<Object>(
                          valueListenable: screenIdentity,
                          builder: (context, identity, child) =>
                              shell(child!, identity),
                          child: DesktopSubScreen(
                            title: 'Vrt na zidu',
                            child: duplicateDetailPages
                                ? _ArtworkDetailPageSwitcher(
                                    first: page,
                                    second: secondPage,
                                    remount: remountDetailPages,
                                  )
                                : page,
                          ),
                        ),
                      if (chrome && desktop)
                        Positioned(
                            left: 40,
                            top: (size.height - 469) ~/ 2 + 0.0,
                            child: Column(children: [
                              plate(KubusPlace.main),
                              const SizedBox(height: 21),
                              plate(KubusPlace.beside
                                  .where((p) =>
                                      p !=
                                      (sparse
                                          ? KubusPlace.invites
                                          : KubusPlace.wallet))
                                  .toList())
                            ])),
                      if (chrome && !desktop)
                        Positioned(
                            left: 0,
                            right: 0,
                            bottom: 21,
                            child: Center(child: plate(KubusPlace.main)))
                    ]))));
          }))));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return provider;
}

class _ArtworkDetailPageSwitcher extends StatefulWidget {
  const _ArtworkDetailPageSwitcher({
    required this.first,
    required this.second,
    this.remount = false,
  });

  final Widget first;
  final Widget second;
  final bool remount;

  @override
  State<_ArtworkDetailPageSwitcher> createState() =>
      _ArtworkDetailPageSwitcherState();
}

class _ArtworkDetailPageSwitcherState
    extends State<_ArtworkDetailPageSwitcher> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      KeyedSubtree(
        key: const ValueKey('artwork-page-one'),
        child: widget.first,
      ),
      KeyedSubtree(
        key: const ValueKey('artwork-page-two'),
        child: widget.second,
      ),
    ];
    return Column(
      children: [
        Row(
          children: [
            TextButton(
              key: const Key('artwork-page-first'),
              onPressed: () => setState(() => _index = 0),
              child: const Text('Page one'),
            ),
            TextButton(
              key: const Key('artwork-page-second'),
              onPressed: () => setState(() => _index = 1),
              child: const Text('Page two'),
            ),
          ],
        ),
        Expanded(
          child: widget.remount
              ? children[_index]
              : IndexedStack(index: _index, children: children),
        ),
      ],
    );
  }
}
