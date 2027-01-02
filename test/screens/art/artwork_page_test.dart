import 'dart:async';
import 'dart:ui' as ui;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/record_page_memory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/screens/art/artwork_edit_screen.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as wide;
import 'package:art_kubus/screens/web3/artist/artwork_ar_manager_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/artwork_detail/artwork_detail_page.dart';
import 'package:art_kubus/widgets/collaboration_panel.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/kubus_whole_words.dart';
import 'package:art_kubus/widgets/detail/place_square.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_opened_page.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/account_session_fixture.dart';
import '../../support/artwork_page_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

UserProfile _profileForAccount(String accountId) => UserProfile(
      id: 'same-profile-row',
      userId: accountId,
      walletAddress: 'fixture-owner',
      username: 'owner',
      displayName: 'Owner',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2025),
      updatedAt: DateTime.utc(2026),
    );

Future<void> _pumpUntilArtworkState(
  WidgetTester tester,
  bool Function() ready,
) async {
  for (var i = 0; i < 80; i++) {
    if (ready()) return;
    await tester.pump();
  }
  expect(ready(), isTrue);
}

class _CachedNotFoundProvider extends SampleProvider {
  @override
  Future<Artwork?> refreshArtworkDetailMetadata(String artworkId) async => null;

  @override
  bool detailRefreshFoundNotFound(String artworkId) => true;
}

class _MismatchedDetailProvider extends SampleProvider {
  @override
  Artwork? getArtworkById(String artworkId) =>
      artworkId == artworkKey ? null : super.getArtworkById(artworkId);

  @override
  Future<Artwork?> fetchArtworkIfNeeded(String artworkId) async =>
      super.getArtworkById(artworkId)?.copyWith(id: 'resolved-$artworkId');
}

class _RestoredArtworkCommentProvider extends PendingActionProvider {
  _RestoredArtworkCommentProvider(this.intent);

  final PendingActionIntent intent;
  int takeCalls = 0;

  @override
  PendingActionIntent? takeRestoredCommentDraft({
    required PendingActionTargetType targetType,
    required String targetId,
  }) {
    takeCalls++;
    if (takeCalls != 1 ||
        targetType != PendingActionTargetType.artwork ||
        targetId != artworkKey) {
      return null;
    }
    return intent;
  }
}

// The parts under the opening are slivers of their own: below the fold they are
// built but offstage.
Finder part(String id) {
  final on = find.byKey(Key('work-$id'));
  return on.evaluate().isNotEmpty
      ? on
      : find.byKey(Key('work-$id'), skipOffstage: false);
}

