import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collection_record.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/screens/community/profile_posts_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_profile;
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/user_profile_navigation.dart';
import 'package:art_kubus/widgets/common/artwork_cover_fallback.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_ink_numeral.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_list.dart';
import 'package:art_kubus/widgets/creator/creator_kit.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/island_harness.dart';
import '../../support/product_surface_harness.dart';
import '../../store_profile/store_profile_test_helpers.dart';

Finder get _more => find.byWidgetPredicate(
    (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.more);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('review 1', _review);

  testWidgets('a public viewer can save, share and report a collection',
      (tester) async {
    final harness = _CollectionHarness();
    addTearDown(harness.dispose);

    await pumpWithIsland(
      tester,
      harness.app(const CollectionDetailScreen(collectionId: 'collection-1')),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byTooltip('Share'), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    await tester.tap(_more);
    await tester.pumpAndSettle();
    expect(find.text('Report content'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('on the phone Back is the plain arrow, without an offset',
      (tester) async {
    final harness = _CollectionHarness();
    addTearDown(harness.dispose);
    _view(tester, const Size(390, 1200));
    await tester.pumpWidget(harness.app(Builder(
        builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const CollectionDetailScreen(
                    collectionId: 'collection-1'))),
            child: const Text('open')))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.widget<KubusBackSquare>(find.byType(KubusBackSquare)).block,
        isFalse);
  });

  testWidgets('a public embedded collection offers the same actions',
      (tester) async {
    final harness = _CollectionHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const CollectionDetailScreen(
      collectionId: 'collection-1',
      embedded: true,
    )));
    await tester.pumpAndSettle();

    expect(_more, findsOneWidget);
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

    final picture = tester
        .getRect(find.byKey(const ValueKey<String>('record-opening-picture')));
    final name = tester.getRect(find.text('Public collection'));
    final save = tester
        .getRect(find.byKey(const ValueKey<String>('collection-save-action')));
    expect(picture.left, 0);
    expect(picture.width, closeTo(390, .5));
    expect(picture.top, 0);
    expect(name.top, greaterThan(picture.bottom));
    expect(name.left, closeTo(21, .5));
    // Save is the labelled button of the other records.
    expect(find.text('Save'), findsOneWidget);
    expect(save.left, closeTo(21, .5));
    expect(save.width, closeTo(348, .5));
  });

  for (final (label, size, at) in const [
    ('phone', Size(390, 700), Offset(21, 34)),
    ('tablet', Size(768, 700), Offset(40, 40)),
  ]) {
    testWidgets('on a $label Back stands over the picture, at the margin',
        (tester) async {
      final harness = _CollectionHarness(works: const [
        {'id': 'w1', 'title': 'First work'},
      ]);
      addTearDown(harness.dispose);
      _view(tester, size);
      await tester.pumpWidget(harness.app(Builder(
          builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const CollectionDetailScreen(
                      collectionId: 'collection-1'))),
              child: const Text('open')))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final back = tester.getRect(find.byType(KubusBackSquare));
      final picture = tester.getRect(
          find.byKey(const ValueKey<String>('record-opening-picture')));
      expect(picture.top, 0);
      expect(picture.left, 0);
      expect(back.topLeft, at);
      expect(back.size, const Size(48, 48));
      expect(find.byKey(const ValueKey<String>('collection-save-action')),
          findsOneWidget);

      // It leaves with the picture and never lies over the words below.
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pump();
      final gone = picture.top -
          tester
              .getRect(
                  find.byKey(const ValueKey<String>('record-opening-picture')))
              .top;
      expect(gone, greaterThan(100));
      expect(tester.getRect(find.byType(KubusBackSquare)).top,
          moreOrLessEquals(at.dy - gone, epsilon: .5));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a work credits its maker by name, as the head does',
      (tester) async {
    final harness = _CollectionHarness(
        seed: false,
        answer: Future.value(const {
          'id': 'collection-1',
          'name': 'Public collection',
          'walletAddress': 'owner-wallet-address',
          'owner': {'displayName': 'Maja Novak', 'username': 'maja_novak'},
          'artworkCount': 1,
          'artworks': [
            {'id': 'w1', 'title': 'Passage', 'artistName': '@maja_novak'},
          ],
        }));
    addTearDown(harness.dispose);
    _view(tester, const Size(390, 2000));
    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pumpAndSettle();
    expect(find.text('Maja Novak'), findsNWidgets(2));
    expect(find.text('@maja_novak'), findsNothing);
    // The maker's name leads to a person: it is no bold action.
    final head = tester
        .widget<Text>(find.descendant(
            of: find.widgetWithText(HomeLink, 'Maja Novak'),
            matching: find.text('Maja Novak')))
        .style!;
    expect(head.fontWeight, FontWeight.w400);
    expect(head.decoration, TextDecoration.underline);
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
    // The number and its word stand on the square's left edge: the figure's
    // own room at its left stays outside the line.
    final figure = find.text('3');
    final style = tester.widget<Text>(figure).style!;
    expect(
        tester.getTopLeft(figure).dx +
            KubusInkNumeral.lead('3', style.fontSize!,
                spacing: style.letterSpacing ?? 0),
        closeTo(165, 1));
    expect(tester.getTopLeft(figure).dx, lessThan(160));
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

  testWidgets('outside the shell a wider window centres the 1440 page',
      (tester) async {
    final harness = _CollectionHarness(works: const [
      {'id': 'w1', 'title': 'First work'},
    ]);
    addTearDown(harness.dispose);
    _view(tester, const Size(2000, 1800));

    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pumpAndSettle();

    final picture = tester
        .getRect(find.byKey(const ValueKey<String>('record-opening-picture')));
    final wall = tester
        .getRect(find.byKey(const ValueKey<String>('collection-artwork-wall')));
    expect(picture.left, closeTo(280, .01));
    expect(picture.width, closeTo(899, .01));
    expect(wall.left, closeTo(280 + 419, .01));
    expect(wall.right, lessThanOrEqualTo(1720));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the collection list scrolls through the wide window margins',
      (tester) async {
    final harness = _CollectionHarness(works: const [
      {'id': 'w1', 'title': 'First work'},
      {'id': 'w2', 'title': 'Second work'},
      {'id': 'w3', 'title': 'Third work'},
    ]);
    addTearDown(harness.dispose);
    _view(tester, const Size(2560, 500));

    await tester.pumpWidget(harness
        .app(const CollectionDetailScreen(collectionId: 'collection-1')));
    await tester.pumpAndSettle();

    final list = find.byType(ListView);
    expect(tester.getRect(list).left, 0);
    expect(tester.getRect(list).width, 2560);
    final scroll = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)).first);
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    await tester.dragFrom(const Offset(4, 450), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, greaterThan(0));
  });

  for (final (width, words) in const [(390.0, 'phone'), (1440.0, 'desktop')]) {
    testWidgets('the $words page names who made the collection',
        (tester) async {
      _view(tester, Size(width, 2000));
      Future<void> open(Map<String, dynamic> maker) async {
        final harness = _CollectionHarness(
            seed: false,
            answer: Future.value({
              'id': 'collection-1',
              'name': 'Public collection',
              'isPublic': true,
              'artworkCount': 0,
              ...maker,
            }));
        addTearDown(harness.dispose);
        await tester.pumpWidget(harness.app(CollectionDetailScreen(
            key: UniqueKey(), collectionId: 'collection-1')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // An account without a wallet is a maker like any other.
      await open(const {
        'walletAddress': null,
        'owner': {'username': 'example_maker', 'displayName': 'Example Maker'},
      });
      expect(find.widgetWithText(HomeLink, 'Example Maker'), findsOneWidget);
      final name = tester.getRect(find.text('Public collection'));
      final maker = tester.getRect(find.text('Example Maker'));
      expect(maker.left, closeTo(name.left, .5));
      expect(maker.top, greaterThan(name.bottom));

      // A name beats the address, a username stands in for a missing name.
      const wallet = '4Nd1mYw3uQbQb1cQ1M8uQ6H8mY1kz3pV7yqX2sT5aBcD';
      await open(const {
        'walletAddress': wallet,
        'owner': {'username': 'example_maker', 'displayName': ''},
      });
      expect(find.text('@example_maker'), findsOneWidget);
      expect(find.textContaining('4Nd1'), findsNothing);

      // Without any name the address still says that somebody made it.
      await open(const {'walletAddress': wallet});
      expect(find.textContaining('4Nd1'), findsOneWidget);

      // Nobody is invented.
      await open(const {'walletAddress': null});
      expect(find.byType(HomeLink), findsNothing);
    });
  }

  testWidgets(
      'a cold phone collection maker retries, follows the account, and returns to the collection',
      (tester) async {
    final backend = _ColdMakerBackend(searchMode: 'partial');
    final takeover = PublicEntityTakeoverProvider();
    final observer = _RoutePushCounter();
    Object? signInArguments;
    await _pumpColdCollectionMaker(
      tester,
      size: const Size(390, 844),
      backend: backend,
      takeover: takeover,
      observer: observer,
      onSignInArguments: (value) => signInArguments = value,
    );
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(HomeLink, 'Ana'), findsOneWidget);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CollectionDetailScreen)),
    )!;
    final collectionContext = tester.element(
      find.byType(CollectionDetailScreen),
    );
    final pushesBeforeProfile = observer.pushes;

    await tester.tap(find.widgetWithText(HomeLink, 'Ana'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(observer.pushes, pushesBeforeProfile + 1);
    expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
    expect(backend.searchReads, 1);
    expect(backend.profileReads, 0,
        reason: 'a partial username result cannot open another profile');
    await tester.tap(find.byTooltip(l10n.commonBack).hitTestable().first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.widgetWithText(HomeLink, 'Ana'), findsOneWidget);

    backend.searchMode = 'failed';
    await tester.tap(find.widgetWithText(HomeLink, 'Ana'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(observer.pushes, pushesBeforeProfile + 2);
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);

    backend.searchMode = 'exact';
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    expect(backend.searchReads, 3);
    expect(backend.profileReads, 1);
    expect(find.text('Ana'), findsWidgets);
    expect(find.text(l10n.commonFollow), findsOneWidget);

    await _openAllMakerPostsAndReturn(
      tester,
      backend,
      expectedSearchReads: 3,
      firstPageFillsWindow: true,
    );
    expect(find.text(l10n.commonFollow), findsOneWidget);

    final profileContext = tester.element(find.text(l10n.commonFollow));
    // The posts below were opened: the head is above the window's edge.
    await tester.ensureVisible(find.text(l10n.commonFollow));
    await tester.pump();
    await tester.tap(find.text(l10n.commonFollow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Already have an account? Sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final pending = tester
        .element(find.text('collection maker sign-in'))
        .read<PendingActionProvider>()
        .pending;
    expect(pending?.targetId, _ColdMakerBackend.accountId);
    final redirectRoute = (signInArguments as Map?)?['redirectRoute'] as String;
    expect(redirectRoute,
        '/u/${Uri.encodeComponent(_ColdMakerBackend.profileId)}');

    Navigator.of(tester.element(find.text('collection maker sign-in'))).pop();
    await tester.pump(const Duration(milliseconds: 400));
    // The sheet closed itself on the way to the sign-in page.
    Navigator.of(profileContext).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.widgetWithText(HomeLink, 'Ana'), findsOneWidget);

    final restoredId = Uri.decodeComponent(
      Uri.parse(redirectRoute).pathSegments.last,
    );
    final pushesBeforeRestore = observer.pushes;
    unawaited(UserProfileNavigation.open(
      collectionContext,
      userId: restoredId,
      routeName: redirectRoute,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    expect(observer.pushes, pushesBeforeRestore + 1);
    expect(backend.searchReads, 3,
        reason: 'the restored profile is opened from its route id');
    expect(find.text(l10n.commonFollow), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.commonBack).hitTestable().first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.widgetWithText(HomeLink, 'Ana'), findsOneWidget,
        reason:
            'one Back from the reconstructed profile returns to collection');

    await tester.pumpWidget(const SizedBox.shrink());
    // The last profile read still waits for the stored session.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
      'a cold desktop collection maker messages the account and returns to the collection',
      (tester) async {
    final backend = _ColdMakerBackend(searchMode: 'partial');
    final takeover = PublicEntityTakeoverProvider();
    final observer = _RoutePushCounter();
    Object? signInArguments;
    await _pumpColdCollectionMaker(
      tester,
      size: const Size(1280, 900),
      backend: backend,
      takeover: takeover,
      observer: observer,
      onSignInArguments: (value) => signInArguments = value,
    );
    expect(tester.takeException(), isNull);
    final maker = find.widgetWithText(HomeLink, 'Ana');
    expect(maker, findsOneWidget);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CollectionDetailScreen)),
    )!;
    final collectionContext = tester.element(
      find.byType(CollectionDetailScreen),
    );
    final pushesBeforeProfile = observer.pushes;

    await tester.tap(maker);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(observer.pushes, pushesBeforeProfile + 1);
    expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
    expect(backend.searchReads, 1);
    expect(backend.profileReads, 0,
        reason: 'a partial username result cannot open another profile');
    await tester.tap(find.byTooltip(l10n.commonBack).hitTestable().first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.widgetWithText(HomeLink, 'Ana'), findsOneWidget);

    backend.searchMode = 'exact';
    await tester.tap(find.widgetWithText(HomeLink, 'Ana'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    final profileMessage = find.text('Message');
    expect(profileMessage, findsOneWidget);
    expect(observer.pushes, pushesBeforeProfile + 2);
    expect(backend.searchReads, 2);
    expect(backend.profileReads, 1);
    await _openAllMakerPostsAndReturn(
      tester,
      backend,
      expectedSearchReads: 2,
      firstPageFillsWindow: false,
    );

    expect(
      backend.postRequests.any((request) =>
          Uri.splitQueryString(request)['authorWallet'] ==
          _ColdMakerBackend.linkedWallet),
      isTrue,
    );

    final profileContext = tester.element(profileMessage);
    await tester.ensureVisible(profileMessage);
    await tester.pump();
    await tester.tap(profileMessage);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Already have an account? Sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // A message is not kept for later: sign-in only comes back to the maker.
    final redirectRoute = (signInArguments as Map?)?['redirectRoute'] as String;
    expect(redirectRoute,
        '/u/${Uri.encodeComponent(_ColdMakerBackend.profileId)}');

    Navigator.of(tester.element(find.text('collection maker sign-in'))).pop();
    await tester.pump(const Duration(milliseconds: 400));
    // The sheet closed itself on the way to the sign-in page.
    Navigator.of(profileContext).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.widgetWithText(HomeLink, 'Ana'), findsOneWidget);

    final restoredId = Uri.decodeComponent(
      Uri.parse(redirectRoute).pathSegments.last,
    );
    final pushesBeforeRestore = observer.pushes;
    unawaited(UserProfileNavigation.open(
      collectionContext,
      userId: restoredId,
      routeName: redirectRoute,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    expect(observer.pushes, pushesBeforeRestore + 1);
    expect(backend.searchReads, 2,
        reason: 'the restored profile is opened from its route id');
    expect(find.text('Message'), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.commonBack).hitTestable().first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.widgetWithText(HomeLink, 'Ana'), findsOneWidget,
        reason:
            'one Back from the reconstructed profile returns to collection');

    await tester.pumpWidget(const SizedBox.shrink());
    // The last profile read still waits for the stored session.
    await tester.pump(const Duration(seconds: 2));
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

  storeProfileWidgetTest(
      'collection makers never show a wallet in store layouts', (tester) async {
    const wallet = 'So11111111111111111111111111111111111111112';
    for (final locale in const [Locale('en'), Locale('sl')]) {
      for (final size in const [Size(390, 1000), Size(1024, 1400)]) {
        final harness = _CollectionHarness(
          answer: Future<Map<String, dynamic>>.value(<String, dynamic>{
            'id': 'collection-1',
            'name': 'Public collection',
            'wallet_address': wallet,
            'is_public': true,
            'artwork_count': 0,
          }),
        );
        _view(tester, size);
        await tester.pumpWidget(harness.app(
          const CollectionDetailScreen(collectionId: 'collection-1'),
          locale: locale,
        ));
        await tester.pumpAndSettle();

        final loaded = harness.collections.getCollectionById('collection-1');
        expect(loaded?.id, 'collection-1');
        expect(loaded?.walletAddress, wallet,
            reason: 'the maker privacy assertion needs the loaded wallet');
        expect(find.textContaining(wallet), findsNothing);
        expect(find.bySemanticsLabel(RegExp(wallet)), findsNothing);
        final shortWallet =
            '${wallet.substring(0, 6)}...${wallet.substring(wallet.length - 4)}';
        expect(find.textContaining(shortWallet), findsNothing);
        expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(shortWallet))),
          findsNothing,
        );
        if (size.width >= 900) {
          final label =
              locale.languageCode == 'sl' ? 'Ogled profila' : 'View profile';
          final maker = find.text(label);
          expect(maker, findsOneWidget);
          await tester.tap(maker);
          await tester.pump();
          final destination = tester.widget<desktop_profile.UserProfileScreen>(
            find.byType(desktop_profile.UserProfileScreen),
          );
          expect(destination.userId, wallet,
              reason: 'the localized link still opens the public maker');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        harness.dispose();
      }
    }
  });

  testWidgets('a public maker name takes the place of the profile link',
      (tester) async {
    if (AppConfig.web3Enabled) {
      markTestSkipped(
          'Store collection copy requires --dart-define=KUBUS_WEB3_ENABLED=false.');
      return;
    }
    final harness = _CollectionHarness(
      answer: Future<Map<String, dynamic>>.value(const <String, dynamic>{
        'id': 'collection-1',
        'name': 'Public collection',
        'wallet_address': 'So11111111111111111111111111111111111111112',
        'owner': <String, dynamic>{'displayName': 'Public maker'},
        'is_public': true,
        'artwork_count': 0,
      }),
    );
    addTearDown(harness.dispose);
    _view(tester, const Size(1024, 1400));
    await tester.pumpWidget(harness.app(
      const CollectionDetailScreen(collectionId: 'collection-1'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Public maker'), findsOneWidget);
    expect(find.text('View profile'), findsNothing);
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
    expect(find.byType(ArtworkCoverFallback), findsNWidgets(3));
    // The opening draws its own picture, like the other records (V2, 6d).
    expect(find.byType(ArtworkWallDrawing), findsOneWidget);
    expect(find.text('Maja Novak'), findsOneWidget);
    // A work without an address says its name and is no button.
    expect(
      find.ancestor(
          of: find.text('No address'), matching: find.byType(KubusPressable)),
      findsNothing,
    );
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
    expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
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
    expect(find.byType(PublicEntityNotFoundWords), findsNothing);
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
    expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
    expect(find.text('Public collection'), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
    // Without its own address Back would start the first page afresh.
    expect(PublicEntryNavigation.instance.visibleEntityUrl,
        endsWith('/collections/collection-1'));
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
      expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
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

  for (final (label, size) in const <(String, Size)>[
    ('320 square', Size(320, 320)),
    ('390 phone', Size(390, 320)),
    ('1440 short desktop', Size(1440, 400)),
  ]) {
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final status in const <int>[404, 503]) {
        testWidgets(
            'collection $status action survives drag at $label in ${locale.languageCode} with large text',
            (tester) async {
          _view(tester, size);
          final harness = _CollectionHarness(
            loadError: BackendApiRequestException(
              statusCode: status,
              path: '/api/collections/collection-1',
            ),
            seed: false,
          );
          addTearDown(harness.dispose);
          final places = <KubusPlace>[];
          await tester.pumpWidget(harness.app(
            DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () {},
              navigateToRoute: (_) {},
              openPlace: places.add,
              openNotifications: () {},
              openFunctionsPanel: (_, {Widget? content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: true,
              child: const CollectionDetailScreen(
                collectionId: 'collection-1',
              ),
            ),
            locale: locale,
            textScale: 2,
          ));
          await tester.pumpAndSettle();
          final l10n = AppLocalizations.of(
            tester.element(find.byType(CollectionDetailScreen)),
          )!;
          final action = find.text(
            status == 404 ? l10n.commonOpenMap : l10n.commonRetry,
            // Under the title of a low window: reached by scrolling.
            skipOffstage: false,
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
          await tester.tap(action.hitTestable());
          await tester.pumpAndSettle();
          if (status == 404) {
            expect(places, contains(KubusPlace.map));
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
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

  Widget app(
    Widget child, {
    ThemeData? theme,
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) =>
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionsProvider>.value(value: collections),
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ChangeNotifierProvider<SavedItemsProvider>.value(value: savedItems),
          ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
            value: takeover,
          ),
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
          // The phone island of the page reads the unread count.
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: MaterialApp(
          theme: theme,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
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

class _RoutePushCounter extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
    super.didPush(route, previousRoute);
  }
}

class _ColdMakerBackend {
  _ColdMakerBackend({required this.searchMode});

  static const profileId = '22222222-2222-4222-8222-222222222222';
  static const accountId = '33333333-3333-4333-8333-333333333333';
  static const linkedWallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

  String searchMode;
  int searchReads = 0;
  int profileReads = 0;
  final List<String> profileReadPaths = <String>[];
  final List<String> postRequests = <String>[];

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (path == '/api/collections/collection-1') {
      return http.Response(
        '{"success":true,"data":{"id":"collection-1",'
        '"name":"Public collection","walletAddress":null,'
        '"owner":{"username":"ana","displayName":"Ana"},'
        '"isPublic":true,"artworkCount":0,"artworks":[]}}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (path == '/api/search') {
      searchReads++;
      if (searchMode == 'failed') {
        return http.Response('{}', 503);
      }
      final profiles = <Map<String, String>>[
        <String, String>{
          'profileId': '44444444-4444-4444-8444-444444444444',
          'username': 'ana_studio',
        },
        if (searchMode == 'exact')
          <String, String>{'profileId': profileId, 'username': '@ANA'},
      ];
      return http.Response(
        jsonEncode(<String, Object>{
          'success': true,
          'results': <String, Object>{'profiles': profiles},
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (path == '/api/profiles/$profileId') {
      profileReads++;
      profileReadPaths.add(path);
      return http.Response(
        '{"success":true,"data":{"profileId":"$profileId",'
        '"userId":"$accountId","username":"ana",'
        '"displayName":"Ana","walletAddress":"$linkedWallet",'
        '"allowMessages":true,"createdAt":"2026-12-01T00:00:00.000Z"}}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (path.contains('/api/community/posts')) {
      postRequests.add(request.url.query);
      return http.Response(
        jsonEncode(<String, Object>{
          'success': true,
          'data': <Map<String, Object>>[
            for (var index = 0; index < 4; index++)
              <String, Object>{
                'id': 'maker-post-$index',
                'content': 'Collection maker post $index',
                'createdAt': '2026-12-01T00:00:00.000Z',
                'author': <String, Object>{
                  'userId': accountId,
                  'walletAddress': linkedWallet,
                  'displayName': 'Ana',
                  'username': 'ana',
                },
                'stats': <String, int>{
                  'likes': 0,
                  'comments': 0,
                  'shares': 0,
                  'views': 0,
                },
              },
          ],
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (path.contains('/api/achievements/')) {
      return http.Response(
        '{"success":true,"definitions":[],"progress":[]}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (path.contains('/api/stats/user/')) {
      return http.Response(
        '{"success":true,"data":{"counters":{"posts":4,'
        '"followers":0,"following":0}}}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.Response(
      '{"success":true,"isFollowing":false,"data":[]}',
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

Future<void> _pumpColdCollectionMaker(
  WidgetTester tester, {
  required Size size,
  required _ColdMakerBackend backend,
  required PublicEntityTakeoverProvider takeover,
  required _RoutePushCounter observer,
  required void Function(Object?) onSignInArguments,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  // Without an answer from the secure store every request waits a second.
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  await UserService.clearCache();
  ProfilePackageService.clearMemoryCacheForTesting();
  BackendApiService().setHttpClient(MockClient(backend.handle));
  addTearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    unawaited(UserService.clearCache());
    ProfilePackageService.clearMemoryCacheForTesting();
  });
  addTearDown(takeover.dispose);
  takeover.seed(
    initialUri: Uri.parse('/en/collections/collection-1'),
    target: const ShareDeepLinkTarget(
      type: ShareEntityType.collection,
      id: 'collection-1',
      localeCode: 'en',
    ),
  );
  final errorHandler = FlutterError.onError;
  await pumpProductSurface(
    tester,
    size: size,
    extraProviders: [
      ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
        value: takeover,
      ),
    ],
    navigatorObservers: [observer],
    routes: {
      '/sign-in': (context) {
        onSignInArguments(ModalRoute.of(context)?.settings.arguments);
        return const Scaffold(body: Text('collection maker sign-in'));
      },
    },
    child: const CollectionDetailScreen(collectionId: 'collection-1'),
  );
  // A failure below must show itself, not trip over the harness's handler.
  FlutterError.onError = errorHandler;
}

Future<void> _openAllMakerPostsAndReturn(
  WidgetTester tester,
  _ColdMakerBackend backend, {
  required int expectedSearchReads,
  required bool firstPageFillsWindow,
}) async {
  await tester.ensureVisible(find.text('View all posts'));
  await tester.pump();
  await tester.tap(find.text('View all posts'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(seconds: 1));
  final postsScreen = tester.widget<ProfilePostsScreen>(
    find.byType(ProfilePostsScreen),
  );
  expect(postsScreen.userId, _ColdMakerBackend.profileId);
  expect(postsScreen.username, isNull);
  expect(backend.searchReads, expectedSearchReads,
      reason:
          'View all uses the resolved profile id without another name read');
  expect(
    backend.profileReadPaths,
    everyElement('/api/profiles/${_ColdMakerBackend.profileId}'),
    reason: 'profile reads keep the canonical address across a linked wallet',
  );
  for (var turn = 0;
      turn < 10 && find.text('Collection maker post 0').evaluate().isEmpty;
      turn++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(find.text('Collection maker post 0'), findsOneWidget);
  await tester.pump(const Duration(milliseconds: 100));
  // Read by the profile and by the list of all posts, which reads on where its
  // first page does not fill the window.
  expect(
    backend.postRequests.map((read) => Uri.splitQueryString(read)['page']),
    ['1', '1', if (!firstPageFillsWindow) '2'],
  );
  for (final request in backend.postRequests) {
    final query = Uri.splitQueryString(request);
    expect(query['authorWallet'], _ColdMakerBackend.linkedWallet);
    expect(query.containsKey('authorUserId'), isFalse);
  }
  Navigator.of(tester.element(find.byType(ProfilePostsScreen))).pop();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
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