Future<void> press(WidgetTester tester, String id) async {
  final target = part(id);
  expect(target, findsOneWidget);
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pump();
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Closes what lies on top: a sheet on a phone, a panel on a wide window.
void closeTop(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    PublicEntryNavigation.instance.resetForTest();
    PublicEntryNavigation.instance.clock = DateTime.now;
    RecordPageMemory.resetForTest();
  });
  tearDown(() {
    ArtworkDetailPage.artworkViewedRecorderForTesting = null;
    PublicEntryNavigation.instance.resetForTest();
    PublicEntryNavigation.instance.clock = DateTime.now;
    RecordPageMemory.resetForTest();
  });
  testWidgets('Back lies on a plate exactly where it lies on the picture',
      (tester) async {
    Future<ui.Image> picture(int width, int height) async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const Color(0xff884422), BlendMode.src);
      return recorder.endRecording().toImage(width, height);
    }

    for (final (size, width, height, plate) in const [
      // On a tablet every picture begins at the window's edge.
      (Size(834, 1112), 400, 600, true),
      (Size(834, 1112), 600, 600, true),
      (Size(1000, 1112), 400, 600, true),
      // On a wide page only a wide one does.
      (Size(1440, 900), 400, 600, false),
      (Size(1440, 900), 600, 600, false),
      (Size(1440, 900), 900, 600, true),
    ]) {
      final image = (await tester.runAsync(() => picture(width, height)))!;
      await showWork(tester, size, images: [image, image, image, image]);
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(KubusBackSquare),
              matching: find.byType(KubusOffsetBlock)),
          plate ? findsOneWidget : findsNothing,
          reason: '$size with $width x $height');
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('equal and unknown creation dates sort by artwork id', () {
    final provider = SampleProvider();
    Artwork work(String id, {bool hasCreatedAt = true}) => Artwork(
          id: id,
          walletAddress: 'fixture-owner',
          title: id,
          artist: 'Maker',
          description: '',
          rewards: 0,
          position: const LatLng(0, 0),
          createdAt: DateTime.utc(2025, 1, 1),
          hasCreatedAt: hasCreatedAt,
          isPublic: true,
        );
    provider.seedArtworksForTesting(<Artwork>[
      work('z-known'),
      work('a-unknown', hasCreatedAt: false),
      work('a-known'),
      work('z-unknown', hasCreatedAt: false),
    ]);

    expect(
      provider.artworksForWallet('fixture-owner').map((artwork) => artwork.id),
      <String>['a-known', 'z-known', 'a-unknown', 'z-unknown'],
    );
  });
  test(
      'unknown record facts survive cache and copy without becoming zero or today',
      () {
    final work = parseArtworkFromBackendJson({
      'id': 'unreported',
      'likesCount': 0,
      'ratings_count': 3,
      'average_rating': 4.5
    });
    final stored = work.toMap();
    expect(stored, isNot(contains('artworkFactPresenceVersion')));
    final cached = Artwork.fromMap(stored).copyWith(title: 'Changed');
    expect(cached.reportedLikesCount, 0);
    expect(cached.reportedViewsCount, isNull);
    expect(cached.reportedDiscoveryCount, isNull);
    expect(cached.reportedCommentsCount, isNull);
    expect(cached.hasCreatedAt, isFalse);
    expect(cached.reportedRatingsCount, 3);
    expect(cached.averageRating, 4.5);
  });
  test('public presentation omits unknown dates and full records replace it',
      () {
    final provider = SampleProvider();
    provider.seedPublicPresentation({
      'id': 'presented-without-date',
      'title': 'Presented work',
      'primaryMedia': {'url': photo(0)}
    });
    expect(provider.getArtworkById('presented-without-date')!.hasCreatedAt,
        isFalse);

    final later = Artwork(
      id: 'later-known',
      walletAddress: 'fixture-owner',
      title: 'Known date',
      artist: 'Maker',
      description: '',
      rewards: 0,
      position: const LatLng(0, 0),
      createdAt: DateTime.utc(2025, 1, 1),
      isPublic: true,
    );
    final unknown = Artwork(
      id: 'unknown-date',
      walletAddress: 'fixture-owner',
      title: 'Unknown date',
      artist: 'Maker',
      description: '',
      rewards: 0,
      position: const LatLng(0, 0),
      createdAt: DateTime.utc(2026, 12, 20),
      hasCreatedAt: false,
      isPublic: true,
    );
    provider.addOrUpdateArtwork(later);
    provider.addOrUpdateArtwork(unknown);
    provider.addOrUpdateArtwork(parseArtworkFromBackendJson({
      'id': 'presented-without-date',
      'walletAddress': 'fixture-owner',
      'title': 'Presented work',
      'artist': 'Maker',
      'createdAt': '2020-06-07T00:00:00.000Z'
    }));
    final replacement = provider.getArtworkById('presented-without-date')!;
    expect(replacement.hasCreatedAt, isTrue);
    expect(replacement.createdAt, DateTime.utc(2020, 6, 7));
    expect(provider.artworksForWallet('fixture-owner').map((a) => a.id),
        ['later-known', 'presented-without-date', 'unknown-date']);

    provider.seedPublicPresentation({
      'id': 'presented-with-date',
      'title': 'Dated work',
      'createdAt': '2017-08-03T00:00:00.000Z',
      'primaryMedia': {'url': photo(0)}
    });
    expect(provider.getArtworkById('presented-with-date')!.createdAt,
        DateTime.utc(2017, 8, 3));
  });
  for (final desktop in [false, true]) {
    final size = desktop ? const Size(1440, 900) : const Size(390, 844);
    testWidgets(
        'photo credits follow the promoted gallery source and swipe $size',
        (tester) async {
      final provider = await showWork(tester, size);
      final original = provider.getArtworkById(artworkKey)!;
      provider.addOrUpdateArtwork(original.copyWith(
        clearImageUrl: true,
        metadata: const <String, dynamic>{},
        galleryUrls: [photo(1), photo(2)],
        galleryMeta: [
          {
            'author': 'Promoted source',
            'license': 'CC0',
            'sourceUrl': 'https://source.example.test/promoted'
          },
          {
            'author': 'Gallery source',
            'license': 'CC BY 4.0',
            'sourceUrl': 'https://source.example.test/gallery'
          }
        ],
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('Promoted source'), findsOneWidget);
      expect(find.textContaining('CC0'), findsOneWidget);
      // The source is a named link, never its bare address.
      expect(find.textContaining('https://source.example.test'), findsNothing);
      expect(
          find.descendant(
              of: find.byKey(const Key('work-credit')),
              matching: find.text('source.example.test')),
          findsOneWidget);
      expect(find.textContaining('Gallery source', skipOffstage: false),
          findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Open photo 1 of 2'));
      await tester.pump(const Duration(milliseconds: 350));
      final viewer = find.byType(Dialog);
      expect(
          find.descendant(
              of: viewer, matching: find.textContaining('Promoted source')),
          findsOneWidget);
      if (size.width < 900) {
        await tester.fling(
            find.descendant(of: viewer, matching: find.byType(PageView)).first,
            const Offset(-300, 0),
            1800);
      } else {
        await tester.tap(find.byTooltip('Next photo'));
      }
      await tester.pump(const Duration(milliseconds: 350));
      expect(
          find.descendant(
              of: viewer, matching: find.textContaining('Gallery source')),
          findsOneWidget);
      expect(
          find.descendant(
              of: viewer,
              matching: find.bySemanticsLabel(
                  RegExp('https://source.example.test/gallery'))),
          findsOneWidget);
      closeTop(tester);
      await tester.pump(const Duration(milliseconds: 350));

      final promoted = provider.getArtworkById(artworkKey)!;
      provider.addOrUpdateArtwork(promoted.copyWith(
        imageUrl: photo(0),
        galleryUrls: [photo(0), photo(2)],
        galleryMeta: [
          {
            'url': photo(0),
            'author': 'Gallery credit cannot replace cover',
            'license': 'CC BY',
            'sourceUrl': 'https://source.example.test/wrong-cover'
          },
          {
            'url': photo(2),
            'author': 'Second gallery source',
            'license': 'CC BY 4.0'
          },
        ],
        metadata: <String, dynamic>{
          ...?promoted.metadata,
          'imageAuthor': 'Explicit cover source',
          'imageLicense': 'CC0',
        },
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Explicit cover source'), findsOneWidget);
      expect(
          find.textContaining('Gallery credit cannot replace cover',
              skipOffstage: false),
          findsNothing);

      provider.addOrUpdateArtwork(promoted.copyWith(
        imageUrl: photo(0),
        galleryUrls: [photo(1), photo(1), photo(2)],
        galleryMeta: [
          {'author': 'First duplicate source', 'license': 'CC0'},
          {'author': 'Second duplicate source', 'license': 'CC BY'},
          {'author': 'Third source', 'license': 'CC BY 4.0'},
        ],
      ));
      await tester.pumpAndSettle();
      Finder written(String text) =>
          find.textContaining(text, skipOffstage: false);
      expect(written('First duplicate source'), findsOneWidget);
      expect(written('Second duplicate source'), findsNothing);
      expect(written('Third source'), findsOneWidget);
    });
  }

  for (final desktop in [false, true]) {
    final size = desktop ? const Size(1440, 900) : const Size(390, 844);
    testWidgets('round 2 rectangles and headings $size', (tester) async {
      final fixture = await showWork(tester, size);
      expect(find.byType(KubusBackSquare), findsOneWidget);
      expect(find.byKey(const Key('work-name')), findsOneWidget);
      expect(find.text('Vrt na zidu'), findsOneWidget);
      expect(
          tester
              .widget<KubusSquareTitle>(
                  find.byType(KubusSquareTitle, skipOffstage: false))
              .headingLevel,
          2);
      expect(
          find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.headingLevel == 1),
          findsOneWidget);
      expect(fixture.calls.where((s) => s == 'view'), hasLength(1));
      void check(String id, double x, double y, double w, double h) {
        final rect = tester.getRect(part(id));
        for (final (actual, expected) in [
          (rect.left, x),
          (rect.top, y),
          (rect.width, w),
          (rect.height, h)
        ]) {
          expect(actual, closeTo(expected, 1), reason: '$id $rect');
        }
      }

      // R77 artwork opening: drawn picture widths, the words beside or under
      // it, the 254 (phone 167.5) square and the chapters on the content edge.
      if (desktop) {
        check('picture', 419, 0, 480, 720);
        check('name', 920, 120, 200.3, 48);
        check('responses', 920, 421, 480, 48);
        check('map', 144, 466, 254, 283);
        check('directions', 920, 348, 233.5, 60);
        check('scan', 1166.5, 348, 233.5, 60);
        // At the work, confirming stands first and over the whole column.
        check('visit', 920, 275, 480, 60);
        check('gallery-1', 419, 846, 313, 250.4);
        check('gallery-2', 753, 867, 313, 250.4);
        check('gallery-3', 1087, 888, 313, 250.4);
        // Round 2: the figures are one quiet table after Talk, which stands
        // under the owner's way to add a 3D view (144; phone 140).
        check('figures', 419, 1875.4, 480, 166);
      } else {
        check('picture', 0, 0, 390, 520);
        check('name', 21, 750.5, 153.6, 38);
        check('responses', 21, 1041.5, 348, 48);
        check('map', 21, 520, 167.5, 167.5);
        check('directions', 21, 968.5, 167.5, 60);
        check('scan', 201.5, 968.5, 167.5, 60);
        check('visit', 21, 895.5, 348, 60);
        check('gallery-1', 21, 1238.5, 107.33, 134.17);
        check('gallery-2', 141.33, 1259.5, 107.33, 134.17);
        check('gallery-3', 261.66, 1280.5, 107.33, 134.17);
        // R48: the gallery no longer repeats the cover's credit (two lines).
        // 8 more: the drawn room under Talk. on a narrow window.
        check('figures', 21, 2297.8, 348, 166);
      }
      final galleryCountFinder = part('gallery-total');
      expect(galleryCountFinder, findsOneWidget);
      final galleryCount = tester.widget<Text>(galleryCountFinder);
      final countContext = tester.element(galleryCountFinder);
      final countPainter = TextPainter(
        text: TextSpan(text: galleryCount.data, style: galleryCount.style),
        textDirection: Directionality.of(countContext),
        textScaler: MediaQuery.textScalerOf(countContext),
      )..layout(maxWidth: tester.getSize(galleryCountFinder).width);
      expect(countPainter.computeLineMetrics(), hasLength(1),
          reason: 'the rendered gallery count stays on one line');
      countPainter.dispose();
      final l = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      for (final id in [
        'like',
        'comments',
        'share',
        'save',
        'visit',
        'more',
        // Round 2: the thread stands open, so it has no disclosure or
        // refresh control.
        'compose',
        // R77: the pair is two buttons, the map is the place square.
        'directions',
        'scan',
        desktop ? 'map' : 'open-map',
      ]) {
        expect(part(id), findsOneWidget, reason: id);
        final widget = tester.widget(part(id));
        final (String label, Object? onPressed) = switch (widget) {
          KubusPressable w => (w.label, w.onPressed),
          KubusButton w => (w.label, w.onPressed),
          TextButton w => ((w.child! as Text).data!, w.onPressed),
          PlaceSquare w => (l.commonOpenOnMap, w.onOpenMap),
          _ => throw StateError('unknown control $id: $widget'),
        };
        expect(label, isNotEmpty);
        expect(onPressed, isNotNull);
        await Scrollable.ensureVisible(tester.element(part(id)), alignment: .5);
        await tester.pump();
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: id);
      }
      // As on the event page, Back belongs to the opening and scrolls with it.
      await Scrollable.ensureVisible(
          tester
              .element(find.byType(KubusBackSquare, skipOffstage: false).first),
          alignment: .5);
      await tester.pump();
      await tester.tap(find.byType(KubusBackSquare));
      expect(fixture.calls, contains('back'));
    });
    testWidgets(
        'viewer opens the chosen frame, changes credit and supports keys and zoom $size',
        (tester) async {
      await showWork(tester, size);
      await press(tester, 'gallery-2');
      final modal = find.byType(Dialog);
      Finder caption(String label) =>
          find.descendant(of: modal, matching: find.text(label));
      expect(caption('Leaves'), findsOneWidget);
      Future<void> tap(String label) async {
        await tester.tap(find.byTooltip(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
      }

      await tap('Next photo');
      expect(caption('Signature'), findsOneWidget);
      await tap('Previous photo');
      expect(caption('Leaves'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(caption('Roofline'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(caption('Leaves'), findsOneWidget);
      double zoom() => tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      await tap('Zoom in');
      expect(zoom(), greaterThan(1));
      await tap('Fit whole photo');
      expect(zoom(), 1);
      await tap('Zoom out');
      expect(zoom(), lessThan(1));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(modal, findsNothing);
      await press(tester, 'picture');
      expect(caption('Leaves'), findsNothing);
      await tap('Close');
      expect(modal, findsNothing);
    });
    testWidgets('held load, offline retry, thread failure and refresh $size',
        (tester) async {
      final viewedArtworkIds = <String>[];
      ArtworkDetailPage.artworkViewedRecorderForTesting = viewedArtworkIds.add;
      final ready = Completer<void>();
      final p = SampleProvider()
        ..offline = true
        ..readBarrier = ready
        ..threadFailed = true;
      await showWork(tester, size, sample: p);
      expect(find.byKey(const Key('work-name')), findsNothing);
      expect(find.text('Retry'), findsNothing);
      ready.complete();
      await tester.pumpAndSettle();
      final retry = find.text(
        AppLocalizations.of(tester.element(find.byType(ArtworkDetailPage)))!
            .commonRetry,
      );
      expect(retry, findsOneWidget);
      expect(viewedArtworkIds, isEmpty);
      expect(p.calls.where((s) => s == 'view'), isEmpty);
      p.offline = false;
      await Scrollable.ensureVisible(tester.element(retry), alignment: .5);
      await tester.pump();
      await tester.tap(retry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('work-name')), findsOneWidget);
      expect(viewedArtworkIds, [artworkKey]);
      expect(p.calls.where((s) => s == 'view'), hasLength(1));
      p.notifyListeners();
      await tester.pumpAndSettle();
      expect(viewedArtworkIds, [artworkKey]);
      await press(tester, 'comments');
      expect(part('root-first'), findsOneWidget);
      expect(part('empty'), findsNothing);
      // Round 2: a failed read is the shared sentence with a Retry link.
      final threadRetry = find.descendant(
          of: part('retry-thread'),
          matching: find.byType(TextButton, skipOffstage: false),
          matchRoot: true);
      await Scrollable.ensureVisible(tester.element(threadRetry),
          alignment: .5);
      await tester.pump();
      await tester.tap(threadRetry);
      await tester.pumpAndSettle();
      expect(part('retry-thread'), findsNothing);
      expect(p.calls, contains('refresh'));
    });
    testWidgets('cached not-found detail is never reported $size',
        (tester) async {
      final viewedArtworkIds = <String>[];
      ArtworkDetailPage.artworkViewedRecorderForTesting = viewedArtworkIds.add;
      final provider = await showWork(
        tester,
        size,
        sample: _CachedNotFoundProvider(),
      );

      expect(find.byKey(const Key('work-name')), findsNothing);
      expect(part('retry'), findsNothing);
      expect(viewedArtworkIds, isEmpty);
      expect(provider.calls.where((s) => s == 'view'), isEmpty);
    });
    testWidgets('a fetched row for a different id is never reported $size',
        (tester) async {
      final viewedArtworkIds = <String>[];
      ArtworkDetailPage.artworkViewedRecorderForTesting = viewedArtworkIds.add;
      final provider = await showWork(
        tester,
        size,
        sample: _MismatchedDetailProvider(),
      );

      expect(find.byKey(const Key('work-name')), findsNothing);
      expect(viewedArtworkIds, isEmpty);
      expect(provider.calls.where((s) => s == 'view'), isEmpty);
    });
    testWidgets('a successful detail is reported once across resize $size',
        (tester) async {
      final viewedArtworkIds = <String>[];
      ArtworkDetailPage.artworkViewedRecorderForTesting = viewedArtworkIds.add;
      final provider = await showWork(tester, size);

      expect(viewedArtworkIds, [artworkKey]);
      provider.notifyListeners();
      await tester.pumpAndSettle();
      tester.view.physicalSize =
          size.width < 1024 ? const Size(1440, 900) : const Size(390, 844);
      await tester.pumpAndSettle();

      expect(viewedArtworkIds, [artworkKey]);
      expect(provider.calls.where((s) => s == 'view'), hasLength(1));
    });
    if (size.width < 1024) {
      testWidgets('a remembered phone artwork draft opens and cancels cleanly',
          (tester) async {
        await showWork(tester, size);
        final memory = RecordPageMemory.of(ShareEntityType.artwork, artworkKey)
          ..write(
            text: 'Restored artwork words',
            replyToCommentId: 'reply-target',
            replyToAuthorName: 'Neza',
          );

        await _pumpUntilArtworkState(
          tester,
          () => find.byType(TextField).evaluate().isNotEmpty,
        );
        final field = find.byType(TextField);
        final l10n = AppLocalizations.of(tester.element(field))!;
        expect(tester.widget<TextField>(field).controller!.text,
            'Restored artwork words');
        expect(find.text(l10n.workReplying('Neza')), findsOneWidget);

        await tester.tap(find.text(l10n.commonCancel));
        await _pumpUntilArtworkState(
          tester,
          () => find.byType(TextField).evaluate().isEmpty,
        );
        expect(memory.draft, isNull);
      });
    }
    testWidgets('artwork view counts survive replacement and reopening $size',
        (tester) async {
      final viewedArtworkIds = <String>[];
      // The activation prompt counts views on phones only.
      final phoneViews = desktop ? 0 : 1;
      final start = DateTime.utc(2026, 12, 29, 8);
      var now = start;
      PublicEntryNavigation.instance.clock = () => now;
      final shellIdentity = ValueNotifier<Object>(Object());
      final coveredPage = ValueNotifier<bool>(false);
      final activation = ActivationPromptProvider();
      addTearDown(shellIdentity.dispose);
      addTearDown(coveredPage.dispose);
      addTearDown(activation.dispose);
      ArtworkDetailPage.artworkViewedRecorderForTesting = viewedArtworkIds.add;

      final provider = await showWork(
        tester,
        size,
        duplicateDetailPages: true,
        remountDetailPages: true,
        screenIdentity: shellIdentity,
        coveredPage: coveredPage,
        activationPromptProvider: activation,
      );
      expect(viewedArtworkIds, [artworkKey]);
      expect(provider.calls.where((call) => call == 'view'), hasLength(1));
      expect(activation.entityViews, phoneViews);

      await tester.tap(find.byKey(const Key('artwork-page-second')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('artwork-page-first')));
      await tester.pumpAndSettle();

      expect(viewedArtworkIds, [artworkKey]);
      expect(provider.calls.where((call) => call == 'view'), hasLength(1));
      expect(activation.entityViews, phoneViews);

      now = start.add(const Duration(minutes: 31));
      if (desktop) {
        coveredPage.value = true;
        provider.notifyListeners();
        await tester.pumpAndSettle();
        expect(viewedArtworkIds, [artworkKey]);
        expect(provider.calls.where((call) => call == 'view'), hasLength(1));
        expect(activation.entityViews, phoneViews);

        coveredPage.value = false;
        provider.notifyListeners();
      } else {
        await tester.tap(find.byKey(const Key('artwork-page-second')));
      }
      await tester.pumpAndSettle();

      expect(viewedArtworkIds, [artworkKey, artworkKey]);
      expect(provider.calls.where((call) => call == 'view'), hasLength(2));
      expect(activation.entityViews, phoneViews * 2);
    });
    testWidgets(
        'guest protected actions can be declined without a mutation $size',
        (tester) async {
      final p = await showWork(tester, size, sparse: true);
      await press(tester, 'comments');
      for (final id in ['join', 'like', 'save']) {
        await press(tester, id);
        await tester.pumpAndSettle();
        expect(find.text('Not now'), findsOneWidget);
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
        expect(find.text('Not now'), findsNothing);
        expect(find.byKey(const Key('work-name')), findsOneWidget);
      }
      expect(p.calls.where((c) => c.contains(':')), isEmpty);
    });
    testWidgets('edition action respects devnet and build flags $size',
        (tester) async {
      for (final network in ['devnet', 'mainnet-beta']) {
        await showWork(tester, size, network: network);
        final l = AppLocalizations.of(
            tester.element(find.byKey(const Key('work-name'))))!;
        await press(tester, 'more');
        final enabled = network == 'devnet' &&
            AppConfig.enableWeb3 &&
            AppConfig.enableNFTMinting;
        expect(find.text(l.artworkDetailMintNft),
            enabled ? findsOneWidget : findsNothing);
        closeTop(tester);
        await tester.pumpAndSettle();
      }
    });
    testWidgets(
        'profile, setup and owner edit preserve their different identities $size',
        (tester) async {
      final p = await showWork(tester, size, inspectRoutes: true);
      await press(tester, 'maker');
      // The page keeps the app's menu; the profile is what it shows.
      final opened = p.destinations.single;
      final profile = opened is KubusOpenedPage
          ? opened.builder(tester.element(find.byType(MaterialApp)))
          : opened;
      expect(
          desktop
              ? (profile as wide.UserProfileScreen).userId
              : (profile as mobile.UserProfileScreen).userId,
          'maker');
      await press(tester, 'setup');
      expect((p.destinations.last as ArtworkArManagerScreen).artworkId,
          artworkKey);
      await press(tester, 'more');
      await tester.tap(find.text('Edit').last);
      await tester.pump(const Duration(milliseconds: 350));
      expect((p.destinations.last as ArtworkEditScreen).artworkId, artworkKey);
    });
    testWidgets('a reader can report the work, its owner cannot $size',
        (tester) async {
      await showWork(tester, size, accountId: 'reader', viewerOwns: false);
      await press(tester, 'more');
      expect(find.text('Report content'), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      await showWork(tester, size, screenIdentity: ValueNotifier<Object>(1));
      await press(tester, 'more');
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Report content'), findsNothing);
    });
    testWidgets('an owner without a wallet has the owner menu $size',
        (tester) async {
      await showWork(tester, size, walletlessOwner: true);
      await press(tester, 'more');
      for (final label in ['Edit', 'Unpublish', 'Delete']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Report content'), findsNothing);
    });
    testWidgets('options stand where they are drawn $size', (tester) async {
      await showWork(tester, size);
      // The options stand where the event page has them, level with Back.
      expect(
          tester.getRect(part('more')),
          desktop
              ? const Rect.fromLTWH(1352, 34, 48, 48)
              : const Rect.fromLTWH(321, 34, 48, 48));
      expect(
          find.ancestor(
              of: part('more'), matching: find.byType(KubusOffsetBlock)),
          desktop ? findsNothing : findsOneWidget,
          reason: 'the offset block only lifts them off the phone picture');
      final name = tester.getTopLeft(part('name')).dy;
      await tester.drag(
          find.byType(CustomScrollView).first, const Offset(0, -200));
      await tester.pump();
      final moved = tester.getTopLeft(part('name')).dy - name;
      expect(moved, lessThan(-100));
      // As on the event page, the options belong to the opening and move
      // with it.
      expect(tester.getTopLeft(part('more')).dy, closeTo(34 + moved, .01));
    });
    testWidgets('a screen reader meets Back and the options first $size',
        (tester) async {
      await showWork(tester, size);
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      final spoken = tester.semantics
          .simulatedAccessibilityTraversal()
          .map((node) => node.label)
          .where((label) => label.isNotEmpty)
          .toList();
      expect(spoken.take(2), [l10n.commonBack, l10n.commonActions]);
      if (!desktop) {
        expect(
          spoken.where((label) => label == l10n.commonBack),
          hasLength(1),
          reason: 'the phone page exposes only its single Back control',
        );
      }
    });
    testWidgets('an open photo closes when the account changes $size',
        (tester) async {
      final provider = await showWork(tester, size);
      await press(tester, 'gallery-2');
      expect(find.byType(InteractiveViewer), findsOneWidget);
      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.byType(InteractiveViewer), findsNothing);
    });
    testWidgets('owner AR setup route closes on account change',
        (tester) async {
      final provider = await showWork(tester, size, arDraft: true);
      await press(tester, 'setup');
      expect(find.byType(ArtworkArManagerScreen), findsOneWidget);
      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.byType(ArtworkArManagerScreen), findsNothing);
    });

    testWidgets('two artwork pages disable a shared reservation $size',
        (tester) async {
      final viewedArtworkIds = <String>[];
      ArtworkDetailPage.artworkViewedRecorderForTesting = viewedArtworkIds.add;
      final provider = await showWork(
        tester,
        size,
        duplicateDetailPages: true,
      );
      // Both mounted pages share one record view count.
      expect(viewedArtworkIds, [artworkKey]);
      expect(provider.calls.where((s) => s == 'view'), hasLength(1));
      final reservation = provider.takeArtworkReservation(
        artworkKey,
        ArtworkReservationKind.publication,
      )!;
      addTearDown(() => provider.releaseArtworkReservation(
            artworkKey,
            ArtworkReservationKind.publication,
            reservation,
          ));
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;

      Future<void> expectUnpublishDisabled() async {
        await press(tester, 'more');
        final unpublishRow = find.ancestor(
          of: find.text(l10n.commonUnpublish),
          matching: find.byType(ListTile),
        );
        expect(unpublishRow, findsOneWidget);
        expect(tester.widget<ListTile>(unpublishRow).onTap, isNull);
        closeTop(tester);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();
      }

      await expectUnpublishDisabled();
      await tester.tap(find.byKey(const Key('artwork-page-second')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(viewedArtworkIds, [artworkKey]);
      expect(provider.calls.where((s) => s == 'view'), hasLength(1));
      await expectUnpublishDisabled();
    });
    testWidgets('a changed account id closes the same profile row dialog $size',
        (tester) async {
      final provider = await showWork(
        tester,
        size,
        accountId: 'account-a',
        initialProfile: _profileForAccount('account-a'),
      );
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;

      await press(tester, 'more');
      await tester.tap(find.text(l10n.commonDelete).last);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(l10n.artistGalleryDeleteArtworkTitle), findsOneWidget);

      provider.viewer.setCurrentUser(_profileForAccount('account-b'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text(l10n.artistGalleryDeleteArtworkTitle), findsNothing);
    });
    testWidgets('only a guest is asked to sign in before writing $size',
        (tester) async {
      Future<void> expectBelow(String shown, String absent) async {
        await tester.scrollUntilVisible(find.byKey(Key(shown)), 300,
            scrollable: find.byType(Scrollable).first);
        expect(find.byKey(Key(shown)), findsOneWidget);
        expect(find.byKey(Key(absent)), findsNothing);
      }

      final provider = await showWork(
        tester,
        size,
        viewerSignedIn: false,
        viewerArriving: true,
        accountId: 'account-a',
      );
      await expectBelow('work-compose', 'work-join');

      provider.viewer
        ..arriving = false
        ..notifyListeners();
      await tester.pumpAndSettle();
      await expectBelow('work-join', 'work-compose');
    });
    testWidgets('the arriving profile does not read the work again $size',
        (tester) async {
      final provider = await showWork(
        tester,
        size,
        viewerSignedIn: false,
        viewerArriving: true,
        accountId: 'account-a',
      );
      final name = find.byKey(const Key('work-name'));
      expect(name, findsOneWidget);

      // Any further read would now stay open, and the page empty.
      provider.readBarrier = Completer<void>();
      provider.viewer
        ..signedIn = true
        ..arriving = false
        ..setCurrentUser(_profileForAccount('account-a'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(name, findsOneWidget);

      // Another person is a change, as before.
      provider.viewer.setCurrentUser(_profileForAccount('account-b'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(name, findsNothing);
      provider.readBarrier!.complete();
      await tester.pumpAndSettle();
      expect(name, findsOneWidget);
    });
    testWidgets('the work does not wait for the answer about saving it $size',
        (tester) async {
      final saved = Completer<void>();
      await showWork(tester, size, savedAnswer: saved.future);
      expect(find.byKey(const Key('work-name')), findsOneWidget);
      saved.completeError(StateError('no answer'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('work-name')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets('stale artwork load failure is discarded after account change',
        (tester) async {
      final viewedArtworkIds = <String>[];
      ArtworkDetailPage.artworkViewedRecorderForTesting = viewedArtworkIds.add;
      final ready = Completer<void>();
      final provider = SampleProvider()
        ..readBarrier = ready
        ..failStaleReadOnAccountChange = true;
      await showWork(tester, size, sample: provider);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(viewedArtworkIds, isEmpty);
      ready.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('work-name')), findsOneWidget);
      expect(find.text(l10n.artDetailLoadFailedMessage), findsNothing);
      expect(viewedArtworkIds, [artworkKey]);
    });

    testWidgets('stale attendance failure is discarded after account change',
        (tester) async {
      final provider = await showWork(tester, size);
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      final gate = Completer<void>();
      provider.visit.confirmBarrier = gate;
      await press(tester, 'visit');
      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text(l10n.workVisitFailed), findsNothing);
    });

    testWidgets('save ignores a second tap until the first result $size',
        (tester) async {
      final gate = Completer<void>();
      final provider = await showWork(
        tester,
        size,
        sample: SampleProvider()..saveBarrier = gate,
      );
      final firstTap = tester.widget<KubusPressable>(part('save')).onPressed!;

      firstTap();
      await tester.pump();
      expect(tester.widget<KubusPressable>(part('save')).onPressed, isNull);
      firstTap();
      await tester.pump();
      expect(
        provider.calls.where((call) => call.startsWith('save:')),
        hasLength(1),
      );

      gate.complete();
      await tester.pumpAndSettle();
      expect(
        provider.calls.where((call) => call.startsWith('save:')),
        hasLength(1),
      );
    });

    testWidgets('one solid action: the visit at the work, the way elsewhere',
        (tester) async {
      final provider = await showWork(tester, size);
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      KubusButtonVariant look(String id) =>
          tester.widget<KubusButton>(part(id)).variant;
      final state = provider.visit.stateFor(marker);
      Future<void> stand(double metres) async {
        provider.visit.updateProximity(
            markerId: marker,
            lat: 46.051,
            lng: 14.5088,
            distanceMeters: metres,
            activationRadiusMeters: 50,
            requiresProximity: true);
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(look('visit'), KubusButtonVariant.primary);
      expect(look('directions'), KubusButtonVariant.secondary);

      await stand(400);
      expect(part('visit'), findsNothing);
      expect(find.byKey(const Key('visit-hint')), findsNothing);
      expect(look('directions'), KubusButtonVariant.primary);

      // Confirmed before: the way is first again, one quiet line remains.
      state.challenge = AttendanceChallengeDto(
          alreadyAttended: true,
          challengeToken: '',
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 1)));
      await stand(5);
      expect(look('directions'), KubusButtonVariant.primary);
      await tester.scrollUntilVisible(find.text(l10n.workVisitAlready), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text(l10n.workVisitAlready), findsOneWidget);
      expect(tester.widget<KubusPressable>(part('visit')).onPressed, isNull);
    });

    testWidgets('the visit stays while the map rests, and says what it found',
        (tester) async {
      final provider = await showWork(tester, size);
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      void seen(double metres, Duration ago) {
        provider.visit.updateProximity(
            markerId: marker,
            lat: 46.051,
            lng: 14.5088,
            distanceMeters: metres + 100,
            activationRadiusMeters: 50,
            requiresProximity: true);
        provider.visit.stateFor(marker).proximity = AttendanceProximitySnapshot(
            lat: 46.051,
            lng: 14.5088,
            distanceMeters: metres,
            activationRadiusMeters: 50,
            requiresProximity: true,
            timestampMs: DateTime.now().subtract(ago).millisecondsSinceEpoch,
            observedAt: DateTime.now().subtract(ago),
            markerPosition: const LatLng(46.051, 14.5088));
        provider.visit.notifyListeners();
      }

      seen(10, const Duration(minutes: 5));
      await tester.pump(const Duration(milliseconds: 50));
      expect(part('visit'), findsOneWidget);
      final gate = Completer<void>();
      provider.visit.confirmBarrier = gate;
      tester.widget<KubusButton>(part('visit')).onPressed!();
      await tester.pump();
      // Read again meanwhile: the person has walked on.
      seen(400, Duration.zero);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text(l10n.workVisitCloser), findsOneWidget);
      expect(find.text(l10n.workVisitFailed), findsNothing);

      seen(10, const Duration(minutes: 16));
      await tester.pump(const Duration(milliseconds: 50));
      expect(part('visit'), findsNothing);
    });

    testWidgets('visit ignores a second tap and shows the first result $size',
        (tester) async {
      final provider = await showWork(tester, size);
      final gate = Completer<void>();
      provider.visit.confirmBarrier = gate;
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      final firstTap = tester.widget<KubusButton>(part('visit')).onPressed!;

      firstTap();
      await tester.pump();
      expect(tester.widget<KubusButton>(part('visit')).onPressed, isNull);
      firstTap();
      await tester.pump();
      expect(
        provider.calls.where((call) => call.startsWith('visit:')),
        hasLength(1),
      );
      expect(find.text(l10n.workVisitFailed), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text(l10n.workVisitFailed), findsOneWidget);
    });
    testWidgets(
        'edition controllers dispose when the account closes the form $size',
        (tester) async {
      if (!AppConfig.isFeatureEnabled('web3') ||
          !AppConfig.isFeatureEnabled('nftMinting')) {
        return;
      }
      final provider = await showWork(tester, size, signerReady: true);
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      await press(tester, 'more');
      await tester.tap(find.text(l10n.artworkDetailMintNft).last);
      await tester.pump(const Duration(milliseconds: 350));
      final controllers = tester
          .widgetList<TextField>(find.byType(TextField))
          .map((field) => field.controller!)
          .toList();
      expect(controllers, hasLength(5));

      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      for (final controller in controllers) {
        expect(() => controller.addListener(() {}), throwsFlutterError);
      }
    });
    testWidgets(
        'delete and edition reservations disable duplicate menu actions $size',
        (tester) async {
      if (!AppConfig.isFeatureEnabled('web3') ||
          !AppConfig.isFeatureEnabled('nftMinting')) {
        return;
      }
      final provider = await showWork(tester, size, signerReady: true);
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;

      await press(tester, 'more');
      await tester.tap(find.text(l10n.commonDelete).last);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(Dialog), findsOneWidget);
      tester.widget<KubusPressable>(part('more')).onPressed!();
      await tester.pump(const Duration(milliseconds: 350));
      final deleteRow = find.ancestor(
        of: find.text(l10n.commonDelete).last,
        matching: find.byType(ListTile),
      );
      expect(tester.widget<ListTile>(deleteRow).enabled, isFalse);
      closeTop(tester);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text(l10n.commonCancel).last);
      await tester.pumpAndSettle();

      await press(tester, 'more');
      await tester.tap(find.text(l10n.artworkDetailMintNft).last);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(Dialog), findsOneWidget);
      tester.widget<KubusPressable>(part('more')).onPressed!();
      await tester.pump(const Duration(milliseconds: 350));
      final editionRow = find.ancestor(
        of: find.text(l10n.artworkDetailMintNft).last,
        matching: find.byType(ListTile),
      );
      expect(tester.widget<ListTile>(editionRow).enabled, isFalse);
      closeTop(tester);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text(l10n.commonCancel).last);
      await tester.pumpAndSettle();
      expect(provider.publishCallCount, 0);
    });

    testWidgets('pending publication disables a second owner action $size',
        (tester) async {
      final gate = Completer<void>();
      final provider = SampleProvider()..publishBarrier = gate;
      await showWork(tester, size, sample: provider);
      provider.addOrUpdateArtwork(
          provider.getArtworkById(artworkKey)!.copyWith(isPublic: false));
      await tester.pump();
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;

      await press(tester, 'more');
      await tester.tap(find.text(l10n.commonPublish).last);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text(l10n.commonPublish).last);
      await tester.pump();
      await tester.pump();
      expect(provider.publishCallCount, 1);

      await press(tester, 'more');
      final row = find.ancestor(
        of: find.text(l10n.commonPublish).last,
        matching: find.byType(ListTile),
      );
      expect(tester.widget<ListTile>(row).enabled, isFalse);
      await tester.tap(find.text(l10n.commonPublish).last);
      await tester.pump();
      expect(provider.publishCallCount, 1);

      closeTop(tester);
      await tester.pump(const Duration(milliseconds: 350));
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('private artwork share explains why no link is available $size',
        (tester) async {
      final provider = await showWork(tester, size);
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      await press(tester, 'more');
      expect(find.text('Share'), findsOneWidget);
      final artwork = provider.getArtworkById(artworkKey)!;
      provider.addOrUpdateArtwork(artwork.copyWith(isPublic: false));
      await tester.pump();
      await tester.tap(find.text('Share').last);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(l10n.workShareUnavailable), findsOneWidget);
    });
    testWidgets('unknown artwork facts stay absent in the page',
        (tester) async {
      await showWork(tester, size, unknownFacts: true);
      expect(find.byKey(const Key('work-date')), findsNothing);
      expect(part('views'), findsNothing);
      expect(part('discoveries'), findsNothing);
      final like = tester.widget<KubusPressable>(part('like'));
      final comments = tester.widget<KubusPressable>(part('comments'));
      expect(like.label, isNot(contains('18')));
      expect(comments.label, isNot(contains('0')));
    });

    testWidgets(
        'artwork like is disabled without changing its label while pending $size',
        (tester) async {
      final gate = Completer<void>();
      final provider = SampleProvider()..likeBarrier = gate;
      await showWork(tester, size, sample: provider);
      final before = tester.widget<KubusPressable>(part('like'));
      final label = before.label;
      await press(tester, 'like');
      final pending = tester.widget<KubusPressable>(part('like'));
      expect(provider.calls, contains('like:$artworkKey'));
      expect(pending.onPressed, isNull);
      expect(pending.label, label);
      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<KubusPressable>(part('like')).onPressed, isNotNull);
    });
    testWidgets('comment reaction targets have 48 pixel hit areas',
        (tester) async {
      await showWork(tester, size);
      await press(tester, 'comments');
      for (final id in ['like-first', 'reply-first']) {
        final target = part(id);
        await Scrollable.ensureVisible(tester.element(target), alignment: .5);
        await tester.pump();
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('collaborator without a profile name uses the agreed fallback',
        (tester) async {
      final provider = SampleProvider()
        ..collaborators = const [CollabMember(userId: '', role: 'viewer')];
      await showWork(tester, size, sample: provider);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
      await press(tester, 'team');
      await tester.pumpAndSettle();
      expect(find.text(l10n.workCollaborator), findsOneWidget);
    });
    testWidgets('a collaborator role fits its menu in large text $size',
        (tester) async {
      // The opened menu is a route of its own: it takes the device's text size.
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final role in [
        'viewer',
        'publisher',
        'VIEWER',
        'owner',
        'reviewer'
      ]) {
        final provider = SampleProvider()
          ..collaborators = [CollabMember(userId: 'ana', role: role)];
        await showWork(tester, size, sample: provider, scale: 2, sl: true);
        final l10n =
            AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
        await press(tester, 'team');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: role);
        final menu = find.byKey(const ValueKey<String>('memberRole:ana'));
        expect(
            find.descendant(
                of: menu,
                matching: find.text(switch (role) {
                  'publisher' => l10n.collabRolePublisher,
                  'owner' => l10n.commonOwner,
                  'reviewer' => 'reviewer',
                  _ => l10n.collabRoleViewer,
                })),
            findsOneWidget,
            reason: role);
        if (role != 'publisher') continue;
        await tester.ensureVisible(menu);
        await tester.pumpAndSettle();
        await tester.tap(menu);
        await tester.pumpAndSettle();
        // R62.2: the invite role is a choice whose words stand open, so the
        // name is there once before the menu opens and twice with it.
        expect(find.text(l10n.collabRoleAdmin), findsNWidgets(2),
            reason: 'the menu is open');
        for (final label in [
          l10n.collabRoleViewer,
          l10n.collabRoleCurator,
          l10n.collabRoleEditor,
          l10n.collabRolePublisher,
          l10n.collabRoleAdmin,
        ]) {
          final option = find.text(label).last;
          final text = tester.renderObject<RenderParagraph>(
              find.descendant(of: option, matching: find.byType(RichText)));
          expect(text.size.width,
              greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity)),
              reason: '$label is cut off');
        }
        expect(tester.takeException(), isNull);
      }
    });
    testWidgets('account switch closes the opened edit route $size',
        (tester) async {
      final provider = await showWork(tester, size);
      await press(tester, 'more');
      await tester.tap(find.text('Edit').last);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));
      if (desktop) {
        expect(
            provider.destinations.whereType<ArtworkEditScreen>(), hasLength(1));
      } else {
        expect(find.byType(ArtworkEditScreen), findsOneWidget);
      }

      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      if (desktop) {
        expect(provider.destinations.whereType<ArtworkEditScreen>(), isEmpty);
      } else {
        expect(find.byType(ArtworkEditScreen), findsNothing);
      }
    });

    testWidgets('long description and collaborators expand independently $size',
        (tester) async {
      final p = await showWork(tester, size,
          description: List.filled(20, 'One line').join('\n'));
      final l = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      for (final label in [l.detailShowMore, l.detailShowLess]) {
        final action = find.text(label);
        await Scrollable.ensureVisible(tester.element(action), alignment: .5);
        await tester.pump();
        await tester.tap(action);
        await tester.pumpAndSettle();
      }
      expect(find.text(l.detailShowMore), findsOneWidget);
      await press(tester, 'team');
      expect(p.calls, contains('members:artworks:$artworkKey'));
      expect(find.text(l.collabPanelNoCollaborators), findsOneWidget);
      await press(tester, 'team');
      expect(find.text(l.collabPanelNoCollaborators), findsNothing);
    });
    testWidgets('15 a credit equal to the cover is written once $size',
        (tester) async {
      await showWork(tester, size);
      expect(part('caption-1'), findsOneWidget);
      expect(part('source'), findsNothing);
      expect(part('scope'), findsNothing);
      expect(find.textContaining('Mique Multipraktik'), findsOneWidget);
    });
    testWidgets('a like of a comment that did not arrive says so $size',
        (tester) async {
      final p = await showWork(tester, size);
      p.failReact = true;
      await press(tester, 'like-first');
      await tester.pump(const Duration(milliseconds: 400));
      final l10n = AppLocalizations.of(tester.element(part('name')))!;
      expect(p.calls, contains('react:first'));
      expect(find.text(l10n.postDetailUpdateCommentLikeFailedToast),
          findsOneWidget);
    });
    testWidgets('name ladder and gallery cardinality $size', (tester) async {
      for (final (n, name) in [
        'Vrt na zidu',
        'Spomenik žrtvam vseh vojn',
        longName,
        'Vrt na zidu pod zadnjo ulično svetilko na robu starega mesta'
      ].indexed) {
        await showWork(tester, size, name: name, extras: n);
        // R77.4: 44 beside the picture and 34 on the phone, one step smaller
        // past two lines.
        expect(
            tester.widget<KubusFamilyBrandText>(part('name')).style!.fontSize,
            n < 2 ? (desktop ? 44 : 34) : (desktop ? 34 : 29));
        expect(find.text(name), findsOneWidget);
        for (int i = 1; i <= 3; i++) {
          expect(part('gallery-$i'), i <= n ? findsOneWidget : findsNothing);
        }
      }
    });
    testWidgets('attendance, save, like, reply, edit history and refresh $size',
        (tester) async {
      final p = await showWork(tester, size, edited: true);
      for (final id in [
        'like',
        'save',
        'visit',
        'comments',
        'like-first',
        'reply-first'
      ]) {
        await press(tester, id);
      }
      expect(
          p.calls,
          containsAllInOrder([
            'like:$artworkKey',
            'save:$artworkKey',
            'visit:$marker',
            'react:first'
          ]));
      expect(find.text('Replying to Neža'), findsOneWidget);
      await tester.enterText(find.byType(TextField), ' reply ');
      await tester.ensureVisible(find.text('Post comment'));
      await tester.pump();
      await tester.tap(find.text('Post comment'));
      await tester.pump();
      expect(p.calls, contains('post:first:reply'));
      await press(tester, 'history-first');
      expect(find.text('Earlier observation'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await press(tester, 'more-first');
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });
    testWidgets(
        'comment edits, confirmation and deletion reach only the owner row $size',
        (tester) async {
      final p = await showWork(tester, size, edited: true);
      await press(tester, 'comments');
      expect(part('more-second'), findsNothing);
      Future<void> choose(String label) async {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await press(tester, 'more-first');
      await choose('Edit');
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          p.discussion.first.content);
      await tester.enterText(find.byType(TextField), '   ');
      await choose('Save');
      expect(p.calls.where((c) => c.startsWith('edit:')), isEmpty);
      await tester.enterText(find.byType(TextField), '  New words ');
      await tester.pump();
      await choose('Save');
      expect(p.calls, contains('edit:first:New words'));
      for (final confirm in [false, true]) {
        await press(tester, 'more-first');
        await choose('Delete');
        await choose(confirm ? 'Delete' : 'Cancel');
        expect(p.calls.contains('delete:first'), confirm);
      }
    });
    testWidgets('reply cancellation, retry and draft lifetime $size',
        (tester) async {
      final p = await showWork(tester, size);
      await press(tester, 'comments');
      await press(tester, 'reply-first');
      expect(find.byType(BottomSheet), desktop ? findsNothing : findsOneWidget);
      await tester.enterText(find.byType(TextField), '@Neža my note');
      await tester.tap(part('cancel-reply'));
      await tester.pump();
      expect(find.text('my note'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await press(tester, 'compose');
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      await tester.enterText(find.byType(TextField), 'Keep this');
      for (final fail in [true, false]) {
        p.failPost = fail;
        await tester.ensureVisible(find.text('Post comment'));
        await tester.pump();
        await tester.tap(find.text('Post comment'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), fail ? findsOneWidget : findsNothing);
        if (fail) expect(find.text('Keep this'), findsOneWidget);
      }
      expect(p.calls.where((c) => c == 'post:null:Keep this'), hasLength(2));
    });
    if (size.width == 390) {
      testWidgets(
          'the open phone comment sheet refreshes a delayed failure and retry',
          (tester) async {
        final provider = await showWork(tester, size);
        await press(tester, 'comments');
        await press(tester, 'reply-first');
        expect(find.byType(BottomSheet), findsOneWidget);
        await tester.enterText(
          find.byType(TextField),
          '@Neža Keep the reply while the request waits',
        );

        provider.postBarrier = Completer<void>();
        provider.failPost = true;
        final submit = find.text('Post comment');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await _pumpUntilArtworkState(
          tester,
          () =>
              tester.widget<TextField>(find.byType(TextField)).enabled == false,
        );
        expect(provider.calls.where((call) => call.startsWith('post:')),
            hasLength(1));
        expect(
            tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

        provider.postBarrier!.complete();
        provider.postBarrier = null;
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ArtworkDetailPage)),
        )!;
        await _pumpUntilArtworkState(
          tester,
          () =>
              tester.widget<TextField>(find.byType(TextField)).enabled == true,
        );
        expect(find.text(l10n.commonNetworkErrorToast), findsOneWidget);
        expect(find.text('Replying to Neža'), findsOneWidget);

        await tester.tap(part('cancel-reply'));
        await tester.pump();
        expect(find.text('Replying to Neža'), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Keep the reply while the request waits',
        );

        provider.failPost = false;
        provider.postBarrier = Completer<void>();
        final retry = find.text('Post comment');
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pump();
        expect(provider.calls.where((call) => call.startsWith('post:')),
            hasLength(2));
        provider.postBarrier!.complete();
        provider.postBarrier = null;
        await _pumpUntilArtworkState(
          tester,
          () => find.byType(TextField).evaluate().isEmpty,
        );
        expect(
          provider.calls.where((call) => call.startsWith('post:')).toList(),
          <String>[
            'post:first:@Neža Keep the reply while the request waits',
            'post:null:Keep the reply while the request waits',
          ],
        );
      });

      testWidgets('a late send leaves a newer phone reply sheet open',
          (tester) async {
        final provider = await showWork(tester, size);
        await press(tester, 'comments');
        await press(tester, 'reply-first');
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ArtworkDetailPage)),
        )!;
        await tester.enterText(find.byType(TextField), 'First request words');
        provider.postBarrier = Completer<void>();
        await tester.ensureVisible(find.text(l10n.workPostComment));
        await tester.tap(find.text(l10n.workPostComment));
        await _pumpUntilArtworkState(
          tester,
          () =>
              tester.widget<TextField>(find.byType(TextField)).enabled == false,
        );

        await tester.tap(find.text(l10n.commonCancel));
        await tester.pumpAndSettle();
        await press(tester, 'reply-second');
        final nextReply = provider.discussion[1];
        RecordPageMemory.of(ShareEntityType.artwork, artworkKey).write(
          text: 'Second draft words',
          replyToCommentId: nextReply.id,
          replyToAuthorName: nextReply.userName,
        );
        await tester.pump();

        provider.postBarrier!.complete();
        provider.postBarrier = null;
        await _pumpUntilArtworkState(
          tester,
          () =>
              tester.widget<TextField>(find.byType(TextField)).enabled == true,
        );
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Second draft words',
        );
        expect(
          find.text(l10n.workReplying(nextReply.userName)),
          findsOneWidget,
        );
        expect(find.text(l10n.workPosted), findsOneWidget);
        expect(
          provider.calls.where((call) => call.startsWith('post:')),
          <String>['post:first:First request words'],
        );

        await tester.tap(find.text(l10n.commonCancel));
        await tester.pumpAndSettle();
      });
    }
    if (desktop) {
      testWidgets('a confirmed send closes the other artwork page editor',
          (tester) async {
        final provider = await showWork(
          tester,
          size,
          duplicateDetailPages: true,
        );
        await press(tester, 'comments');
        await press(tester, 'compose');
        await tester.enterText(find.byType(TextField), 'Shared artwork words');
        await tester.tap(find.byKey(const Key('artwork-page-second')));
        await tester.pump();
        // The other page stands at its opening; its thread is below the fold.
        await Scrollable.ensureVisible(tester.element(part('comments')));
        await tester.pump();
        expect(find.byType(TextField), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Shared artwork words',
        );

        provider.postBarrier = Completer<void>();
        await tester.ensureVisible(find.text('Post comment'));
        await tester.pump();
        await tester.tap(find.text('Post comment'));
        await _pumpUntilArtworkState(
          tester,
          () =>
              tester.widget<TextField>(find.byType(TextField)).enabled == false,
        );
        await tester.tap(find.byKey(const Key('artwork-page-first')));
        await tester.pump();
        expect(find.byType(TextField), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );

        provider.postBarrier!.complete();
        // Neither page keeps an editor, on stage or off.
        final anyEditor = find.byType(TextField, skipOffstage: false);
        await _pumpUntilArtworkState(
          tester,
          () => anyEditor.evaluate().isEmpty,
        );
        await tester.tap(find.byKey(const Key('artwork-page-second')));
        await tester.pump();
        expect(anyEditor, findsNothing);
        expect(
          provider.calls.where((call) => call.startsWith('post:')),
          <String>['post:null:Shared artwork words'],
        );
      });
    }
    testWidgets('private and inactive work cannot open share surfaces $size',
        (tester) async {
      final provider = await showWork(tester, size);
      provider.addOrUpdateArtwork(
          provider.getArtworkById(artworkKey)!.copyWith(isPublic: false));
      await tester.pump(const Duration(milliseconds: 350));
      expect(part('share'), findsNothing);
      await press(tester, 'more');
      expect(find.text('Share'), findsNothing);
      closeTop(tester);
      await tester.pump(const Duration(milliseconds: 350));

      provider.addOrUpdateArtwork(provider
          .getArtworkById(artworkKey)!
          .copyWith(isPublic: true, isActive: false));
      await tester.pump(const Duration(milliseconds: 350));
      expect(part('share'), findsNothing);
      await press(tester, 'more');
      expect(find.text('Share'), findsNothing);
    });

    testWidgets(
        'account switch closes owner dialogs and collaborator surface $size',
        (tester) async {
      for (final (option, isPublic) in [
        ('Unpublish', true),
        ('Publish', false),
        ('Delete', true)
      ]) {
        final provider = await showWork(tester, size);
        if (!isPublic) {
          provider.addOrUpdateArtwork(
              provider.getArtworkById(artworkKey)!.copyWith(isPublic: false));
          await tester.pump(const Duration(milliseconds: 350));
        }
        await press(tester, 'more');
        await tester.tap(find.text(option).last);
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(Dialog), findsOneWidget);

        provider.viewer.signOut();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();
        expect(find.byType(Dialog), findsNothing);
      }

      final provider = await showWork(tester, size);
      await press(tester, 'team');
      expect(find.byType(CollaborationPanel), findsOneWidget);
      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.byType(CollaborationPanel), findsNothing);
    });

    testWidgets('account switch leaves unrelated dialog open $size',
        (tester) async {
      final provider = await showWork(tester, size);
      await press(tester, 'more');
      await tester.tap(find.text('Delete').last);
      await tester.pump(const Duration(milliseconds: 350));
      final l = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      expect(find.text(l.artistGalleryDeleteArtworkTitle), findsOneWidget);

      unawaited(showDialog<void>(
        context: tester.element(find.byKey(const Key('work-name'))),
        builder: (_) => const AlertDialog(
          key: Key('unrelated-dialog'),
          content: Text('Unrelated dialog remains'),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('unrelated-dialog')), findsOneWidget);

      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text(l.artistGalleryDeleteArtworkTitle), findsNothing);
      expect(find.byKey(const Key('unrelated-dialog')), findsOneWidget);
    });
    testWidgets('share rechecks visibility after an owner menu is open $size',
        (tester) async {
      final provider = await showWork(tester, size);
      await press(tester, 'more');
      expect(find.text('Share'), findsOneWidget);
      provider.addOrUpdateArtwork(
          provider.getArtworkById(artworkKey)!.copyWith(isPublic: false));
      await tester.pump();
      await tester.tap(find.text('Share').last);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.textContaining('Copy link'), findsNothing);
    });

    testWidgets('share copy rechecks current artwork visibility $size',
        (tester) async {
      final provider = await showWork(tester, size);
      final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))))!;
      final clipboardCalls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clipboardCalls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ));

      await press(tester, 'share');
      expect(find.text(l10n.postDetailCopyLink), findsOneWidget);
      final artwork = provider.getArtworkById(artworkKey)!;
      provider.addOrUpdateArtwork(artwork.copyWith(isPublic: false));
      await tester.pump();
      await tester.ensureVisible(find.text(l10n.postDetailCopyLink));
      await tester.tap(find.text(l10n.postDetailCopyLink));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();

      expect(clipboardCalls, isEmpty);
      expect(find.text(l10n.workShareUnavailable), findsOneWidget);
      expect(find.text(l10n.shareLinkCopiedToast), findsNothing);
    });
    testWidgets(
        'session gap closes owner routes and settles an in-flight comment $size',
        (tester) async {
      final provider = await showWork(tester, size);
      await press(tester, 'more');
      expect(find.text('Delete'), findsOneWidget);
      provider.viewer.signOut();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Delete'), findsNothing);

      final second = await showWork(tester, size);
      await press(tester, 'comments');
      await press(tester, 'compose');
      expect(find.byType(TextField), findsOneWidget);
      second.postBarrier = Completer<void>();
      await tester.enterText(find.byType(TextField), 'Pending comment');
      final oldMemory = RecordPageMemory.of(
        ShareEntityType.artwork,
        artworkKey,
      );
      expect(oldMemory.draft?.text, 'Pending comment');
      await tester.tap(find.text('Post comment'));
      await tester.pump();
      expect(
          second.calls.where((call) => call.startsWith('post:')), hasLength(1));

      AccountSessionFixture.end();
      second.viewer.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      final newMemory = RecordPageMemory.of(
        ShareEntityType.artwork,
        artworkKey,
      );
      expect(newMemory, same(oldMemory));
      expect(newMemory.draft?.text, 'Pending comment');
      expect(newMemory.draft?.sending, isTrue);
      second.postBarrier!.complete();
      await tester.pumpAndSettle();
      expect(newMemory.draft?.sending, isNot(true),
          reason: 'the ended session cannot leave the send busy');
      expect(find.text('Comment posted'), findsNothing);
    });

    testWidgets(
        'a kept artwork action attaches without replacing page words $size',
        (tester) async {
      AccountSessionFixture.start(accountId: 'fixture-owner');
      final intent = PendingActionIntent.create(
        actionType: PendingActionType.comment,
        targetType: PendingActionTargetType.artwork,
        targetId: artworkKey,
        returnRoute: '/a/$artworkKey',
        sourceScreen: 'artwork_detail',
        draftText: 'Stored words from the action',
        replyToCommentId: 'stored-parent',
        replyToAuthorName: 'Stored author',
      )!;
      final memory = RecordPageMemory.of(ShareEntityType.artwork, artworkKey)
        ..write(
          text: 'Words already on this page',
          replyToCommentId: 'page-parent',
          replyToAuthorName: 'Page author',
        );
      final pending = _RestoredArtworkCommentProvider(intent);
      addTearDown(pending.dispose);

      await showWork(tester, size, pendingActionProvider: pending);
      await letSessionReadsAnswer(tester);
      await _pumpUntilArtworkState(tester, () => pending.takeCalls > 0);

      expect(memory.draft?.text, 'Words already on this page');
      expect(memory.draft?.replyToCommentId, 'page-parent');
      expect(memory.draft?.replyToAuthorName, 'Page author');
      expect(memory.draft?.keptAction, same(intent));
      expect(pending.takeCalls, 1,
          reason: 'the matching kept action is claimed once');
    });

    testWidgets(
        'owner actions require confirmation and menu share opens the real sheet $size',
        (tester) async {
      final p = await showWork(tester, size);
      for (final option in ['Delete', 'Unpublish', 'Share']) {
        await press(tester, 'more');
        await tester.tap(find.text(option).last);
        await tester.pump(const Duration(milliseconds: 350));
        if (option == 'Share') {
          expect(find.textContaining('Copy link'), findsWidgets);
        } else {
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(p.calls, isNot(contains('back')));
          expect(find.byKey(const Key('work-name')), findsOneWidget);
        }
      }
    });
    testWidgets('owner, route sheet, share and AR $size', (tester) async {
      final p = await showWork(tester, size);
      await press(tester, 'map');
      expect(p.calls, contains('/explore'));
      final request = p.map.takeShellRequest()!;
      expect(request.target.artworkId, artworkKey);
      expect(request.target.minZoom, 16);
      expect(request.autoFollow, isFalse);
      for (final id in ['more', 'directions', 'share', 'scan']) {
        await press(tester, id);
        switch (id) {
          case 'more':
            for (final label in ['Edit', 'Share', 'Unpublish', 'Delete']) {
              expect(find.text(label), findsOneWidget);
            }
          case 'directions':
            expect(find.textContaining('OpenStreetMap'), findsWidgets);
            expect(find.text('Directions to Vrt na zidu'), findsOneWidget);
          case 'share':
            expect(find.textContaining('Copy link'), findsWidgets);
          case 'scan':
            expect(find.text('scanner destination'), findsOneWidget);
        }
        Navigator.of(tester.element(
                find.byKey(const Key('work-name'), skipOffstage: false)))
            .pop();
        await tester.pumpAndSettle();
      }
    });
    testWidgets('no photograph, no place, guest, empty thread $size',
        (tester) async {
      await showWork(tester, size, sparse: true);
      expect(find.text('Unknown artist'), findsOneWidget);
      // R77 (artwork-bare): the kind's drawing takes the large place and no
      // caption is drawn; the words are still spoken.
      expect(find.bySemanticsLabel('No photo yet'), findsOneWidget);
      expect(tester.getSize(part('picture')).width,
          closeTo(desktop ? 437 : 348, 1));
      for (final id in [
        'map',
        'directions',
        'visit',
        'team',
        'gallery',
        'scan'
      ]) {
        expect(part(id), findsNothing);
      }
      await press(tester, 'comments');
      // Round 2: the thread stands open; a guest is offered the sign-in link.
      expect(part('join'), findsOneWidget);
      expect(part('compose'), findsNothing);
      // The history read's wait for a stored session ends on the test clock.
      await tester.pump(const Duration(seconds: 2));
    });
    testWidgets('failed request keeps the photograph frame $size',
        (tester) async {
      await showWork(tester, size, fail: true, extras: 0);
      // R77: the opening says a failed photograph in the shared words.
      expect(find.text('This did not load.'), findsOneWidget);
      expect(find.bySemanticsLabel('This did not load.'), findsWidgets);
      expect(find.bySemanticsLabel('No photo yet'), findsNothing);
      final frame = tester.getRect(part('picture'));
      await Scrollable.ensureVisible(tester.element(find.text('Retry')),
          alignment: .5);
      await tester.pump();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(tester.getSize(part('picture')), frame.size);
    });
  }
  for (final size in const <Size>[Size(768, 1400), Size(1440, 1200)]) {
    testWidgets(
        'a signed-in nonmanager is told when nobody else is there $size',
        (tester) async {
      if (!AppConfig.isFeatureEnabled('collabInvites')) return;
      final provider = SampleProvider()..collaborators = const <CollabMember>[];
      await showWork(tester, size,
          sample: provider, viewerOwns: false, viewerSignedIn: true);
      final l10n = AppLocalizations.of(
        tester.element(find.byKey(const Key('work-name'))),
      )!;

      // The list is read when the section is opened. A pressed row answers:
      // it stays and says that nobody is there, without a tool to add people.
      expect(find.byKey(const Key('work-team')), findsOneWidget);
      await press(tester, 'team');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(provider.calls, contains('members:artworks:$artworkKey'));
      expect(find.byKey(const Key('work-team')), findsOneWidget);
      expect(find.text(l10n.collectionSettingsCollaboration), findsNothing);
      expect(find.text(l10n.collabPanelNoCollaborators), findsOneWidget);
      expect(find.text(l10n.collabPanelInviteTitle), findsNothing);
      expect(find.byTooltip(l10n.commonRefresh), findsNothing);
      await press(tester, 'team');
      expect(find.text(l10n.collabPanelNoCollaborators), findsNothing);
      expect(tester.takeException(), isNull);
    }, skip: !AppConfig.isFeatureEnabled('collabInvites'));
  }
  testWidgets(
      'an empty collaborator result is scoped to the work and current manager',
      (tester) async {
    final provider = SampleProvider()..collaborators = const <CollabMember>[];
    await showWork(
      tester,
      const Size(768, 1200),
      sample: provider,
      viewerOwns: false,
      viewerSignedIn: true,
    );
    int reads() =>
        provider.calls.where((call) => call.startsWith('members:')).length;
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
    }

    // A new viewer finds the section closed; opened, it is read for them and
    // an empty answer is said.
    Future<void> opensAndGoes(String who) async {
      final before = reads();
      expect(part('team'), findsOneWidget, reason: who);
      await press(tester, 'team');
      await settle();
      expect(reads(), greaterThan(before), reason: who);
      expect(part('team-empty'), findsOneWidget, reason: who);
    }

    Future<void> becomes(String account, String wallet,
        {bool owner = false}) async {
      // A change of account signs the viewer of before out first.
      provider.viewer.signOut();
      await settle();
      AccountSessionFixture.start(accountId: account, wallet: wallet);
      provider.viewer
        ..owner = owner
        ..signedIn = true
        ..notifyListeners();
      await settle();
    }

    await opensAndGoes('first viewer');
    await becomes('second-viewer', 'second');
    await opensAndGoes('second viewer');

    // The same work learns its owner: the answer of before no longer counts.
    final beforeOwner = reads();
    provider.addOrUpdateArtwork(provider
        .getArtworkById(artworkKey)!
        .copyWith(walletAddress: 'hydrated-owner'));
    await settle();
    expect(reads(), greaterThan(beforeOwner));
    expect(part('team-empty'), findsOneWidget);
    provider.addOrUpdateArtwork(provider
        .getArtworkById(artworkKey)!
        .copyWith(walletAddress: 'fixture-owner'));
    await settle();

    // The manager keeps the section, empty or not: people are added there.
    await becomes('owner-again', 'fixture-owner', owner: true);
    await press(tester, 'team');
    await settle();
    expect(part('team'), findsOneWidget);

    await becomes('second-visitor', 'second');
    await opensAndGoes('visitor after the owner');
    await becomes('first-visitor', 'first');
    await opensAndGoes('first visitor again');
    expect(tester.takeException(), isNull);
  }, skip: !AppConfig.isFeatureEnabled('collabInvites'));
  for (final width in const <double>[761, 768]) {
    for (final scale in const <double>[1, 1.3, 2]) {
      testWidgets(
          'real artwork collaborator heading keeps the control clear at $width x$scale',
          (tester) async {
        await showWork(
          tester,
          Size(width, 1200),
          scale: scale,
          viewerOwns: true,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('work-name'))),
        )!;
        await press(tester, 'team');

        final section = find.byKey(const Key('work-team'));
        final heading = find.descendant(
          of: section,
          matching: find.byType(HomeHeading),
        );
        final word = find.descendant(
          of: heading,
          matching: find.byType(KubusFamilyBrandText),
        );
        final chevron = find.descendant(
          of: section,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is KubusIcon && widget.glyph == KubusGlyph.chevron,
          ),
        );
        final control = find
            .ancestor(
              of: chevron,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is SizedBox &&
                    widget.width == 48 &&
                    widget.height == 48,
              ),
            )
            .first;
        expect(find.text(l10n.workCollaborators), findsOneWidget);
        expect(word, findsOneWidget);
        expect(chevron, findsOneWidget);
        expect(control, findsOneWidget);

        final context = tester.element(word);
        final style = tester.widget<KubusFamilyBrandText>(word).style!;
        final titleRect = tester.getRect(word);
        final controlRect = tester.getRect(control);
        final headingRect = tester.getRect(heading);
        final availableForWord = controlRect.top >= titleRect.bottom
            ? headingRect.width
            : controlRect.left - headingRect.left;
        expect(style.fontSize, greaterThanOrEqualTo(15));
        expect(
          kubusWidestWord(context, l10n.workCollaborators, style),
          lessThanOrEqualTo(availableForWord + 1),
        );
        expect(tester.takeException(), isNull);
      }, skip: !AppConfig.isFeatureEnabled('collabInvites'));
    }
  }
  for (final (label, size) in const <(String, Size)>[
    ('320 square', Size(320, 320)),
    ('390 phone', Size(390, 320)),
    ('1440 short desktop', Size(1440, 400)),
  ]) {
    for (final sl in const <bool>[false, true]) {
      for (final missing in const <bool>[true, false]) {
        testWidgets(
            'work ${missing ? 'missing' : 'failed'} action survives drag at $label in ${sl ? 'sl' : 'en'} with large text',
            (tester) async {
          final provider =
              missing ? _CachedNotFoundProvider() : SampleProvider()
                ..offline = true;
          await showWork(
            tester,
            size,
            sample: provider,
            scale: 2,
            sl: sl,
            extras: 0,
          );
          await tester.pumpAndSettle();
          final l10n = AppLocalizations.of(
            tester.element(find.byType(ArtworkDetailPage)),
          )!;
          final action = find.text(
            missing ? l10n.commonOpenMap : l10n.commonRetry,
          );
          expect(action, findsOneWidget);
          final scrollable = find
              .ancestor(of: action, matching: find.byType(Scrollable))
              .first;
          await tester.dragUntilVisible(
            action,
            scrollable,
            const Offset(0, -80),
          );
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          if (missing) {
            // The map itself needs the whole app; the page's part is the way.
            final button = tester.widget<KubusStateAction>(
              find.ancestor(
                of: action,
                matching: find.byType(KubusStateAction),
              ),
            );
            expect(button.onPressed, isNotNull);
          } else {
            provider.offline = false;
            await tester.tap(action.hitTestable());
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 600));
            expect(find.byKey(const Key('work-name')), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
  test('the written place of a full record reaches the page', () {
    final work = parseArtworkFromBackendJson({
      'id': 'placed',
      'location': {'lat': 46.05, 'lng': 14.5, 'name': 'Vodnikov trg, Ljubljana'}
    });
    expect(work.metadata?['locationName'], 'Vodnikov trg, Ljubljana');
  });
  testWidgets('inside the app the recorded place stands above the coordinates',
      (tester) async {
    await showWork(tester, const Size(1440, 900),
        recordedPlace: 'Valence, France');
    expect(find.text('Valence, France'), findsOneWidget);
  });
  testWidgets(
      'a shared link page uses full desktop width and still has the drawn facts column',
      (tester) async {
    final sample = SampleProvider()
      ..seedSpatialHistoryForTesting(
        artworkKey,
        ArtworkSpatialHistory(
          history: [
            ArtworkSpatialCapture(
              id: 'public-capture',
              artworkId: artworkKey,
              capturedAt: DateTime.utc(2026, 12, 12),
              version: 1,
              variants: const [],
              isCurrent: true,
            ),
          ],
        ),
      );
    await showWork(
      tester,
      const Size(1440, 900),
      sample: sample,
      spatialCaptureCount: 1,
    );
    // R77: the words and facts stand in the column beside the picture, the
    // chapters below it on one content edge.
    final picture = tester.getRect(part('picture'));
    final name = tester.getRect(find.byKey(const Key('work-name')));
    final facts = tester.getRect(part('facts'));
    expect(name.left, greaterThan(picture.right));
    expect(facts.left, closeTo(name.left, 1));
    final archive = tester.getRect(find.text('Model', skipOffstage: false));
    expect(archive.top, greaterThan(picture.bottom));
    expect(archive.left, closeTo(tester.getRect(part('figures')).left, 1));
    expect(tester.takeException(), isNull);
  });
  testWidgets('on a very wide window the page keeps the 1440 grid, centred',
      (tester) async {
    await showWork(tester, const Size(2400, 1300));
    const outer = (2400 - 1440) / 2;
    // R77: the opening keeps the drawn widths on the centred page, as the
    // event page does; a tall photograph starts at 419.
    final picture = tester.getRect(part('picture'));
    expect(picture.left, closeTo(outer + 419, 1));
    expect(picture.right, closeTo(outer + 899, 1));
    expect(tester.getRect(find.byKey(const Key('work-name'))).left,
        closeTo(outer + 920, 1));
    expect(tester.getRect(part('facts')).left, closeTo(outer + 920, 1));
    expect(tester.getRect(part('date')).right,
        lessThanOrEqualTo(outer + 1440 - 40 + 1));
    expect(tester.takeException(), isNull);
  });
  for (final size in [
    const Size(360, 780),
    const Size(390, 844),
    const Size(430, 932),
    const Size(844, 390),
    const Size(1024, 768),
    const Size(1216, 900),
    const Size(1440, 900),
    const Size(2400, 1300)
  ]) {
    testWidgets('wraps and scales at $size', (tester) async {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final sl in [true, false]) {
          for (final dark in [false, true]) {
            await showWork(tester, size,
                scale: scale, dark: dark, sl: sl, long: true);
            await press(tester, 'comments');
            expect(tester.takeException(), isNull,
                reason: '$size $scale sl=$sl dark=$dark');
          }
        }
      }
    });
  }
}
