import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_stock_icon.dart';
import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/home/home_parts.dart'
    show HomeLink, HomeMessage;
import 'package:art_kubus/widgets/community/community_group_form.dart';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/community/community_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_profile;
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart'
    show KubusBackSquare;
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/community/community_post_caption.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/community/community_art_discovery_feed.dart';
import 'package:art_kubus/widgets/community/community_feed_header.dart';
import 'package:art_kubus/widgets/community/community_group_card.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/common/kubus_flat_tap.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/community/contextual_contribution_card.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/search/kubus_general_search.dart';
import 'package:art_kubus/widgets/search/kubus_search_bar.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/widgets/profile_identity_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/repeat_art_sources.dart';
import '../../support/account_session_fixture.dart';
import '../../support/block_server.dart';
import '../../support/drawn_text.dart';
import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';
import '../../support/semantics_tree.dart';
import '../../helpers/recording_socket.dart';

Finder _glyph(KubusGlyph glyph) => find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == glyph,
      description: 'KubusGlyph.$glyph',
    );

/// The bookmark button of a post card, saved or not.
Finder _saveGlyph() => find.byWidgetPredicate(
      (widget) =>
          widget is KubusIcon &&
          (widget.glyph == KubusGlyph.bookmark(true) ||
              widget.glyph == KubusGlyph.bookmark(false)),
      description: 'bookmark button glyph',
    );

void main() {
  test('blocking describes a local feed filter in both languages', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final sl = lookupAppLocalizations(const Locale('sl'));
    expect(en.userProfileBlockDialogDescription,
        'Their posts will be hidden from your feed on this device.');
    expect(sl.userProfileBlockDialogDescription,
        'V viru na tej napravi bodo objave te osebe skrite.');
    expect(sl.userProfileBlockDialogTitle('Ana'), 'Želiš blokirati osebo Ana?');
  });

  setUp(() {
    // The block list and the legacy-record cleanup keep a pending read in a
    // static between tests; one that began inside an earlier test's fake clock
    // never completes, and a second signed-in test then waits on it for ever.
    AccountIdentity.resetForTesting();
    AccountIdentity.notifyListenersChanged();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SocketService.debugDisableConnect = true;
  });

  tearDown(() => SocketService.debugDisableConnect = false);

  for (final entry in <({Locale locale, double textScale})>[
    (locale: const Locale('en'), textScale: 1),
    (locale: const Locale('sl'), textScale: 1.8),
  ]) {
    testWidgets(
      'four Community tabs fill a 320px phone in '
      '${entry.locale.languageCode} at ${entry.textScale}x text',
      (tester) async {
        final previousOnError = FlutterError.onError;
        final errors = await pumpProductSurface(
          tester,
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                viewPadding: const EdgeInsets.only(bottom: 34),
              ),
              child: const CommunityScreen(),
            ),
          ),
          size: const Size(320, 844),
          locale: entry.locale,
          textScale: entry.textScale,
          settle: const Duration(milliseconds: 400),
        );
        FlutterError.onError = previousOnError;

        final context = tester.element(find.byType(CommunityScreen));
        final l10n = AppLocalizations.of(context)!;
        final sectionLabels = <String>[
          l10n.communityForYouTab,
          l10n.communityFollowingTab,
          l10n.communityGroupsTab,
          l10n.communityArtTab,
        ];
        for (final label in sectionLabels) {
          expect(find.text(label), findsOneWidget);
          expect(
              tester.getRect(find.text(label)).right, lessThanOrEqualTo(299));
        }
        // The base places Add in the Feed head, above the section labels.
        final add = find.byTooltip(l10n.communityFabNewPost);
        expect(add, findsOneWidget);
        expect(
          tester
              .getRect(find.descendant(
                of: add,
                matching: find.byType(KubusIcon),
              ))
              .right,
          lessThanOrEqualTo(299),
        );
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(errors, isEmpty);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final desktop in <bool>[false, true]) {
    testWidgets(
        'mounted ${desktop ? "desktop" : "phone"} feed waits for the first block list and reloads on undo',
        (tester) async {
      const blockedAccount = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
      const blockedWallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
      final viewer = _owner();
      final heldBlockRead = Completer<void>();
      final backend = _FakeBackend(<Map<String, dynamic>>[
        {
          ..._photoPost(id: 'block-watch-post'),
          'authorId': blockedAccount,
          'authorUserId': blockedAccount,
          'authorWallet': blockedWallet,
        },
      ])
        ..blocks.know(userId: blockedAccount, wallet: blockedWallet)
        ..blocks.failing = true
        ..holdBlockReads = heldBlockRead
        ..blockReadStarted = Completer<void>();
      BackendApiService().setHttpClient(MockClient(backend.handle));
      AccountSessionFixture.start(
        accountId: viewer.userId!,
        wallet: viewer.walletAddress,
      );
      final errors = await _pumpCommunity(
        tester,
        size: desktop ? const Size(1440, 1000) : const Size(390, 844),
        backend: backend,
        signedIn: viewer,
      );
      for (var i = 0; i < 30 && !backend.blockReadStarted!.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(backend.blockReadStarted!.isCompleted, isTrue);
      expect(find.text('A mural on the riverside wall.'), findsNothing);

      heldBlockRead.complete();
      await tester.pump(const Duration(milliseconds: 500));
      await _settleTabs(tester);
      final screen = desktop
          ? find.byType(DesktopCommunityScreen)
          : find.byType(CommunityScreen);
      final l10n = AppLocalizations.of(tester.element(screen))!;
      final notLoaded = find.text(l10n.commonDidNotLoad);
      expect(notLoaded, findsOneWidget);
      // The feed's own Retry: a wide screen has another beside the side
      // column's lists, which this fake server does not answer either.
      final retry = desktop
          ? find.descendant(
              of: find
                  .ancestor(of: notLoaded, matching: find.byType(Column))
                  .first,
              matching: find.text(l10n.commonRetry),
            )
          : find.text(l10n.commonRetry);
      expect(retry, findsOneWidget);

      backend.blocks.failing = false;
      await tester.tap(retry);
      await tester.pump(const Duration(milliseconds: 500));
      await _settleTabs(tester);
      expect(find.text('A mural on the riverside wall.'), findsOneWidget);

      await BlockListService().blockWallet(blockedWallet);
      await tester.pump();
      expect(find.text('A mural on the riverside wall.'), findsNothing);
      await BlockListService().unblockWallet(blockedWallet);
      await tester.pump(const Duration(milliseconds: 500));
      await _settleTabs(tester);
      expect(find.text('A mural on the riverside wall.'), findsOneWidget,
          reason: 'Undo reloads rows the mounted feed removed');
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });
  }

  for (final desktop in <bool>[false, true]) {
    testWidgets(
        'mounted ${desktop ? "desktop" : "phone"} feed rereads when undo overlaps a refresh',
        (tester) async {
      const blockedAccount = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
      const blockedWallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
      final viewer = _owner();
      final backend = _FakeBackend(<Map<String, dynamic>>[
        {
          ..._photoPost(id: 'block-refresh-race'),
          'authorId': blockedAccount,
          'authorUserId': blockedAccount,
          'authorWallet': blockedWallet,
        },
      ])
        ..blocks.know(userId: blockedAccount, wallet: blockedWallet);
      BackendApiService().setHttpClient(MockClient(backend.handle));
      AccountSessionFixture.start(
        accountId: viewer.userId!,
        wallet: viewer.walletAddress,
      );
      final errors = await _pumpCommunity(
        tester,
        size: desktop ? const Size(1440, 1000) : const Size(390, 844),
        backend: backend,
        signedIn: viewer,
      );
      await _letFeedLoad(tester);
      expect(find.text('A mural on the riverside wall.'), findsOneWidget);

      await BlockListService().blockWallet(blockedWallet);
      await _settleTabs(tester);
      expect(find.text('A mural on the riverside wall.'), findsNothing);

      backend.posts = <Map<String, dynamic>>[];
      final heldRead = Completer<void>();
      backend.holdNextPostRead = heldRead;
      backend.heldPostReadStarted = Completer<void>();
      final priorReads = backend.postRequests.length;
      final refresh = find.byType(RefreshIndicator).first;
      unawaited(tester.widget<RefreshIndicator>(refresh).onRefresh());
      for (var i = 0;
          i < 30 && !backend.heldPostReadStarted!.isCompleted;
          i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(backend.heldPostReadStarted!.isCompleted, isTrue);
      expect(backend.postRequests.length, priorReads + 1);

      backend.posts = <Map<String, dynamic>>[
        {
          ..._photoPost(id: 'block-refresh-race'),
          'authorId': blockedAccount,
          'authorUserId': blockedAccount,
          'authorWallet': blockedWallet,
        },
      ];
      await BlockListService().unblockWallet(blockedWallet);
      await tester.pump();
      heldRead.complete();
      await _letFeedLoad(tester);
      await _settleTabs(tester);
      expect(find.text('A mural on the riverside wall.'), findsOneWidget,
          reason: 'Undo queues a read after the held empty refresh completes');
      expect(backend.postRequests.length, greaterThan(priorReads + 1));
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });
  }

  for (final desktop in <bool>[false, true]) {
    testWidgets(
        'mounted ${desktop ? "desktop" : "phone"} Art feed refreshes after Undo',
        (tester) async {
      const author = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';
      const wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
      final viewer = _owner();
      final backend = _FakeBackend(<Map<String, dynamic>>[
        {
          ..._photoPost(id: 'art-undo-row'),
          'authorId': author,
          'authorUserId': author,
          'authorWallet': wallet,
          'author': {
            'id': author,
            'userId': author,
            'displayName': 'Ana Umetnica',
          },
        },
      ])
        ..blocks.know(userId: author, wallet: wallet)
        ..answerEmptyArtDiscoverySources = true
        ..likedViewer = true
        ..target = 'art-undo-row';
      BackendApiService().setHttpClient(MockClient(backend.handle));
      // Location is off: without an answer the feed waits for a position.
      const geolocator = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
          geolocator,
          (call) async =>
              call.method == 'isLocationServiceEnabled' ? false : null);
      addTearDown(() => messenger.setMockMethodCallHandler(geolocator, null));
      AccountSessionFixture.start(
        accountId: viewer.userId!,
        wallet: viewer.walletAddress,
      );

      Future<void> pumpFeedFrames() async {
        for (var i = 0; i < 8; i++) {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      final errors = await _pumpCommunity(
        tester,
        size: desktop ? const Size(1440, 1000) : const Size(390, 844),
        backend: backend,
        signedIn: viewer,
      );
      final screen = desktop
          ? find.byType(DesktopCommunityScreen)
          : find.byType(CommunityScreen);
      final l10n = AppLocalizations.of(tester.element(screen))!;
      final artTab =
          desktop ? l10n.desktopCommunityTabArt : l10n.communityArtTab;
      await tester.tap(find.text(artTab).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await pumpFeedFrames();
      expect(find.text('A mural on the riverside wall.'), findsOneWidget);

      if (!desktop) {
        final viewPost = find.text(l10n.communityViewPostButton);
        await tester.ensureVisible(viewPost);
        await tester.pump();
        await tester.tap(viewPost);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await pumpFeedFrames();
      }
      final card = find.byType(CommunityPostCard).first;
      final menu = find.descendant(
        of: card,
        matching: find.byTooltip(
          MaterialLocalizations.of(tester.element(card)).showMenuTooltip,
        ),
      );
      await tester.tap(menu);
      await _settleTabs(tester);
      await tester.tap(find.text(l10n.userProfileMoreOptionsBlockUser));
      await _settleTabs(tester);
      await tester.tap(find.text(l10n.userProfileBlockButtonLabel));
      await _settleTabs(tester);
      await pumpFeedFrames();
      expect(find.text('A mural on the riverside wall.'), findsNothing);
      expect(find.text(l10n.commonUndo), findsOneWidget);

      final discoveryReadsBeforeUndo = backend.postRequests
          .where((query) => query.contains('surface=discover'))
          .length;
      await tester.tap(find.text(l10n.commonUndo));
      await _settleTabs(tester);
      await pumpFeedFrames();
      expect(find.text('A mural on the riverside wall.'), findsOneWidget,
          reason: 'Undo asks the mounted Art feed to read again');
      expect(
        backend.postRequests
            .where((query) => query.contains('surface=discover'))
            .length,
        greaterThan(discoveryReadsBeforeUndo),
      );
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });
  }

  for (final entry in <({Locale locale, double textScale})>[
    (locale: const Locale('en'), textScale: 1),
    (locale: const Locale('sl'), textScale: 1.8),
  ]) {
    testWidgets(
        'routed phone Feed renders and selects four vertical sections '
        'in ${entry.locale.languageCode} at ${entry.textScale}x text',
        (tester) async {
      final errors = await _pumpCommunity(
        tester,
        size: Size(entry.textScale == 1 ? 390 : 320, 844),
        locale: entry.locale,
        textScale: entry.textScale,
      );
      final screen = find.byType(CommunityScreen);
      expect(screen, findsOneWidget);
      final l10n = AppLocalizations.of(tester.element(screen))!;
      final title = tester.widget<KubusSquareTitle>(
        find.descendant(of: screen, matching: find.byType(KubusSquareTitle)),
      );
      expect(title.title, l10n.commonFeed);

      final names = [
        l10n.communityForYouTab,
        l10n.communityFollowingTab,
        l10n.communityGroupsTab,
        l10n.communityArtTab,
      ];
      final tabs = names.map(find.text).toList();
      final rects = tabs.map(tester.getRect).toList();
      // One column: the labels share their right edge and run downward.
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].right, closeTo(rects.first.right, 0.5));
        expect(rects[i].top, greaterThan(rects[i - 1].top));
      }
      // The section column never lies over the title or the composer entry.
      final titleRect = tester.getRect(
        find.descendant(
          of: screen,
          matching: find.byWidget(title),
        ),
      );
      final composerRect = tester.getRect(
        find.text(l10n.communityFeedComposerEntry),
      );
      for (final rect in rects) {
        expect(rect.overlaps(titleRect), isFalse);
        expect(rect.overlaps(composerRect), isFalse);
      }
      expect(find.byTooltip(l10n.homeBoardUpdates), findsOneWidget,
          reason: 'N22 the bell names the Updates page');
      expect(find.byTooltip(l10n.messagesTitle), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CommunityFeedHeader),
          matching: find.byType(KubusStockIcon),
        ),
        findsNothing,
        reason: 'the phone Feed head uses only the family glyph set',
      );

      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await tester.pump();
      expect(find.byType(TextField), findsOneWidget);
      // While search is open the same control is named Close.
      expect(find.byTooltip(l10n.commonSearch), findsNothing);
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pump();
      expect(find.byType(TextField), findsNothing);

      // The tabs run in the board's order: For you, Following, Groups, Art.
      // A guest lands on For you.
      int selected() =>
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;
      expect(selected(), 0);
      for (final position in <int>[1, 2, 3, 0]) {
        // A notice about a feed that failed floats over the page for a few
        // seconds; in the square test font at 1.8x it reaches the tabs.
        ScaffoldMessenger.of(tester.element(screen)).removeCurrentSnackBar();
        await tester.pump();
        await tester.tap(tabs[position]);
        await tester.pump(const Duration(milliseconds: 400));
        expect(selected(), position, reason: 'section ${names[position]}');
      }
      expect(errors, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the active section is the ink-filled one and says so',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final errors = await _pumpCommunity(tester, size: const Size(390, 844));
    final screen = find.byType(CommunityScreen);
    final l10n = AppLocalizations.of(tester.element(screen))!;
    final roles = KubusColorRoles.of(tester.element(screen));

    // The fill is the Material under the ink, so a press shows on top of it.
    Color? fillOf(String label) {
      final box = tester.widget<Material>(find
          .ancestor(of: find.text(label), matching: find.byType(Material))
          .first);
      return box.color;
    }

    // A guest starts on For you.
    expect(fillOf(l10n.communityForYouTab), roles.foreground);
    expect(fillOf(l10n.communityFollowingTab), Colors.transparent);
    expect(
      tester.getSemantics(find.bySemanticsLabel(l10n.communityFollowingTab)),
      isSemantics(isButton: true, isSelected: false),
    );
    await tester.tap(find.text(l10n.communityFollowingTab));
    await tester.pump(const Duration(milliseconds: 400));
    expect(fillOf(l10n.communityFollowingTab), roles.foreground);
    expect(fillOf(l10n.communityForYouTab), Colors.transparent);
    expect(
      tester.getSemantics(find.bySemanticsLabel(l10n.communityFollowingTab)),
      isSemantics(isButton: true, isSelected: true),
    );
    expect(errors, isEmpty);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  for (final desktop in <bool>[false, true]) {
    testWidgets(
        'disabled Following hides the event panel on ${desktop ? "desktop" : "phone"}',
        (tester) async {
      final following = HomeFollowingProvider(followingEnabled: false);
      addTearDown(following.dispose);
      final backend = _FakeBackend(const []);
      final errors = await _pumpCommunity(
        tester,
        size: desktop ? const Size(1440, 1000) : const Size(390, 844),
        backend: backend,
        signedIn: _owner(),
        followingProvider: following,
      );
      await _letFeedLoad(tester);
      final screen = desktop
          ? find.byType(DesktopCommunityScreen)
          : find.byType(CommunityScreen);
      final l10n = AppLocalizations.of(tester.element(screen))!;
      await tester.tap(find.text(l10n.communityFollowingTab));
      await _settleTabs(tester);

      expect(find.byType(FollowedInstitutionEventsFeed), findsNothing);
      expect(backend.followingPostRequests, isEmpty);
      expect(
        backend.postRequests
            .where((request) => request.contains('followingOnly=true')),
        isEmpty,
      );
      expect(backend.followingEventRequests, isEmpty);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });
  }

  for (final desktop in <bool>[false, true]) {
    testWidgets(
        'Home and Community independently read Following posts on '
        '${desktop ? "desktop" : "phone"}', (tester) async {
      final backend = _FakeBackend([
        {..._photoPost(id: 'warm-following-post'), 'content': 'Warm Following'},
      ])
        ..followingPosts = <Map<String, dynamic>>[];
      final profile = _owner();
      final following = HomeFollowingProvider();
      addTearDown(following.dispose);
      BackendApiService().setHttpClient(MockClient(backend.handle));
      AccountSessionFixture.start(
        accountId: profile.userId ?? profile.id,
        wallet: profile.walletAddress,
      );
      final homeReadComplete = Completer<void>();
      void onHomeChanged() {
        if (following.posts.status == HomeFollowingStatus.empty &&
            following.events.status == HomeFollowingStatus.empty &&
            !homeReadComplete.isCompleted) {
          homeReadComplete.complete();
        }
      }

      following.addListener(onHomeChanged);
      following.initialize();
      await tester.runAsync(() => homeReadComplete.future);
      following.removeListener(onHomeChanged);
      expect(following.posts.status, HomeFollowingStatus.empty);

      final errors = await _pumpCommunity(
        tester,
        size: desktop ? const Size(1440, 1000) : const Size(390, 844),
        backend: backend,
        signedIn: profile,
        followingProvider: following,
      );
      await _letFeedLoad(tester);

      final screen = desktop
          ? find.byType(DesktopCommunityScreen)
          : find.byType(CommunityScreen);
      expect(
        tester.element(screen).read<HomeFollowingProvider>(),
        same(following),
      );
      final l10n = AppLocalizations.of(tester.element(screen))!;
      await tester.tap(find.text(l10n.communityFollowingTab).first);
      await _settleTabs(tester);
      await _letFeedLoad(tester);

      expect(find.text('Warm Following'), findsOneWidget);
      final column = tester.getTopLeft(find.text('Warm Following')).dx;
      final eventsBlock = find.byType(FollowedInstitutionEventsFeed);
      expect(find.text(l10n.homeFollowEventsTitle), findsNothing);
      expect(find.text(l10n.homeBoardNoEvents), findsNothing);
      final alone = tester.getRect(find.byType(CommunityPostCard).first).top;

      // A period the reader chose stays, so it can be changed again.
      await tester.runAsync(
        () => following.selectEventPeriod(HomeFollowingEventPeriod.past),
      );
      expect(following.events.status, HomeFollowingStatus.empty);
      await tester.pump();
      expect(
        tester.getRect(find.byType(CommunityPostCard).first).top,
        greaterThan(alone + 34),
        reason: 'without events the posts had moved up, gap included',
      );
      final eventsHead = find.descendant(
        of: eventsBlock,
        matching: find.text(l10n.homeFollowEventsTitle),
      );
      expect(tester.getTopLeft(eventsHead).dx, closeTo(column, .01),
          reason: 'the events stand on the column of the posts');
      expect(
        tester.getRect(find.byType(CommunityPostCard).first).top -
            tester
                .getRect(find
                    .descendant(
                      of: eventsBlock,
                      matching: find.byType(HomeMessage),
                    )
                    .first)
                .bottom,
        greaterThanOrEqualTo(21),
        reason: 'the events do not touch the first post',
      );
      if (desktop) {
        expect(find.text(l10n.desktopCommunityComingUp), findsNothing,
            reason: 'empty followed events have no Coming up heading');
      }
      expect(backend.followingPostRequests, hasLength(1));
      expect(
        backend.postRequests
            .where((request) => request.contains('followingOnly=true')),
        hasLength(1),
        reason: 'Community reads its ranked Following contract independently',
      );
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });
  }

  testWidgets('the + and the composer entry send a guest to the account gate',
      (tester) async {
    final errors = await _pumpCommunity(tester, size: const Size(390, 844));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
    expect(find.byType(FloatingActionButton), findsNothing);

    for (final opener in <Finder>[
      find.byTooltip(l10n.communityFabNewPost),
      find.text(l10n.communityFeedComposerEntry),
    ]) {
      await tester.tap(opener);
      await tester.pumpAndSettle();
      expect(find.text('Write a post'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text('Write a post'), findsNothing);
    }
    expect(errors, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the Groups add sheet has two family option rows',
      (tester) async {
    final errors = await _pumpCommunity(tester, size: const Size(390, 844));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
    await tester.tap(find.text(l10n.communityGroupsTab));
    await _settleTabs(tester);
    await tester.tap(find.byTooltip(l10n.communityFabNewPost));
    await tester.pump();

    expect(find.text(l10n.commonCreate), findsOneWidget);
    expect(find.text(l10n.desktopCommunityCreateOptionCreateGroup),
        findsOneWidget);
    expect(
        find.text(l10n.desktopCommunityCreateOptionGroupPost), findsOneWidget);
    expect(find.byType(KubusOptionRow), findsNWidgets(2));
    expect(find.byType(ListTile), findsNWidgets(2));
    for (final label in <String>[
      l10n.desktopCommunityCreateOptionCreateGroup,
      l10n.desktopCommunityCreateOptionGroupPost,
    ]) {
      expect(
        find.ancestor(
            of: find.text(label), matching: find.byType(KubusOptionRow)),
        findsOneWidget,
      );
    }
    expect(errors, isEmpty);
    await _closeFeed(tester);
  });

  for (final desktop in <bool>[false, true]) {
    testWidgets(
        'failed Following stays a failed read on '
        '${desktop ? "desktop" : "phone"}', (tester) async {
      final backend = _FakeBackend(const [])
        ..failPosts = true
        ..groups = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'failed-following-group',
            'name': 'River painters',
            'isPublic': true,
            'isMember': true,
            'memberCount': 5,
          },
        ]
        ..artists = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'failed-following-artist',
            'walletAddress': 'failed-following-artist-wallet',
            'username': 'klara',
            'displayName': 'Klara Svit',
          },
        ]
        ..trendingTags = <Map<String, dynamic>>[
          <String, dynamic>{'tag': 'river', 'count': 4},
        ];
      await _pumpCommunity(
        tester,
        size: desktop ? const Size(1440, 900) : const Size(390, 844),
        backend: backend,
        signedIn: _owner(),
      );
      await _letFeedLoad(tester);
      final l10n = AppLocalizations.of(
        tester.element(desktop
            ? find.byType(DesktopCommunityScreen)
            : find.byType(CommunityScreen)),
      )!;

      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      expect(find.text(l10n.communityDiscoverEmptyTitle), findsNothing);
      expect(find.text(l10n.desktopCommunityEmptyDiscoverTitle), findsNothing);
      expect(find.byType(EmptyStateCard), findsNothing);
      await _closeFeed(tester);
    });
  }

  for (final width in <double>[390, 1440]) {
    testWidgets('a first new comment raises a large count, width=$width',
        (tester) async {
      final comments = CommunityCommentsProvider(api: _FeedWriteApi());
      addTearDown(comments.dispose);
      await _pumpCommunity(
        tester,
        size: Size(width, 900),
        backend: _FakeBackend([
          {..._photoPost(), 'commentCount': 300},
        ]),
        comments: comments,
        signedIn: _owner(),
      );
      await _letFeedLoad(tester);
      expect(inCard(find.text('300')), findsOneWidget);

      unawaited(comments.addComment(postId: 'post-1', content: 'One more.'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(inCard(find.text('301')), findsOneWidget);
      await _closeFeed(tester);
    });

    testWidgets('a second like press says nothing, width=$width',
        (tester) async {
      final api = _FeedWriteApi();
      final interactions = CommunityInteractionsProvider(api: api);
      addTearDown(interactions.dispose);
      await _pumpCommunity(
        tester,
        size: Size(width, 900),
        backend: _FakeBackend([_photoPost()]),
        interactions: interactions,
        signedIn: _owner(),
      );
      await _letFeedLoad(tester);
      final heart = inCard(find.byWidgetPredicate((widget) =>
          widget is KubusIcon && widget.glyph.name.startsWith('like')));
      await tester.ensureVisible(heart);
      await tester.pump();

      // The liked heart is another glyph, in the same place.
      final at = tester.getCenter(heart);
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsNothing);

      api.likeAnswer.completeError(StateError('refused'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.likes, 1);
      expect(api.unlikes, 0);
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await _closeFeed(tester);
    });
  }

  testWidgets('the phone likes sheet draws a picture for an unnamed person',
      (tester) async {
    final interactions = CommunityInteractionsProvider(api: _FeedWriteApi());
    addTearDown(interactions.dispose);
    await _pumpCommunity(
      tester,
      size: const Size(390, 844),
      backend: _FakeBackend([_photoPost()]),
      interactions: interactions,
      signedIn: _owner(),
    );
    await _letFeedLoad(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CommunityScreen)),
    )!;

    final count = inCard(find.text('3'));
    await tester.ensureVisible(count);
    await tester.pump();
    await tester.tap(count);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(l10n.communityPostLikesTitle), findsOneWidget);
    // The sheet's row is the last avatar built.
    final avatar = tester.widget<AvatarWidget>(find.byType(AvatarWidget).last);
    expect(avatar.allowFabricatedFallback, isTrue);
    await _closeFeed(tester);
  });

  for (final signedIn in [false, true]) {
    testWidgets(
        'empty desktop side sections leave no empty blocks, signed=$signedIn',
        (tester) async {
      final backend = _FakeBackend(const [])
        ..groups = <Map<String, dynamic>>[]
        ..suggestions = <Map<String, dynamic>>[]
        ..artists = <Map<String, dynamic>>[]
        ..trendingTags = <Map<String, dynamic>>[];
      await _pumpCommunity(
        tester,
        size: const Size(1440, 900),
        backend: backend,
        signedIn: signedIn ? _owner() : null,
      );
      await _letFeedLoad(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(DesktopCommunityScreen)),
      )!;

      expect(find.text(l10n.desktopCommunityTrendingTitle), findsNothing);
      expect(find.text(l10n.desktopCommunityWhoToFollowTitle), findsNothing);
      expect(
          find.text(l10n.desktopCommunityActiveCommunitiesTitle), findsNothing);
      expect(find.text(l10n.desktopCommunityNoSuggestions), findsNothing);
      expect(find.text(l10n.desktopCommunityNoCommunitiesFoundLabel),
          findsNothing);
      expect(find.text(l10n.desktopCommunityComingUp), findsNothing,
          reason: 'the Following events panel has no heading without events');
      await _closeFeed(tester);
    });
  }

  testWidgets('ranked Following skips a repeated page and appends the next one',
      (tester) async {
    final backend = _FakeBackend([
      for (var index = 0; index < 72; index++)
        <String, dynamic>{
          ..._photoPost(id: 'ranked-post-${index.toString().padLeft(2, '0')}'),
          'content': 'Ranked post ${index.toString().padLeft(2, '0')}',
        },
    ])
      ..repeatSecondPage = true;
    await _pumpCommunity(
      tester,
      size: const Size(390, 844),
      backend: backend,
      signedIn: _owner(),
    );
    await _letFeedLoad(tester);
    final more = find.text('Show older posts');
    final feedScrollable = find
        .ancestor(
          of: find.byType(CommunityPostCard).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      more,
      400,
      scrollable: feedScrollable,
      maxScrolls: 50,
    );
    await tester.pump();
    expect(more, findsOneWidget);
    await tester.tap(more);
    await _letFeedLoadUntil(
      tester,
      () => backend.postRequests.any(
        (query) => query.split('&').contains('page=3'),
      ),
    );
    await _letFeedLoad(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(CommunityScreen)),
    )!;
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
    final nextPagePost = find.text('Ranked post 48');
    await tester.scrollUntilVisible(
      nextPagePost,
      400,
      scrollable: feedScrollable,
      maxScrolls: 50,
    );
    expect(nextPagePost, findsOneWidget);
    final first = find.text('Ranked post 00');
    await tester.scrollUntilVisible(
      first,
      -400,
      scrollable: feedScrollable,
      maxScrolls: 50,
    );
    expect(first, findsOneWidget);
    expect(find.text('Ranked post 47'), findsNothing);
    expect(
        backend.postRequests.where(
          (query) => query.split('&').contains('page=2'),
        ),
        hasLength(1));
    expect(
        backend.postRequests.where(
          (query) => query.split('&').contains('page=3'),
        ),
        hasLength(1));
    await _closeFeed(tester);
  });

  for (final desktop in <bool>[false, true]) {
    for (final following in <bool>[false, true]) {
      testWidgets(
        'page 2 appends without repeats and keeps scroll on '
        '${desktop ? "desktop" : "phone"} '
        '${following ? "Following" : "For you"}',
        (tester) async {
          final backend = _FakeBackend([
            for (var index = 0; index < 48; index++)
              <String, dynamic>{
                ..._photoPost(
                    id: 'page-post-${index.toString().padLeft(2, '0')}'),
                'content': 'Community page ${index.toString().padLeft(2, '0')}',
              },
          ])
            ..overlapSecondPage = true;
          final errors = await _pumpCommunity(
            tester,
            size: desktop ? const Size(1440, 900) : const Size(390, 844),
            backend: backend,
            signedIn: following ? _owner() : null,
          );
          await _letFeedLoad(tester);
          if (following && !desktop) {
            final l10n = AppLocalizations.of(
              tester.element(find.byType(CommunityScreen)),
            )!;
            await tester.tap(find.text(l10n.communityFollowingTab));
            await _settleTabs(tester);
            await _letFeedLoad(tester);
          }
          final more = find.text('Show older posts');
          final feedScrollable = find
              .ancestor(
                of: find.byType(CommunityPostCard).first,
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            more,
            400,
            scrollable: feedScrollable,
            maxScrolls: 50,
          );
          await tester.pump();
          expect(more, findsOneWidget);
          expect(
            tester.getTopLeft(more).dx,
            closeTo(
              tester.getTopLeft(find.textContaining('Community page').last).dx,
              .01,
            ),
            reason: 'the way on stands on the column of the posts',
          );
          await tester.pump();
          final scrollable = tester.state<ScrollableState>(feedScrollable);
          final before = scrollable.position.pixels;
          expect(before, greaterThan(0));

          final column =
              tester.getTopLeft(find.textContaining('Community page').last).dx;
          final page = backend.hold = Completer<void>();
          final extent = scrollable.position.maxScrollExtent;
          await tester.tap(more);
          await _letFeedLoadUntil(
            tester,
            () => backend.postRequests.any(
              (query) => query.split('&').contains('page=2'),
            ),
          );
          await tester.pump();
          expect(scrollable.position.maxScrollExtent, closeTo(extent, .01),
              reason: 'the feed keeps its height while the page is on its way');
          final waiting = find.descendant(
            of: feedScrollable,
            matching: find.byType(InlineLoading),
          );
          expect(waiting, findsOneWidget);
          expect(tester.getTopLeft(waiting).dx, closeTo(column, .01),
              reason: 'the loading squares stand on the column of the posts');
          backend.hold = null;
          page.complete();
          await _letFeedLoad(tester);
          expect(
            backend.postRequests.where(
              (query) => query.split('&').contains('page=2'),
            ),
            hasLength(1),
          );
          expect(scrollable.position.pixels, closeTo(before, 1));

          final last = find.text('Community page 47');
          await tester.scrollUntilVisible(
            last,
            400,
            scrollable: feedScrollable,
            maxScrolls: 50,
          );
          await tester.pump();
          expect(last, findsOneWidget);
          final first = find.text('Community page 00');
          await tester.scrollUntilVisible(
            first,
            -400,
            scrollable: feedScrollable,
            maxScrolls: 120,
          );
          await tester.pump();
          expect(first.evaluate(), hasLength(1));
          final overlap = find.text('Community page 23');
          await tester.scrollUntilVisible(
            overlap,
            400,
            scrollable: feedScrollable,
            maxScrolls: 120,
          );
          await tester.pump();
          expect(overlap, findsOneWidget);
          expect(errors, isEmpty);
          await _closeFeed(tester);
        },
      );
    }
  }

  testWidgets('notifications and messages stay in the head and open',
      (tester) async {
    final errors = await _pumpCommunity(tester, size: const Size(390, 844));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
    await tester.tap(find.byTooltip(l10n.messagesTitle));
    await tester.pumpAndSettle();
    expect(find.byType(MessagesScreen), findsOneWidget);
    expect(errors, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  group('the routed Feed with posts', () {
    testWidgets('a feed post is the flat post at 390 px, in English',
        (tester) async {
      final backend = _FakeBackend([_photoPost()]);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
      );
      await _letFeedLoad(tester);
      _expectFlatRoutedPost(tester, screenWidth: 390);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('a feed post is the flat post at 320 px, Slovene, 1.8x text',
        (tester) async {
      final backend = _FakeBackend([_photoPost()]);
      final errors = await _pumpCommunity(
        tester,
        // Tall enough that the 1.8x head leaves the first post on screen.
        size: const Size(320, 1800),
        locale: const Locale('sl'),
        textScale: 1.8,
        backend: backend,
      );
      await _letFeedLoad(tester);
      _expectFlatRoutedPost(tester, screenWidth: 320);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('dark theme: same head, same flat post, no errors',
        (tester) async {
      final backend = _FakeBackend([_photoPost()]);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        brightness: Brightness.dark,
        backend: backend,
      );
      await _letFeedLoad(tester);
      final screen = find.byType(CommunityScreen);
      final l10n = AppLocalizations.of(tester.element(screen))!;
      final roles = KubusColorRoles.of(tester.element(screen));
      expect(Theme.of(tester.element(screen)).brightness, Brightness.dark);
      expect(find.byType(KubusSquareTitle), findsOneWidget);
      final fill = tester.widget<Material>(find
          .ancestor(
            of: find.text(l10n.communityForYouTab),
            matching: find.byType(Material),
          )
          .first);
      expect(fill.color, roles.foreground);
      _expectFlatRoutedPost(tester, screenWidth: 390);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    for (final width in <double>[768, 899]) {
      testWidgets('at ${width.toInt()} px the post stays a sane column',
          (tester) async {
        final backend = _FakeBackend([_photoPost()]);
        final errors = await _pumpCommunity(
          tester,
          size: Size(width, 1024),
          backend: backend,
        );
        await _letFeedLoad(tester);
        final media = find.byType(CommunityPostMediaCarousel);
        expect(media, findsOneWidget);
        final size = tester.getSize(media);
        // Never wider than the 560 px column, never taller than it is wide,
        // and centred instead of stretched to the screen.
        expect(size.width, lessThanOrEqualTo(560));
        expect(size.height, lessThanOrEqualTo(size.width));
        expect(size.height, lessThan(700));
        final centre = tester.getCenter(media).dx;
        expect(centre, closeTo(width / 2, 1));
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    group('at 768 px the side margins act like the column', () {
      // The column is 602 px in the middle; the margins (83 px each) belong
      // to the section's own scroll view, so a gesture that starts there
      // does what it does over the posts.
      const margin = Offset(20, 700);

      testWidgets('a vertical drag in the margin scrolls the feed',
          (tester) async {
        final backend = _FakeBackend([
          for (var i = 1; i <= 3; i++) _photoPost(id: 'post-$i'),
        ]);
        final errors = await _pumpCommunity(
          tester,
          size: const Size(768, 1024),
          backend: backend,
        );
        await _letFeedLoad(tester);
        final first = find.byType(CommunityPostCard).first;
        final before = tester.getTopLeft(first).dy;
        await tester.dragFrom(margin, const Offset(0, -300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.getTopLeft(first).dy, lessThan(before - 200));
        // The head is inset by the same margin as the posts; its actions'
        // targets reach past the column so that their icons end on it.
        final head = tester.getRect(find.byType(CommunityFeedHeader));
        expect(head.left, closeTo(83 + 21, 0.5));
        expect(head.right - CommunityFeedHeader.actionReach,
            closeTo(768 - 83 - 21, 0.5));
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });

      testWidgets('a pull in the margin refreshes the feed', (tester) async {
        final backend = _FakeBackend([_photoPost()]);
        final errors = await _pumpCommunity(
          tester,
          size: const Size(768, 1024),
          backend: backend,
        );
        await _letFeedLoad(tester);
        final before = backend.postRequests.length;
        await tester.flingFrom(margin, const Offset(0, 400), 1000);
        await tester.pump();
        await _letFeedLoad(tester);
        await _letFeedLoad(tester);
        expect(backend.postRequests.length, greaterThan(before));
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });

      testWidgets('a swipe in the margin changes the section', (tester) async {
        final backend = _FakeBackend(const []);
        final errors = await _pumpCommunity(
          tester,
          size: const Size(768, 1024),
          backend: backend,
        );
        await _letFeedLoad(tester);
        int selected() => tester
            .widget<TabBarView>(find.byType(TabBarView))
            .controller!
            .index;
        expect(selected(), 0);
        // From the right margin, two thirds of the screen to the left.
        await tester.dragFrom(const Offset(748, 700), const Offset(-500, 0));
        await _settleTabs(tester);
        await _letFeedLoad(tester);
        expect(selected(), 1);
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    });

    testWidgets('selecting a section loads it', (tester) async {
      final backend = _FakeBackend([_photoPost()]);
      final discovery = CommunityArtDiscoveryProvider();
      final hub = CommunityHubProvider();
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
        discovery: discovery,
        hub: hub,
      );
      await _letFeedLoad(tester);
      final screen = find.byType(CommunityScreen);
      final l10n = AppLocalizations.of(tester.element(screen))!;
      int selected() =>
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;

      // A guest starts on For you: the discover feed is the one loaded.
      expect(selected(), 0);
      expect(backend.postRequests.any((q) => q.contains('surface=discover')),
          isTrue);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isFalse);

      // Selecting Following by tap loads the following feed.
      await tester.tap(find.text(l10n.communityFollowingTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _letFeedLoad(tester);
      expect(selected(), 1);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isTrue);

      // Groups loads the groups; Art loads the art discovery.
      expect(hub.groupsInitialized || hub.groupsLoading, isFalse);
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _letFeedLoad(tester);
      expect(selected(), 2);
      expect(hub.groupsInitialized || hub.groupsLoading, isTrue,
          reason: 'the Groups section asked the hub for its groups');
      expect(discovery.loaded || discovery.loading, isFalse);
      await tester.tap(find.text(l10n.communityArtTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _letFeedLoad(tester);
      expect(selected(), 3);
      expect(discovery.loaded || discovery.loading, isTrue,
          reason: 'the Art section asked for the art discovery');

      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'identity resets choose the feed from the profile owner in listener order',
        (tester) async {
      final backend = _FakeBackend(const []);
      final profile = ProfileProvider();
      final hub = CommunityHubProvider();
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
        hub: hub,
        profile: profile,
      );
      await _letFeedLoad(tester);

      int selected() =>
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;

      // The session-start notification is synchronous, but the signed-in
      // profile arrives later. Until then the owner still says "guest".
      final account = _owner(suffix: '24');
      backend.postRequests.clear();
      final beforeSignIn = hub.session;
      AccountSessionFixture.start(accountId: account.userId ?? account.id);
      expect(profile.isSignedIn, isFalse);
      expect(hub.session, beforeSignIn + 1);
      await tester.pump();
      await _letFeedLoad(tester);
      expect(selected(), 0);
      expect(backend.postRequests.any((q) => q.contains('surface=discover')),
          isTrue);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isFalse);

      // Once the owner has the profile for that live session, the Feed follows
      // the owner and loads Following.
      profile.setCurrentUser(account);
      expect(profile.isSignedIn, isTrue);
      await tester.pump();
      await _letFeedLoad(tester);
      expect(selected(), 1);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isTrue);

      // Forced sign-out clears the credential and synchronously notifies the
      // same AccountIdentity listeners as the production clear path.
      backend.postRequests.clear();
      final beforeSignOut = hub.session;
      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      expect(profile.isSignedIn, isFalse);
      expect(hub.session, beforeSignOut + 1);
      await tester.pump();
      await _letFeedLoad(tester);
      expect(selected(), 0);
      expect(backend.postRequests.any((q) => q.contains('surface=discover')),
          isTrue);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isFalse);

      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'manual Discover selection survives profile hydration after reset',
        (tester) async {
      final backend = _FakeBackend(const []);
      final profile = ProfileProvider();
      addTearDown(profile.dispose);
      addTearDown(AccountSessionFixture.end);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
        profile: profile,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      int selected() =>
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;

      final account = _owner(suffix: 'manual-discover');
      AccountSessionFixture.start(accountId: account.userId ?? account.id);
      expect(profile.isSignedIn, isFalse);
      await tester.pump();
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      expect(selected(), 0);

      // The person deliberately visits Following and returns to Discover while
      // the session profile is still being hydrated.
      await tester.tap(find.text(l10n.communityFollowingTab));
      await _settleTabs(tester);
      await tester.tap(find.text(l10n.communityForYouTab));
      await _settleTabs(tester);
      expect(profile.isSignedIn, isFalse);
      expect(selected(), 0);

      profile.setCurrentUser(account);
      expect(profile.isSignedIn, isTrue);
      await tester.pump();
      await _settleTabs(tester);
      await _letFeedLoad(tester);

      expect(selected(), 0);
      expect(backend.postRequests.any((q) => q.contains('surface=discover')),
          isTrue);
      expect(errors, isEmpty);

      await _closeFeed(tester);
    });

    testWidgets('a socket post lookup completing after reset is discarded',
        (tester) async {
      final socketService = SocketService();
      final before = socketService.debugFeedListenerCounts;
      final socket = RecordingSocket();
      socketService.debugAttachSocketForTesting(socket);
      socketService.debugRegisterHandlersForTesting();
      addTearDown(() => socketService.debugAttachSocketForTesting(null));

      final profile = ProfileProvider();
      addTearDown(profile.dispose);
      final hub = CommunityHubProvider();
      addTearDown(hub.dispose);
      final backend = _FakeBackend(const [])
        ..socketPostLookupHold = Completer<void>()
        ..socketPostLookupStarted = Completer<void>();
      addTearDown(AccountSessionFixture.end);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
        hub: hub,
        profile: profile,
      );
      await _letFeedLoad(tester);

      final account = _owner(suffix: 'socket');
      AccountSessionFixture.start(accountId: account.userId ?? account.id);
      profile.setCurrentUser(account);
      await tester.pump();
      await _settleTabs(tester);
      await _letFeedLoad(tester);

      expect(socketService.debugFeedListenerCounts.posts, before.posts + 1);
      socket.fire('community:new_post', <String, dynamic>{'id': 'socket-post'});
      await tester.runAsync(
        () => backend.socketPostLookupStarted!.future,
      );
      expect(backend.waitingSocketPostLookup, isTrue);

      final beforeSignOut = hub.session;
      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      expect(hub.session, beforeSignOut + 1);
      await tester.pump();
      await _settleTabs(tester);
      await _letFeedLoad(tester);

      backend.socketPostLookupHold!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await _settleTabs(tester);
      expect(
        tester
            .widgetList<CommunityPostCard>(find.byType(CommunityPostCard))
            .any((card) => card.post.id == 'socket-post'),
        isFalse,
      );
      expect(errors, isEmpty);
      await _closeFeed(tester);
      expect(socketService.debugFeedListenerCounts, before);
    });

    testWidgets('a swipe loads the section it lands on, in the listed order',
        (tester) async {
      // No post: a photo's own carousel would take the horizontal drag.
      final backend = _FakeBackend(const []);
      final hub = CommunityHubProvider();
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
        hub: hub,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      int selected() =>
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;
      expect(selected(), 0);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isFalse);
      expect(hub.groupsInitialized || hub.groupsLoading, isFalse);

      // A left swipe from For you lands on Following, the section listed
      // under it, and loads that feed.
      await tester.drag(find.byType(TabBarView), const Offset(-250, 0));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      expect(selected(), 1);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isTrue,
          reason: 'swiping to Following loaded the following feed');
      expect(
        tester.getSemantics(find.bySemanticsLabel(l10n.communityFollowingTab)),
        isSemantics(isButton: true, isSelected: true),
      );
      // The next swipe reaches Groups and loads the groups.
      await tester.drag(find.byType(TabBarView), const Offset(-250, 0));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      expect(selected(), 2);
      expect(hub.groupsInitialized || hub.groupsLoading, isTrue,
          reason: 'swiping to Groups asked the hub for its groups');
      // And a swipe back reaches Following again. It starts under the search
      // field, which takes a drag of its own for the text.
      await tester.dragFrom(const Offset(195, 620), const Offset(250, 0));
      await _settleTabs(tester);
      expect(selected(), 1);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'the + offers what Groups and Art can add, behind the guest gate',
        (tester) async {
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: _FakeBackend(const []),
      );
      await _letFeedLoad(tester);
      final screen = find.byType(CommunityScreen);
      final l10n = AppLocalizations.of(tester.element(screen))!;

      Future<void> openOption(String section, String option) async {
        await tester.tap(find.text(section));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byTooltip(l10n.communityFabNewPost));
        await _settleTabs(tester);
        expect(find.byKey(ValueKey<String>('feed_add_$option')), findsOneWidget,
            reason: '$section offers $option');
        await tester.tap(find.byKey(ValueKey<String>('feed_add_$option')));
        await _settleTabs(tester);
        // A guest meets the account gate for every one of them.
        expect(find.text('Not now'), findsOneWidget,
            reason: '$option reaches the guest gate');
        await tester.tap(find.text('Not now'));
        await _settleTabs(tester);
        expect(find.text('Not now'), findsNothing);
      }

      // Groups: create a group, post in a group.
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byTooltip(l10n.communityFabNewPost));
      await _settleTabs(tester);
      expect(
          find.byKey(
              ValueKey<String>('feed_add_${l10n.communityFabGroupPost}')),
          findsOneWidget);
      expect(
          find.byKey(
              ValueKey<String>('feed_add_${l10n.communityFabCreateGroup}')),
          findsOneWidget);
      await tester.tap(find
          .byKey(ValueKey<String>('feed_add_${l10n.communityFabGroupPost}')));
      await _settleTabs(tester);
      expect(find.text('Not now'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await _settleTabs(tester);

      // Art: art drop and review.
      await openOption(l10n.communityArtTab, l10n.communityFabArtDrop);
      await openOption(l10n.communityArtTab, l10n.communityFabPostReview);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('unread notifications and messages mark their icons',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: _FakeBackend(const []),
        notifications: _UnreadNotifications(notifications: 2, messages: 5),
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      expect(find.byKey(const ValueKey<String>('feed_unread_mark')),
          findsNWidgets(2));
      expect(
        tester.getSemantics(find.bySemanticsLabel(l10n.homeBoardUpdates)),
        isSemantics(isButton: true, value: '2'),
        reason: 'N22 the unread sign stays on the Updates button',
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel(l10n.messagesTitle)),
        isSemantics(isButton: true, value: '5'),
      );
      // The mark alone carries the colour (contract 4.1): both icons are ink.
      final ink =
          KubusColorRoles.of(tester.element(find.byType(CommunityScreen)))
              .foreground;
      for (final glyph in <KubusGlyph>[KubusGlyph.bell, KubusGlyph.mail]) {
        final icon = find.byWidgetPredicate(
          (widget) => widget is KubusIcon && widget.glyph == glyph,
        );
        expect(tester.widget<KubusIcon>(icon).color, ink, reason: '$glyph');
      }
      // The search and + icons carry no mark.
      expect(
        tester.getSemantics(find.bySemanticsLabel(l10n.commonSearch)),
        isSemantics(isButton: true, value: ''),
      );
      expect(errors, isEmpty);
      semantics.dispose();
      await _closeFeed(tester);
    });

    testWidgets('closing search clears the query', (tester) async {
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: _FakeBackend(const []),
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await tester.pump();
      // The search icon opens the field with the keyboard up.
      expect(_searchFieldHasFocus(tester), isTrue);
      await tester.enterText(find.byType(TextField), 'mural');
      await tester.pump();
      expect(find.text('mural'), findsOneWidget);
      // The head's search icon is now a close, and says so: it ends the search.
      expect(
        tester.getSemantics(find.bySemanticsLabel(l10n.commonClose)),
        isSemantics(isButton: true),
      );
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pump();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text ?? '', isEmpty,
          reason: 'the earlier query is gone');
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'the composer entry shows the signed-in person, a guest a square; a '
        'signed-in like reaches the backend', (tester) async {
      final guestErrors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: _FakeBackend(const []),
      );
      await _letFeedLoad(tester);
      expect(find.byType(KubusIdentityAvatar), findsNothing);
      expect(guestErrors, isEmpty);
      await _closeFeed(tester);

      final collab = CollabProvider();
      final chat = _SilentChat();
      final backend = _FakeBackend([_photoPost()]);
      try {
        final errors = await _pumpCommunity(
          tester,
          size: const Size(390, 1500),
          backend: backend,
          signedIn: _owner(),
          collab: collab,
          chat: chat,
        );
        await _letFeedLoad(tester);
        final avatar = find.descendant(
          of: find.byType(CommunityFeedHeader),
          matching: find.byType(KubusIdentityAvatar),
        );
        expect(avatar, findsOneWidget);
        // The whole line is one action, its portrait too: the room that is
        // pressed is 44 on a phone, the picture in it keeps its own size.
        final room = find
            .byKey(const ValueKey<String>('community-feed-composer-portrait'));
        expect(tester.getSize(room), const Size(44, 44));
        expect(tester.getSize(avatar), const Size(34, 34));
        expect(find.ancestor(of: room, matching: find.byType(KubusFlatTap)),
            findsOneWidget);
        _expectSquareAvatar(tester, avatar);
        // A signed-in person lands on Following.
        expect(
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index,
          1,
        );
        expect(errors, isEmpty);
        // A signed-in like reaches the backend and fills the heart.
        for (var i = 0;
            i < 40 && find.byType(CommunityPostCard).evaluate().isEmpty;
            i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        final heart = inCard(_glyph(KubusGlyph.like));
        expect(heart, findsOneWidget);
        final unlikedColor = tester.widget<KubusIcon>(heart).color;
        await tester.tap(heart);
        // The like settles through real async work: wait for it, bounded.
        final liked = inCard(_glyph(KubusGlyph.liked));
        for (var i = 0; i < 40 && liked.evaluate().isEmpty; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(backend.writes.any((w) => w.contains('like')), isTrue,
            reason: 'the like was sent: ${backend.writes}');
        // A like is told by the filled heart, not by its colour alone.
        expect(heart, findsNothing);
        expect(tester.widget<KubusIcon>(liked).color, isNot(unlikedColor));
      } finally {
        collab.stopInvitePolling();
        await _closeFeed(tester);
        SocketService().disconnect();
        await tester.pump(const Duration(seconds: 1));
        chat.dispose();
      }
    });
  });

  group('the routed Feed keeps its functions', () {
    Future<AppLocalizations> openFeed(
      WidgetTester tester, {
      _FakeBackend? backend,
      Size size = const Size(390, 1500),
      List<NavigatorObserver> observers = const <NavigatorObserver>[],
    }) async {
      final errors = await _pumpCommunity(
        tester,
        // Tall by default, so the post's whole action row is on screen.
        size: size,
        backend: backend ?? _FakeBackend([_photoPost()]),
        observers: observers,
      );
      await _letFeedLoad(tester);
      expect(errors, isEmpty);
      return AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
    }

    testWidgets(
        'the likes sheet shows a localised failure without server details',
        (tester) async {
      final l10n = await openFeed(tester);
      await tester.tap(inCard(find.text('3')));
      await _letFeedLoad(tester);
      await _settleTabs(tester);
      expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      expect(find.text(l10n.postDetailLoadLikesFailedMessage), findsNothing);
      expect(find.textContaining('Exception'), findsNothing);
      await _closeFeed(tester);
    });

    testWidgets('like asks a guest to sign in', (tester) async {
      await openFeed(tester);
      await tester.tap(inCard(_glyph(KubusGlyph.like)));
      await _settleTabs(tester);
      expect(find.text('Not now'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await _settleTabs(tester);
      await _closeFeed(tester);
    });

    testWidgets('save asks a guest to sign in', (tester) async {
      await openFeed(tester);
      await tester.tap(inCard(_glyph(KubusGlyph.save)));
      await _settleTabs(tester);
      expect(find.text('Not now'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await _settleTabs(tester);
      await _closeFeed(tester);
    });

    testWidgets('comments open inline under the post', (tester) async {
      await openFeed(tester);
      CommunityPostCard card() =>
          tester.widget<CommunityPostCard>(find.byType(CommunityPostCard));
      expect(card().commentsExpanded, isFalse);
      await tester.tap(inCard(_glyph(KubusGlyph.comment)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(card().commentsExpanded, isTrue);
      expect(card().inlineComments, isNotNull);
      await tester.tap(inCard(_glyph(KubusGlyph.comment)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(card().commentsExpanded, isFalse);
      await _closeFeed(tester);
    });

    testWidgets('repost opens the repost sheet', (tester) async {
      final l10n = await openFeed(tester);
      BackendApiService().setAuthTokenForTesting('signed-in');
      addTearDown(() => BackendApiService().setAuthTokenForTesting(null));
      await tester.tap(inCard(_glyph(KubusGlyph.repost)));
      await _settleTabs(tester);
      expect(find.text(l10n.communityQuickRepostAction), findsOneWidget);
      expect(find.text(l10n.communityRepostWithCommentAction), findsOneWidget);
      // Leaving it reposts nothing.
      tester.state<NavigatorState>(find.byType(Navigator).last).pop();
      await _settleTabs(tester);
      expect(find.text(l10n.communityQuickRepostAction), findsNothing);
      await _closeFeed(tester);
    });

    for (final holdArtRead in <bool>[false, true]) {
      testWidgets(
          'unreposting removes the commented repost from Art'
          '${holdArtRead ? ' after a held Art interaction read' : ''}',
          (tester) async {
        final repost = CommunityPost(
          id: 'commented-repost',
          authorId: 'user-owner-1',
          authorWallet: 'owner-wallet-1',
          authorName: 'Ana Kovac',
          postType: 'repost',
          originalPostId: 'source-post',
          content: 'A comment on the repost.',
          timestamp: DateTime.utc(2026, 12, 1),
        );
        final other = CommunityPost(
          id: 'other-art-post',
          authorId: 'other-user',
          authorName: 'Bor Slikar',
          content: 'The other Art post.',
          timestamp: DateTime.utc(2026, 11, 30),
        );
        final feedRepost = <String, dynamic>{
          ..._photoPost(id: repost.id),
          'authorId': repost.authorId,
          'authorWallet': repost.authorWallet,
          'authorName': repost.authorName,
          'postType': repost.postType,
          'originalPostId': repost.originalPostId,
          'content': repost.content,
        };
        final backend = _FakeBackend(<Map<String, dynamic>>[
          feedRepost,
          {..._photoPost(id: other.id), 'content': other.content},
        ]);
        final interactions = CommunityInteractionsProvider();
        addTearDown(interactions.dispose);
        BackendApiService().setHttpClient(MockClient(backend.handle));
        // The page's provider ends it.
        final discovery =
            CommunityArtDiscoveryProvider(interactions: interactions);
        final artPosts = <CommunityPost>[repost, other];

        final errors = await _pumpCommunity(
          tester,
          size: const Size(390, 1500),
          backend: backend,
          discovery: discovery,
          interactions: interactions,
          signedIn: _owner(),
        );
        await _letFeedLoad(tester);
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        expect(errors, isEmpty);
        await tester.tap(find.text(l10n.communityForYouTab));
        await _settleTabs(tester);
        await _letFeedLoad(tester);
        expect(find.text(repost.content), findsOneWidget);

        // Art belongs to the signed-in account, so it is filled only now.
        final artLoaded = discovery.refresh(_artDiscoverySources(artPosts));
        await _letFeedLoadUntil(tester, () => discovery.allItems.length == 2);
        await tester.runAsync(() => artLoaded);
        expect(discovery.allItems.map((item) => item.id),
            unorderedEquals(<String>[repost.id, other.id]));

        Completer<void>? artRead;
        Future<void>? pendingArtRefresh;
        if (holdArtRead) {
          final readsBeforeRefresh = backend.stateReads;
          artRead = Completer<void>();
          backend
            ..target = repost.id
            ..holdFlags = artRead;
          pendingArtRefresh = discovery.refresh(_artDiscoverySources(artPosts));
          await _letFeedLoadUntil(
            tester,
            () => backend.stateReads > readsBeforeRefresh,
          );
          expect(backend.stateReads, greaterThan(readsBeforeRefresh));
        }

        final repostCard = find
            .ancestor(
              of: find.text(repost.content),
              matching: find.byType(CommunityPostCard),
            )
            .first;
        await tester.tap(
          find.descendant(of: repostCard, matching: _glyph(KubusGlyph.repost)),
        );
        await _settleTabs(tester);
        await tester.tap(find.text(l10n.communityUnrepostAction).first);
        await _settleTabs(tester);
        await tester.tap(find.text(l10n.communityUnrepostAction).last);
        await _settleTabs(tester);

        if (holdArtRead) {
          await _letFeedLoadUntil(
            tester,
            () => !discovery.allItems.any((item) => item.id == repost.id),
          );
          final removedWhileReadWasHeld =
              !discovery.allItems.any((item) => item.id == repost.id);
          artRead!.complete();
          backend.holdFlags = null;
          await tester.runAsync(() => pendingArtRefresh!);
          expect(removedWhileReadWasHeld, isTrue);
        }

        await tester.tap(find.text(l10n.communityArtTab));
        await _settleTabs(tester);
        expect(find.text(repost.content), findsNothing);
        expect(find.text(other.content), findsOneWidget);
        await _closeFeed(tester);
      });
    }

    for (final desktop in <bool>[false, true]) {
      testWidgets(
          '${desktop ? "desktop" : "phone"} unrepost updates Art after the Community page closes',
          (tester) async {
        final repost = CommunityPost(
          id: 'phone-disposed-repost',
          authorId: 'user-owner-1',
          authorWallet: 'owner-wallet-1',
          authorName: 'Ana Kovac',
          postType: 'repost',
          originalPostId: 'phone-source-post',
          content: 'A repost on the phone feed.',
          timestamp: DateTime.utc(2026, 12, 1),
        );
        final other = CommunityPost(
          id: 'phone-control-post',
          authorId: 'other-user',
          authorName: 'Bor Slikar',
          content: 'The other phone Art post.',
          timestamp: DateTime.utc(2026, 11, 30),
        );
        final backend = _FakeBackend(<Map<String, dynamic>>[
          {
            ..._photoPost(id: repost.id),
            'authorId': repost.authorId,
            'authorWallet': repost.authorWallet,
            'authorName': repost.authorName,
            'postType': repost.postType,
            'originalPostId': repost.originalPostId,
            'content': repost.content,
          },
          {..._photoPost(id: other.id), 'content': other.content},
        ]);
        final deleteStarted = Completer<void>();
        final deleteRelease = Completer<void>();
        addTearDown(() {
          if (!deleteRelease.isCompleted) deleteRelease.complete();
        });
        backend
          ..repostDeleteStarted = deleteStarted
          ..holdRepostDelete = deleteRelease;
        final interactions = CommunityInteractionsProvider();
        addTearDown(interactions.dispose);
        final discovery =
            CommunityArtDiscoveryProvider(interactions: interactions);

        final errors = await _pumpCommunity(
          tester,
          size: desktop ? const Size(1440, 1000) : const Size(390, 844),
          desktopShell: desktop,
          backend: backend,
          discovery: discovery,
          interactions: interactions,
          signedIn: _owner(),
        );
        await _letFeedLoad(tester);
        final screen = desktop
            ? find.byType(DesktopCommunityScreen)
            : find.byType(CommunityScreen);
        final initiatingState = tester.state<State>(screen);
        final l10n = AppLocalizations.of(tester.element(screen))!;
        expect(errors, isEmpty);
        await tester.tap(find.text(l10n.communityForYouTab).first);
        await _settleTabs(tester);
        await _letFeedLoad(tester);

        final artLoaded =
            discovery.refresh(_artDiscoverySources([repost, other]));
        await _letFeedLoadUntil(tester, () => discovery.allItems.length == 2);
        await tester.runAsync(() => artLoaded);
        expect(discovery.allItems.map((item) => item.id),
            unorderedEquals(<String>[repost.id, other.id]));

        final repostCard = find
            .ancestor(
              of: find.text(repost.content),
              matching: find.byType(CommunityPostCard),
            )
            .first;
        await tester.ensureVisible(repostCard);
        await tester.tap(
          find.descendant(
            of: repostCard,
            matching: _glyph(KubusGlyph.repost),
          ),
        );
        await _settleTabs(tester);
        await tester.tap(find.text(l10n.communityUnrepostAction).first);
        await _settleTabs(tester);
        await tester.tap(find.text(l10n.communityUnrepostAction).last);
        await tester.pump();
        for (var index = 0;
            index < 20 && !deleteStarted.isCompleted;
            index += 1) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(deleteStarted.isCompleted, isTrue);

        final navigator = Navigator.of(tester.element(screen));
        unawaited(navigator.pushReplacement<void, void>(
          MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
        ));
        await tester.pump();
        for (var frame = 0; frame < 20 && initiatingState.mounted; frame++) {
          await tester.pump(const Duration(milliseconds: 25));
        }
        expect(initiatingState.mounted, isFalse);
        expect(screen, findsNothing);
        expect(discovery.allItems.map((item) => item.id),
            unorderedEquals(<String>[repost.id, other.id]));

        deleteRelease.complete();
        for (var index = 0;
            index < 20 &&
                discovery.allItems.any((item) => item.id == repost.id);
            index += 1) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }

        expect(discovery.allItems.map((item) => item.id), <String>[other.id]);
        expect(discovery.allItems.any((item) => item.id == repost.id), isFalse);
      });
    }

    testWidgets('bookmark toast waits for the matching save to settle',
        (tester) async {
      const postId = 'bookmark-toast-race';
      final backend = _FakeBackend(<Map<String, dynamic>>[
        _photoPost(id: postId),
      ])
        ..likedViewer = true
        ..target = postId
        ..holdSavedDelete = Completer<void>()
        ..savedDeleteStarted = Completer<void>()
        ..holdSavedPost = Completer<void>()
        ..savedPostStarted = Completer<void>();
      final deleteRelease = backend.holdSavedDelete!;
      final postRelease = backend.holdSavedPost!;
      addTearDown(() {
        if (!deleteRelease.isCompleted) deleteRelease.complete();
        if (!postRelease.isCompleted) postRelease.complete();
      });
      final viewer = _owner();
      AccountSessionFixture.start(
        accountId: viewer.userId!,
        wallet: viewer.walletAddress,
      );
      addTearDown(AccountSessionFixture.end);
      final interactions = CommunityInteractionsProvider();
      addTearDown(interactions.dispose);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
        interactions: interactions,
        signedIn: viewer,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityForYouTab));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      final card = find
          .ancestor(
            of: find.text('A mural on the riverside wall.'),
            matching: find.byType(CommunityPostCard),
          )
          .first;
      final savedGlyph = find.descendant(
        of: card,
        matching: _glyph(KubusGlyph.bookmark(true)),
      );
      await tester.ensureVisible(savedGlyph);
      await tester.pump();
      await tester.tap(savedGlyph);
      for (var frame = 0;
          frame < 30 && !backend.savedDeleteStarted!.isCompleted;
          frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(backend.savedDeleteStarted!.isCompleted, isTrue);

      await tester.pump();
      // The same button again: the card may still draw the old glyph while the
      // request is on the wire.
      await tester.tap(find.descendant(of: card, matching: _saveGlyph()));
      deleteRelease.complete();
      for (var frame = 0;
          frame < 30 && !backend.savedPostStarted!.isCompleted;
          frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(backend.savedPostStarted!.isCompleted, isTrue);
      expect(find.text(l10n.communityBookmarkAddedToast), findsNothing);
      expect(find.text(l10n.communityBookmarkRemovedToast), findsNothing);

      postRelease.complete();
      await _letFeedLoadUntil(
        tester,
        () => find.text(l10n.communityBookmarkAddedToast).evaluate().isNotEmpty,
      );
      expect(find.text(l10n.communityBookmarkAddedToast), findsOneWidget);
      expect(find.text(l10n.communityBookmarkRemovedToast), findsNothing);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('a newer remove suppresses an older save toast',
        (tester) async {
      const postId = 'bookmark-reverse-race';
      final backend = _FakeBackend(<Map<String, dynamic>>[
        _photoPost(id: postId),
      ])
        ..likedViewer = true
        ..target = postId
        ..unliked = true
        ..holdSavedPost = Completer<void>()
        ..savedPostStarted = Completer<void>()
        ..holdSavedDelete = Completer<void>()
        ..savedDeleteStarted = Completer<void>();
      final postRelease = backend.holdSavedPost!;
      final deleteRelease = backend.holdSavedDelete!;
      addTearDown(() {
        if (!postRelease.isCompleted) postRelease.complete();
        if (!deleteRelease.isCompleted) deleteRelease.complete();
      });
      final viewer = _owner();
      AccountSessionFixture.start(
        accountId: viewer.userId!,
        wallet: viewer.walletAddress,
      );
      addTearDown(AccountSessionFixture.end);
      final interactions = CommunityInteractionsProvider();
      addTearDown(interactions.dispose);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
        interactions: interactions,
        signedIn: viewer,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityForYouTab));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      final card = find
          .ancestor(
            of: find.text('A mural on the riverside wall.'),
            matching: find.byType(CommunityPostCard),
          )
          .first;
      final unsavedGlyph = find.descendant(
        of: card,
        matching: _glyph(KubusGlyph.bookmark(false)),
      );
      await tester.ensureVisible(unsavedGlyph);
      await tester.pump();
      await tester.tap(unsavedGlyph);
      for (var frame = 0;
          frame < 30 && !backend.savedPostStarted!.isCompleted;
          frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(backend.savedPostStarted!.isCompleted, isTrue);

      await tester.pump();
      await tester.tap(find.descendant(of: card, matching: _saveGlyph()));
      postRelease.complete();
      for (var frame = 0;
          frame < 30 && !backend.savedDeleteStarted!.isCompleted;
          frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(backend.savedDeleteStarted!.isCompleted, isTrue);
      expect(find.text(l10n.communityBookmarkAddedToast), findsNothing);
      expect(find.text(l10n.communityBookmarkRemovedToast), findsNothing);

      deleteRelease.complete();
      await _letFeedLoadUntil(
        tester,
        () =>
            find.text(l10n.communityBookmarkRemovedToast).evaluate().isNotEmpty,
      );
      expect(find.text(l10n.communityBookmarkAddedToast), findsNothing);
      expect(find.text(l10n.communityBookmarkRemovedToast), findsOneWidget);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    for (final desktop in <bool>[false, true]) {
      testWidgets(
          'deleted posts leave retained timelines, including empty state, desktop=$desktop',
          (tester) async {
        const deletedId = 'retained-deleted-post';
        const controlId = 'retained-control-post';
        const deletedText = 'This repost was removed.';
        const controlText = 'This post remains visible.';
        final backend = _FakeBackend(<Map<String, dynamic>>[
          {..._photoPost(id: deletedId), 'content': deletedText},
        ])
          ..followingByQuery = true
          ..followingPosts = <Map<String, dynamic>>[
            {..._photoPost(id: deletedId), 'content': deletedText},
            {..._photoPost(id: controlId), 'content': controlText},
          ];
        final interactions = CommunityInteractionsProvider();
        addTearDown(interactions.dispose);
        final errors = await _pumpCommunity(
          tester,
          size: desktop ? const Size(1440, 1000) : const Size(390, 844),
          desktopShell: desktop,
          backend: backend,
          interactions: interactions,
          signedIn: _owner(),
        );
        await _letFeedLoad(tester);
        final screen = desktop
            ? find.byType(DesktopCommunityScreen)
            : find.byType(CommunityScreen);
        final l10n = AppLocalizations.of(tester.element(screen))!;
        final followingTab = l10n.communityFollowingTab;
        final forYouTab = l10n.communityForYouTab;
        final emptyTitle = desktop
            ? l10n.desktopCommunityEmptyDiscoverTitle
            : l10n.communityDiscoverEmptyTitle;

        await tester.tap(find.text(followingTab).first);
        await _settleTabs(tester);
        await _letFeedLoadUntil(
          tester,
          () => find.text(controlText).evaluate().isNotEmpty,
        );
        await tester.tap(find.text(forYouTab).first);
        await _settleTabs(tester);
        await _letFeedLoadUntil(
          tester,
          () => find.text(deletedText).evaluate().isNotEmpty,
        );
        await tester.tap(find.text(followingTab).first);
        await _settleTabs(tester);
        final readsBeforeDelete = backend.postRequests.length;

        interactions.markPostDeleted(deletedId);
        await tester.pump();
        expect(find.text(deletedText), findsNothing);
        expect(find.text(controlText), findsOneWidget);
        await tester.tap(find.text(forYouTab).first);
        await _settleTabs(tester);
        expect(find.text(deletedText), findsNothing);
        expect(find.text(controlText), findsNothing);
        expect(find.text(emptyTitle), findsOneWidget);
        expect(backend.postRequests, hasLength(readsBeforeDelete));
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    testWidgets('the overflow menu opens the post options', (tester) async {
      final l10n = await openFeed(tester);
      final menu = find.byTooltip(
          MaterialLocalizations.of(tester.element(find.byType(CommunityScreen)))
              .showMenuTooltip);
      expect(menu, findsOneWidget);
      await tester.tap(menu);
      await _settleTabs(tester);
      expect(find.text(l10n.profileMoreOptionsTitle), findsOneWidget);
      expect(find.text(l10n.postDetailMoreOptionsReportAction), findsOneWidget);
      // Reporting takes nothing away, so only Block is red.
      bool red(String label) => tester
          .widget<KubusOptionRow>(find.widgetWithText(KubusOptionRow, label))
          .destructive;
      expect(red(l10n.postDetailMoreOptionsReportAction), isFalse);
      expect(red(l10n.userProfileMoreOptionsBlockUser), isTrue);
      await _closeFeed(tester);
    });

    testWidgets('the author opens their profile', (tester) async {
      final observer = _PushCounter();
      await openFeed(tester, observers: [observer]);
      final before = observer.pushes;
      // The pushed profile screen needs a real backend: only the push is
      // asserted, and whatever it draws afterwards is not under test.
      final handler = FlutterError.onError;
      FlutterError.onError = (_) {};
      await tester.tap(find.text('Ana Umetnica'));
      await tester.pump(const Duration(milliseconds: 100));
      FlutterError.onError = handler;
      expect(observer.pushes, greaterThan(before));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
        'tapping a #tag filters the Feed through a visible search that can '
        'be closed', (tester) async {
      final tagged = <String, dynamic>{
        ..._photoPost(id: 'post-tagged'),
        'content': 'A mural on the riverside wall.',
        'tags': <String>['mural'],
      };
      final other = <String, dynamic>{
        ..._photoPost(id: 'post-other'),
        'authorName': 'Bor Slikar',
        'content': 'Studio notes from the weekend.',
        'imageUrl': null,
      };
      final l10n =
          await openFeed(tester, backend: _FakeBackend([tagged, other]));
      expect(find.byType(CommunityPostCard), findsNWidgets(2));
      // No search yet: the head says Search and there is no field.
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip(l10n.commonSearch), findsOneWidget);

      // Even after the search icon opened and closed the field once (which
      // focused it), a tag tap opens it unfocused: no keyboard over the feed.
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_searchFieldHasFocus(tester), isTrue);
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(TextField), findsNothing);

      await tester.tap(find.text('#mural'));
      await tester.pump(const Duration(milliseconds: 300));
      // The filter is a search the reader can see and end.
      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      expect(_searchFieldHasFocus(tester), isFalse);
      expect(tester.widget<TextField>(field).controller?.text, '#mural');
      expect(find.byTooltip(l10n.commonClose), findsOneWidget);
      expect(find.byTooltip(l10n.commonSearch), findsNothing);
      expect(find.text('Studio notes from the weekend.'), findsNothing);
      expect(find.text('A mural on the riverside wall.'), findsOneWidget);

      // Closing it clears the filter: the whole Feed is back.
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Studio notes from the weekend.'), findsOneWidget);
      expect(find.text('A mural on the riverside wall.'), findsOneWidget);
      await _closeFeed(tester);
    });

    testWidgets(
        'a waiting composer request opens once and a pushed tag Feed has Back',
        (tester) async {
      final hub = CommunityHubProvider()..requestComposerOpen();
      addTearDown(hub.dispose);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 1500),
        backend: _FakeBackend(const []),
        hub: hub,
      );
      await _letFeedLoad(tester);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(CommunityScreen, skipOffstage: false)))!;

      // The word is the composer's title and its button.
      expect(find.text(l10n.communityComposerPageTitle), findsWidgets);
      await tester.tap(find.byTooltip(l10n.commonBack));
      await _settleTabs(tester);
      expect(find.byType(CommunityScreen), findsOneWidget);

      unawaited(Navigator.of(tester.element(find.byType(CommunityScreen)))
          .push<void>(MaterialPageRoute<void>(
        builder: (_) => const CommunityScreen(initialSearchQuery: '#mural'),
      )));
      await _settleTabs(tester);
      expect(find.byType(CommunityScreen), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(find.text(l10n.communityComposerPageTitle), findsNothing);
      await tester.tap(find.byKey(const Key('page_back')));
      await _settleTabs(tester);
      expect(find.byType(CommunityScreen), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsNothing);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'the composer entry writes a post on every section; the + keeps the '
        'section\'s own options', (tester) async {
      final l10n = await openFeed(tester, backend: _FakeBackend(const []));
      for (final section in [
        l10n.communityGroupsTab,
        l10n.communityArtTab,
      ]) {
        await tester.tap(find.text(section));
        await tester.pump(const Duration(milliseconds: 400));
        await _settleTabs(tester);
        await tester.tap(find.text(l10n.communityFeedComposerEntry));
        await _settleTabs(tester);
        // A guest meets the post gate, not the sheet of group/art options.
        expect(find.text('Write a post'), findsOneWidget,
            reason: '$section: "Share what you found" is a post');
        expect(
            find.byKey(
                ValueKey<String>('feed_add_${l10n.communityFabGroupPost}')),
            findsNothing);
        expect(
            find.byKey(
                ValueKey<String>('feed_add_${l10n.communityFabArtDrop}')),
            findsNothing);
        await tester.tap(find.text('Not now'));
        await _settleTabs(tester);
        // The + still offers the section's options.
        await tester.tap(find.byTooltip(l10n.communityFabNewPost));
        await _settleTabs(tester);
        // The rows of every sheet of choices: 17 at 800 in the ink.
        for (final label in section == l10n.communityGroupsTab
            ? [l10n.communityFabCreateGroup, l10n.communityFabGroupPost]
            : [l10n.communityFabArtDrop, l10n.communityFabPostReview]) {
          final drawn = tester
              .renderObject<RenderParagraph>(find.descendant(
                  of: find.text(label), matching: find.byType(RichText)))
              .text
              .style!;
          expect(drawn.fontFamily, KubusTypography.contentFamily);
          expect(drawn.fontSize, 17, reason: label);
          expect(drawn.fontWeight, FontWeight.w800, reason: label);
          expect(drawn.color,
              KubusColorRoles.of(tester.element(find.text(label))).foreground);
        }
        expect(
          find.byWidgetPredicate((w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>).value.startsWith('feed_add_')),
          findsNWidgets(2),
          reason: '$section: the + offers its two options',
        );
        await tester.tapAt(const Offset(10, 10)); // dismiss the sheet
        await _settleTabs(tester);
      }
      await _closeFeed(tester);
    });

    testWidgets(
        'leaving the Community place and coming back keeps the section, as '
        'the shell\'s IndexedStack does; so does a pushed page and its back',
        (tester) async {
      final shown = ValueNotifier<int>(0);
      addTearDown(shown.dispose);
      final observer = _PushCounter();
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: _FakeBackend([_photoPost()]),
        observers: [observer],
        wrap: (feed) => ValueListenableBuilder<int>(
          valueListenable: shown,
          builder: (_, index, __) => IndexedStack(
            index: index,
            children: [feed, const SizedBox.expand()],
          ),
        ),
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      int selected() => tester
          .widget<TabBarView>(find.byType(TabBarView, skipOffstage: false))
          .controller!
          .index;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      expect(selected(), 2);

      // Another place of the shell, then back.
      shown.value = 1;
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CommunityScreen), findsNothing);
      expect(find.byType(CommunityScreen, skipOffstage: false), findsOneWidget);
      shown.value = 0;
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CommunityScreen), findsOneWidget);
      expect(selected(), 2, reason: 'Groups is still the selected section');

      // A page pushed over the screen, then back.
      final navigator =
          Navigator.of(tester.element(find.byType(CommunityScreen)));
      final before = observer.pushes;
      unawaited(navigator.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('pushed page')))));
      await _settleTabs(tester);
      expect(observer.pushes, greaterThan(before));
      expect(find.text('pushed page'), findsOneWidget);
      navigator.pop();
      await _settleTabs(tester);
      expect(find.text('pushed page'), findsNothing);
      expect(selected(), 2);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'signing out and switching accounts update the head and keep the '
        'Feed on screen', (tester) async {
      final collab = CollabProvider();
      final chat = _SilentChat();
      final profile = ProfileProvider();
      try {
        final errors = await _pumpCommunity(
          tester,
          size: const Size(390, 1500),
          backend: _FakeBackend([_photoPost()]),
          signedIn: _owner(),
          profile: profile,
          collab: collab,
          chat: chat,
        );
        await _letFeedLoad(tester);
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        Finder avatar() => find.descendant(
              of: find.byType(CommunityFeedHeader),
              matching: find.byType(KubusIdentityAvatar),
            );
        expect(avatar(), findsOneWidget);
        expect(tester.widget<KubusIdentityAvatar>(avatar()).wallet,
            'owner-wallet-1');

        // Another account: the head follows it.
        AccountSessionFixture.start(
            accountId: 'user-owner-2', wallet: 'owner-wallet-2');
        profile.setCurrentUser(_owner(suffix: '2'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.widget<KubusIdentityAvatar>(avatar()).wallet,
            'owner-wallet-2');

        // Signed out: the head shows the guest square, the Feed stays, and
        // writing asks for an account again.
        // A real sign-out ends the session credential and clears the profile.
        AccountSessionFixture.end();
        profile.signOut();
        await tester.pump(const Duration(milliseconds: 300));
        expect(avatar(), findsNothing);
        expect(find.byType(CommunityFeedHeader), findsOneWidget);
        expect(find.text(l10n.communityForYouTab), findsOneWidget);
        // The feeds reload for the new account state: the post is back.
        await _letFeedLoadUntil(
            tester, () => find.byType(CommunityPostCard).evaluate().isNotEmpty);
        expect(find.byType(CommunityPostCard), findsOneWidget);
        await tester.tap(find.text(l10n.communityFeedComposerEntry));
        await _settleTabs(tester);
        expect(find.text('Write a post'), findsOneWidget);
        await tester.tap(find.text('Not now'));
        await _settleTabs(tester);
        expect(errors, isEmpty);
      } finally {
        collab.stopInvitePolling();
        await _closeFeed(tester);
        SocketService().disconnect();
        await tester.pump(const Duration(seconds: 1));
        chat.dispose();
      }
    });

    testWidgets(
        'the Art section is flat too: its post has no tile, border or '
        'radius, and keeps View post, Group, share and the tag filter',
        (tester) async {
      // The Art section's own data: a discovery already loaded with one post
      // (the screen asks the live sources only when nothing is loaded).
      final discovery = CommunityArtDiscoveryProvider();
      final now = DateTime.now();
      await discovery.refresh(ArtDiscoverySources(
        artFeed: (lat, lng, radius, {int limit = 30}) async => const [],
        publicPosts: ({int limit = 30}) async => [
          CommunityPost(
            id: 'post-art',
            authorIdentityData: ProfileIdentityData.fromIdentityPayload({
              'author': {
                'displayName': 'Ana Umetnica',
                'username': 'ana',
                'walletAddress': 'w-ana',
              }
            }, fallbackLabel: 'x'),
            content: 'A drop by the river.',
            timestamp: now.subtract(const Duration(hours: 1)),
            tags: const ['river'],
          ),
          CommunityPost(
            id: 'post-art-group',
            authorIdentityData: ProfileIdentityData.fromIdentityPayload({
              'author': {
                'displayName': 'Bor Slikar',
                'username': 'bor',
                'walletAddress': 'w-bor',
              }
            }, fallbackLabel: 'x'),
            content: 'A wall the group found.',
            timestamp: now.subtract(const Duration(hours: 2)),
            group: const CommunityGroupReference(
              id: 'g-river',
              name: 'River walkers',
            ),
            location: const CommunityLocation(name: 'Cukrarna'),
          ),
        ],
        artworks: () async => const <Artwork>[],
        exhibitions: (location, radius) async => const <Exhibition>[],
        signals: () async => ArtDiscoverySignals.none,
        selectedArea: () => null,
        mapCenter: () => null,
        deviceLocation: ({required bool prompt}) async => null,
        savedLocation: () async => null,
        saveLocation: (l) async {},
        now: () => now,
      ));
      final observer = _PushCounter();
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 1500),
        backend: _FakeBackend(const []),
        discovery: discovery,
        observers: [observer],
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityArtTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      expect(errors, isEmpty);
      expect(find.text('A drop by the river.'), findsWidgets);
      // The Art section holds no rounded bordered box, gradient or shadow, and
      // no filled button: plain lines and text links.
      final art = find.byType(CommunityScreen);
      for (final box in tester.widgetList<DecoratedBox>(
        find.descendant(of: art, matching: find.byType(DecoratedBox)),
      )) {
        final decoration = box.decoration;
        if (decoration is! BoxDecoration) continue;
        expect(
          decoration.border != null && decoration.borderRadius != null,
          isFalse,
          reason: 'a rounded bordered box: $decoration',
        );
        expect(decoration.gradient, isNull);
        expect(decoration.boxShadow, isNull);
      }
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      // Use my location is a text link here, not a bordered button.
      expect(
          find.text(l10n.communityArtDiscoveryUseMyLocation), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text(l10n.communityArtDiscoveryUseMyLocation),
          matching: find.byType(HomeLink),
        ),
        findsOneWidget,
      );
      // The functions of the old card: both links, share, the tag. Group is
      // there only on the post in a group: a post without one has no dead
      // link.
      final viewPost = find.text(l10n.communityViewPostButton);
      expect(viewPost, findsNWidgets(2));
      final groupLink = find.text(l10n.commonGroup);
      expect(groupLink, findsOneWidget);
      final riverPost = find.byKey(const ValueKey<String>('art_post_post-art'));
      final groupPost =
          find.byKey(const ValueKey<String>('art_post_post-art-group'));
      expect(
          find.descendant(of: groupPost, matching: groupLink), findsOneWidget);
      expect(find.descendant(of: riverPost, matching: groupLink), findsNothing,
          reason: 'a post without a group shows no Group link');
      expect(
          find.descendant(
              of: riverPost, matching: find.text(l10n.communityViewPostButton)),
          findsOneWidget);
      expect(find.byTooltip(l10n.commonShare), findsWidgets);
      expect(
          tester
              .getSize(find
                  .ancestor(
                      of: viewPost.first, matching: find.byType(TextButton))
                  .first)
              .height,
          greaterThanOrEqualTo(48));
      // No text below 15 px (contract 4.2), and the links in the active role
      // as the Feed's own links.
      final roles =
          KubusColorRoles.of(tester.element(find.byType(CommunityScreen)));
      _expectTextAtLeast15(tester, find.byType(CommunityArtDiscoveryFeed));
      for (final link in <Finder>[viewPost.first, groupLink]) {
        expect(
            tester
                .widget<TextButton>(find
                    .ancestor(of: link, matching: find.byType(TextButton))
                    .first)
                .style!
                .foregroundColor!
                .resolve(<WidgetState>{}),
            roles.active);
      }
      // The place icon of a post is the muted role, not the accent.
      expect(
          tester
              .widget<KubusStockIcon>(find.descendant(
                  of: groupPost, matching: find.byIcon(Icons.place)))
              .color,
          roles.foregroundMuted);
      // The tag filters the Feed through the visible search field.
      await tester.tap(find.text('#river'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text,
          '#river');
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pump(const Duration(milliseconds: 300));
      // View post opens the post.
      final handler = FlutterError.onError;
      FlutterError.onError = (_) {};
      final before = observer.pushes;
      await tester.tap(viewPost.first);
      await tester.pump(const Duration(milliseconds: 200));
      FlutterError.onError = handler;
      expect(observer.pushes, greaterThan(before));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
        'comments open as plain rows: square avatars, no glass, rule or '
        'radius, the family field, and every control a 48 px target',
        (tester) async {
      final now = DateTime.now().toUtc();
      final backend = _FakeBackend([_photoPost()])
        ..comments = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'c-1',
            'authorId': 'user-2',
            'authorName': 'Bor Slikar',
            'content': 'Lovely light.',
            'createdAt':
                now.subtract(const Duration(minutes: 30)).toIso8601String(),
            'likes': 2,
          },
          <String, dynamic>{
            'id': 'c-2',
            'parentCommentId': 'c-1',
            'authorId': 'user-1',
            'authorName': 'Ana Umetnica',
            'content': 'Thank you!',
            'createdAt':
                now.subtract(const Duration(minutes: 10)).toIso8601String(),
          },
        ];
      backend.holdComments = Completer<void>();
      final l10n = await openFeed(tester, backend: backend);
      await tester.tap(inCard(_glyph(KubusGlyph.comment)));
      await tester.pump(const Duration(milliseconds: 300));
      // Until the comments land: the family's square tiles.
      _expectSquareLoading(tester,
          find.byKey(const ValueKey<String>('inline_comments_loading')));
      backend.holdComments!.complete();
      await _letFeedLoadUntil(
          tester,
          () => find
              .byKey(const ValueKey<String>('inline_comment_c-2'))
              .evaluate()
              .isNotEmpty);
      final comments =
          find.byKey(const ValueKey<String>('inline_comments_post-1'));
      expect(comments, findsOneWidget);
      expect(find.text('Lovely light.'), findsOneWidget);
      expect(find.text('Thank you!'), findsOneWidget);
      Finder inComments(Finder f) => find.descendant(of: comments, matching: f);

      // No glass, blur or rule.
      expect(inComments(find.byType(LiquidGlassPanel)), findsNothing);
      expect(inComments(find.byType(BackdropFilter)), findsNothing);
      expect(inComments(find.byType(Divider)), findsNothing);
      // No rounded corner anywhere in the comments.
      for (final box in tester
          .widgetList<DecoratedBox>(inComments(find.byType(DecoratedBox)))) {
        final d = box.decoration;
        if (d is BoxDecoration) {
          expect(d.borderRadius ?? BorderRadius.zero, BorderRadius.zero,
              reason: '$d');
        }
      }
      for (final clip
          in tester.widgetList<ClipRRect>(inComments(find.byType(ClipRRect)))) {
        expect(clip.borderRadius, BorderRadius.zero);
      }
      for (final ink
          in tester.widgetList<InkWell>(inComments(find.byType(InkWell)))) {
        expect(ink.borderRadius ?? BorderRadius.zero, BorderRadius.zero);
      }
      for (final material
          in tester.widgetList<Material>(inComments(find.byType(Material)))) {
        expect(material.borderRadius, isNull);
        final shape = material.shape;
        if (shape is RoundedRectangleBorder) {
          expect(shape.borderRadius, BorderRadius.zero, reason: '$material');
        } else {
          expect(shape == null || shape is RoundedRectangleBorder, isTrue,
              reason: 'a rounded shape: $shape');
        }
      }
      // Square avatars, one per comment.
      final avatars = inComments(find.byType(KubusIdentityAvatar));
      expect(avatars, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        _expectSquareAvatar(tester, avatars.at(i));
        // The author opens a profile: a 48 px target, with or without a handle.
        final author = find.ancestor(
            of: avatars.at(i), matching: find.byType(ProfileIdentitySummary));
        expect(tester.getSize(author).height, greaterThanOrEqualTo(48));
      }
      // The comment field is the family's flat field: square, one 2 px edge.
      final field =
          tester.widget<TextField>(inComments(find.byType(TextField)));
      for (final border in <InputBorder?>[
        field.decoration!.enabledBorder,
        field.decoration!.focusedBorder,
      ]) {
        expect(border, isA<OutlineInputBorder>());
        expect((border! as OutlineInputBorder).borderRadius, BorderRadius.zero);
        expect(border.borderSide.width, 2);
      }
      expect(field.decoration!.filled, isFalse);
      // Every control is at least 48 x 48.
      void expectTarget(Finder f) {
        expect(f, findsOneWidget);
        final size = tester.getSize(f);
        expect(size.width, greaterThanOrEqualTo(48), reason: '$f $size');
        expect(size.height, greaterThanOrEqualTo(48), reason: '$f $size');
      }

      expectTarget(
          find.byKey(const ValueKey<String>('inline_comment_like_c-1')));
      expectTarget(
          find.byKey(const ValueKey<String>('inline_comment_like_c-2')));
      final replies =
          inComments(find.widgetWithText(TextButton, l10n.commonReply));
      expect(replies, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        final size = tester.getSize(replies.at(i));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      expectTarget(inComments(find.byTooltip(l10n.commonSend)));
      // Reply still addresses the comment, and its cancel is a 48 px target.
      await tester.tap(replies.first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(field.controller!.text, '@Bor Slikar ');
      expect(find.text(l10n.communityReplyingToCommentLabel), findsOneWidget);
      final cancel = inComments(find.byTooltip(l10n.commonCancel));
      expectTarget(cancel);
      await tester.tap(cancel);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(l10n.communityReplyingToCommentLabel), findsNothing);
      expect(field.controller!.text, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'the Feed search and the group search are the same flat field: '
        'square, one 2 px ink edge, no glass or blur; search speaks "Search"',
        (tester) async {
      final l10n = await openFeed(tester);
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await tester.pump(const Duration(milliseconds: 300));
      final head = find.byType(CommunityFeedHeader);
      final bar =
          find.descendant(of: head, matching: find.byType(KubusSearchBar));
      expect(bar, findsOneWidget);
      final searchBar = tester.widget<KubusSearchBar>(bar);
      expect(searchBar.semanticsLabel, l10n.commonSearch,
          reason: 'a screen reader says Search, not an id');
      final style = searchBar.style!;
      final box = tester.widget<AnimatedContainer>(
          find.descendant(of: bar, matching: find.byType(AnimatedContainer)));
      expect((box.foregroundDecoration! as BoxDecoration).borderRadius, isNull,
          reason: 'square');
      expect(style.borderWidth, 2);
      final roles = KubusColorRoles.of(tester.element(bar));
      expect(style.borderColor, roles.foreground);
      expect(find.descendant(of: head, matching: find.byType(BackdropFilter)),
          findsNothing);
      expect(find.descendant(of: head, matching: find.byType(LiquidGlassPanel)),
          findsNothing);
      // Its cursor is the focus role, as in the group and comment fields.
      final input = find.descendant(of: bar, matching: find.byType(TextField));
      expect(tester.widget<TextField>(input).cursorColor, roles.focus);

      // One letter shows the hint: the panel is still as wide as the field,
      // and the block stands at the panel's own size, not past its edge.
      await tester.enterText(input, 'm');
      await tester.pump(const Duration(milliseconds: 300));
      final panel = find.byKey(const ValueKey<String>('search_results_panel'));
      expect(panel, findsOneWidget);
      // The field's own target, which the panel follows and whose width it
      // reports (the text editor inside holds a narrower one of its own).
      final fieldTarget = find
          .ancestor(of: bar, matching: find.byType(CompositedTransformTarget))
          .first;
      final hintBlock =
          find.byKey(const ValueKey<String>('search_results_offset_block'));
      expect(tester.getSize(panel).width, tester.getSize(fieldTarget).width,
          reason: 'a short hint must not shrink the panel');
      expect(tester.getSize(hintBlock), tester.getSize(panel));
      _expectTextAtLeast15(tester, panel);

      // Typing on opens the results: the family's floating sheet under the
      // flat field, square, with no hairline, standing on the 6/6 offset block.
      await tester.enterText(input, 'mu');
      await tester.pump(const Duration(milliseconds: 300));
      expect(panel, findsOneWidget);
      final panelShape = tester.widget<Material>(panel).shape;
      expect(panelShape, isA<RoundedRectangleBorder>());
      final square = panelShape! as RoundedRectangleBorder;
      expect(square.borderRadius, BorderRadius.zero);
      expect(square.side, BorderSide.none, reason: 'no hairline');
      final block =
          find.byKey(const ValueKey<String>('search_results_offset_block'));
      expect(block, findsOneWidget);
      final painter = tester
          .widget<CustomPaint>(
            find.descendant(
              of: block,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is CustomPaint &&
                    widget.painter is KubusOffsetBlockPainter,
              ),
            ),
          )
          .painter! as KubusOffsetBlockPainter;
      expect(painter.block, KubusProductPalette.offsetBlockLight);
      expect(painter.depth, KubusOffsetBlock.phoneDepth);
      expect(tester.getSize(block), tester.getSize(panel));

      // The clear control beside the field is square, in the muted role.
      final clear = find.ancestor(
        // Named as the group search's own.
        of: find.byTooltip(l10n.communityClearSearchTooltip),
        matching: find.byType(IconButton),
      );
      expect(clear, findsOneWidget);
      _expectSquareInk(tester, clear);
      expect((tester.widget<IconButton>(clear).icon as KubusIcon).color,
          roles.foregroundMuted);

      // Without focus, the search icon is the muted role, the same colour
      // the group field gives its icon.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 300));
      final searchIcon = tester.widget<KubusIcon>(
          find.descendant(of: bar, matching: find.byType(KubusIcon)).first);
      expect(searchIcon.color, roles.foregroundMuted);

      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pump(const Duration(milliseconds: 300));

      // Groups: the same field.
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      final groupField = tester.widget<TextField>(find.byType(TextField));
      expect(groupField.decoration!.hintText, l10n.communityGroupsSearchHint);
      final edge = groupField.decoration!.enabledBorder;
      expect(edge, isA<OutlineInputBorder>(),
          reason: 'not an underline: a rule inside content');
      expect((edge! as OutlineInputBorder).borderRadius, BorderRadius.zero);
      expect(edge.borderSide.width, style.borderWidth);
      expect(edge.borderSide.color, style.borderColor);
      expect(groupField.decoration!.filled, isFalse);
      expect(groupField.cursorColor, roles.focus,
          reason: 'the same cursor as the Feed search and the comment field');
      await _closeFeed(tester);
    });

    testWidgets(
        'on a wide phone Feed the one-letter hint keeps the panel at the '
        "field's width, the block at the panel's size", (tester) async {
      // At 820 px the field is wider than the hint line, so a panel that
      // shrank to its text would show here (at 390 px the hint wraps and
      // fills the field either way).
      final errors = await _pumpCommunity(
        tester,
        size: const Size(820, 1000),
        backend: _FakeBackend(const []),
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await tester.pump(const Duration(milliseconds: 300));
      final bar = find.descendant(
          of: find.byType(CommunityFeedHeader),
          matching: find.byType(KubusSearchBar));
      await tester.enterText(
          find.descendant(of: bar, matching: find.byType(TextField)), 'm');
      await tester.pump(const Duration(milliseconds: 300));
      final panel = find.byKey(const ValueKey<String>('search_results_panel'));
      expect(panel, findsOneWidget);
      final fieldTarget = find
          .ancestor(of: bar, matching: find.byType(CompositedTransformTarget))
          .first;
      final fieldWidth = tester.getSize(fieldTarget).width;
      expect(fieldWidth, greaterThan(500));
      expect(tester.getSize(panel).width, fieldWidth,
          reason: 'a short hint must not shrink the panel');
      final block =
          find.byKey(const ValueKey<String>('search_results_offset_block'));
      expect(tester.getSize(block), tester.getSize(panel));
      final painter = tester
          .widget<CustomPaint>(
            find.descendant(
              of: block,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is CustomPaint &&
                    widget.painter is KubusOffsetBlockPainter,
              ),
            ),
          )
          .painter! as KubusOffsetBlockPainter;
      expect(painter.depth, KubusOffsetBlock.phoneDepth);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'the Feed search results are flat rows: content headings with no '
        'rule, a square avatar, a square tile with no border, no text below '
        '15 px', (tester) async {
      final backend = _FakeBackend(const [])
        ..suggestions = <Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'profile',
            'label': 'Mura Kos',
            'id': 'wallet-mura',
            'walletAddress': 'wallet-mura',
          },
          <String, dynamic>{
            'type': 'artwork',
            'label': 'Mural by the river',
            'id': 'art-mural',
          },
        ];
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await tester.pump(const Duration(milliseconds: 300));
      final input = find.descendant(
          of: find.byType(CommunityFeedHeader),
          matching: find.byType(TextField));
      backend.holdSuggestions = Completer<void>();
      await tester.enterText(input, 'mu');
      final panel = find.byKey(const ValueKey<String>('search_results_panel'));
      // While it searches: the family's square tiles.
      final searching =
          find.descendant(of: panel, matching: find.byType(InlineLoading));
      await _letFeedLoadUntil(tester, () => searching.evaluate().isNotEmpty);
      _expectSquareLoading(tester, searching);
      backend.holdSuggestions!.complete();
      await _letFeedLoadUntil(
          tester,
          () => find
              .descendant(of: panel, matching: find.text('Mura Kos'))
              .evaluate()
              .isNotEmpty);
      expect(find.descendant(of: panel, matching: find.text('Mura Kos')),
          findsOneWidget);
      expect(
          find.descendant(of: panel, matching: find.text('Mural by the river')),
          findsOneWidget);

      // Headings are content type in sentence case, in the ink role; no
      // Space Mono caption, no upper case, no rule between the groups.
      final roles = KubusColorRoles.of(tester.element(panel));
      for (final label in <String>[
        l10n.communitySearchTypeArtworks,
        l10n.homeBoardPeople,
      ]) {
        final heading = find.descendant(of: panel, matching: find.text(label));
        expect(heading, findsOneWidget, reason: label);
        final style = tester.widget<Text>(heading).style!;
        expect(style.fontFamily, isNot(KubusTypography.structuralFamily));
        expect(style.fontFamily, KubusTypography.contentFamily);
        expect(style.color, roles.foreground);
      }
      expect(
          find.descendant(
              of: panel,
              matching: find.text(l10n.homeBoardPeople.toUpperCase())),
          findsNothing);
      for (final container in tester.widgetList<Container>(
          find.descendant(of: panel, matching: find.byType(Container)))) {
        final decoration = container.decoration;
        if (decoration is! BoxDecoration) continue;
        expect(decoration.border, isNull, reason: 'no rule or hairline');
        expect(decoration.borderRadius ?? BorderRadius.zero, BorderRadius.zero,
            reason: 'square');
      }

      // The profile's avatar is a square; the artwork's tile is a square
      // with no border.
      final leadings = find.descendant(
          of: panel, matching: find.byType(KubusSearchResultLeading));
      // The two served results, and any app screen whose name matches.
      expect(leadings, findsAtLeastNWidgets(2));
      final avatar = find.descendant(
          of: panel, matching: find.byType(KubusIdentityAvatar));
      expect(avatar, findsOneWidget);
      _expectSquareAvatar(tester, avatar);
      final artworkLeading = find.byWidgetPredicate((w) =>
          w is KubusSearchResultLeading &&
          w.result.kind == KubusSearchResultKind.artwork);
      final tile = tester.widget<Container>(find
          .descendant(of: artworkLeading, matching: find.byType(Container))
          .first);
      final tileDecoration = tile.decoration! as BoxDecoration;
      expect(tileDecoration.borderRadius, isNull);
      expect(tileDecoration.border, isNull);

      _expectTextAtLeast15(tester, panel);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'the Groups section is content type at 15 px or more in the colour '
        'roles, with its links in the active role', (tester) async {
      final backend = _FakeBackend(const [])
        ..groups = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'g-river',
            'name': 'River walkers',
            'description': 'We walk the river and look at the walls.',
            'isPublic': true,
            'ownerWallet': '',
            'memberCount': 4,
            'isMember': false,
            'isOwner': false,
            'latestPost': <String, dynamic>{
              'id': 'gp-1',
              'content': 'A new mural under the bridge.',
              'createdAt': DateTime.now()
                  .subtract(const Duration(hours: 3))
                  .toUtc()
                  .toIso8601String(),
            },
          },
        ];
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 1500),
        backend: backend,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _letFeedLoadUntil(
          tester, () => find.byType(CommunityGroupCard).evaluate().isNotEmpty);
      await _settleTabs(tester);
      expect(find.text(l10n.communityGroupsDirectoryTitle), findsNothing);
      expect(find.text(l10n.communityGroupsDirectoryDescription), findsNothing);

      // The group: every line at 15 px or more; the links in the active role.
      final card = find.byType(CommunityGroupCard);
      expect(card, findsOneWidget);
      for (final glyph in [KubusGlyph.add]) {
        expect(
          find.descendant(
            of: card,
            matching: find.byWidgetPredicate(
              (widget) => widget is KubusIcon && widget.glyph == glyph,
            ),
          ),
          findsOneWidget,
        );
      }
      final searchGlyph = find.descendant(
        of: find.byKey(
          const ValueKey<String>('community-group-search-field'),
        ),
        matching: find.byWidgetPredicate(
          (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.search,
        ),
      );
      expect(searchGlyph, findsOneWidget);
      expect(tester.widget<KubusIcon>(searchGlyph).size, 20);
      expect(find.descendant(of: card, matching: find.text('River walkers')),
          findsOneWidget);
      expect(find.text('${l10n.commonPublic} · ${l10n.commonMembersCount(4)}'),
          findsOneWidget);
      _expectTextAtLeast15(tester, card);
      expect(find.descendant(of: card, matching: find.byType(HomeLink)),
          findsOneWidget);
      expect(find.text(l10n.communityOpenGroupFeedButton), findsNothing);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    for (final width in <double>[390, 1440]) {
      testWidgets(
          'a guest Join on a group card asks for an account at $width px',
          (tester) async {
        final hub = _JoinCountingHub();
        addTearDown(hub.dispose);
        final backend = _FakeBackend(const [])
          ..groups = <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'guest-join',
              'name': 'River walkers',
              'description': 'Walk by the river together.',
              'isPublic': true,
              'memberCount': 4,
              'isMember': false,
              'isOwner': false,
            },
          ];
        await _pumpCommunity(
          tester,
          size: Size(width, 1500),
          backend: backend,
          hub: hub,
        );
        await _letFeedLoad(tester);
        final desktop = width >= 1200;
        final feed =
            find.byType(desktop ? DesktopCommunityScreen : CommunityScreen);
        final l10n = AppLocalizations.of(tester.element(feed))!;
        await tester.tap(find
            .text(
              desktop
                  ? l10n.desktopCommunityTabGroups
                  : l10n.communityGroupsTab,
            )
            .first);
        await tester.pump(const Duration(milliseconds: 400));
        await _letFeedLoadUntil(tester,
            () => find.byType(CommunityGroupCard).evaluate().isNotEmpty);
        await _settleTabs(tester);

        final card = find.byType(CommunityGroupCard);
        final join = find.descendant(
          of: card,
          matching: find.text(l10n.commonJoin),
        );
        expect(join.hitTestable(), findsOneWidget);
        await tester.tap(join);
        await _settleTabs(tester);
        expect(find.text('Not now'), findsOneWidget);
        expect(hub.joinCalls, 0);

        await tester.tap(find.text('Not now'));
        await _settleTabs(tester);
        expect(hub.joinCalls, 0);
        expect(backend.writes, isEmpty);
        await _closeFeed(tester);
      });
    }

    for (final width in <double>[390, 1440]) {
      testWidgets('a group card shows that a change is under way at $width px',
          (tester) async {
        final hub = _JoinCountingHub()..answer = Completer<void>();
        addTearDown(hub.dispose);
        await _pumpCommunity(
          tester,
          size: Size(width, 1500),
          backend: _FakeBackend(const [])
            ..groups = <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'slow-leave',
                'name': 'River walkers',
                'isPublic': true,
                'memberCount': 4,
                'isMember': true,
                'isOwner': false,
              },
            ],
          hub: hub,
        );
        await _letFeedLoad(tester);
        final desktop = width >= 1200;
        final l10n = AppLocalizations.of(tester.element(
            find.byType(desktop ? DesktopCommunityScreen : CommunityScreen)))!;
        await tester.tap(find
            .text(
              desktop
                  ? l10n.desktopCommunityTabGroups
                  : l10n.communityGroupsTab,
            )
            .first);
        await tester.pump(const Duration(milliseconds: 400));
        await _letFeedLoadUntil(tester,
            () => find.byType(CommunityGroupCard).evaluate().isNotEmpty);
        await _settleTabs(tester);

        final card = find.byType(CommunityGroupCard).first;
        final busy =
            find.descendant(of: card, matching: find.byType(InlineLoading));
        expect(busy, findsNothing);
        await tester.tap(
            find.descendant(of: card, matching: find.byType(HomeLink)).first);
        await tester.pump();
        expect(hub.joinCalls, 1);
        expect(busy, findsOneWidget);

        hub.answer!.complete();
        await _settleTabs(tester);
        expect(busy, findsNothing);
        await _closeFeed(tester);
      });
    }

    testWidgets(
        'Groups shows an actionable empty sentence between retry and the directory end',
        (tester) async {
      final backend = _FakeBackend(const [])..failGroups = true;
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 1500),
        backend: backend,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      final message = find.text(l10n.commonDidNotLoad);
      await _letFeedLoadUntil(tester, () => message.evaluate().isNotEmpty);
      await _settleTabs(tester);
      expect(message, findsOneWidget);
      final retry = find.text(l10n.commonRetry);
      expect(retry, findsOneWidget);
      expect(retry.hitTestable(), findsOneWidget);
      _expectTextAtLeast15(tester, message);

      expect(find.text(l10n.communityGroupsEmptyDescription), findsNothing);
      backend
        ..failGroups = false
        ..groups = [];
      await tester.tap(retry);
      await _letFeedLoadUntil(
          tester,
          () => find
              .text(l10n.communityGroupsEmptyDescription)
              .evaluate()
              .isNotEmpty);
      expect(message, findsNothing);
      expect(find.byType(EmptyStateCard), findsNothing);
      expect(find.byIcon(Icons.groups_outlined), findsNothing);
      expect(find.text(l10n.communityGroupsEmptyDescription), findsOneWidget);
      final emptySentence = find.text(l10n.communityGroupsEmptyDescription);
      expect(tester.widget<Text>(emptySentence).textAlign, isNull);
      final createGroup =
          find.byKey(const ValueKey<String>('community_groups_empty_action'));
      expect(createGroup.hitTestable(), findsOneWidget);
      expect(find.text(l10n.communityFabCreateGroup), findsOneWidget);

      backend.failGroups = true;
      final hub = tester
          .element(find.byType(CommunityScreen))
          .read<CommunityHubProvider>();
      unawaited(hub.loadGroups(refresh: true, loadMore: false));
      await _letFeedLoadUntil(tester, () => message.evaluate().isNotEmpty);

      // The server is back with a short (last) page: Retry loads it and the
      // directory ends with its line at 15 px in the muted role.
      backend
        ..failGroups = false
        ..groups = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'g-river',
            'name': 'River walkers',
            'description': 'We walk the river and look at the walls.',
            'isPublic': true,
            'ownerWallet': '',
            'memberCount': 4,
            'isMember': false,
            'isOwner': false,
          },
        ];
      await tester.tap(retry);
      final endLine = find.byKey(const ValueKey<String>('group_directory_end'));
      await _letFeedLoadUntil(tester, () => endLine.evaluate().isNotEmpty);
      await _settleTabs(tester);
      expect(message, findsNothing);
      expect(find.byType(CommunityGroupCard), findsOneWidget);
      expect(endLine, findsOneWidget);
      _expectTextAtLeast15(tester, endLine);
      final endText = tester.widget<Text>(endLine);
      expect(endText.style!.fontFamily, KubusTypography.contentFamily);
      expect(
          endText.style!.color,
          KubusColorRoles.of(tester.element(find.byType(CommunityScreen)))
              .foregroundMuted);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('a group search miss has a clear action on the left',
        (tester) async {
      final backend = _FakeBackend(const [])..groups = [];
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 1200),
        backend: backend,
      );
      await _letFeedLoad(tester);
      final screen = find.byType(CommunityScreen);
      final context = tester.element(screen);
      final hub = context.read<CommunityHubProvider>();
      final l10n = AppLocalizations.of(context)!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await _letFeedLoadUntil(tester, () => hub.groupsInitialized);
      await _settleTabs(tester);

      final field = find.byKey(
        const ValueKey<String>('community-group-search-field'),
      );
      await tester.enterText(field, 'unknown group');
      await tester.pump(const Duration(milliseconds: 400));
      await _letFeedLoadUntil(
        tester,
        () => hub.currentGroupSearchQuery == 'unknown group',
      );
      final sentence =
          l10n.communityGroupsEmptySearchDescription('unknown group');
      final text = find.text(sentence);
      expect(text, findsOneWidget);
      expect(tester.widget<Text>(text).textAlign, isNull);
      expect(find.byType(EmptyStateCard), findsNothing);
      expect(find.byIcon(Icons.groups_outlined), findsNothing);
      final clear = find.byKey(
        const ValueKey<String>('community_groups_empty_action'),
      );
      expect(clear.hitTestable(), findsOneWidget);
      await tester.tap(clear);
      await _letFeedLoadUntil(
          tester, () => hub.requestedGroupSearchQuery.isEmpty);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text(l10n.communityGroupsEmptyDescription), findsOneWidget);
      expect(find.text(l10n.communityFabCreateGroup), findsOneWidget);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'Groups load first under the same square tiles as the other sections',
        (tester) async {
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: _FakeBackend(const []),
        hub: _FirstLoadHub(),
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      final loading =
          find.byKey(const ValueKey<String>('feed_section_loading'));
      _expectSquareLoading(tester, loading);
      expect(tester.getSize(loading), const Size.square(40));
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    for (final brightness in Brightness.values) {
      testWidgets(
          'the Groups error banner and its Retry can be read: '
          '${brightness.name}', (tester) async {
        final errors = await _pumpCommunity(
          tester,
          size: const Size(390, 1500),
          brightness: brightness,
          backend: _FakeBackend(const [])..failGroups = true,
        );
        await _letFeedLoad(tester);
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        await tester.tap(find.text(l10n.communityGroupsTab));
        await tester.pump(const Duration(milliseconds: 400));
        final message = find.text(l10n.commonDidNotLoad);
        await _letFeedLoadUntil(tester, () => message.evaluate().isNotEmpty);
        await _settleTabs(tester);
        expect(message, findsOneWidget);
        expect(find.text(l10n.commonRetry), findsOneWidget);
        expect(find.text(l10n.commonRetry).hitTestable(), findsOneWidget);
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    testWidgets(
        'the next page of groups loads under square tiles in the active role, '
        'and its heads stand over the 17/600 names', (tester) async {
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 1500),
        backend: _FakeBackend(const []),
        hub: _PagingHub(),
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      _expectSquareLoading(
          tester, find.byKey(const ValueKey<String>('group_paging_loading')));
      for (final (head, size, weight) in <(String, double, FontWeight)>[
        (l10n.communityGroupsDiscoverSectionTitle, 21, FontWeight.w800),
        ('River walkers', 17, FontWeight.w600),
      ]) {
        final style = tester.widget<Text>(find.text(head)).style!;
        expect(style.fontFamily, KubusTypography.contentFamily, reason: head);
        expect(style.fontSize, size, reason: head);
        expect(style.fontWeight, weight, reason: head);
      }
      // 34 px from the search field to the first head (contract 4.3).
      expect(
          tester
                  .getTopLeft(
                      find.text(l10n.communityGroupsDiscoverSectionTitle))
                  .dy -
              tester.getBottomLeft(find.byType(TextField)).dy,
          34);
      final semantics = tester.ensureSemantics();
      await tester.pump();
      for (final head in <String>[
        l10n.communityGroupsDiscoverSectionTitle,
      ]) {
        expect(spokenNode(tester, head).flagsCollection.isHeader, isTrue,
            reason: head);
      }
      semantics.dispose();
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('desktop directory has an explicit page two action',
        (tester) async {
      final hub = CommunityHubProvider();
      addTearDown(hub.dispose);
      final backend = _FakeBackend(const [])
        ..groups = List.generate(
          20,
          (index) => <String, dynamic>{
            'id': 'desktop-group-$index',
            'name': 'Studio $index',
            'isPublic': true,
            'memberCount': index,
          },
        );
      await _pumpCommunity(
        tester,
        size: const Size(1440, 1300),
        backend: backend,
        hub: hub,
      );
      await _letFeedLoad(tester);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      await tester.tap(find.text(l10n.desktopCommunityTabGroups).first);
      await _settleTabs(tester);
      await _letFeedLoad(tester);

      final loadMore = find.text(l10n.savedItemsLoadMoreButton);
      final list = find
          .descendant(
            of: find
                .ancestor(
                  of: find.byKey(const Key('desktop-group-search')),
                  matching: find.byType(ListView),
                )
                .first,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(loadMore, 900, scrollable: list);
      expect(loadMore.hitTestable(), findsOneWidget);
      await tester.tap(loadMore);
      await _letFeedLoadUntil(tester, () => backend.groupPages.contains(':2'));
      expect(backend.groupPages.map((page) => page.split(':').last),
          contains('2'));
      await _closeFeed(tester);
    });

    testWidgets(
        'the group search, while it holds a query, clears it with a square '
        'control', (tester) async {
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: _FakeBackend(const []),
        hub: _SearchingHub('mural'),
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      final clear = find.ancestor(
        of: find.byTooltip(l10n.communityClearSearchTooltip),
        matching: find.byType(IconButton),
      );
      expect(clear, findsOneWidget);
      _expectSquareInk(tester, clear);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('r20 1 wallet flags reload the lazy Discover cards',
        (tester) async {
      AccountIdentity.setAccountKey('');
      final profile = ProfileProvider();
      addTearDown(profile.dispose);
      final backend = _FakeBackend([
        for (var i = 1; i <= 24; i++)
          {..._photoPost(id: 'post-$i'), 'content': 'Row $i', 'imageUrl': null}
      ])
        ..target = 'post-24';
      addTearDown(AccountSessionFixture.end);
      await _pumpCommunity(tester,
          size: const Size(390, 900), backend: backend, profile: profile);
      await _letFeedLoad(tester);
      final cards = find.byType(CommunityPostCard);
      expect(find.text('Row 24'), findsNothing);
      BackendApiService().setAuthTokenForTesting(_sessionToken());
      final replacement = backend.hold = Completer<void>();
      backend.likedViewer = true;
      AccountIdentity.setAccountKey('viewer');
      profile.setCurrentUser(
        _owner().copyWith(userId: BackendApiService().authAccountKey),
      );
      expect(profile.isSignedIn, isTrue);
      await tester.pump();
      await _settleTabs(tester);
      expect(find.byType(CommunityPostCard), findsNothing);
      replacement.complete();
      await _letFeedLoad(tester);
      for (var i = 0; i < 45 && find.text('Row 24').evaluate().isEmpty; i++) {
        await tester.dragFrom(const Offset(170, 710), const Offset(0, -420));
        await tester.pump(const Duration(milliseconds: 400));
      }
      await _letFeedLoad(tester);
      final last = tester
          .widgetList<CommunityPostCard>(cards)
          .firstWhere((c) => c.post.id == 'post-24');
      expect((last.post.isLiked, last.post.isBookmarked), (true, true));
      expect(backend.authenticatedDiscover, [false]);
      expect(
          backend.postRequests
              .where((request) => request.contains('followingOnly=true')),
          hasLength(1));
      await _closeFeed(tester);
    });

    testWidgets('r18 4 a mounted desktop tag drops a late answer from A',
        (tester) async {
      final backend = _FakeBackend([_photoPost()]);
      AccountIdentity.setAccountKey('first');
      await _pumpCommunity(tester,
          size: const Size(1440, 1600), backend: backend);
      await _letFeedLoad(tester);
      final card = tester
          .widget<CommunityPostCard>(find.byType(CommunityPostCard).first);
      backend.posts = [
        {..._photoPost(id: 'tag-a'), 'content': 'Tag A'}
      ];
      final gate = backend.hold = Completer<void>();
      card.onTagTap!('mural');
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      Iterable<String> tagReads() =>
          backend.postRequests.where((q) => q.contains('tag=mural'));
      expect(tagReads(), hasLength(1));
      backend.hold = null;
      backend.posts = [
        {..._photoPost(id: 'tag-b'), 'content': 'Tag B'}
      ];
      AccountIdentity.setAccountKey('second');
      AccountIdentity.notifyListenersChanged();
      await _letFeedLoad(tester);
      gate.complete();
      await _letFeedLoad(tester);
      expect(tagReads(), hasLength(2));
      final pane = find.byKey(const ValueKey('tag-pane-mural'));
      final tagCard =
          find.descendant(of: pane, matching: find.byType(CommunityPostCard));
      expect(tester.widget<CommunityPostCard>(tagCard).post.id, 'tag-b');
      await _closeFeed(tester);
    });

    testWidgets('r18 8 unseen Art detail requests its flags once',
        (tester) async {
      final backend = _FakeBackend(const [])..target = 'art-new';
      final discovery = await _discoveryOf([
        CommunityPost(
            id: 'art-new',
            authorName: 'Ana',
            content: 'New artwork',
            timestamp: DateTime.now())
      ], repeatSources: true);
      addTearDown(AccountSessionFixture.end);
      await _pumpCommunity(
        tester,
        size: const Size(390, 1800),
        backend: backend,
        discovery: discovery,
        signedIn: _owner(),
      );
      await _letFeedLoad(tester);
      final context = tester.element(find.byType(CommunityScreen));
      context.read<CommunityInteractionsProvider>();
      final l10n = AppLocalizations.of(context)!;
      await tester.tap(find.text(l10n.communityArtTab));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      backend.stateReads = 0;
      await tester.tap(find.text(l10n.communityViewPostButton).first);
      await _settleTabs(tester);
      expect(find.byType(PostDetailScreen), findsOneWidget);
      await _letFeedLoadUntil(tester, () => backend.stateReads == 1);
      await _letFeedLoad(tester);
      expect(find.byType(CommunityPostCard), findsWidgets);
      expect(backend.stateReads, 1);
      await _closeFeed(tester);
    });

    for (final scenario in [
      '3 group like',
      '3 timeline save',
      '4 settled',
      '4 late',
      '5 private'
    ]) {
      testWidgets(
          scenario.startsWith('3')
              ? 'r20 1 wallet flag changes clear the feed before reload $scenario'
              : 'r18 $scenario', (tester) async {
        final collab = CollabProvider();
        final chat = _SilentChat();
        final profile = ProfileProvider();
        final hub = CommunityHubProvider();
        final wallet = _LinkWallet();
        final backend = _FakeBackend([_photoPost()])
          ..groups = [
            {
              'id': 'g',
              'name': 'River',
              'isPublic': scenario != '5 private',
              'isMember': true
            }
          ];
        final group = scenario == '5 private' || scenario == '3 group like';
        final gate = Completer<void>();
        if (scenario.startsWith('4')) {
          backend.posts = [
            {
              ..._photoPost(id: 'only-a'),
              'content': 'Chosen for A',
              'authorId': 'artist-a'
            }
          ];
          if (scenario == '4 late') backend.hold = gate;
        }
        try {
          await _pumpCommunity(tester,
              size: const Size(390, 1800),
              backend: backend,
              wallet: wallet,
              hub: hub,
              signedIn: _owner(),
              profile: profile,
              collab: collab,
              chat: chat,
              wrap: group
                  ? (_) => GroupFeedScreen(
                      group: CommunityGroupSummary(
                          id: 'g',
                          name: 'River',
                          isPublic: scenario != '5 private',
                          ownerWallet: '',
                          memberCount: 1,
                          isMember: true,
                          isOwner: false))
                  : null);
          await _letFeedLoad(tester);
          final ctx = tester
              .element(find.byType(group ? GroupFeedScreen : CommunityScreen));
          hub.bindWalletProvider(wallet);
          ctx.read<CommunityInteractionsProvider>().bindWalletProvider(wallet);
          final cards = find.byType(CommunityPostCard);
          CommunityPostCard card() =>
              tester.widget<CommunityPostCard>(cards.first);
          if (scenario.startsWith('3')) {
            expect(card().post.id, 'post-1');
            backend.hold = gate;
            backend.likedViewer = true;
            backend.target = 'post-1';
            wallet.link();
            await tester.pump();
            expect(find.byType(CommunityPostCard), findsNothing);
            gate.complete();
            await _letFeedLoad(tester);
            expect(card().post.isLiked, isTrue);
            expect(card().post.isBookmarked, isTrue);
            expect(backend.stateReads, greaterThan(0));
          } else {
            if (group) {
              expect(backend.groupPostReads, 1);
              backend.groups = [];
              backend.holdGroups = gate;
            } else {
              expect(
                  backend.postRequests.single, contains('followingOnly=true'));
              if (scenario == '4 settled') {
                expect(find.text('Chosen for A'), findsOneWidget);
              }
              backend.hold = null;
              backend.posts = [
                {
                  ..._photoPost(id: 'only-b'),
                  'content': 'Chosen for B',
                  'authorId': 'artist-b'
                }
              ];
            }
            AccountSessionFixture.start(
                accountId: 'user-owner-2', wallet: 'owner-wallet-2');
            AccountIdentity.notifyListenersChanged();
            profile.setCurrentUser(_owner(suffix: '2'));
            wallet.link();
            await _letFeedLoad(tester);
            final held = backend.groupPostReads;
            gate.complete();
            await _letFeedLoad(tester);
            if (group) {
              expect([held, backend.groupPostReads], [1, 1]);
              expect(hub.groupPosts('g'), isEmpty);
              backend.groups = [
                {
                  'id': 'g',
                  'name': 'River',
                  'isPublic': false,
                  'isMember': true
                }
              ];
              backend.posts = [_photoPost(id: 'fresh-for-b')];
              unawaited(hub.loadGroups(loadMore: false, refresh: true));
              await _letFeedLoad(tester);
              expect(backend.groupPostReads, 2);
              expect(hub.groupPosts('g').single.id, 'fresh-for-b');
            } else {
              expect(find.text('Chosen for A'), findsNothing);
              expect(find.text('Chosen for B'), findsOneWidget);
              expect(
                  backend.postRequests
                      .where((q) => q.contains('followingOnly=true')),
                  hasLength(2));
            }
          }
        } finally {
          if (!gate.isCompleted) gate.complete();
          collab.stopInvitePolling();
          await _closeFeed(tester);
          SocketService().disconnect();
          await tester.pump(const Duration(seconds: 1));
          chat.dispose();
          collab.dispose();
          hub.dispose();
          wallet.dispose();
        }
      });
    }

    testWidgets(
        'r20 1 desktop Art clears and reloads the open thread on each account change',
        (tester) async {
      final discovery = await _discoveryOf([
        CommunityPost(
            id: 'art-one',
            authorName: 'Ana',
            content: 'Art post',
            timestamp: DateTime.now())
      ], repeatSources: true);
      final api = _SlowThread()..afterSwitch = Completer<List<Comment>>();
      api.first.complete([api.row(1)]);
      final comments = CommunityCommentsProvider(api: api);
      addTearDown(comments.dispose);
      await _pumpCommunity(tester,
          size: const Size(1440, 1800),
          comments: comments,
          discovery: discovery,
          backend: _FakeBackend([_photoPost(id: 'art-one')]));
      await _letFeedLoad(tester);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      await tester.tap(find.text(l10n.desktopCommunityTabArt).first);
      await _settleTabs(tester);
      final card = tester
          .widget<CommunityPostCard>(find.byType(CommunityPostCard).first);
      card.onOpenComments!();
      await _letFeedLoad(tester);
      expect(find.text('row 1'), findsOneWidget);
      AccountIdentity.setAccountKey('first');
      await _letFeedLoad(tester);
      expect(find.text('row 1'), findsNothing);
      expect(api.reads, 2);
      expect(comments.commentsForPost('art-one'), isEmpty);
      api.refresh.complete([api.row(2)]);
      await _letFeedLoad(tester);
      expect(find.text('row 2'), findsOneWidget);
      AccountIdentity.setAccountKey('second');
      AccountIdentity.notifyListenersChanged();
      await _letFeedLoadUntil(tester, () => api.reads == 3);
      expect(api.reads, 3);
      expect(find.text('row 2'), findsNothing);
      api.afterSwitch!.complete([api.row(2)]);
      await _letFeedLoad(tester);
      expect(find.text('row 2'), findsOneWidget);
      await _closeFeed(tester);
      expect((discovery as RepeatArtSources).reads, 3);
    });

    testWidgets(
        'r20 1 mounted group clears posts and reloads on account changes',
        (tester) async {
      AccountIdentity.setAccountKey('');
      AccountIdentity.notifyListenersChanged();
      AccountIdentity.setAccountKey('first');
      final backend = _FakeBackend([_photoPost()])
        ..groups = [
          {'id': 'g', 'name': 'River', 'isPublic': true}
        ];
      final hub = CommunityHubProvider();
      addTearDown(hub.dispose);
      await _pumpCommunity(tester,
          size: const Size(390, 1900),
          backend: backend,
          hub: hub,
          wrap: (_) => const GroupFeedScreen(
              group: CommunityGroupSummary(
                  id: 'g',
                  name: 'River',
                  isPublic: true,
                  ownerWallet: '',
                  memberCount: 1,
                  isMember: false,
                  isOwner: false)));
      await _letFeedLoad(tester);
      expect(hub.groupPosts('g').single.id, 'post-1');
      final gate = backend.holdGroupPosts = Completer<void>();
      AccountIdentity.setAccountKey('second');
      AccountIdentity.notifyListenersChanged();
      await tester.pump();
      expect(hub.groupPosts('g'), isEmpty);
      expect(hub.groupPostsLoading('g'), isTrue);
      expect(find.byType(CommunityPostCard), findsNothing);
      backend.failGroups = true;
      gate.complete();
      await _letFeedLoad(tester);
      expect(hub.groupPosts('g'), isEmpty);
      expect(hub.groupPostsError('g'), isNotNull);
      expect(backend.groupPostReads, 2);
      backend.failGroups = false;
      backend.holdGroupPosts = null;
      AccountIdentity.setAccountKey('third');
      AccountIdentity.notifyListenersChanged();
      await _letFeedLoad(tester);
      expect(backend.groupPostReads, 3);
      expect(hub.groupPosts('g'), hasLength(1));
      expect(hub.groupPosts('g').single.id, 'post-1');
      await _closeFeed(tester);
    });

    testWidgets(
        'r20 1 sign-in and sign-out clear visible cards and retry after failure',
        (tester) async {
      AccountIdentity.setAccountKey('');
      final backend = _FakeBackend([_photoPost()]);
      addTearDown(AccountSessionFixture.end);
      await _pumpCommunity(tester,
          size: const Size(390, 1600), backend: backend);
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      final card = find.byType(CommunityPostCard).first;
      final guest = tester.widget<CommunityPostCard>(card).post;
      BackendApiService().setAuthTokenForTesting(_sessionToken());
      backend.likedViewer = true;
      final hold = backend.hold = Completer<void>();
      AccountIdentity.setAccountKey('viewer');
      await tester.pump();
      expect(find.byType(CommunityPostCard), findsNothing);
      expect(guest.isLiked, isFalse);
      hold.complete();
      await _letFeedLoad(tester);
      final post = tester
          .widget<CommunityPostCard>(find.byType(CommunityPostCard).first)
          .post;
      expect(post, isNot(same(guest)));
      expect(post.isLiked, isTrue);
      expect(post.isBookmarked, isTrue);
      expect(backend.stateReads, greaterThan(0));

      final failedReplacement = backend.hold = Completer<void>();
      backend.likedViewer = false;
      backend.failPosts = true;
      AccountIdentity.setAccountKey('');
      AccountIdentity.notifyListenersChanged();
      await tester.pump();
      expect(find.byType(CommunityPostCard), findsNothing);
      failedReplacement.complete();
      await _letFeedLoad(tester);
      expect(find.byType(CommunityPostCard), findsNothing);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      expect(find.text(l10n.communityDiscoverEmptyTitle), findsNothing);
      backend.failPosts = false;
      final refresh = find.byType(RefreshIndicator).first;
      unawaited(tester.widget<RefreshIndicator>(refresh).onRefresh());
      await _letFeedLoad(tester);
      final retried = tester
          .widget<CommunityPostCard>(find.byType(CommunityPostCard).first)
          .post;
      expect(retried.isLiked, isFalse);
      expect(retried.isBookmarked, isFalse);
      await _closeFeed(tester);
    });

    testWidgets(
        'restoration inside a timeline refresh applies its first answer once',
        (tester) async {
      final backend = _FakeBackend([_photoPost()])..likedViewer = true;
      await _pumpCommunity(tester,
          size: const Size(390, 1600), backend: backend);
      await _letFeedLoad(tester);
      final card = find.byType(CommunityPostCard).first;
      final requests = backend.postRequests.length;
      final store = _RestoreStore();
      final service = BackendApiService()
        ..setAuthTokenForTesting(null)
        ..resetCredentialStoreForTesting(store: store);
      addTearDown(() {
        service.setAuthTokenForTesting(null);
        service.resetCredentialStoreForTesting();
      });
      final refresh =
          find.ancestor(of: card, matching: find.byType(RefreshIndicator));
      unawaited(tester.widget<RefreshIndicator>(refresh.first).onRefresh());
      await tester.pump();
      expect(store.entered, isTrue);
      store.token.complete(_sessionToken());
      await _letFeedLoad(tester);
      expect(backend.stateReads, 1);
      expect(backend.postRequests, hasLength(requests + 1));
      expect(tester.widget<CommunityPostCard>(card).post.isLiked, isTrue);
      await _closeFeed(tester);
    });

    testWidgets(
        'restoration inside the first directory request sends one authenticated GET',
        (tester) async {
      final backend = _FakeBackend(const [])
        ..groups = [
          {'id': 'g', 'name': 'River', 'isPublic': true}
        ];
      final hub = CommunityHubProvider();
      addTearDown(hub.dispose);
      await _pumpCommunity(tester,
          size: const Size(390, 1500), backend: backend, hub: hub);
      await _letFeedLoad(tester);
      final store = _RestoreStore();
      final service = BackendApiService()
        ..setAuthTokenForTesting(null)
        ..resetCredentialStoreForTesting(store: store);
      addTearDown(() {
        service.setAuthTokenForTesting(null);
        service.resetCredentialStoreForTesting();
      });
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump(const Duration(milliseconds: 100));
      expect(store.entered, isTrue);
      expect(backend.groupPages, isEmpty);
      store.token.complete(_sessionToken());
      await _letFeedLoad(tester);
      await _settleTabs(tester);
      expect(backend.groupPages, hasLength(1));
      expect(backend.authenticatedGroups, 1);
      expect(hub.groups.single.name, 'River');
      await _closeFeed(tester);
    });

    for (final desktop in [false, true]) {
      for (final scenario in [
        'dismissed',
        'switched',
        'confirmed',
        if (!desktop) 'under dialog',
        if (desktop) ...['return during', 'return after', 'covered reset'],
      ]) {
        testWidgets(
            '$scenario create form cannot pop the next route desktop=$desktop',
            (tester) async {
          AccountIdentity.setAccountKey('first');
          final gate = Completer<void>();
          final backend = _FakeBackend(const [])
            ..groups = []
            ..creation = gate;
          final chat = _SilentChat();
          final collab = CollabProvider();
          try {
            await _pumpCommunity(tester,
                size: Size(desktop ? 1440 : 390, 1600),
                signedIn: _owner(),
                backend: backend,
                chat: chat,
                collab: collab);
            await _letFeedLoad(tester);
            final context = tester.element(find
                .byType(desktop ? DesktopCommunityScreen : CommunityScreen));
            final l10n = AppLocalizations.of(context)!;
            final rootNavigator = Navigator.of(context, rootNavigator: true);
            final groupHub = context.read<CommunityHubProvider>();
            await tester.tap(find
                .text(desktop
                    ? l10n.desktopCommunityTabGroups
                    : l10n.communityGroupsTab)
                .first);
            await _settleTabs(tester);
            await _letFeedLoad(tester);
            if (desktop) {
              await tester.tap(find.text(l10n.commonCreate).first);
            } else {
              await tester.tap(find.byTooltip(l10n.communityFabNewPost));
              await _settleTabs(tester);
              await tester.tap(find.byKey(ValueKey<String>(
                  'feed_add_${l10n.communityFabCreateGroup}')));
            }
            await _settleTabs(tester);
            await _letFeedLoad(tester);
            expect(find.byType(CommunityGroupForm), findsOneWidget);
            final name = find.byKey(const ValueKey('community_group_name'));
            if (desktop) {
              expect(context.mounted, isFalse,
                  reason: 'the editor replaced the shell content');
              expect(find.text(l10n.communityGroupNext), findsOneWidget);
            }
            final cover =
                scenario.startsWith('return') || scenario == 'covered reset';
            final private = scenario == 'confirmed' || cover;
            if (private) {
              await tester.tap(find.descendant(
                  of: find.byType(CommunityGroupForm),
                  matching: find.byType(KubusCheckSquare)));
              await tester.pump();
              expect(find.text(l10n.communityCreateGroupPrivateHint),
                  findsWidgets);
            }
            await tester.enterText(name, 'New river');
            await tester.pump();
            final create = find.text(l10n.communityCreateGroupButton).last;
            await tester.ensureVisible(create);
            await tester.pump();
            await tester.tap(create);
            await tester.tap(create);
            await _letFeedLoad(tester);
            expect(backend.writes.where((s) => s == 'POST /api/groups'),
                hasLength(1));
            expect(backend.createdPublic, !private);
            if (scenario == 'under dialog') {
              await tester.binding.handlePopRoute();
              await _settleTabs(tester);
              expect(name, findsOneWidget);
              unawaited(showDialog<void>(
                context: tester.element(name),
                builder: (_) =>
                    const AlertDialog(content: Text('Covering dialog')),
              ));
              await _settleTabs(tester);
              gate.complete();
              await _letFeedLoad(tester);
              await _settleTabs(tester);
              expect(find.text('Covering dialog'), findsOneWidget);
              expect(groupHub.groups.any((g) => g.name == 'New river'), isTrue);
              expect(find.byType(GroupFeedScreen), findsNothing);
              Navigator.of(tester.element(find.text('Covering dialog'))).pop();
              await _settleTabs(tester);
              await _letFeedLoad(tester);
              await _settleTabs(tester);
              expect(find.byType(GroupFeedScreen), findsOneWidget);
              expect(find.byType(CommunityGroupForm), findsNothing);
              expect(backend.writes.where((s) => s == 'POST /api/groups'),
                  hasLength(1));
              return;
            }
            if (cover) {
              final shell = DesktopShellScope.of(tester.element(name))!;
              shell.pushScreen(const Scaffold(body: Text('Covering page')));
              await _settleTabs(tester);
              expect(name, findsNothing);
              if (scenario == 'covered reset') {
                AccountIdentity.setAccountKey('second');
                AccountIdentity.notifyListenersChanged();
              }
              if (scenario != 'return during') {
                gate.complete();
                await _letFeedLoad(tester);
              }
              if (scenario == 'covered reset') {
                expect(find.text('Covering page'), findsNothing,
                    reason: 'another person finds none of the pages before');
              } else {
                expect(find.text('Covering page'), findsOneWidget);
                shell.popScreen();
              }
              await _settleTabs(tester);
              if (scenario == 'return during') {
                final restored = tester.widget<CommunityGroupForm>(
                    find.byType(CommunityGroupForm));
                expect(restored.name.text, 'New river');
                expect(restored.isPublic, isFalse);
                expect(restored.creating, isTrue);
                gate.complete();
              }
              await _letFeedLoad(tester);
              await _settleTabs(tester);
              expect(find.byType(GroupFeedScreen),
                  scenario == 'covered reset' ? findsNothing : findsOneWidget);
              expect(backend.writes.where((s) => s == 'POST /api/groups'),
                  hasLength(1));
            } else if (scenario == 'confirmed') {
              final directory = backend.holdGroups = Completer<void>();
              final hub = groupHub;
              unawaited(hub.loadGroups(loadMore: false, search: 'river'));
              await _letFeedLoad(tester);
              gate.complete();
              await _letFeedLoad(tester);
              await _settleTabs(tester);
              expect(name, findsNothing);
              expect(hub.groupsLoading, isTrue);
              directory.complete();
            } else if (scenario == 'switched') {
              AccountIdentity.setAccountKey('second');
              AccountIdentity.notifyListenersChanged();
            } else {
              Navigator.of(tester.element(name)).pop();
            }
            await _settleTabs(tester);
            expect(name, findsNothing);
            unawaited(showDialog<void>(
                context: rootNavigator.overlay!.context,
                builder: (_) =>
                    const AlertDialog(content: Text('Next route'))));
            await _settleTabs(tester);
            if (!gate.isCompleted) gate.complete();
            await _letFeedLoad(tester);
            await _settleTabs(tester);
            expect(find.text('Next route'), findsOneWidget);
          } finally {
            if (!gate.isCompleted) gate.complete();
            collab.stopInvitePolling();
            await _closeFeed(tester);
            SocketService().disconnect();
            await tester.pump(const Duration(seconds: 1));
            chat.dispose();
            collab.dispose();
          }
        });
      }
    }

    for (final desktop in [false, true]) {
      testWidgets(
          'r20 1 active Groups clears rows and reloads once on sign-in desktop=$desktop',
          (tester) async {
        final hub = CommunityHubProvider();
        addTearDown(hub.dispose);
        final backend = _FakeBackend(const [])
          ..groups = [
            {'id': 'g', 'name': 'River', 'isPublic': true}
          ];
        await _pumpCommunity(tester,
            size: Size(desktop ? 1440 : 390, 1500), backend: backend, hub: hub);
        await _letFeedLoad(tester);
        final l10n = AppLocalizations.of(tester.element(
            find.byType(desktop ? DesktopCommunityScreen : CommunityScreen)))!;
        await tester.tap(find
            .text(desktop
                ? l10n.desktopCommunityTabGroups
                : l10n.communityGroupsTab)
            .first);
        await _settleTabs(tester);
        await _letFeedLoad(tester);
        expect(find.byType(CommunityGroupCard), findsOneWidget);
        final before = backend.groupPages.length;
        final gate = backend.holdGroups = Completer<void>();
        AccountIdentity.setAccountKey('signed-in');
        await tester.pump();
        expect(hub.groups, isEmpty);
        expect(hub.groupsLoading, isTrue);
        expect(find.byType(CommunityGroupCard), findsNothing);
        gate.complete();
        await _letFeedLoad(tester);
        expect(hub.groupsLoading, isFalse);
        expect(backend.groupPages.length, before + 1);
        expect(hub.currentGroupSearchQuery, isEmpty);
        expect(find.byType(CommunityGroupCard), findsOneWidget);
        await _closeFeed(tester);
      });
    }

    testWidgets('the number of groups on Home opens Community at its groups',
        (tester) async {
      final hub = CommunityHubProvider();
      final backend = _FakeBackend(const [])
        ..groups = [
          {'id': 'g', 'name': 'River walkers', 'isPublic': true}
        ];
      for (final asked in [true, false]) {
        if (asked) hub.requestGroupsTab();
        await _pumpCommunity(
          tester,
          size: const Size(1440, 1500),
          backend: backend,
          hub: hub,
          desktopShell: true,
        );
        await _letFeedLoad(tester);
        // Once: the next visit opens where Community always opens.
        expect(find.byType(CommunityGroupCard),
            asked ? findsWidgets : findsNothing,
            reason: 'asked $asked');
        await _closeFeed(tester);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets(
      'opening a desktop group pushes one shell detail and delegates Back',
      (tester) async {
        // The routed Feed is in its desktop shell: the group must open inside
        // it, not as a route over it.
        final backend = _FakeBackend(const [])
          ..groups = [
            {'id': 'g', 'name': 'River walkers', 'isPublic': true}
          ];
        await _pumpCommunity(
          tester,
          size: const Size(1440, 1500),
          backend: backend,
          desktopShell: true,
        );
        await _letFeedLoad(tester);
        final l10n = AppLocalizations.of(
            tester.element(find.byType(DesktopCommunityScreen)))!;
        await tester.tap(find.text(l10n.desktopCommunityTabGroups).first);
        await _settleTabs(tester);
        await _letFeedLoad(tester);

        final open = find.descendant(
          of: find.byType(CommunityGroupCard),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is KubusPressable &&
                widget.label.startsWith('River walkers,'),
          ),
        );
        await tester.tap(open);
        await _settleTabs(tester);

        final detail = tester.widget<DesktopSubScreen>(
            find.byType(DesktopSubScreen, skipOffstage: false));
        expect(detail.title, 'River walkers');
        expect(detail.child, isA<GroupFeedScreen>());
        expect((detail.child as GroupFeedScreen).embedded, isTrue);
        expect(find.byType(GroupFeedScreen), findsOneWidget);
        // A person opened from the group stands over it; Back returns to the
        // very same group page, not to one built again.
        final groupPage = tester.element(find.byType(GroupFeedScreen));
        DesktopShellScope.of(groupPage)!.pushScreen(
          const desktop_profile.UserProfileScreen(userId: 'someone-else'),
        );
        await _settleTabs(tester);
        expect(find.byType(desktop_profile.UserProfileScreen), findsOneWidget);
        expect(find.byType(GroupFeedScreen), findsNothing);
        await tester.tap(find.byKey(const Key('page_back')));
        await _settleTabs(tester);
        expect(find.byType(desktop_profile.UserProfileScreen), findsNothing);
        expect(tester.element(find.byType(GroupFeedScreen)), same(groupPage));
        // One Back on the whole page, and it returns to the directory.
        final back = find.byWidgetPredicate((widget) =>
            widget is KubusBackSquare ||
            widget is IconButton && widget.tooltip == l10n.commonBack);
        expect(back, findsOneWidget);
        await tester.tap(back);
        await _settleTabs(tester);
        expect(find.byType(GroupFeedScreen), findsNothing);
        expect(
            find.byType(DesktopSubScreen, skipOffstage: false), findsNothing);
        expect(find.byType(DesktopCommunityScreen), findsOneWidget);
        expect(
          find.byType(CommunityGroupCard),
          findsOneWidget,
          reason: 'Back keeps the Groups section selected',
        );
        await _closeFeed(tester);
      },
    );

    testWidgets(
        'desktop author profile Back returns to the same section and open post',
        (tester) async {
      final posts = [
        for (var index = 0; index < 8; index++)
          <String, dynamic>{
            ..._photoPost(id: 'profile-post-$index'),
            'content': 'Profile post $index',
          },
      ];
      await _pumpCommunity(
        tester,
        size: const Size(1440, 1000),
        backend: _FakeBackend(posts),
        desktopShell: true,
      );
      await _letFeedLoad(tester);

      final communityElement = tester.element(
        find.byType(DesktopCommunityScreen),
      );
      final tabIndex = tester
          .widget<CommunityFeedSections>(find.byType(CommunityFeedSections))
          .selectedIndex;
      final lastPost = find.text('Profile post 7');
      // The list builds lazily: take it from a post that stands, and hold that
      // element, since the first post is gone once the list has moved.
      final feedList = tester.element(find
          .ancestor(
              of: find.text('Profile post 0'),
              matching: find.byType(Scrollable))
          .first);
      final feedScrollable = find.byElementPredicate(
          (element) => identical(element, feedList),
          skipOffstage: false);
      await tester.scrollUntilVisible(
        lastPost,
        280,
        scrollable: feedScrollable,
        maxScrolls: 20,
      );
      await tester.pump();
      final feedScrollableElement = tester.element(feedScrollable);
      final feedScrollableState = tester.state<ScrollableState>(
        feedScrollable,
      );
      final scrollOffset = feedScrollableState.position.pixels;

      await tester.tap(lastPost);
      await _settleTabs(tester);
      final postDetailFinder = find.byType(PostDetailScreen);
      expect(postDetailFinder, findsOneWidget);
      final postDetailElement = tester.element(postDetailFinder);
      await tester.tap(
        find
            .descendant(
              of: postDetailFinder,
              matching: find.text('Ana Umetnica'),
            )
            .first,
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(desktop_profile.UserProfileScreen), findsOneWidget);
      expect(feedScrollableElement.mounted, isTrue);
      expect(postDetailElement.mounted, isTrue);
      await tester.tap(find.byKey(const Key('page_back')));
      await _settleTabs(tester);

      expect(find.byType(desktop_profile.UserProfileScreen), findsNothing);
      expect(
        tester.element(find.byType(DesktopCommunityScreen)),
        same(communityElement),
      );
      expect(
        tester.element(find.byType(PostDetailScreen)),
        same(postDetailElement),
      );
      expect(tester.element(feedScrollable), same(feedScrollableElement));
      expect(
        tester.state<ScrollableState>(feedScrollable),
        same(feedScrollableState),
      );
      expect(feedScrollableState.position.pixels, scrollOffset);
      expect(
        tester
            .widget<CommunityFeedSections>(
                find.byType(CommunityFeedSections, skipOffstage: false))
            .selectedIndex,
        tabIndex,
      );
      expect(find.text('Profile post 7'), findsOneWidget);
      await _closeFeed(tester);
    });

    testWidgets(
        'rendered Groups Retry repeats page three and keeps pages one and two',
        (tester) async {
      final hub = CommunityHubProvider();
      addTearDown(hub.dispose);
      List<Map<String, dynamic>> rows(int page) => List.generate(
          20,
          (i) =>
              {'id': '$page-$i', 'name': 'River $page $i', 'isPublic': true});
      final backend = _FakeBackend(const [])..groups = rows(1);
      await _pumpCommunity(tester,
          size: const Size(390, 1500), backend: backend, hub: hub);
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      backend.groups = rows(2);
      unawaited(hub.loadGroups(loadMore: true));
      await _letFeedLoad(tester);
      expect(hub.groups, hasLength(40));
      backend.failGroups = true;
      unawaited(hub.loadGroups(loadMore: true));
      await _letFeedLoad(tester);
      expect(hub.groupsError, isNotNull);
      backend
        ..failGroups = false
        ..groups = rows(3);
      await tester.tap(find.text(l10n.commonRetry));
      await _letFeedLoad(tester);
      expect(backend.groupPages.map((s) => s.split(':').last),
          ['1', '2', '3', '3']);
      expect(hub.groups, hasLength(60));
      await _closeFeed(tester);
    });

    testWidgets('mounted Groups clears account text and cancels pending search',
        (tester) async {
      final backend = _FakeBackend(const [])
        ..groups = [
          {'id': 'g', 'name': 'River walkers', 'isPublic': true}
        ];
      await _pumpCommunity(tester,
          size: const Size(390, 1500), backend: backend);
      await _letFeedLoad(tester);
      final context = tester.element(find.byType(CommunityScreen));
      final hub = context.read<CommunityHubProvider>();
      final l10n = AppLocalizations.of(context)!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      final field = find.byType(TextField);
      AccountIdentity.setAccountKey('first-user');
      await tester.pump();
      await _settleTabs(tester);
      await tester.tap(find.text(l10n.communityGroupsTab));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      await tester.enterText(field, 'mural');
      await _letFeedLoadUntil(
          tester, () => hub.currentGroupSearchQuery == 'mural');
      await tester.enterText(field, 'private');
      AccountIdentity.notifyListenersChanged();
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, 'private');
      final controller = tester.widget<TextField>(field).controller!;
      AccountIdentity.setAccountKey('');
      AccountIdentity.notifyListenersChanged();
      final afterReset = controller.text;
      await tester.pump();
      await _settleTabs(tester);
      await tester.tap(find.text(l10n.communityForYouTab));
      await _settleTabs(tester);
      await tester.tap(find.text(l10n.communityGroupsTab));
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      expect(afterReset, isEmpty);
      expect(backend.groupPages, isNot(contains('private:1')));
      expect(hub.currentGroupSearchQuery, isEmpty);
      expect(find.text('River walkers'), findsOneWidget);
      await _closeFeed(tester);
    });

    for (final desktop in [false, true]) {
      testWidgets(
          'matching Groups stay usable after refresh failure desktop=$desktop',
          (tester) async {
        AccountIdentity.setAccountKey('first-user');
        final hub = CommunityHubProvider();
        addTearDown(hub.dispose);
        final backend = _FakeBackend(const [])
          ..groups = [
            {'id': 'g', 'name': 'River walkers', 'isPublic': true}
          ];
        await _pumpCommunity(tester,
            size: Size(desktop ? 1440 : 390, 1600), backend: backend, hub: hub);
        await _letFeedLoad(tester);
        final context = tester.element(
            find.byType(desktop ? DesktopCommunityScreen : CommunityScreen));
        final l10n = AppLocalizations.of(context)!;
        await tester.tap(find
            .text(desktop
                ? l10n.desktopCommunityTabGroups
                : l10n.communityGroupsTab)
            .first);
        await _settleTabs(tester);
        await _letFeedLoad(tester);
        final field = desktop
            ? find
                .descendant(
                    of: find.byKey(const Key('desktop-group-search')),
                    matching: find.byType(TextField))
                .last
            : find.byType(TextField);
        if (desktop) {
          final searchGlyph = find.descendant(
            of: find.byKey(const Key('desktop-group-search')),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is KubusIcon && widget.glyph == KubusGlyph.search,
            ),
          );
          expect(searchGlyph, findsOneWidget);
          expect(tester.widget<KubusIcon>(searchGlyph).size, 20);
        }
        await tester.enterText(field, 'river');
        await _letFeedLoadUntil(
            tester, () => hub.currentGroupSearchQuery == 'river');
        await tester.pump();
        expect(hub.currentGroupSearchQuery, 'river');
        final card = find.byType(CommunityGroupCard);
        expect(card, findsOneWidget);
        backend.failGroups = true;
        unawaited(hub.loadGroups(refresh: true, loadMore: false));
        await _letFeedLoadUntil(tester, () => hub.groupsError != null);
        await tester.pump();
        if (desktop) {
          final open = find.descendant(
            of: card,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is KubusPressable &&
                  widget.label.startsWith('River walkers,'),
            ),
          );
          expect(open, findsOneWidget);
          expect(open.hitTestable(), findsOneWidget);
          expect(tester.widget<KubusPressable>(open).onPressed,
              tester.widget<CommunityGroupCard>(card).onOpenGroupFeed);
        } else {
          expect(card.hitTestable(), findsOneWidget);
        }
        expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        expect(find.text(l10n.commonRetry).hitTestable(), findsOneWidget);
        await tester.enterText(field, 'mural');
        await _letFeedLoadUntil(
            tester,
            () =>
                hub.requestedGroupSearchQuery == 'mural' &&
                hub.groupsError != null);
        await tester.pump();
        expect(card, findsNothing);
        expect(find.text('River walkers'), findsNothing);
        expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        await tester.enterText(field, 'private');
        final controller = tester.widget<TextField>(field).controller!;
        AccountIdentity.setAccountKey('next-user');
        AccountIdentity.notifyListenersChanged();
        expect(controller.text, isEmpty);
        await tester.pump();
        await _settleTabs(tester);
        expect(hub.requestedGroupSearchQuery, isEmpty);
        await _closeFeed(tester);
      });
    }

    testWidgets(
        'group search keeps unfinished input through slow and reversed replies',
        (tester) async {
      final backend = _FakeBackend(const [])..groups = [];
      await _pumpCommunity(tester,
          size: const Size(390, 1500), backend: backend);
      await _letFeedLoad(tester);
      final context = tester.element(find.byType(CommunityScreen));
      final hub = context.read<CommunityHubProvider>();
      final l10n = AppLocalizations.of(context)!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await _letFeedLoadUntil(tester, () => hub.groupsInitialized);
      await _settleTabs(tester);
      final field = find.byType(TextField);
      final first = backend.holdGroups = Completer<void>();
      await tester.enterText(field, 'mu');
      await tester.pump(const Duration(milliseconds: 400));
      await _letFeedLoadUntil(tester, () => backend.waitingGroups);
      final pending = tester.widget<TextField>(field).controller!.text;
      expect(backend.waitingGroups, isTrue);
      backend.holdGroups = null;
      await tester.enterText(field, 'mural ');
      await tester.pump(const Duration(milliseconds: 400));
      await _letFeedLoadUntil(
          tester, () => hub.currentGroupSearchQuery == 'mural');
      first.complete();
      await _letFeedLoad(tester);
      expect(pending, 'mu');
      expect(hub.currentGroupSearchQuery, 'mural');
      expect(tester.widget<TextField>(field).controller!.text, 'mural ');
      await _closeFeed(tester);
    });

    for (final fail in [false, true]) {
      testWidgets(
          'remounted Groups keeps the pending search and pages only matching rows, failure=$fail',
          (tester) async {
        final hub = CommunityHubProvider();
        addTearDown(hub.dispose);
        final backend = _FakeBackend(const [])
          ..groups = [
            {'id': 'river', 'name': 'River walkers', 'isPublic': true}
          ];
        Future<void> open() async {
          await _pumpCommunity(tester,
              size: const Size(390, 1200), backend: backend, hub: hub);
          await _letFeedLoad(tester);
          final l10n = AppLocalizations.of(
              tester.element(find.byType(CommunityScreen)))!;
          await tester.tap(find.text(l10n.communityGroupsTab));
          await _settleTabs(tester);
          await _letFeedLoad(tester);
        }

        await open();
        final field = find.byType(TextField);
        await tester.enterText(field, 'river');
        await _letFeedLoadUntil(
            tester, () => hub.currentGroupSearchQuery == 'river');
        await tester.pump();
        expect(find.text('River walkers'), findsOneWidget);
        final gate = backend.holdGroups = Completer<void>();
        await tester.enterText(field, 'mural');
        await tester.pump();
        final duringEdit = find.text('River walkers').evaluate().length;
        await _letFeedLoadUntil(tester, () => backend.waitingGroups);
        await _closeFeed(tester);
        await open();
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        final restored = tester.widget<TextField>(field).controller!.text;
        final whileWaiting = find.text('River walkers').evaluate().length;
        backend.failGroups = fail;
        backend.groups = List.generate(
            20, (i) => {'id': 'g$i', 'name': 'Mural $i', 'isPublic': true});
        gate.complete();
        await _letFeedLoadUntil(tester, () => !hub.groupsLoading);
        await tester.pump();
        expect(restored, 'mural');
        expect(duringEdit, 0);
        expect(whileWaiting, 0);
        expect(find.text('River walkers'), findsNothing);
        if (fail) {
          expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
          backend.failGroups = false;
          await tester.tap(find.text(l10n.commonRetry));
          await _letFeedLoadUntil(
              tester, () => hub.currentGroupSearchQuery == 'mural');
        }
        expect(hub.currentGroupSearchQuery, 'mural');
        expect(hub.hasMoreGroups, isTrue);
        await tester.pump();
        final list =
            find.ancestor(of: field, matching: find.byType(ListView)).first;
        await tester.drag(list, const Offset(0, -18000));
        await _letFeedLoad(tester);
        expect(backend.groupPages, contains('mural:2'));
        await _closeFeed(tester);
      });
    }

    testWidgets('an Art post draws a place and its words only when it has them',
        (tester) async {
      final now = DateTime.now();
      CommunityPost post(String id, CommunityLocation? location, String words,
              {double? distanceKm}) =>
          CommunityPost(
            distanceKm: distanceKm,
            id: id,
            authorIdentityData: ProfileIdentityData.fromIdentityPayload({
              'author': {
                'displayName': 'Ana Umetnica',
                'username': 'ana',
                'walletAddress': 'w-ana',
              }
            }, fallbackLabel: 'x'),
            content: words,
            timestamp: now.subtract(const Duration(hours: 1)),
            location: location,
          );
      final discovery = await _discoveryOf([
        post('coords', const CommunityLocation(lat: 46.05, lng: 14.51), 'One.'),
        post('far', const CommunityLocation(lat: 46.05, lng: 14.51), 'Far.',
            distanceKm: 1.2),
        post('half', const CommunityLocation(lat: 46.05), 'Two.'),
        post('blank', const CommunityLocation(name: ' '), '  '),
      ]);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 2400),
        backend: _FakeBackend(const []),
        discovery: discovery,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityArtTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      Finder inPost(String id, Finder finder) => find.descendant(
          of: find.byKey(ValueKey<String>('art_post_$id')), matching: finder);
      // A position without a name reads as its coordinates, a machine value.
      final coordinates = inPost('coords', find.text('46.0500, 14.5100'));
      expect(coordinates, findsOneWidget);
      expect(drawnFamilies(tester, coordinates),
          {'46.0500, 14.5100': KubusTypography.structuralFamily});
      // The words after them are content type (contract 4.2).
      expect(
          drawnFamilies(tester,
              inPost('far', find.textContaining('46.0500, 14.5100 \u00b7'))),
          {
            '46.0500, 14.5100': KubusTypography.structuralFamily,
            ' \u00b7 ${l10n.commonDistanceKmAway('1.2')}':
                KubusTypography.contentFamily,
          });
      expect(inPost('coords', find.byIcon(Icons.place)), findsOneWidget);
      // Half a position or a blank name is no place: no lone pin.
      expect(inPost('half', find.text('Two.')), findsOneWidget);
      for (final id in const <String>['half', 'blank']) {
        expect(inPost(id, find.byIcon(Icons.place)), findsNothing, reason: id);
      }
      // No words, no empty line.
      for (final text in tester
          .widgetList<Text>(inPost('blank', find.byType(Text)))
          .where((t) => t.data != null)) {
        expect(text.data!.trim(), isNotEmpty);
      }
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'a screen reader meets named controls only: posts, comments and Art',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final backend = _FakeBackend([_photoPost()])
        ..comments = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'c1',
            'authorId': 'user-9',
            'authorName': 'Bor Slikar',
            'content': 'Lovely.',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
            'likeCount': 2,
          },
        ];
      final discovery = await _discoveryOf([
        CommunityPost(
          id: 'post-art',
          authorIdentityData: ProfileIdentityData.fromIdentityPayload({
            'author': {
              'displayName': 'Maja Novak',
              'username': 'maja',
              'walletAddress': 'w-maja',
            }
          }, fallbackLabel: 'x'),
          content: 'A drop by the river.',
          timestamp: DateTime.now().subtract(const Duration(hours: 1)),
        ),
      ]);
      await _pumpCommunity(
        tester,
        size: const Size(390, 2400),
        backend: backend,
        discovery: discovery,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      // The head's controls, and the entry's link with its own name alone.
      for (final label in <String>[
        l10n.commonSearch,
        l10n.communityFeedComposerEntry,
        l10n.communityGroupsTab,
        l10n.contributionJoin,
      ]) {
        expectSpokenButton(tester, label);
      }
      // A Feed post: its author, its words and its picture.
      expectSpokenButton(tester, RegExp(r'^Ana Umetnica\n'));
      expectSpokenButton(tester, 'A mural on the riverside wall.');
      expectSpokenButton(tester, l10n.communityMediaCarouselPosition(1, 1));
      // A comment: its author, its words on their own, its like and its field.
      await tester.tap(inCard(_glyph(KubusGlyph.comment)));
      await _letFeedLoad(tester);
      expectSpokenButton(tester, RegExp('^Bor Slikar'));
      spokenNode(tester, 'Lovely.');
      final like = expectSpokenButton(
          tester,
          '${l10n.communityPostActionLike}, '
          '${l10n.communityPostLikesCount(2)}');
      expect(like.flagsCollection.isToggled, Tristate.isFalse);
      final field = find.byType(TextField);
      expect(spokenNode(tester, l10n.postDetailWriteCommentHint).rect.height,
          closeTo(tester.getSize(field).height, 1),
          reason: 'the field is its own node, not the whole post');
      await tester.enterText(field, 'Yes');
      // The hint fades out first.
      await _settleTabs(tester);
      expect(spokenNode(tester, l10n.postDetailWriteCommentHint).value, 'Yes',
          reason: 'typed text does not take the name away');
      expectNoUnnamedControl(tester);

      await tester.tap(find.text(l10n.communityArtTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      // The chosen section says "Art"; the tab opens with where it looks.
      spokenNode(tester, l10n.communityArtDiscoverySubtitlePublic);
      expectSpokenButton(tester, l10n.communityArtDiscoveryUseMyLocation);
      expectSpokenButton(tester, RegExp(r'^Maja Novak\n@maja$'));
      // The author, then when it was, then Share, which stands beside both.
      expectInOrder(readingOrder(tester), <Pattern>[
        RegExp(r'^Maja Novak\n@maja$'),
        RegExp(r'^1h ago'),
        l10n.commonShare,
        'A drop by the river.',
      ]);
      expectNoUnnamedControl(tester);
      semantics.dispose();
      await _closeFeed(tester);
    });

    for (final scenario in ['old identical', 'switch', 'guest', 'return']) {
      testWidgets(
          (scenario == 'guest' || scenario == 'return')
              ? 'r20 1 open inline comment reloads after sign-in $scenario'
              : 'open inline comment handles $scenario', (tester) async {
        final chat = _SilentChat();
        final collab = CollabProvider();
        final api = _SlowThread();
        final comments = CommunityCommentsProvider(api: api);
        addTearDown(comments.dispose);
        final returning = scenario == 'return';
        final guest = scenario == 'guest' || returning;
        final old = scenario == 'old identical';
        if (!guest) AccountIdentity.setAccountKey('user-owner-1');
        try {
          await _pumpCommunity(tester,
              size: const Size(390, 2000),
              comments: comments,
              signedIn: guest ? null : _owner(),
              chat: chat,
              collab: collab,
              backend: _FakeBackend([_photoPost()]));
          await _letFeedLoad(tester);
          final l10n = AppLocalizations.of(
              tester.element(find.byType(CommunityScreen)))!;
          if (!old) api.first.complete([api.row(1)]);
          await tester.tap(inCard(_glyph(KubusGlyph.comment)));
          await _letFeedLoad(tester);
          final field = inCard(find.byType(TextField));
          if (!old) {
            await tester.tap(inCard(find.text(l10n.commonReply)));
            await _settleTabs(tester);
          }
          await tester.enterText(field, 'Fourth');
          String draft() => tester.widget<TextField>(field).controller!.text;
          if (guest) {
            if (returning) {
              await tester.tap(find.text(l10n.communityGroupsTab));
              await _settleTabs(tester);
            }
            AccountIdentity.setAccountKey('signed-in');
            await tester.pump();
            expect(find.text('row 1'), findsNothing);
            expect(comments.commentsForPost('post-1'), isEmpty);
            if (returning) {
              await tester.tap(find.text(l10n.communityForYouTab));
              await _settleTabs(tester);
            }
            // Rule A for replies written in the feed (29 December): a guest's
            // own sign-in keeps what they wrote.
            expect(draft(), 'Fourth');
            expect(api.reads, 2);
            api.refresh.complete([api.row(2)]);
            await _letFeedLoad(tester);
            expect(
                find.text(l10n.postDetailNoCommentsDescription), findsNothing);
            expect(api.reads, 2);
            expect(find.text('row 2'), findsOneWidget);
          } else {
            final write = api.writeGate = Completer<void>();
            api.lost = old;
            final send = inCard(find.byTooltip(l10n.commonSend));
            await tester.tap(send);
            await tester.tap(send);
            await _letFeedLoad(tester);
            expect(api.writes, 1);
            if (old) {
              write.complete();
              await _letFeedLoad(tester);
              api.refresh.complete([api.row(4)]);
              await _letFeedLoad(tester);
              api.first.complete([api.row(4)]);
              await tester.pump();
              expect(api.reads, 2);
              expect(draft(), 'Fourth');
              expect(
                  find.text(
                      'We could not confirm that your comment was sent. Check the comments before you send it again.'),
                  findsOneWidget);
              api.lost = false;
              await tester.tap(send);
              await _letFeedLoad(tester);
              expect(api.writes, 2);
              expect(draft(), isEmpty);
            } else {
              AccountIdentity.setAccountKey('user-owner-2');
              AccountIdentity.notifyListenersChanged();
              await _letFeedLoad(tester);
              final cleared = draft();
              await tester.enterText(field, 'New account');
              write.complete();
              api.refresh.complete([api.row(1)]);
              await _letFeedLoad(tester);
              expect(cleared, isEmpty);
              expect(find.text(l10n.communityReplyingToCommentLabel),
                  findsNothing);
              expect(find.text(l10n.postDetailAddCommentFailedToast),
                  findsNothing);
              expect(draft(), 'New account');
            }
          }
        } finally {
          collab.stopInvitePolling();
          await _closeFeed(tester);
          SocketService().disconnect();
          await tester.pump(const Duration(seconds: 1));
          chat.dispose();
          collab.dispose();
        }
      });
    }

    for (final size in <Size>[const Size(390, 2000), const Size(1440, 1300)]) {
      final desktop = size.width >= 900;
      testWidgets(
          'Reply replaces only an untouched mention and keeps words through same-account refresh desktop=$desktop',
          (tester) async {
        AccountSessionFixture.start(accountId: 'user-owner-1');
        final chat = _SilentChat();
        final collab = CollabProvider();
        final profile = ProfileProvider()..setCurrentUser(_owner());
        final hub = CommunityHubProvider();
        final wallet = _LinkWallet();
        final api = _NamedReplyThread();
        final comments = CommunityCommentsProvider(api: api);
        addTearDown(comments.dispose);
        addTearDown(profile.dispose);
        try {
          await _pumpCommunity(
            tester,
            size: size,
            comments: comments,
            hub: hub,
            wallet: wallet,
            profile: profile,
            signedIn: _owner(),
            chat: chat,
            collab: collab,
            backend: _FakeBackend([_photoPost()]),
          );
          await _letFeedLoad(tester);
          final screen = find.byType(
            desktop ? DesktopCommunityScreen : CommunityScreen,
          );
          final l10n = AppLocalizations.of(tester.element(screen))!;
          api.first.complete(<Comment>[api.row(1), api.row(2)]);
          await tester.tap(inCard(_glyph(KubusGlyph.comment)));
          await _letFeedLoad(tester);
          final field = inCard(find.byType(TextField));
          final controller = tester.widget<TextField>(field).controller!;

          // The Reply under a comment is the first one below its words.
          Future<void> replyTo(String id) async {
            final words = inCard(find.text('Reply target ${id.substring(1)}'));
            final links = inCard(find.text(l10n.commonReply));
            final below = <int>[
              for (var i = 0; i < links.evaluate().length; i++)
                if (tester.getTopLeft(links.at(i)).dy >
                    tester.getTopLeft(words).dy)
                  i,
            ]..sort((x, y) => tester
                .getTopLeft(links.at(x))
                .dy
                .compareTo(tester.getTopLeft(links.at(y)).dy));
            final action = links.at(below.first);
            await tester.ensureVisible(action);
            await tester.tap(action);
            await _settleTabs(tester);
          }

          await replyTo('c1');
          expect(controller.text, '@Maja ');
          await replyTo('c2');
          expect(controller.text, '@Neža ');
          await tester.enterText(field, 'My own reply words.');
          await tester.pump(const Duration(milliseconds: 300));
          await replyTo('c1');
          expect(controller.text, 'My own reply words.');

          api.refresh.complete(<Comment>[api.row(1), api.row(2)]);
          hub.bindWalletProvider(wallet);
          comments.bindWalletProvider(wallet);
          wallet.link();
          await _letFeedLoad(tester);
          expect(controller.text, 'My own reply words.',
              reason:
                  'linking a wallet does not discard the same person\'s reply');

          AccountSessionFixture.end();
          AccountIdentity.notifyListenersChanged();
          await tester.pump();
          expect(controller.text, 'My own reply words.',
              reason: 'ending a session alone does not discard the reply');
          AccountSessionFixture.start(accountId: 'user-owner-2');
          profile.setCurrentUser(_owner(suffix: '2'));
          AccountIdentity.notifyListenersChanged();
          await tester.pump();
          expect(controller.text, isEmpty,
              reason: 'a different account cannot inherit the reply');
        } finally {
          collab.stopInvitePolling();
          await _closeFeed(tester);
          SocketService().disconnect();
          await tester.pump(const Duration(seconds: 1));
          chat.dispose();
          collab.dispose();
          hub.dispose();
          wallet.dispose();
          AccountSessionFixture.end();
        }
      });
    }

    for (final newer in [false, true]) {
      testWidgets(
          'lost inline answer keeps text on reopen, changed draft=$newer',
          (tester) async {
        final chat = _SilentChat();
        final collab = CollabProvider();
        final api = _SlowThread()..lost = true;
        final comments = CommunityCommentsProvider(api: api);
        addTearDown(comments.dispose);
        addTearDown(collab.dispose);
        await _pumpCommunity(tester,
            size: const Size(390, 1900),
            comments: comments,
            signedIn: _owner(),
            chat: chat,
            collab: collab,
            backend: _FakeBackend([_photoPost()]));
        await _letFeedLoad(tester);
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        final toggle = inCard(_glyph(KubusGlyph.comment));
        api.first.complete([api.row(1)]);
        await tester.tap(toggle);
        await _letFeedLoad(tester);
        final field = inCard(find.byType(TextField));
        await tester.enterText(field, 'Fourth');
        await tester.tap(inCard(find.byTooltip(l10n.commonSend)));
        await _letFeedLoadUntil(tester, () => api.reads == 2);
        expect(api.writes, 1);
        if (newer) await tester.enterText(field, 'Different');
        api.refresh.completeError(TimeoutException('offline'));
        await _letFeedLoad(tester);
        expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        await tester.tap(toggle);
        await tester.pump();
        await tester.tap(toggle);
        await _letFeedLoad(tester);
        expect(api.reads, 3);
        expect(api.writes, 1);
        expect(find.text('Fourth'), newer ? findsOneWidget : findsNWidgets(2));
        expect(tester.widget<TextField>(field).controller!.text,
            newer ? 'Different' : 'Fourth');
        collab.stopInvitePolling();
        await _closeFeed(tester);
        SocketService().disconnect();
        await tester.pump(const Duration(seconds: 1));
        chat.dispose();
      });
    }

    for (final failed in [false, true]) {
      testWidgets(
          'partial thread preserves visible and spoken total failed=$failed',
          (tester) async {
        final semantics = tester.ensureSemantics();
        final api = _SlowThread();
        final comments = CommunityCommentsProvider(api: api);
        addTearDown(comments.dispose);
        await _pumpCommunity(tester,
            size: const Size(390, 1800),
            comments: comments,
            backend: _FakeBackend([
              {..._photoPost(), 'commentCount': 3, 'likeCount': 0}
            ]));
        await _letFeedLoad(tester);
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        void check(int n) {
          expect(inCard(find.text('$n')), findsOneWidget);
          expectSpokenButton(tester,
              '${l10n.communityPostActionComment}, ${l10n.commonCommentsCount(n)}');
        }

        check(3);
        await tester.tap(inCard(_glyph(KubusGlyph.comment)));
        await tester.pump();
        await comments.addComment(postId: 'post-1', content: 'Fourth');
        api.first.complete([for (var i = 1; i <= 3; i++) api.row(i)]);
        await tester.pump();
        expect(find.text('Fourth'), findsOneWidget);
        // Accepted by the server: it counts, whether or not the thread is read.
        check(4);
        if (failed) {
          api.refresh.completeError(TimeoutException('offline'));
        } else {
          api.refresh.complete([for (var i = 1; i <= 4; i++) api.row(i)]);
        }
        await tester.pump();
        await tester.pump();
        check(4);
        if (failed) {
          expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        }
        semantics.dispose();
        await _closeFeed(tester);
      });
    }

    testWidgets(
        'what the open comments say is read in its place, not as the name of '
        'the post', (tester) async {
      final semantics = tester.ensureSemantics();
      final comments = _Comments();
      final backend = _FakeBackend([_photoPost()])
        ..comments = <Map<String, dynamic>>[];
      await _pumpCommunity(
        tester,
        size: const Size(390, 1800),
        backend: backend,
        comments: comments,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(inCard(_glyph(KubusGlyph.comment)));
      await _letFeedLoad(tester);

      void expectLine(String line, List<Pattern> before) {
        expect(spokenNode(tester, line).rect.height,
            closeTo(tester.getSize(find.text(line)).height, 1),
            reason: '"$line" is a node of its own line');
        expectInOrder(readingOrder(tester), <Pattern>[
          RegExp('^Ana Umetnica'),
          ...before,
          line,
          l10n.postDetailWriteCommentHint,
        ]);
      }

      final row = <Pattern>[
        RegExp('^${l10n.communityPostActionLike}'),
        RegExp('^${l10n.commonSave}'),
      ];
      expectLine(l10n.postDetailNoCommentsDescription, row);
      comments.fail('The comments did not load.');
      await tester.pump();
      expect(find.text('The comments did not load.'), findsNothing);
      expectLine(l10n.commonDidNotLoad, row);
      expect(find.text(l10n.commonRetry), findsOneWidget);

      comments.fail(null);
      backend.comments = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'c1',
          'authorId': 'user-9',
          'authorName': 'Bor Slikar',
          'content': 'Lovely.',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        },
      ];
      await tester.tap(find.text(l10n.commonRetry));
      await _letFeedLoad(tester);
      comments.fail('raw exception');
      await tester.pump();
      expect(find.text('Lovely.'), findsOneWidget);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      comments.fail(null);
      await tester.pump();
      await tester.tap(find.text(l10n.commonReply));
      await _settleTabs(tester);
      expectLine(l10n.communityReplyingToCommentLabel, [...row, 'Lovely.']);
      semantics.dispose();
      await _closeFeed(tester);
    });

    testWidgets(
        'the Feed search is one named field, and Tab goes from it to the '
        'results before the post they cover', (tester) async {
      final semantics = tester.ensureSemantics();
      final backend = _FakeBackend([_photoPost()])
        ..suggestions = <Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'artwork',
            'label': 'Mural by the river',
            'id': 'art-mural',
            'detail': 'Ana Umetnica',
          },
        ];
      final l10n = await openFeed(tester, backend: backend);
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await _settleTabs(tester);
      List<SemanticsData> fields() => [
            for (final node in spokenNodes(tester))
              if (node.flagsCollection.isTextField) node,
          ];
      expect(fields(), hasLength(1), reason: 'not a field inside a field');
      expect(fields().single.label, l10n.commonSearchHint);

      // One letter: the hint is its own line, not the name of the screen.
      await tester.enterText(find.byType(TextField), 'm');
      await _settleTabs(tester);
      final hint = l10n.desktopCommunitySearchMinCharsHint;
      expect(spokenNode(tester, hint).rect.height,
          closeTo(tester.getSize(find.text(hint)).height, 1));

      await tester.enterText(find.byType(TextField), 'mu');
      await _letFeedLoadUntil(
          tester, () => find.text('Mural by the river').evaluate().isNotEmpty);
      await _settleTabs(tester);
      expect(fields(), hasLength(1));
      final field = fields().single;
      expect(field.label, l10n.commonSearch,
          reason: 'typed text does not take the name away');
      expect(field.value, 'mu');
      expect(field.hasAction(SemanticsAction.tap), isTrue);
      expect(field.flagsCollection.isFocused, Tristate.isTrue);
      expectNoUnnamedControl(tester);
      expect(
          spokenNode(tester, l10n.searchResultsSemanticLabel)
              .flagsCollection
              .isLiveRegion,
          isTrue,
          reason: 'the results are announced when they arrive');

      final order = readingOrder(tester);
      expectInOrder(order, [
        l10n.commonSearch,
        l10n.searchResultsSemanticLabel,
        RegExp('^Mural by the river')
      ]);
      expect(
          order.where(
              (label) => label.startsWith('A mural on the riverside wall.')),
          isEmpty);
      final stops = await tabOrder(tester, 2);
      expect(stops.first, l10n.communityClearSearchTooltip);
      expect(stops.last, startsWith('Mural by the river'));
      await tester.tap(find.byTooltip(l10n.communityClearSearchTooltip));
      await _settleTabs(tester);
      expect(readingOrder(tester), contains('A mural on the riverside wall.'));
      semantics.dispose();
      await _closeFeed(tester);
    });

    testWidgets(
        'with reduced motion a section is there at once, and the setting can '
        'change while the Feed is open', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final reduced = ValueNotifier<bool>(true);
      addTearDown(reduced.dispose);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: _FakeBackend([_photoPost()]),
        wrap: (feed) => ValueListenableBuilder<bool>(
          valueListenable: reduced,
          child: feed,
          builder: (context, off, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: off),
            child: child!,
          ),
        ),
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      final arrivals = find.byType(CommunityFeedArrival);
      expect(arrivals, findsWidgets);
      expect(
          find.descendant(
            of: arrivals,
            matching: find.byType(TweenAnimationBuilder<double>),
          ),
          findsNothing,
          reason:
              'post arrivals paint at their final position with reduced motion');
      double page() => tester
          .widget<PageView>(find
              .descendant(
                  of: find.byType(TabBarView), matching: find.byType(PageView))
              .first)
          .controller!
          .page!;
      expect(page(), 0);
      // A neighbour, then a section further away, then back over two.
      for (final (label, index) in <(String, double)>[
        (l10n.communityFollowingTab, 1),
        (l10n.communityArtTab, 3),
        (l10n.communityForYouTab, 0),
      ]) {
        await tester.tap(find.text(label));
        await tester.pump();
        expect(page(), index, reason: '$label after one frame');
      }

      // Motion back on: the same section, the same loading, and it slides.
      await tester.tap(find.text(l10n.communityGroupsTab));
      await tester.pump();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      reduced.value = false;
      await tester.pump();
      expect(page(), 2, reason: 'Groups stays the open section');
      await tester.tap(find.text(l10n.communityFollowingTab));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(page(), allOf(greaterThan(1), lessThan(2)));
      await _settleTabs(tester);
      expect(page(), 1);
      await _letFeedLoad(tester);
      expect(find.byType(CommunityPostCard), findsOneWidget,
          reason: 'the section still loads when it is chosen');
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('a Feed search with no match says so once', (tester) async {
      final l10n =
          await openFeed(tester, backend: _FakeBackend([_photoPost()]));
      await tester.tap(find.byTooltip(l10n.commonSearch));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byType(TextField), 'zzzz');
      // Enter puts the list of quick results away; the Feed stands under it.
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _letFeedLoad(tester);
      expect(find.byType(EmptyStateCard), findsNothing);
      expect(find.text(l10n.communitySearchEmptyNoResults), findsOneWidget);
      expect(find.byIcon(Icons.feed), findsNothing);
      final clear = find.byKey(const ValueKey<String>('empty_feed_action'));
      expect(clear.hitTestable(), findsOneWidget);
      expect(find.text(l10n.commonClear), findsOneWidget);
      await tester.tap(clear);
      await _letFeedLoad(tester);
      expect(find.text(l10n.communitySearchEmptyNoResults), findsNothing);
      expect(find.byType(CommunityPostCard), findsOneWidget);
      await _closeFeed(tester);
    });

    testWidgets(
        'an Art post in Slovene: square avatar, its kind as a word with " · ", '
        'the place joined the same way, on the Feed\'s gutter', (tester) async {
      final discovery = CommunityArtDiscoveryProvider();
      final now = DateTime.now();
      await discovery.refresh(ArtDiscoverySources(
        artFeed: (lat, lng, radius, {int limit = 30}) async => const [],
        publicPosts: ({int limit = 30}) async => [
          CommunityPost(
            id: 'post-art-sl',
            authorIdentityData: ProfileIdentityData.fromIdentityPayload({
              'author': {
                'displayName': 'Ana Umetnica',
                'username': 'ana',
                'walletAddress': 'w-ana',
              }
            }, fallbackLabel: 'x'),
            content: 'Nova stenska slika.',
            timestamp: now.subtract(const Duration(hours: 1)),
            category: 'art_drop',
            location: const CommunityLocation(
                name: 'Cukrarna', lat: 46.05, lng: 14.51),
            distanceKm: 1.2,
          ),
        ],
        artworks: () async => const <Artwork>[],
        exhibitions: (location, radius) async => const <Exhibition>[],
        signals: () async => ArtDiscoverySignals.none,
        selectedArea: () => null,
        mapCenter: () => null,
        deviceLocation: ({required bool prompt}) async => null,
        savedLocation: () async => null,
        saveLocation: (l) async {},
        now: () => now,
      ));
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 1500),
        locale: const Locale('sl'),
        backend: _FakeBackend(const []),
        discovery: discovery,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityArtTab));
      await tester.pump(const Duration(milliseconds: 400));
      await _settleTabs(tester);
      expect(errors, isEmpty);
      final subtitle = tester
          .widget<Text>(find.byKey(const ValueKey<String>('art_post_subtitle')))
          .data!;
      expect(subtitle, endsWith(' · ${l10n.communityPostCategoryArtDrop}'));
      expect(subtitle, isNot(contains('art_drop')));
      expect(find.textContaining('Cukrarna · '), findsOneWidget);
      final avatar = find.byType(KubusIdentityAvatar);
      expect(avatar, findsOneWidget);
      _expectSquareAvatar(tester, avatar);
      // The Art column starts on the Feed's 21 px gutter, like the head.
      expect(tester.getTopLeft(avatar).dx, 21);
      // Its share control is square, as every control beside the flat posts.
      final share = find.ancestor(
        of: find.byTooltip(l10n.commonShare),
        matching: find.byType(IconButton),
      );
      expect(share, findsOneWidget);
      _expectSquareInk(tester, share);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the bell opens the Home updates', (tester) async {
      final l10n = await openFeed(tester);
      // Home and Updates replaced the notifications sheet: the bell pushes the
      // Home updates screen. Only its opening is asserted here.
      final handler = FlutterError.onError;
      FlutterError.onError = (_) {};
      await tester.tap(find.byTooltip(l10n.homeBoardUpdates));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await _settleTabs(tester);
      // A failing expect hangs while the handler is swallowing: restore it.
      FlutterError.onError = handler;
      expect(
        find.byType(HomeUpdatesScreen, skipOffstage: false).evaluate().length,
        1,
      );
      FlutterError.onError = (_) {};
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      FlutterError.onError = handler;
    });

    testWidgets('loading, then empty: each has its own state', (tester) async {
      final backend = _FakeBackend(const [])..hold = Completer<void>();
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
      );
      await tester.pump(const Duration(milliseconds: 200));
      // The same square tiles the Art section loads with, on the ground: not
      // the app's splash with its hairlines and cube.
      final loading =
          find.byKey(const ValueKey<String>('feed_section_loading'));
      _expectSquareLoading(tester, loading);
      expect(tester.getSize(loading), const Size.square(40));
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      final semantics = tester.ensureSemantics();
      await tester.pump();
      spokenNode(tester, l10n.commonLoading);
      semantics.dispose();
      backend.hold!.complete();
      await _letFeedLoad(tester);
      expect(loading, findsNothing);
      expect(find.text(l10n.communityDiscoverEmptyTitle), findsOneWidget);
      expect(find.byType(EmptyStateCard), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('empty_feed_action')),
        findsNothing,
      );
      expect(find.text(l10n.communityFeedComposerEntry), findsOneWidget);
      _expectTextAtLeast15(tester, find.byType(ContextualContributionCard));
      final screen = find.byType(CommunityScreen);
      final emptyTitle = tester.widget<Text>(
        find.text(l10n.communityDiscoverEmptyTitle),
      );
      expect(emptyTitle.style!.fontFamily, KubusTypography.contentFamily);
      expect(emptyTitle.style!.fontSize, 21);
      expect(
        find.descendant(of: screen, matching: find.byType(Card)),
        findsNothing,
      );
      expect(
        find.descendant(of: screen, matching: find.byType(Chip)),
        findsNothing,
      );
      // It stands right under the entry, not in the middle of an empty slot.
      expect(
          tester.getTopLeft(find.text(l10n.communityDiscoverEmptyTitle)).dy -
              tester.getBottomLeft(find.byType(ContextualContributionCard)).dy,
          inInclusiveRange(0, 64));
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'a failed load says it did not load and pull to refresh '
        'brings the posts back', (tester) async {
      final backend = _FakeBackend([_photoPost()])..failPosts = true;
      await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
      );
      await _letFeedLoad(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      expect(find.byType(CommunityPostCard), findsNothing);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      expect(find.text(l10n.communityDiscoverEmptyTitle), findsNothing);
      expect(find.byType(EmptyStateCard), findsNothing);
      final failedRequests = backend.postRequests.length;
      // The server is back: a pull on the list asks again.
      backend.failPosts = false;
      await tester.fling(
          find.byType(SingleChildScrollView).first, const Offset(0, 400), 1000);
      await tester.pump();
      await _letFeedLoad(tester);
      await _letFeedLoad(tester);
      expect(backend.postRequests.length, greaterThan(failedRequests));
      expect(find.byType(CommunityPostCard), findsOneWidget);
      await _closeFeed(tester);
    });

    testWidgets('pull to refresh on a Feed with posts asks the backend again',
        (tester) async {
      final backend = _FakeBackend([_photoPost()]);
      await openFeed(tester, backend: backend);
      final before = backend.postRequests.length;
      await tester.fling(
          find.byType(ListView).first, const Offset(0, 400), 1000);
      await tester.pump();
      await _letFeedLoad(tester);
      await _letFeedLoad(tester);
      expect(backend.postRequests.length, greaterThan(before));
      expect(find.byType(CommunityPostCard), findsOneWidget);
      await _closeFeed(tester);
    });

    testWidgets(
        'the whole Feed list is flat: the contribution entry, the posts and '
        'the banner carry no rounded bordered box, gradient or glow',
        (tester) async {
      final l10n = await openFeed(
        tester,
        size: const Size(390, 3000),
        backend: _FakeBackend([
          for (var index = 0; index < 4; index++)
            <String, dynamic>{
              ..._photoPost(id: 'contribution-post-$index'),
              'content': 'Contribution position post $index',
            },
        ]),
      );
      final screen = find.byType(CommunityScreen);
      expect(find.byType(CommunityFeedComposerEntry), findsOneWidget);
      // A guest is offered Join: the entry is the flat link.
      final link = find.byKey(const ValueKey<String>('contribution_flat_link'));
      expect(link, findsOneWidget);
      expect(find.text(l10n.contributionJoin), findsOneWidget);
      expect(tester.getSize(link).height, greaterThanOrEqualTo(48));
      // The entry follows post three and stands before the fourth post.
      final entry = find.byType(ContextualContributionCard);
      _expectTextAtLeast15(tester, entry);
      final posts = find.byType(CommunityPostCard);
      expect(posts, findsNWidgets(4));
      expect(
        tester.getTopLeft(entry).dy,
        greaterThan(
          tester.getBottomLeft(posts.at(2)).dy,
        ),
      );
      expect(
        tester.getTopLeft(entry).dy,
        lessThan(tester.getTopLeft(posts.at(3)).dy),
      );
      final entryRoles = KubusColorRoles.of(tester.element(entry));
      final headline = tester.widget<Text>(find.descendant(
          of: entry, matching: find.text(l10n.contributionHeadline)));
      expect(headline.style!.fontFamily, KubusTypography.contentFamily);
      expect(headline.style!.color, entryRoles.foreground);
      final body = tester.widget<Text>(find.descendant(
          of: entry, matching: find.text(l10n.contributionBody)));
      expect(body.style!.fontFamily, KubusTypography.contentFamily);
      expect(body.style!.fontSize, 15);
      expect(body.style!.color, entryRoles.foregroundMuted);
      // "kubus" in "Join art.kubus" is bold italic (the family brand rule);
      // the words and the spoken name are unchanged.
      final label = tester
          .widgetList<RichText>(
              find.descendant(of: link, matching: find.byType(RichText)))
          .singleWhere((r) => r.text.toPlainText() == l10n.contributionJoin);
      TextStyle? brandStyle;
      label.text.visitChildren((span) {
        if (span is TextSpan && span.text == 'kubus') brandStyle = span.style;
        return true;
      });
      expect(brandStyle?.fontWeight, FontWeight.w800);
      expect(brandStyle?.fontStyle, FontStyle.italic);
      expect(
        find.ancestor(
          of: link,
          matching: find.byWidgetPredicate((w) =>
              w is Semantics &&
              w.properties.button == true &&
              w.properties.label == l10n.contributionJoin),
        ),
        findsOneWidget,
      );
      // Nothing under the Feed (head, entry, posts) is a rounded bordered
      // box, a gradient or a shadowed surface.
      expect(
        find.descendant(of: screen, matching: find.byType(Card)),
        findsNothing,
      );
      expect(
        find.descendant(of: screen, matching: find.byType(Chip)),
        findsNothing,
      );
      for (final box in tester.widgetList<DecoratedBox>(
        find.descendant(of: screen, matching: find.byType(DecoratedBox)),
      )) {
        final decoration = box.decoration;
        if (decoration is! BoxDecoration) continue;
        expect(
          decoration.border != null && decoration.borderRadius != null,
          isFalse,
          reason: 'a rounded bordered box: $decoration',
        );
        expect(decoration.gradient, isNull);
        expect(decoration.boxShadow, isNull);
      }
      for (final tile in tester.widgetList<Material>(
        find.descendant(of: screen, matching: find.byType(Material)),
      )) {
        // A transparent ink area draws nothing; only a filled one is a box.
        if (tile.color == null || tile.color!.a == 0) continue;
        final shape = tile.shape;
        expect(
          shape is RoundedRectangleBorder &&
              shape.borderRadius != BorderRadius.zero,
          isFalse,
          reason: 'a rounded Material: $tile',
        );
        expect(tile.borderRadius, isNull, reason: '$tile');
      }
      // The entry still does its job: Join reaches the account gate.
      await tester.tap(link);
      await _settleTabs(tester);
      expect(find.text('Not now'), findsOneWidget);
      // While the gate is open the link shows the family's square loading
      // tiles, not Material's round spinner.
      final loading =
          find.byKey(const ValueKey<String>('contribution_flat_loading'));
      expect(loading, findsOneWidget);
      expect(tester.widget(loading), isA<InlineLoading>());
      expect(
          find.descendant(
              of: link, matching: find.byType(CircularProgressIndicator)),
          findsNothing);
      _expectSquareLoading(tester, loading);
      await tester.tap(find.text('Not now'));
      await _settleTabs(tester);
      await _closeFeed(tester);
    });
  });

  group('the desktop Community keeps its own layout across the breakpoint', () {
    Finder glyph(KubusGlyph glyph) =>
        find.byWidgetPredicate((w) => w is KubusIcon && w.glyph == glyph);
    Finder inDesktopCard(Finder what) => find.descendant(
        of: find.byType(CommunityPostCard).first, matching: what);

    testWidgets('review wide group post keeps the portrait picture stage',
        (tester) async {
      final backend = _FakeBackend([_photoPost()])
        ..groups = [
          {'id': 'g', 'name': 'River', 'isPublic': true}
        ];
      final errors = await _pumpCommunity(tester,
          size: const Size(1024, 1900),
          backend: backend,
          wrap: (_) => const GroupFeedScreen(
              group: CommunityGroupSummary(
                  id: 'g',
                  name: 'River',
                  isPublic: true,
                  ownerWallet: '',
                  memberCount: 1,
                  isMember: false,
                  isOwner: false)));
      await _letFeedLoad(tester);
      final stage = tester.getSize(find.byType(CommunityPostMediaCarousel));
      // As wide as in the Feed: over the whole reading area the picture was
      // taller than the window.
      expect(stage.width, closeTo(560, 1));
      expect(stage.aspectRatio, closeTo(4 / 5, .001));
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('review phone group post keeps the wide picture stage',
        (tester) async {
      final errors = await _pumpCommunity(tester,
          size: const Size(390, 1900),
          backend: _FakeBackend([]),
          wrap: (_) => Material(
              child: SingleChildScrollView(
                  child: CommunityPostCard(
                      post: CommunityPost(
                          id: 'portrait',
                          content: 'Portrait',
                          authorName: 'Ana',
                          timestamp: DateTime(2026),
                          imageUrl: 'https://example.test/uploads/mural.jpg'),
                      accentColor: Colors.blue,
                      onOpenPostDetail: (_) {},
                      flatFeed: true,
                      groupFeed: true))));
      await _letFeedLoad(tester);
      final stage = tester.getSize(find.byType(CommunityPostMediaCarousel));
      expect(stage.aspectRatio, closeTo(4 / 3, .001));
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    // N204: whichever heading comes first in the right column stands on the
    // line of the writing field beside it.
    for (final first in ['messages', 'yours', 'coming', 'active']) {
      testWidgets('the first heading, $first, stands on the field\'s line',
          (tester) async {
        await tester.runAsync(QaFontLoader.ensureLoaded);
        final signed = first == 'messages' || first == 'yours';
        final backend = _FakeBackend([
          {
            ..._photoPost(),
            if (first == 'coming')
              'subjects': [
                {
                  'id': 'e',
                  'title': 'Opening',
                  'type': 'event',
                  'startsAt': '2026-03-12T19:00',
                }
              ],
          }
        ])
          ..groups = [
            {'id': 'g', 'name': 'River', 'isPublic': true, 'isMember': signed},
          ]
          ..trendingTags = <Map<String, dynamic>>[]
          ..artists = <Map<String, dynamic>>[];
        final chat = first == 'messages' ? _RailChat() : null;
        final errors = await _pumpCommunity(tester,
            size: const Size(1440, 1300),
            backend: backend,
            signedIn: signed ? _owner() : null,
            chat: chat,
            wrap: (_) =>
                DesktopCommunityScreen(now: () => DateTime(2026, 3, 12, 18)));
        await _letFeedLoad(tester);
        final l = AppLocalizations.of(
            tester.element(find.byType(DesktopCommunityScreen)))!;
        final rail = find.byKey(const Key('desktop-feed-rail'));
        final heading = find.descendant(
            of: rail,
            matching: find.text(switch (first) {
              'messages' => l.messagesTitle,
              'yours' => l.desktopCommunityYourGroups,
              'coming' => l.desktopCommunityComingUp,
              _ => l.desktopCommunityActiveCommunitiesTitle,
            }));
        final field =
            tester.getRect(find.byKey(const Key('desktop-feed-composer')));
        expect(tester.getRect(heading).center.dy, closeTo(field.top + 24, .6));
        expect(tester.getRect(heading).top,
            lessThan(tester.getRect(rail).top + kMinInteractiveDimension),
            reason: '$first is the first one');
        expect(errors, isEmpty);
        await _closeFeed(tester);
        chat?.dispose();
      });
    }

    testWidgets('review Coming up honours event times and civil dates at 18:00',
        (tester) async {
      final backend = _FakeBackend([
        for (final time in ['09:00', '18:00', '19:00', 'today', 'yesterday'])
          {
            ..._photoPost(id: time),
            'subjects': [
              {
                'id': time,
                'title': 'Exhibition $time',
                'type': 'event',
                'startsAt': switch (time) {
                  'today' => '2026-03-12',
                  'yesterday' => '2026-03-11',
                  _ => '2026-03-12T$time:00',
                }
              },
            ],
          }
      ]);
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 1300),
          backend: backend,
          wrap: (_) =>
              DesktopCommunityScreen(now: () => DateTime(2026, 3, 12, 18)));
      await _letFeedLoad(tester);
      for (final time in ['09:00', '18:00', '19:00', 'today', 'yesterday']) {
        final row = find.descendant(
            of: find.byKey(const Key('desktop-feed-rail')),
            matching: find.text('Exhibition $time'));
        expect(row,
            time == '19:00' || time == 'today' ? findsOneWidget : findsNothing,
            reason: time);
      }
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    for (final width in [390.0, 1440.0]) {
      testWidgets(
          'review Block uses the profile confirmation and hides the author at $width',
          (tester) async {
        const author = 'b7fe7da0-8d7e-4534-a287-88679309eaf7';
        final backend = _FakeBackend([
          for (final id in ['a', 'b'])
            {
              ..._photoPost(id: id),
              'authorId': author,
              'authorUserId': author,
              'author': {
                'id': author,
                'userId': author,
                'displayName': 'Ana Umetnica'
              }
            },
          {..._photoPost(id: 'other'), 'authorName': 'Bo Kralj'},
        ]);
        backend.blocks.know(userId: author);
        final errors = await _pumpCommunity(tester,
            size: Size(width, 1600), backend: backend, signedIn: _owner());
        await _letFeedLoad(tester);
        final card = find.byType(CommunityPostCard).first;
        final l = AppLocalizations.of(tester.element(card))!;
        expect(
            tester.widget<CommunityPostCard>(card).post.authorUserId, author);
        final menu = find.descendant(
            of: card,
            matching: find.byTooltip(
                MaterialLocalizations.of(tester.element(card))
                    .showMenuTooltip));
        Future<void> open() async {
          await tester.tap(menu);
          await _settleTabs(tester);
          expect(
              find.text(l.postDetailMoreOptionsReportAction), findsOneWidget);
          await tester.tap(find.text(l.userProfileMoreOptionsBlockUser));
          await _settleTabs(tester);
          expect(find.text(l.userProfileBlockDialogTitle('Ana Umetnica')),
              findsOneWidget);
          expect(find.text(l.userProfileBlockDialogAccountDescription),
              findsOneWidget);
        }

        await open();
        await tester.tap(find.text(l.commonCancel));
        await _settleTabs(tester);
        expect(await BlockListService().readBlockedWallets(),
            isNot(contains(author)));
        await open();
        await tester.tap(find.text(l.userProfileBlockButtonLabel));
        await _settleTabs(tester);
        await _letFeedLoad(tester);
        expect(await BlockListService().readBlockedWallets(), contains(author));
        expect(
            tester
                .widget<CommunityPostCard>(find.byType(CommunityPostCard))
                .post
                .id,
            'other');
        await BlockListService().unblockWallet(author);
        await _settleTabs(tester);
        await _letFeedLoad(tester);
        expect(
          tester
              .widgetList<CommunityPostCard>(find.byType(CommunityPostCard))
              .where((post) => post.post.authorUserId == author),
          hasLength(2),
          reason: 'Undo reloads profile-blocked posts without manual refresh',
        );
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    testWidgets(
        'review Block is absent for the owner and expires with the session',
        (tester) async {
      final backend = _FakeBackend([
        for (final wallet in ['owner-wallet-1', 'another-wallet'])
          {
            ..._photoPost(id: wallet),
            'authorWallet': wallet,
            'author': {
              'displayName': 'Member $wallet',
              'walletAddress': wallet,
            }
          },
      ]);
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 2100), backend: backend, signedIn: _owner());
      await _letFeedLoad(tester);
      final ctx = tester.element(find.byType(DesktopCommunityScreen));
      final l = AppLocalizations.of(ctx)!;
      final menu = MaterialLocalizations.of(ctx).showMenuTooltip;
      Future<void> open(String wallet) async {
        final card = find.byWidgetPredicate(
            (w) => w is CommunityPostCard && w.post.authorWallet == wallet);
        await tester
            .tap(find.descendant(of: card, matching: find.byTooltip(menu)));
        await _settleTabs(tester);
      }

      await open('owner-wallet-1');
      expect(find.text(l.commonEdit), findsOneWidget);
      expect(find.text(l.commonDelete), findsOneWidget);
      expect(find.text(l.userProfileMoreOptionsBlockUser), findsNothing);
      // The family's dialog closes by its own Close, not by a press beside it.
      await tester.tap(find
          .byTooltip(MaterialLocalizations.of(ctx).closeButtonTooltip)
          .last);
      await _settleTabs(tester);
      expect(find.text(l.commonDelete), findsNothing);
      await open('another-wallet');
      await tester.tap(find.text(l.userProfileMoreOptionsBlockUser));
      await _settleTabs(tester);
      AccountSessionFixture.start(
          accountId: 'user-owner-2', wallet: 'owner-wallet-2');
      AccountIdentity.notifyListenersChanged();
      await tester.tap(find.text(l.userProfileBlockButtonLabel));
      await _settleTabs(tester);
      expect(await BlockListService().readBlockedWallets(),
          isNot(contains('another-wallet')));
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    for (final brightness in Brightness.values) {
      testWidgets(
          'review composer has one framed field with inset words in $brightness',
          (tester) async {
        final errors = await _pumpCommunity(tester,
            size: const Size(1440, 1030),
            brightness: brightness,
            backend: _FakeBackend([_photoPost()]));
        await _letFeedLoad(tester);
        final entry = find.byType(CommunityFeedComposerEntry);
        final field = tester.getRect(entry);
        expect(field.height, 48);
        final frame = find.descendant(
            of: entry,
            matching: find.byWidgetPredicate((w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).border != null));
        final border =
            (tester.widget<DecoratedBox>(frame).decoration as BoxDecoration)
                .border! as Border;
        expect(border.isUniform, isTrue);
        expect(border.top.width, 1);
        expect(
            border.top.color, KubusFamilyColors.of(tester.element(entry)).ink);
        expect(tester.getRect(frame), field);
        // A guest has no portrait here: the words start inside the frame.
        expect(
            find.descendant(
                of: entry,
                matching: find.byKey(const ValueKey<String>(
                    'community-feed-composer-portrait'))),
            findsNothing);
        final words = find.descendant(of: entry, matching: find.byType(Text));
        expect(tester.getTopLeft(words).dx - field.left, closeTo(13, .01));
        expect(find.descendant(of: entry, matching: find.byType(InkWell)),
            findsOneWidget);
        await tester.tapAt(field.bottomRight - const Offset(2, 2));
        await _settleTabs(tester);
        expect(find.text('Not now'), findsOneWidget);
        await tester.tap(find.text('Not now'));
        await _settleTabs(tester);
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    for (final width in [900.0, 1023.0, 1024.0]) {
      testWidgets('review narrow Slovene rail and Show choices at $width',
          (tester) async {
        await tester.runAsync(QaFontLoader.ensureLoaded);
        final backend = _FakeBackend([_photoPost()])
          ..groups = [
            {'id': 'g', 'name': 'River', 'isPublic': true, 'isMember': true},
            {'id': 'h', 'name': 'Hill', 'isPublic': true}
          ]
          ..artists = [
            {
              'id': 'rail-artist',
              'walletAddress': 'rail-artist-wallet',
              'username': 'klara',
              'displayName': 'Klara Svit'
            }
          ];
        final chat = _RailChat();
        final errors = await _pumpCommunity(tester,
            size: Size(width, 2300),
            locale: const Locale('sl'),
            backend: backend,
            signedIn: _owner(),
            chat: chat);
        await _letFeedLoad(tester);
        // Ruling R1, both sides of the 1024 px boundary: 21 below, 40 from it.
        expect(tester.getRect(find.byType(KubusUprightIslands)).left,
            width >= 1024 ? 40 : 21);
        final l = AppLocalizations.of(
            tester.element(find.byType(DesktopCommunityScreen)))!;
        final rail = find.byKey(const Key('desktop-feed-rail'));
        Finder item(String name) =>
            find.descendant(of: rail, matching: find.text(name));
        for (final (heading, action) in [
          (l.messagesTitle, item(l.commonViewAll).first),
          (l.desktopCommunityYourGroups, item(l.desktopCommunityNewGroup)),
          (
            l.desktopCommunityWhoToFollowTitle,
            find
                .descendant(of: rail, matching: find.byTooltip(l.commonRefresh))
                .first
          ),
          (l.desktopCommunityActiveCommunitiesTitle, item(l.commonViewAll).last)
        ]) {
          final title = tester.getRect(item(heading));
          // R75.2 (V3 point 3): at the right end of the heading's line where
          // both fit, below the heading where they do not.
          final spot = tester.getRect(action);
          expect(
              spot.top >= title.bottom ||
                  (spot.left >= title.right && spot.top < title.bottom),
              isTrue,
              reason: '$heading $title $spot');
          if (heading == l.messagesTitle) {
            expect(spot.top, lessThan(title.bottom), reason: heading);
          }
          if (heading == l.desktopCommunityYourGroups) {
            expect(title.height, lessThan(48), reason: heading);
            expect(tester.getSize(action).height, lessThan(42));
          }
        }
        final all = find.text(l.desktopCommunityFilterAllPosts);
        final ar = find.text(l.desktopCommunityFilterArOnly);
        Rect target(Finder text) => tester.getRect(
            find.ancestor(of: text, matching: find.byType(InkWell)).first);
        expect(target(all).size, target(ar).size);
        if (width == 1023) {
          expect(target(all).top, target(ar).top);
        } else {
          expect(target(all).left, target(ar).left);
          expect(tester.getTopLeft(all).dx, tester.getTopLeft(ar).dx);
          expect(target(all).bottom, lessThanOrEqualTo(target(ar).top));
        }
        expect(errors, isEmpty);
        await _closeFeed(tester);
        chat.dispose();
      });
    }

    testWidgets(
        'review desktop controls have 48 px targets without growing the ink',
        (tester) async {
      final backend = _FakeBackend([
        {..._photoPost(), 'shareCount': 7}
      ])
        ..groups = [
          {'id': 'g', 'name': 'River', 'isPublic': true, 'isMember': true},
          {'id': 'h', 'name': 'Hill', 'isPublic': true}
        ]
        ..artists = [
          {
            'id': 'friend',
            'walletAddress': 'KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK',
            'username': 'klara',
            'displayName': 'Klara Svit'
          }
        ];
      final chat = _RailChat();
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 1900),
          backend: backend,
          signedIn: _owner(),
          chat: chat);
      await _letFeedLoad(tester);
      final l = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      void check(Finder finder) {
        expect(finder, findsWidgets);
        for (final e in finder.evaluate()) {
          final rect = (e.findRenderObject()! as RenderBox).size;
          expect(rect.shortestSide, greaterThanOrEqualTo(48),
              reason: '$finder size $rect');
        }
      }

      Finder ink(Finder child) =>
          find.ancestor(of: child, matching: find.byType(InkWell));
      check(ink(inDesktopCard(find.byType(CommunityPostCaption))));
      final avatar = find.descendant(
          of: find.byType(CommunityFeedComposerEntry),
          matching: find.byType(KubusIdentityAvatar));
      expect(tester.widget<KubusIdentityAvatar>(avatar).enableProfileNavigation,
          isFalse);
      for (final icon in [
        KubusGlyph.like,
        KubusGlyph.comment,
        KubusGlyph.repost,
        KubusGlyph.share,
        KubusGlyph.save
      ]) {
        check(ink(inDesktopCard(glyph(icon))));
      }
      for (final label in [
        l.commonViewAll,
        l.desktopCommunityNewGroup,
        l.desktopCommunityFollowButton,
        l.desktopCommunityFilterAllPosts,
        l.desktopCommunityFilterArOnly,
        l.desktopCommunitySortHybrid
      ]) {
        check(ink(find.text(label)));
      }
      final viewAll = tester.widget<Text>(find.text(l.commonViewAll).first);
      expect(viewAll.style?.decoration, TextDecoration.underline);
      expect(
          viewAll.style?.decorationColor,
          KubusFamilyColors.of(
            tester.element(find.text(l.commonViewAll).first),
          ).active);
      expect(l.desktopCommunitySortHybrid, 'Mixed');
      for (final label in [
        l.messagesTitle,
        l.commonSearch,
        l.communityFabNewPost,
        l.commonRefresh
      ]) {
        check(find.byTooltip(label));
      }
      for (final count in ['3', '1', '7']) {
        check(ink(inDesktopCard(find.text(count))));
      }
      final start = tester.getTopLeft(inDesktopCard(glyph(KubusGlyph.like))).dx;
      for (final (index, icon) in [
        KubusGlyph.like,
        KubusGlyph.comment,
        KubusGlyph.repost,
        KubusGlyph.share
      ].indexed) {
        expect(tester.getTopLeft(inDesktopCard(glyph(icon))).dx - start,
            closeTo(index * 92, .01));
      }
      for (final (index, count) in ['3', '1', '7'].indexed) {
        expect(tester.getTopLeft(inDesktopCard(find.text(count))).dx - start,
            closeTo(index * 92 + 28, .01));
      }
      final choice = find
          .ancestor(
              of: find.text(l.desktopCommunityFilterAllPosts),
              matching: find.byType(Ink))
          .first;
      expect(tester.getSize(choice), const Size(112, 44));
      expect(
          tester.getTopLeft(choice).dy -
              tester.getBottomLeft(find.text(l.desktopCommunityShow)).dy,
          8);
      await tester.tap(find.text(l.communityForYouTab));
      await _letFeedLoad(tester);
      backend.failGroups = true;
      await tester
          .element(find.byType(DesktopCommunityScreen))
          .read<CommunityHubProvider>()
          .loadGroups(refresh: true, loadMore: false);
      await _letFeedLoad(tester);
      check(ink(find.text(l.commonRetry)));
      expect(errors, isEmpty);
      await _closeFeed(tester);
      chat.dispose();
    });

    testWidgets('a populated Community feed scrolls once from both margins',
        (tester) async {
      final backend = _FakeBackend([
        for (var index = 0; index < 30; index++)
          {
            ..._photoPost(id: 'margin-post-$index'),
            'content': 'Community margin row $index',
            'subjects': [
              {
                'id': 'margin-event-$index',
                'title': 'Coming event $index',
                'type': 'event',
                'startsAt': '2027-01-15T18:00:00.000Z',
              },
            ],
          },
      ])
        ..trendingTags = <Map<String, dynamic>>[
          for (var index = 0; index < 5; index++)
            <String, dynamic>{'tag': 'wide$index', 'count': index + 1},
        ]
        ..artists = <Map<String, dynamic>>[
          for (var index = 0; index < 4; index++)
            <String, dynamic>{
              'id': 'margin-artist-$index',
              'walletAddress': 'margin-artist-wallet-$index',
              'username': 'artist$index',
              'displayName': 'Suggested artist $index',
            },
        ]
        ..groups = <Map<String, dynamic>>[
          for (var index = 0; index < 3; index++)
            <String, dynamic>{
              'id': 'margin-group-$index',
              'name': 'Margin group $index',
              'isPublic': true,
              'isMember': false,
              'memberCount': index + 1,
            },
        ];
      final hub = CommunityHubProvider();
      addTearDown(hub.dispose);
      BackendApiService().setHttpClient(MockClient(backend.handle));
      await hub.loadGroups(loadMore: false);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(2560, 1030),
        backend: backend,
        hub: hub,
        desktopShell: true,
      );
      await _letFeedLoad(tester);
      await _letFeedLoadUntil(
        tester,
        () => find.text('Suggested artist 0').evaluate().isNotEmpty,
      );
      expect(find.text('Community margin row 0'), findsOneWidget);
      final feedList = find.ancestor(
        of: find.text('Community margin row 0'),
        matching: find.byType(ListView),
      );
      final feedPosition = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: feedList.first,
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      final rail = find.byKey(const Key('desktop-feed-rail'));
      expect(
        find.descendant(of: rail, matching: find.text('Coming event 0')),
        findsOneWidget,
      );
      final railScroll = find.ancestor(
        of: rail,
        matching: find.byType(SingleChildScrollView),
      );
      final railPosition = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: railScroll.first,
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      expect(feedPosition.maxScrollExtent, greaterThan(0));
      expect(railPosition.maxScrollExtent, greaterThan(48));

      Future<void> wheel(
        double x,
        ScrollPosition expected,
        ScrollPosition other,
      ) async {
        final before = expected.pixels;
        final otherBefore = other.pixels;
        await tester.sendEventToBinding(PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: Offset(x, 500),
          // Shorter than the short rail's way, so a second step would show.
          scrollDelta: const Offset(0, 24),
        ));
        await tester.pump();
        expect(expected.pixels - before, 24,
            reason: 'edge x=$x applies one wheel step');
        expect(other.pixels, otherBefore,
            reason: 'edge x=$x leaves the farther pane still');
      }

      await wheel(4, feedPosition, railPosition);
      await wheel(2556, railPosition, feedPosition);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    for (final width in [900.0, 1024.0, 1440.0, 1920.0, 2560.0, 3840.0]) {
      for (final signed in [false, true]) {
        for (final brightness in width == 1440
            ? Brightness.values
            : [signed ? Brightness.light : Brightness.dark]) {
          for (final locale in width == 1440
              ? [const Locale('en'), const Locale('sl')]
              : [Locale(signed ? 'sl' : 'en')]) {
            testWidgets('board width=$width signed=$signed $brightness $locale',
                (tester) async {
              tester.platformDispatcher.accessibilityFeaturesTestValue =
                  const FakeAccessibilityFeatures(disableAnimations: true);
              addTearDown(tester
                  .platformDispatcher.clearAccessibilityFeaturesTestValue);
              final backend = _FakeBackend([
                {
                  ..._photoPost(),
                  'subjects': [
                    {
                      'type': 'artwork',
                      'id': 'art-mural',
                      'title': 'Mural by the river'
                    }
                  ]
                }
              ]);
              final errors = await _pumpCommunity(tester,
                  size: Size(width, 1030),
                  brightness: brightness,
                  locale: locale,
                  signedIn: signed ? _owner() : null,
                  backend: backend);
              await _letFeedLoadUntil(tester,
                  () => find.byType(CommunityPostCard).evaluate().isNotEmpty);
              await _letFeedLoad(tester);
              final sections = tester.widget<CommunityFeedSections>(
                  find.byType(CommunityFeedSections));
              final localization = AppLocalizations.of(
                tester.element(find.byType(DesktopCommunityScreen)),
              )!;
              expect(
                localization.desktopCommunitySortHybrid,
                locale.languageCode == 'sl' ? 'Mešano' : 'Mixed',
              );
              expect(sections.selectedIndex, signed ? 1 : 0);
              expect(find.byType(ContextualContributionCard),
                  signed ? findsNothing : findsOneWidget);
              final composer = tester
                  .getRect(find.byKey(const Key('desktop-feed-composer')));
              final media =
                  tester.getRect(find.byType(CommunityPostMediaCarousel));
              final caption = tester.getRect(find.byType(CommunityPostCaption));
              final action =
                  tester.getRect(inDesktopCard(glyph(KubusGlyph.like)));
              final rail =
                  tester.getRect(find.byKey(const Key('desktop-feed-rail')));
              final frameWidth = width.clamp(0.0, 1440.0);
              final origin = (width - frameWidth) / 2;
              final line = origin + 40 + (frameWidth - 80 + 21) / 3;
              final island = tester.getRect(find.byType(KubusUprightIslands));
              // Ruling R1: literal window margins (40 from 1024 px, 21 below),
              // not the shared helper.
              expect(island.left, width >= 1024 ? 40 : 21);
              expect(tester.getSize(find.byType(DesktopCommunityScreen)).width,
                  width);
              expect(
                  MediaQuery.sizeOf(
                          tester.element(find.byType(DesktopCommunityScreen)))
                      .width,
                  width);
              final expectedWidth = width == 900
                  ? width - 40 - line
                  : (1440 - 80 + 21) * 5 / 12 - 21;
              expect(composer.left, closeTo(line, .01));
              expect(composer.top, closeTo(40, .01));
              expect(media.left, closeTo(line, .01));
              expect(media.width, closeTo(expectedWidth, .01));
              expect(media.height, closeTo(expectedWidth * 380 / 554, .1));
              expect(caption.left, closeTo(line, .01));
              expect(action.top, greaterThanOrEqualTo(media.bottom));
              expect(action.bottom, lessThanOrEqualTo(caption.top));
              expect(
                  tester
                      .getTopLeft(find
                          .textContaining('Mural by the river',
                              findRichText: true)
                          .first)
                      .dy,
                  greaterThanOrEqualTo(caption.bottom));
              if (width >= 1440) {
                final sectionsRect =
                    tester.getRect(find.byType(CommunityFeedSections));
                expect(sectionsRect.left,
                    closeTo(line - (1440 - 80 + 21) / 4, .01));
                expect(sectionsRect.left - origin,
                    closeTo(KubusGrid.forWidth(frameWidth).titleX, .01));
                if (!signed) {
                  final l = AppLocalizations.of(
                      tester.element(find.byType(DesktopCommunityScreen)))!;
                  final invitation =
                      tester.getRect(find.byType(ContextualContributionCard));
                  expect(invitation.left, closeTo(media.left, .01));
                  expect(invitation.right, closeTo(media.right, .01));
                  expect(invitation.top, greaterThan(media.bottom));
                  final link = find.byKey(const Key('contribution_flat_link'));
                  expect(tester.getSize(link).height, greaterThanOrEqualTo(48));
                  final label = tester
                      .widget<Text>(find.descendant(
                          of: link, matching: find.byType(Text)))
                      .textSpan!;
                  expect(label.toPlainText(), '+\u00a0${l.contributionJoin}');
                  expect(label.style?.decoration, TextDecoration.underline);
                  expect(
                      tester
                          .widget<Text>(find.text(l.contributionBody))
                          .style
                          ?.fontSize,
                      17);
                }
                expect(rail.left, closeTo(media.right + 21, .01));
                expect(rail.top, 40);
              } else {
                expect(rail.right, lessThan(line));
                expect(
                    rail.top,
                    greaterThan(tester
                        .getBottomLeft(find.byType(CommunityFeedSections))
                        .dy));
              }
              expect(errors, isEmpty);
              expect(tester.takeException(), isNull);
              await _closeFeed(tester);
            });
          }
        }
      }
    }

    for (final signed in [false, true]) {
      testWidgets(
          'scrolled words go under the writing field itself, signed=$signed',
          (tester) async {
        final errors = await _pumpCommunity(tester,
            size: const Size(1440, 900),
            signedIn: signed ? _owner() : null,
            backend: _FakeBackend([
              for (var i = 1; i <= 6; i++) _photoPost(id: 'post-$i'),
            ])
              ..groups = [
                {'id': 'g', 'name': 'River', 'isPublic': true, 'isMember': true}
              ]);
        await _letFeedLoad(tester);
        final l = AppLocalizations.of(
            tester.element(find.byType(DesktopCommunityScreen)))!;
        final composer = find.byKey(const Key('desktop-feed-composer'));
        for (final tab in [
          l.communityForYouTab,
          l.communityGroupsTab,
          l.communityArtTab,
        ]) {
          await tester.tap(find.text(tab).first);
          await _letFeedLoad(tester);
          final field = tester.getRect(composer).bottom;
          final lists = find.descendant(
              of: find.byType(TabBarView), matching: find.byType(ListView));
          expect(lists, findsWidgets, reason: tab);
          // The list begins at the field; its first line 34 px under it.
          expect(tester.getRect(lists.first).top, closeTo(field, .01),
              reason: tab);
          final padding =
              tester.widget<ListView>(lists.first).padding! as EdgeInsets;
          expect(padding.top, 34, reason: tab);
        }
        await tester.tap(find.text(l.communityForYouTab).first);
        await _letFeedLoad(tester);
        expect(
            tester.getTopLeft(find.byType(CommunityPostCard).first).dy -
                tester.getRect(composer).bottom,
            closeTo(34, .01));
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    testWidgets('groups say in words that they load, on the column',
        (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final hub = _FirstLoadHub();
      addTearDown(hub.dispose);
      await _pumpCommunity(tester,
          size: const Size(1440, 900),
          hub: hub,
          backend: _FakeBackend([_photoPost()]));
      await _letFeedLoad(tester);
      final l = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      await tester.tap(find.text(l.communityGroupsTab).first);
      await _letFeedLoad(tester);
      final field =
          tester.getRect(find.byKey(const Key('desktop-feed-composer')));
      final words = tester.getRect(find.descendant(
          of: find.byType(TabBarView),
          matching: find.text(l.desktopCommunityLoadingGroupsLabel)));
      expect(words.left, closeTo(field.left, .01));
      expect(words.top - field.bottom, closeTo(34, .01));
      await _closeFeed(tester);
    });

    testWidgets('board leaves the open map and its island at the window edge',
        (tester) async {
      for (final width in [1440.0, 1920.0, 2560.0, 3840.0]) {
        await tester.binding.setSurfaceSize(Size(width, 1030));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const map = Key('map');
        const island = Key('map-island');
        await tester.pumpWidget(const MaterialApp(
            home: DesktopShellFrame(
          fullWidth: true,
          island: SizedBox(key: island),
          child: SizedBox(key: map),
        )));
        expect(tester.getSize(find.byKey(map)).width, width);
        expect(tester.getTopLeft(find.byKey(island)).dx, 40);
      }
    });

    for (final signed in [false, true]) {
      testWidgets('board populated sections show real rows, signed=$signed',
          (tester) async {
        final backend = _FakeBackend([_photoPost()])
          ..groups = <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'board-group',
              'name': 'River painters',
              'isPublic': true,
              'isMember': signed,
              'memberCount': 5,
            },
          ]
          ..artists = <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'board-artist',
              'walletAddress': 'board-artist-wallet',
              'username': 'klara',
              'displayName': 'Klara Svit',
            },
          ]
          ..trendingTags = <Map<String, dynamic>>[
            <String, dynamic>{'tag': 'river', 'count': 4},
          ];
        final errors = await _pumpCommunity(
          tester,
          size: const Size(1440, 1300),
          backend: backend,
          signedIn: signed ? _owner() : null,
        );
        await _letFeedLoad(tester);
        final l = AppLocalizations.of(
            tester.element(find.byType(DesktopCommunityScreen)))!;
        if (signed) {
          await tester.tap(find.text(l.communityForYouTab));
          await _letFeedLoad(tester);
        }
        Finder entry(String text) => find.descendant(
            of: find.byKey(const Key('desktop-feed-rail')),
            matching: find.text(text));
        expect(find.byTooltip(l.messagesTitle), findsOneWidget);
        for (final visible in <String>[
          l.desktopCommunityTrendingTitle,
          '#river',
          l.desktopCommunityWhoToFollowTitle,
          'Klara Svit',
          signed
              ? l.desktopCommunityYourGroups
              : l.desktopCommunityActiveCommunitiesTitle,
          'River painters',
        ]) {
          expect(entry(visible), findsOneWidget, reason: visible);
        }
        for (final absent in [
          l.desktopCommunityNoTags,
          l.desktopCommunityNoSuggestions,
          l.desktopCommunityNoCommunitiesFoundLabel
        ]) {
          expect(entry(absent), findsNothing, reason: absent);
        }
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final width in <double>[1280, 1440]) {
        testWidgets(
            'desktop Feed reads tools first and names its actions $locale $width',
            (tester) async {
          final semantics = tester.ensureSemantics();
          final backend = _FakeBackend(const [])
            ..groups = <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'named-board-group',
                'name': 'River painters',
                'isPublic': true,
                'isMember': false,
                'memberCount': 5,
              },
            ]
            ..artists = <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'named-board-artist',
                'walletAddress': 'named-board-artist-wallet',
                'username': 'klara',
                'displayName': 'Klara Svit',
              },
            ]
            ..trendingTags = <Map<String, dynamic>>[
              <String, dynamic>{'tag': 'river', 'count': 4},
              <String, dynamic>{'tag': 'museum', 'count': 2},
            ];
          final chat = _UnreadRailChat();
          final errors = await _pumpCommunity(
            tester,
            size: Size(width, 1200),
            locale: locale,
            backend: backend,
            signedIn: _owner(),
            chat: chat,
          );
          await _letFeedLoad(tester);
          final l10n = AppLocalizations.of(
              tester.element(find.byType(DesktopCommunityScreen)))!;
          await tester.tap(find.text(l10n.communityForYouTab));
          await _letFeedLoad(tester);

          final unread = l10n.messagesUnreadCount(2);
          final messagesName = '${l10n.messagesTitle}, $unread';
          expect(find.bySemanticsLabel(messagesName), findsOneWidget);
          expect(
              find.bySemanticsLabel(
                  RegExp('^Maja Kos,.*${RegExp.escape(unread)}')),
              findsOneWidget,
              reason: 'the unread count belongs to its conversation row');
          expect(find.bySemanticsLabel(RegExp(r'^Thread 1')), findsOneWidget,
              reason: 'a read row keeps its existing name');
          chat.clearUnread();
          await tester.pump();
          expect(find.bySemanticsLabel(messagesName), findsNothing);
          expect(find.bySemanticsLabel(l10n.messagesTitle), findsOneWidget);
          expect(find.bySemanticsLabel(RegExp(r'^Maja Kos')), findsOneWidget);
          expect(
              find.bySemanticsLabel(
                  RegExp('^Maja Kos,.*${RegExp.escape(unread)}')),
              findsNothing);

          final viewMessages =
              l10n.desktopCommunityViewAllSection(l10n.messagesTitle);
          final viewCommunities = l10n.desktopCommunityViewAllSection(
              l10n.desktopCommunityActiveCommunitiesTitle);
          expect(find.bySemanticsLabel(viewMessages), findsOneWidget);
          expect(find.bySemanticsLabel(viewCommunities), findsOneWidget);
          for (final tag in <String>['#river', '#museum']) {
            expect(
                find.bySemanticsLabel(l10n.desktopCommunityAddTagToPost(tag)),
                findsOneWidget,
                reason: tag);
          }
          for (final section in <String>[
            l10n.desktopCommunityTrendingTitle,
            l10n.desktopCommunityWhoToFollowTitle,
            l10n.messagesTitle,
            l10n.desktopCommunityActiveCommunitiesTitle,
          ]) {
            final heading = tester.getSemantics(find.text(section).first);
            expect(heading.flagsCollection.isHeader, isTrue, reason: section);
            expect(heading.headingLevel, 2, reason: section);
          }
          expect(
              find.bySemanticsLabel(l10n.desktopCommunityRefreshSection(
                  l10n.desktopCommunityTrendingTitle)),
              findsOneWidget);
          expect(
              find.bySemanticsLabel(l10n.desktopCommunityRefreshSection(
                  l10n.desktopCommunityWhoToFollowTitle)),
              findsOneWidget);

          final spoken = readingOrder(tester);
          expectInOrder(spoken, <Pattern>[
            l10n.commonSearch,
            RegExp('^${RegExp.escape(l10n.messagesTitle)}'),
            l10n.communityFabNewPost,
            l10n.commonFeed,
            l10n.communityForYouTab,
          ]);
          final tabs = await tabOrder(tester, 40);
          expectInOrder(tabs, <Pattern>[
            l10n.commonSearch,
            RegExp('^${RegExp.escape(l10n.messagesTitle)}'),
            l10n.communityFabNewPost,
            l10n.communityForYouTab,
          ]);
          final reverseTabs = <String>[];
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          for (var i = 0; i < 6; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            final focused = [
              for (final node in spokenNodes(tester))
                if (node.flagsCollection.isFocused == Tristate.isTrue) node,
            ];
            reverseTabs.add(focused.isEmpty
                ? ''
                : focused.last.label.isEmpty
                    ? focused.last.tooltip
                    : focused.last.label);
          }
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          // The first step back leaves the last stop.
          expect(reverseTabs, tabs.reversed.skip(1).take(6).toList());
          expect(errors, isEmpty);
          semantics.dispose();
          await _closeFeed(tester);
          chat.dispose();
        });
      }
    }

    testWidgets(
        'board signed-in rail shows conversations, memberships and New group',
        (tester) async {
      final backend = _FakeBackend([_photoPost()])
        ..groups = [
          {
            'id': 'joined',
            'name': 'River painters',
            'isMember': true,
            'isPublic': true,
            'memberCount': 5
          },
          {
            'id': 'open',
            'name': 'Potters',
            'isMember': false,
            'isPublic': true,
            'memberCount': 6
          },
        ];
      final chat = _RailChat();
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 1300),
          signedIn: _owner(),
          backend: backend,
          chat: chat);
      await _letFeedLoad(tester);
      final l = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      final rail = find.byKey(const Key('desktop-feed-rail'));
      Finder entry(String text) =>
          find.descendant(of: rail, matching: find.text(text));
      for (final label in [
        l.messagesTitle,
        'Thread 1',
        // A conversation of two carries the other person's name; an address
        // is never one.
        'Maja Kos',
        l.collabUnknownSender,
        l.desktopCommunityYourGroups,
        l.desktopCommunityNewGroup,
        'River painters',
        l.desktopCommunityActiveCommunitiesTitle,
        'Potters'
      ]) {
        expect(entry(label), findsOneWidget, reason: label);
      }
      expect(entry('Thread 4'), findsNothing);
      await tester.tap(entry(l.desktopCommunityNewGroup));
      await _settleTabs(tester);
      expect(find.byType(CommunityGroupForm), findsOneWidget);
      expect(find.text(l.communityCreateGroupNameLabel), findsOneWidget);
      expect(
          find.byKey(const ValueKey('community_group_name')), findsOneWidget);
      await tester.tap(find.byTooltip(l.commonClose).last);
      await _settleTabs(tester);
      expect(find.byType(CommunityGroupForm), findsNothing);
      expect(rail, findsOneWidget);
      // On Groups: the shared search hint, and no second way to make a group
      // in the create options.
      await tester.tap(find.text(l.communityGroupsTab));
      await _settleTabs(tester);
      final groupsSearch =
          tester.widget<TextField>(find.byType(TextField).first);
      expect(groupsSearch.decoration!.hintText, l.communityGroupsSearchHint);
      // The column lists the groups itself: the rail keeps the conversations
      // and repeats neither the groups nor their creation.
      expect(entry(l.messagesTitle), findsOneWidget);
      for (final repeated in [
        l.desktopCommunityYourGroups,
        l.desktopCommunityNewGroup,
        'River painters',
        l.desktopCommunityActiveCommunitiesTitle,
        'Potters'
      ]) {
        expect(entry(repeated), findsNothing, reason: repeated);
      }
      expect(find.text(l.commonCreate), findsOneWidget);
      await tester.tap(find.byTooltip(l.communityFabNewPost));
      await tester.pump();
      expect(find.text(l.desktopCommunityCreateOptionCreateGroup), findsNothing,
          reason: 'Create beside the search is the one action here');
      expect(
          find.text(l.desktopCommunityCreateOptionGroupPost), findsOneWidget);
      // The same control folds the options away again.
      await tester.tap(find.byTooltip(l.communityFabNewPost));
      await _settleTabs(tester);
      expect(errors, isEmpty);
      await _closeFeed(tester);
      chat.dispose();
    });

    testWidgets(
        'board text-only post, search, AR and independent timeline orders',
        (tester) async {
      final backend = _FakeBackend([
        {
          ..._photoPost(),
          'imageUrl': null,
          'tags': ['tram']
        },
        {
          ..._photoPost(id: 'other'),
          'imageUrl': null,
          'content': 'Ceramic relief',
          'authorName': 'Bo Kralj'
        }
      ]);
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 1300), backend: backend);
      await _letFeedLoad(tester);
      final l = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      expect(
          tester.getTopLeft(inDesktopCard(glyph(KubusGlyph.like))).dy,
          greaterThan(tester
              .getBottomLeft(find.byType(CommunityPostCaption).first)
              .dy));
      await tester.tap(find.byTooltip(l.commonSearch));
      await _settleTabs(tester);
      for (final (query, id) in [
        ('Ceramic', 'other'),
        ('Ana', 'post-1'),
        ('#tram', 'post-1')
      ]) {
        await tester.enterText(find.byType(TextField).first, query);
        await _settleTabs(tester);
        expect(
            tester
                .widget<CommunityPostCard>(find.byType(CommunityPostCard))
                .post
                .id,
            id);
      }
      await tester.tap(find.byTooltip(l.commonClose).first);
      await _settleTabs(tester);
      expect(find.byType(CommunityPostCard), findsNWidgets(2));
      await tester.tap(find.text(l.desktopCommunityFilterArOnly));
      await _letFeedLoad(tester);
      expect(backend.postRequests.last, contains('arOnly=true'));
      await tester.tap(find.text(l.desktopCommunityFilterAllPosts));
      await _letFeedLoad(tester);
      expect(backend.postRequests.last, isNot(contains('arOnly=true')));
      for (final (label, mode) in [
        (l.desktopCommunitySortRecent, 'recent'),
        (l.desktopCommunitySortTop, 'popularity'),
        (l.desktopCommunitySortHybrid, 'hybrid')
      ]) {
        await tester.tap(find.byTooltip(l.desktopCommunitySortTitle));
        await _settleTabs(tester);
        await tester.tap(find.text(label).last);
        await _settleTabs(tester);
        await _letFeedLoad(tester);
        expect(backend.postRequests.last, contains('sort=$mode'));
        if (mode == 'recent') {
          await tester.tap(find.text(l.communityFollowingTab));
          await _letFeedLoad(tester);
          expect(find.text(l.desktopCommunitySortHybrid), findsOneWidget);
          await tester.tap(find.text(l.communityForYouTab));
          await _letFeedLoad(tester);
          expect(find.text(label), findsOneWidget);
        }
      }
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets(
        'board count targets open likes, replies and reposts below the post',
        (tester) async {
      final backend = _FakeBackend([
        {..._photoPost(), 'shareCount': 7}
      ])
        ..comments = [];
      BackendApiService().setAuthTokenForTesting('signed-in');
      addTearDown(() => BackendApiService().setAuthTokenForTesting(null));
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 1400), backend: backend);
      await _letFeedLoad(tester);
      final context = tester.element(find.byType(DesktopCommunityScreen));
      final l = AppLocalizations.of(context)!;
      await tester.tap(inDesktopCard(find.text('1')));
      await _settleTabs(tester);
      expect(
          tester
              .widget<CommunityPostCard>(find.byType(CommunityPostCard))
              .commentsExpanded,
          isTrue);
      await tester.tap(inDesktopCard(glyph(KubusGlyph.comment)).first);
      await _settleTabs(tester);
      for (final (target, title) in [
        (find.text('3'), l.communityPostLikesTitle),
        (find.text('7'), l.communityRepostedByTitle),
        (glyph(KubusGlyph.repost), l.communityQuickRepostAction),
        (glyph(KubusGlyph.more), l.profileMoreOptionsTitle),
      ]) {
        await tester.tap(inDesktopCard(target));
        await _settleTabs(tester);
        expect(find.text(title), findsWidgets);
        if (context.mounted) Navigator.of(context).pop();
        await _settleTabs(tester);
      }
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    for (final glyphName in [KubusGlyph.share, KubusGlyph.save]) {
      testWidgets('board opens $glyphName from the post', (tester) async {
        final observer = _PushCounter();
        final errors = await _pumpCommunity(tester,
            size: const Size(1440, 1100),
            backend: _FakeBackend([_photoPost()]),
            observers: [observer]);
        await _letFeedLoad(tester);
        final before = observer.pushes;
        await tester.tap(inDesktopCard(glyph(glyphName)));
        await _settleTabs(tester);
        expect(observer.pushes, greaterThan(before));
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    testWidgets(
        'board guest join, compose, event save and tag draft use the sign-in gate',
        (tester) async {
      final backend = _FakeBackend([
        {
          ..._photoPost(),
          'tags': ['tram', 'TRAM'],
          'subjects': [
            {
              'type': 'event',
              'id': 'ev-1',
              'title': 'River walk',
              'startsAt':
                  DateTime.now().add(const Duration(days: 2)).toIso8601String()
            }
          ]
        }
      ]);
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 1300), backend: backend);
      await _letFeedLoad(tester);
      final l = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      final rail = find.byKey(const Key('desktop-feed-rail'));
      expect(
          find.descendant(
              of: rail, matching: find.text(l.desktopCommunityTagCount(1))),
          findsOneWidget);
      for (final target in [
        find.descendant(of: rail, matching: find.byTooltip(l.commonSave)),
        find.byTooltip(l.communityFabNewPost),
        find.byTooltip(l.desktopCommunityAddToPostTooltip).first,
        find.byKey(const Key('contribution_flat_link'))
      ]) {
        await tester.tap(target);
        await _settleTabs(tester);
        expect(find.text('Not now'), findsOneWidget);
        await tester.tap(find.text('Not now'));
        await _settleTabs(tester);
      }
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('board signed-in tag opens the draft with the chosen tag',
        (tester) async {
      final backend = _FakeBackend([
        {
          ..._photoPost(),
          'tags': ['tram']
        }
      ]);
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 1300), backend: backend, signedIn: _owner());
      await _letFeedLoad(tester);
      final l = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      await tester.tap(find.text(l.communityForYouTab));
      await _letFeedLoad(tester);
      await tester
          .tap(find.byTooltip(l.desktopCommunityAddToPostTooltip).first);
      await _settleTabs(tester);
      expect(
          tester
              .widgetList<TextField>(find.byType(TextField))
              .any((field) => field.controller?.text.trim() == '#tram'),
          isTrue);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('board rail opens Messages, Groups, and the ranked tag pane',
        (tester) async {
      final backend = _FakeBackend([
        {
          ..._photoPost(),
          'tags': ['tram']
        }
      ])
        ..groups = [
          {
            'id': 'river',
            'name': 'River painters',
            'isPublic': true,
            'memberCount': 10
          }
        ];
      final errors = await _pumpCommunity(tester,
          size: const Size(1440, 1500), backend: backend);
      await _letFeedLoad(tester);
      final l = AppLocalizations.of(
          tester.element(find.byType(DesktopCommunityScreen)))!;
      // Messages is its own page now; Back returns to the board.
      await tester.tap(find.byTooltip(l.messagesTitle));
      await _settleTabs(tester);
      expect(find.byType(MessagesScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(MessagesScreen))).pop();
      await _settleTabs(tester);
      expect(find.byType(MessagesScreen), findsNothing);
      await tester.tap(find
          .descendant(
              of: find.byKey(const Key('desktop-feed-rail')),
              matching: find.text(l.commonViewAll))
          .last);
      await _settleTabs(tester);
      expect(find.byType(CommunityGroupCard), findsOneWidget);
      await tester.tap(find.byTooltip(l.communityFabNewPost));
      await _settleTabs(tester);
      expect(
          find.text(l.desktopCommunityCreateOptionGroupPost), findsOneWidget);
      // The same control folds the options away again.
      await tester.tap(find.text(l.communityForYouTab));
      await _settleTabs(tester);
      await tester.tap(find.descendant(
          of: find.byKey(const Key('desktop-feed-rail')),
          matching: find.text('#tram')));
      await _letFeedLoad(tester);
      expect(find.byKey(const ValueKey('tag-pane-tram')), findsOneWidget);
      expect(backend.postRequests.last, contains('tag=tram'));
      expect(tester.getTopLeft(find.byType(CommunityPostMediaCarousel)).dx,
          closeTo(40 + (1440 - 80 + 21) / 3, .01));
      // The count ends where the posts end, and the one Refresh is the one
      // beside the feed.
      final tagPane = find.byKey(const ValueKey('tag-pane-tram'));
      expect(
          tester
              .getTopRight(find.descendant(
                  of: tagPane,
                  matching: find.text(l.desktopCommunityTagCount(1))))
              .dx,
          closeTo(tester.getTopRight(tagPane).dx - 13, 1));
      expect(
          find.descendant(
              of: tagPane, matching: find.byTooltip(l.commonRefresh)),
          findsNothing);
      await tester.tap(find.text(l.desktopCommunityFilterArOnly));
      await _letFeedLoad(tester);
      expect(backend.postRequests.last, contains('arOnly=true'));
      await tester.tap(find
          .descendant(
              of: find.byType(CommunityFeedSections),
              matching: find.text(l.communityFollowingTab))
          .first);
      await _letFeedLoad(tester);
      expect(find.byKey(const ValueKey('tag-pane-tram')), findsNothing);
      expect(find.byType(CommunityPostCard), findsOneWidget);
      await tester.tap(find.text(l.communityForYouTab));
      await _letFeedLoad(tester);
      await tester.tap(find.descendant(
          of: find.byKey(const Key('desktop-feed-rail')),
          matching: find.text('#tram')));
      await _letFeedLoad(tester);
      // Inside the shell the rail has the one Back (R65): it closes the pane.
      expect(find.byTooltip(l.desktopCommunityBackToFeedTooltip), findsNothing);
      await tester.tap(find.byTooltip(l.commonBack));
      await _letFeedLoad(tester);
      expect(find.byKey(const ValueKey('tag-pane-tram')), findsNothing);
      expect(find.byTooltip(l.commonBack), findsNothing);
      expect(find.byType(CommunityPostCard), findsOneWidget);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    // DesktopBreakpoints.isDesktop: width >= 900.
    for (final width in <double>[900, 1440]) {
      testWidgets('at ${width.toInt()} px', (tester) async {
        final errors = await _pumpCommunity(tester, size: Size(width, 900));
        expect(find.byType(CommunityScreen), findsNothing);
        final desktop = find.byType(DesktopCommunityScreen);
        expect(desktop, findsOneWidget);
        expect(find.byType(CommunityFeedSections), findsOneWidget);
        expect(find.byType(KubusSquareTitle), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(errors, isEmpty);
        await tester.pumpWidget(const SizedBox());
      });
    }

    for (final entry in <({Locale locale, String note, String otherNote})>[
      (
        locale: const Locale('en'),
        note: 'Pinned: For you',
        otherNote: 'Pinned: Discover',
      ),
      (
        locale: const Locale('sl'),
        note: 'Pripeto: Zate',
        otherNote: 'Pripeto: Odkrij',
      ),
    ]) {
      // These assert the screen's own wiring (`pinnedSurfaceName` on the
      // desktop Community card) only: the harness has no `DesktopShellScope`,
      // so the card's shell default is off here and cannot hide a missing
      // wiring. The shell default has its own test in the card's file.
      testWidgets(
          'a post pinned to discover names the desktop tab '
          '(${entry.locale.languageCode})', (tester) async {
        final backend = _FakeBackend([
          <String, dynamic>{
            ..._photoPost(id: 'post-pinned'),
            'feedPin': <String, dynamic>{
              'isPinned': true,
              'surface': 'discover',
            },
          },
        ]);
        await _pumpCommunity(
          tester,
          size: const Size(1440, 1000),
          locale: entry.locale,
          backend: backend,
        );
        await _letFeedLoadUntil(
          tester,
          () => find.byType(CommunityPostCard).evaluate().isNotEmpty,
        );
        final desktop = find.byType(DesktopCommunityScreen);
        expect(desktop, findsOneWidget);
        final card = find.descendant(
            of: desktop, matching: find.byType(CommunityPostCard));
        expect(card, findsWidgets);
        expect(find.descendant(of: card, matching: find.text(entry.note)),
            findsOneWidget);
        expect(find.descendant(of: card, matching: find.text(entry.otherNote)),
            findsNothing);
        await _closeFeed(tester);
      });
    }

    testWidgets('at 899 px the phone Feed takes over', (tester) async {
      final errors = await _pumpCommunity(tester, size: const Size(899, 900));
      expect(find.byType(DesktopCommunityScreen), findsNothing);
      expect(find.byType(CommunityScreen), findsOneWidget);
      expect(find.byType(CommunityFeedHeader), findsOneWidget);
      expect(errors, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
        'desktop startup does not read after its first page is disposed',
        (tester) async {
      final heldRead = Completer<void>();
      final backend = _FakeBackend(const [])
        ..holdNextPostRead = heldRead
        ..heldPostReadStarted = Completer<void>();
      final errors = await _pumpCommunity(
        tester,
        size: const Size(1440, 1000),
        backend: backend,
      );
      for (var frame = 0;
          frame < 30 && !backend.heldPostReadStarted!.isCompleted;
          frame++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(backend.heldPostReadStarted!.isCompleted, isTrue);
      final discoverReads = backend.postRequests
          .where((query) => query.contains('surface=discover'))
          .length;

      await tester.pumpWidget(const SizedBox());
      heldRead.complete();
      await _settleTabs(tester);

      expect(
        backend.postRequests
            .where((query) => query.contains('surface=discover'))
            .length,
        discoverReads,
      );
      expect(errors, isEmpty);
      expect(tester.takeException(), isNull);
    });

    for (final desktop in <bool>[false, true]) {
      testWidgets(
          'manual Discover survives hydration pending on first mount, desktop=$desktop',
          (tester) async {
        final backend = _FakeBackend(const []);
        final profile = _AnsweringProfileProvider(hydrationPending: true);
        addTearDown(profile.dispose);
        final size = desktop ? const Size(1440, 1000) : const Size(390, 844);
        final errors = await _pumpCommunity(
          tester,
          size: size,
          backend: backend,
          profile: profile,
        );
        await _letFeedLoad(tester);
        final screen = desktop
            ? find.byType(DesktopCommunityScreen)
            : find.byType(CommunityScreen);
        final l10n = AppLocalizations.of(tester.element(screen))!;
        final followingTab = l10n.communityFollowingTab;
        final discoverTab = l10n.communityForYouTab;
        int selected() => tester
            .widget<TabBarView>(find.byType(TabBarView))
            .controller!
            .index;

        expect(profile.isAccountProfileHydrationPending, isTrue);
        await tester.tap(find.text(followingTab));
        await _settleTabs(tester);
        await tester.tap(find.text(discoverTab));
        await _settleTabs(tester);
        expect(selected(), 0);

        profile.setOwnerAnswer(true);
        await tester.pump();
        await _settleTabs(tester);

        expect(selected(), 0,
            reason: 'hydration must keep the manually selected Discover tab');
        expect(errors, isEmpty);
        await _closeFeed(tester);
      });
    }

    testWidgets('a settled guest selection is not treated as profile hydration',
        (tester) async {
      final backend = _FakeBackend(const []);
      final profile = _AnsweringProfileProvider();
      addTearDown(profile.dispose);
      addTearDown(AccountSessionFixture.end);
      final errors = await _pumpCommunity(
        tester,
        size: const Size(390, 844),
        backend: backend,
        profile: profile,
      );
      await _letFeedLoad(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(CommunityScreen)),
      )!;
      int selected() =>
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;

      // The session has an owner event, but this fixture says profile
      // hydration has already settled without a profile for the owner.
      AccountSessionFixture.start(accountId: 'settled-guest-reset');
      await tester.pump();
      await _settleTabs(tester);
      expect(selected(), 0);

      await tester.tap(find.text(l10n.communityFollowingTab));
      await _settleTabs(tester);
      await tester.tap(find.text(l10n.communityForYouTab));
      await _settleTabs(tester);
      expect(selected(), 0);

      // The profile owner can settle to signed-in after a guest reset without
      // another feed reset. A completed guest state must not preserve this tap.
      profile.setOwnerAnswer(true);
      await tester.pump();
      await _settleTabs(tester);
      expect(selected(), 1);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });

    testWidgets('desktop Community follows the profile owner default',
        (tester) async {
      final backend = _FakeBackend(const []);
      final profile = ProfileProvider();
      addTearDown(profile.dispose);
      addTearDown(AccountSessionFixture.end);
      final account = _owner(suffix: 'desktop-default');
      final errors = await _pumpCommunity(
        tester,
        size: const Size(1440, 1000),
        backend: backend,
        profile: profile,
        signedIn: account,
      );
      await _letFeedLoad(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(DesktopCommunityScreen)),
      )!;
      int selected() =>
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;

      expect(selected(), 1);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isTrue);

      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      await tester.pump();
      await _settleTabs(tester);
      await _letFeedLoad(tester);

      expect(selected(), 0);
      expect(backend.postRequests.any((q) => q.contains('surface=discover')),
          isTrue);

      // Sign-in first announces the new account, then its owner publishes the
      // hydrated profile. Desktop follows the same two-step default as phone.
      backend.postRequests.clear();
      AccountSessionFixture.start(
        accountId: account.userId ?? account.id,
      );
      expect(profile.isSignedIn, isFalse);
      await tester.pump();
      await _settleTabs(tester);
      expect(selected(), 0);
      profile.setCurrentUser(account);
      expect(profile.isSignedIn, isTrue);
      await tester.pump();
      await _settleTabs(tester);
      await _letFeedLoad(tester);
      expect(selected(), 1);
      expect(backend.postRequests.any((q) => q.contains('surface=following')),
          isTrue);

      // A Discover choice made during profile hydration is honored on desktop
      // just as it is on phone.
      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      await tester.pump();
      await _settleTabs(tester);
      expect(selected(), 0);
      AccountSessionFixture.start(
        accountId: account.userId ?? account.id,
      );
      await tester.pump();
      await _settleTabs(tester);
      expect(profile.isSignedIn, isFalse);
      await tester.tap(find.text(l10n.communityFollowingTab));
      await _settleTabs(tester);
      await tester.tap(find.text(l10n.communityForYouTab));
      await _settleTabs(tester);
      profile.setCurrentUser(account);
      await tester.pump();
      await _settleTabs(tester);
      expect(selected(), 0);
      expect(errors, isEmpty);
      await _closeFeed(tester);
    });
  });
}

class _JoinCountingHub extends CommunityHubProvider {
  int joinCalls = 0;
  Completer<void>? answer;

  @override
  Future<CommunityGroupSummary> changeMembership(
      CommunityGroupSummary group) async {
    joinCalls++;
    await answer?.future;
    return group;
  }
}

/// What the feed asks the backend for, and what it answers. Only the community
/// posts route answers; every other route is a 404, as in the other feed tests.
class _FakeBackend {
  _FakeBackend(this.posts) : followingPosts = posts;

  List<Map<String, dynamic>> posts;
  List<Map<String, dynamic>> followingPosts;

  /// The Following feed reads the post list with `followingOnly`.
  bool followingByQuery = false;
  final List<String> postRequests = <String>[];
  final List<String> followingPostRequests = <String>[];
  final List<String> followingEventRequests = <String>[];
  final List<String> writes = <String>[];
  final FakeBlockServer blocks = FakeBlockServer();

  /// While set, the posts route waits for it (the loading state).
  Completer<void>? hold;
  Completer<void>? holdNextPostRead;
  Completer<void>? heldPostReadStarted;
  Completer<void>? holdBlockReads;
  Completer<void>? blockReadStarted;

  Completer<void>? socketPostLookupHold;
  Completer<void>? socketPostLookupStarted;
  bool waitingSocketPostLookup = false;

  /// While true, the posts route answers 500 (the failed-load state).
  bool failPosts = false;
  bool answerEmptyArtDiscoverySources = false;

  /// When set, the comments route of every post answers these.
  List<Map<String, dynamic>>? comments;

  /// While set, the comments route waits for it (the loading state).
  Completer<void>? holdComments;

  /// When set, the search suggestions route answers these.
  List<Map<String, dynamic>>? suggestions;

  /// When set, the trending-tags route answers these.
  List<Map<String, dynamic>>? trendingTags;
  bool repeatSecondPage = false;
  bool overlapSecondPage = false;

  /// While set, the suggestions route waits for it (the searching state).
  Completer<void>? holdSuggestions;

  /// When set, the groups route answers these.
  List<Map<String, dynamic>>? groups;
  List<Map<String, dynamic>>? artists;

  /// While true, the groups route answers 500 (the Groups error banner).
  bool failGroups = false;
  Completer<void>? holdGroups;
  bool waitingGroups = false;
  Completer<void>? creation;
  bool? createdPublic;
  int groupPostReads = 0;
  Completer<void>? holdGroupPosts;
  int stateReads = 0;
  final authenticatedDiscover = <bool>[];
  bool likedViewer = false;
  String? target;
  bool unliked = false;
  Completer<void>? holdFlags;
  Completer<void>? holdRepostDelete;
  Completer<void>? repostDeleteStarted;
  Completer<void>? holdSavedDelete;
  Completer<void>? savedDeleteStarted;
  Completer<void>? holdSavedPost;
  Completer<void>? savedPostStarted;
  int authenticatedGroups = 0;
  final groupPages = <String>[];

  Future<http.Response> handle(http.Request request) async {
    final blockAnswer = blocks.answer(request);
    if (blockAnswer != null) {
      final held = holdBlockReads;
      if (request.method == 'GET' && held != null) {
        holdBlockReads = null;
        if (!(blockReadStarted?.isCompleted ?? true)) {
          blockReadStarted!.complete();
        }
        await held.future;
      }
      return blockAnswer;
    }
    if (request.method != 'GET') {
      writes.add('${request.method} ${request.url.path}');
      if (request.method == 'DELETE' &&
          request.url.path.startsWith('/api/saved/community_post/')) {
        final held = holdSavedDelete;
        if (held != null) {
          holdSavedDelete = null;
          if (!(savedDeleteStarted?.isCompleted ?? true)) {
            savedDeleteStarted!.complete();
          }
          await held.future;
        }
        return http.Response('{}', 200);
      }
      if (request.method == 'DELETE' &&
          RegExp(r'^/api/community/posts/[^/]+/repost$')
              .hasMatch(request.url.path)) {
        final held = holdRepostDelete;
        if (held != null) {
          holdRepostDelete = null;
          if (!(repostDeleteStarted?.isCompleted ?? true)) {
            repostDeleteStarted!.complete();
          }
          await held.future;
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'success': true}),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      if (request.method == 'POST' && request.url.path == '/api/saved') {
        final held = holdSavedPost;
        if (held != null) {
          holdSavedPost = null;
          if (!(savedPostStarted?.isCompleted ?? true)) {
            savedPostStarted!.complete();
          }
          await held.future;
        }
        return http.Response(
            jsonEncode({'item': jsonDecode(request.body)}), 201,
            headers: {'content-type': 'application/json'});
      }
      if (request.url.path == '/api/groups' && creation != null) {
        createdPublic = jsonDecode(request.body)['isPublic'] as bool?;
        await creation!.future;
        return http.Response(
            jsonEncode({
              'data': {
                'id': 'g',
                'name': 'New river',
                'isPublic': createdPublic,
                'isOwner': true
              }
            }),
            201,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(
        jsonEncode(
            <String, dynamic>{'success': true, 'data': <String, dynamic>{}}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if ((likedViewer || target != null) &&
        request.url.path == '/api/community/interactions/state') {
      stateReads++;
      if (holdFlags != null) await holdFlags!.future;
      if (failPosts) return http.Response('{"success":false}', 500);
      return http.Response(
          jsonEncode({
            'data': {
              'posts': [
                if (target == null ||
                    (request.url.queryParameters['postIds'] ?? '')
                        .split(',')
                        .contains(target))
                  {
                    'id': target ?? 'post-1',
                    'isLiked': !unliked,
                    'isBookmarked': !unliked,
                    if (unliked) 'likeCount': 3
                  }
              ]
            }
          }),
          200,
          headers: {'content-type': 'application/json'});
    }
    if (request.url.path == '/api/community/posts/socket-post') {
      waitingSocketPostLookup = true;
      if (socketPostLookupStarted != null &&
          !socketPostLookupStarted!.isCompleted) {
        socketPostLookupStarted!.complete();
      }
      if (socketPostLookupHold != null) {
        await socketPostLookupHold!.future;
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'data': {
            ..._photoPost(id: 'socket-post'),
            'content': 'Late socket payload',
          },
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (request.url.path == '/api/community/posts') {
      postRequests.add(request.url.query);
      if (request.url.queryParameters['surface'] == 'discover') {
        authenticatedDiscover.add(request.headers.containsKey('authorization'));
      }
      List<Map<String, dynamic>>? heldPostsSnapshot;
      final nextHeldRead = holdNextPostRead;
      if (nextHeldRead != null) {
        holdNextPostRead = null;
        heldPostsSnapshot = List<Map<String, dynamic>>.of(posts);
        if (!(heldPostReadStarted?.isCompleted ?? true)) {
          heldPostReadStarted!.complete();
        }
        await nextHeldRead.future;
      }
      if (hold != null) await hold!.future;
      if (failPosts) return http.Response('{"success":false}', 500);
      final responsePosts = heldPostsSnapshot ??
          (followingByQuery &&
                  request.url.queryParameters['followingOnly'] == 'true'
              ? followingPosts
              : posts);
      final page =
          int.tryParse(request.url.queryParameters['page'] ?? '1') ?? 1;
      final limit =
          int.tryParse(request.url.queryParameters['limit'] ?? '24') ?? 24;
      if (repeatSecondPage && page == 2) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': responsePosts.take(limit).toList(),
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      final start = ((page - 1) * limit).clamp(0, responsePosts.length).toInt();
      final responseStart = overlapSecondPage && page == 2
          ? (start - 1).clamp(0, responsePosts.length).toInt()
          : start;
      final end = (start + limit).clamp(0, responsePosts.length).toInt();
      return http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'data': responsePosts.sublist(responseStart, end),
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (request.url.path == '/api/community/posts/following') {
      followingPostRequests.add(request.url.query);
      return http.Response(
        jsonEncode({
          'success': true,
          'data': followingPosts,
          'pagination': {'limit': 20, 'nextCursor': null},
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (request.url.path == '/api/institutions/following/events') {
      followingEventRequests.add(request.url.query);
      return http.Response(
        jsonEncode({
          'success': true,
          'events': <Object>[],
          'pagination': {'limit': 20, 'nextCursor': null},
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (answerEmptyArtDiscoverySources && request.url.path == '/api/artworks') {
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': <Object>[]}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (answerEmptyArtDiscoverySources &&
        request.url.path == '/api/exhibitions') {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'data': <String, Object>{'exhibitions': <Object>[]},
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (suggestions != null && request.url.path == '/api/search/suggestions') {
      if (holdSuggestions != null) await holdSuggestions!.future;
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': suggestions}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (request.url.path == '/api/community/tags/trending') {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'data': trendingTags ?? <Map<String, dynamic>>[],
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (artists != null && request.url.path == '/api/profiles/artists/list') {
      return http.Response(jsonEncode({'data': artists}), 200,
          headers: {'content-type': 'application/json'});
    }
    if (failGroups && request.url.path == '/api/groups') {
      final query = request.url.queryParameters;
      groupPages.add('${query['search']}:${query['page']}');
      return http.Response('{"success":false}', 500);
    }
    if (request.url.path == '/api/groups/g/posts') {
      groupPostReads++;
      if (holdGroupPosts != null) {
        await holdGroupPosts!.future;
        if (failGroups) return http.Response('{"success":false}', 500);
      }
      return http.Response(jsonEncode({'data': posts}), 200,
          headers: {'content-type': 'application/json'});
    }
    if (groups != null && request.url.path == '/api/groups') {
      if (request.headers.containsKey('authorization')) authenticatedGroups++;
      final query = request.url.queryParameters;
      groupPages.add('${query['search']}:${query['page']}');
      if (holdGroups != null) {
        waitingGroups = true;
        await holdGroups!.future;
        if (failGroups) return http.Response('{"success":false}', 500);
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': groups}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (comments != null &&
        RegExp(r'^/api/community/posts/[^/]+/comments$')
            .hasMatch(request.url.path)) {
      if (holdComments != null) await holdComments!.future;
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': comments}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.Response('{}', 404);
  }
}

Map<String, dynamic> _photoPost({String id = 'post-1'}) => <String, dynamic>{
      'id': id,
      'authorId': 'user-1',
      'authorName': 'Ana Umetnica',
      'content': 'A mural on the riverside wall.',
      'createdAt': DateTime.now()
          .subtract(const Duration(hours: 2))
          .toUtc()
          .toIso8601String(),
      'likeCount': 3,
      'commentCount': 1,
      'imageUrl': 'https://example.test/uploads/mural.jpg',
    };

UserProfile _owner({String suffix = '1'}) => UserProfile(
      id: 'user-owner-$suffix',
      userId: 'user-owner-$suffix',
      walletAddress: 'owner-wallet-$suffix',
      username: 'ana_kovac',
      displayName: 'Ana Kovac',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

/// Comment writes answer at once, reads after them never do; a like waits for
/// [likeAnswer].
class _FeedWriteApi implements BackendApiService {
  final likeAnswer = Completer<int?>();
  var likes = 0;
  var unlikes = 0;

  @override
  Future<Comment> createComment({
    required String postId,
    required String content,
    String? parentCommentId,
  }) async =>
      Comment(
        id: 'new-comment',
        authorId: 'user-owner-1',
        authorName: 'Ana Kovac',
        content: content,
        timestamp: DateTime.utc(2026, 12, 1),
      );

  @override
  Future<List<Comment>> getComments({
    required String postId,
    int page = 1,
    int limit = 50,
    bool allowSnapshot = true,
    void Function()? onSnapshot,
  }) =>
      Completer<List<Comment>>().future;

  @override
  Future<int?> likePost(String postId) {
    likes += 1;
    return likeAnswer.future;
  }

  @override
  Future<int?> unlikePost(String postId) async {
    unlikes += 1;
    return 3;
  }

  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const <String>[],
    Iterable<String> commentIds = const <String>[],
    Iterable<String> artworkIds = const <String>[],
  }) async =>
      const CommunityInteractionStateBatch();

  @override
  Future<List<CommunityLikeUser>> getPostLikes(
    String postId, {
    int limit = 50,
    int offset = 0,
  }) async =>
      const <CommunityLikeUser>[
        CommunityLikeUser(userId: 'someone', displayName: ''),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Chat is not under test: a signed-in feed would open a live socket.
class _RailChat extends _SilentChat {
  @override
  List<Conversation> get conversations => [
        Conversation(id: 'thread-1', title: 'Thread 1', lastMessage: 'Hello'),
        Conversation(
            id: 'thread-2',
            lastMessage: 'Hello',
            counterpartProfile: const ConversationMemberProfile(
                wallet: '', userId: 'user-maja', displayName: 'Maja Kos')),
        Conversation(
            id: 'thread-3',
            title: '9xQeWvG816bUx9EPjHmaT23yvVM2ZWbrrpZb9PusVFin',
            lastMessage: 'Hello'),
        Conversation(id: 'thread-4', title: 'Thread 4', lastMessage: 'Hello'),
      ];
}

class _UnreadRailChat extends _RailChat {
  Map<String, int> currentUnread = const <String, int>{'thread-2': 2};

  @override
  Map<String, int> get unreadCounts => currentUnread;

  void clearUnread() {
    currentUnread = const <String, int>{};
    notifyListeners();
  }
}

class _SilentChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}
}

class _UnreadNotifications extends NotificationProvider {
  _UnreadNotifications({required this.notifications, required this.messages});

  final int notifications;
  final int messages;

  @override
  int get unreadCount => notifications;

  @override
  int get messageUnreadCount => messages;
}

class _AnsweringProfileProvider extends ProfileProvider {
  _AnsweringProfileProvider({bool hydrationPending = false})
      : _hydrationPending = hydrationPending;

  bool _ownerAnswer = false;
  bool _hydrationPending;

  @override
  bool get isSignedIn => _ownerAnswer;

  @override
  bool get isAccountProfileHydrationPending => _hydrationPending;

  void setOwnerAnswer(bool signedIn, {bool hydrationPending = false}) {
    _ownerAnswer = signedIn;
    _hydrationPending = hydrationPending;
    notifyListeners();
  }
}

/// Lets the fake client's answers (which complete outside the test clock)
/// land and the feed draw them.
Future<void> _letFeedLoad(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets the fake client's answers land until [done] holds (bounded), for
/// screens that reload after a change and so need more than one round.
Future<void> _letFeedLoadUntil(
    WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets a tab change finish. The Art section keeps a loading animation going,
/// so this pumps a fixed time instead of waiting for the frame queue to empty.
Future<void> _settleTabs(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Tears the screen down and lets the debounce timers it started run out.
Future<void> _closeFeed(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

/// The one post of the routed Feed is the flat post: no card, full-width
/// media, counts beside the icons.
void _expectFlatRoutedPost(WidgetTester tester, {required double screenWidth}) {
  final card = find.byType(CommunityPostCard);
  expect(card, findsOneWidget);
  expect(tester.widget<CommunityPostCard>(card).flatFeed, isTrue);
  // No rounded bordered card, no gradient.
  for (final box in tester.widgetList<DecoratedBox>(
    find.descendant(of: card, matching: find.byType(DecoratedBox)),
  )) {
    final decoration = box.decoration;
    if (decoration is! BoxDecoration) continue;
    expect(
        decoration.border != null && decoration.borderRadius != null, isFalse);
    expect(decoration.gradient, isNull);
  }
  // The media runs the whole column: the screen minus the 21 px gutters.
  final media = find.byType(CommunityPostMediaCarousel);
  expect(media, findsOneWidget);
  expect(tester.getSize(media).width, screenWidth - 42);
  // The like count sits beside its icon, on the same row.
  final heart = find.descendant(of: card, matching: _glyph(KubusGlyph.like));
  final count = find.descendant(of: card, matching: find.text('3'));
  expect(count, findsOneWidget);
  expect(tester.getTopLeft(count).dx,
      greaterThan(tester.getTopRight(heart).dx - 1));
  expect((tester.getCenter(count).dy - tester.getCenter(heart).dy).abs(),
      lessThan(8));
}

Future<List<String>> _pumpCommunity(
  WidgetTester tester, {
  required Size size,
  Locale locale = const Locale('en'),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  _FakeBackend? backend,
  WalletProvider? wallet,
  CommunityArtDiscoveryProvider? discovery,
  CommunityInteractionsProvider? interactions,
  CommunityHubProvider? hub,
  CommunityCommentsProvider? comments,
  NotificationProvider? notifications,
  UserProfile? signedIn,
  CollabProvider? collab,
  ChatProvider? chat,
  ProfileProvider? profile,
  HomeFollowingProvider? followingProvider,
  Widget Function(Widget feed)? wrap,
  bool desktopShell = false,
  List<NavigatorObserver> observers = const <NavigatorObserver>[],
}) async {
  if (backend != null) {
    BackendApiService().setHttpClient(MockClient(backend.handle));
    addTearDown(() => BackendApiService().setHttpClient(http.Client()));
  }
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: desktopShell
        ? const DesktopShell(initialIndex: 2)
        : wrap == null
            ? Builder(builder: ShellRoutes.builders[ShellRoutes.community]!)
            : wrap(
                Builder(builder: ShellRoutes.builders[ShellRoutes.community]!)),
    size: size,
    locale: locale,
    textScale: textScale,
    brightness: brightness,
    signedInProfile: signedIn,
    profileProvider: profile,
    navigatorObservers: observers,
    extraProviders: [
      if (wallet != null)
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      if (collab != null)
        ChangeNotifierProvider<CollabProvider>.value(value: collab),
      if (chat != null) ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ChangeNotifierProvider(
          create: (_) => discovery ?? CommunityArtDiscoveryProvider()),
      if (interactions != null)
        ChangeNotifierProvider<CommunityInteractionsProvider>.value(
          value: interactions,
        ),
      if (hub != null)
        ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
      if (comments != null)
        ChangeNotifierProvider<CommunityCommentsProvider>.value(
            value: comments),
      if (notifications != null)
        ChangeNotifierProvider<NotificationProvider>.value(
            value: notifications),
      if (followingProvider != null)
        ChangeNotifierProvider<HomeFollowingProvider>.value(
            value: followingProvider),
      ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
      ChangeNotifierProvider(create: (_) => PresenceProvider()),
      ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
      ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
      if (desktopShell)
        ChangeNotifierProvider<DeepLinkProvider>(
            create: (_) => DeepLinkProvider()),
    ],
    settle: const Duration(milliseconds: 600),
  );
  FlutterError.onError = handler;
  return errors;
}

/// Whether the Feed's search field holds the keyboard focus.
bool _searchFieldHasFocus(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

/// Contract 12: squares have no radius, avatars included.
void _expectSquareAvatar(WidgetTester tester, Finder avatar) {
  final shape =
      find.descendant(of: avatar, matching: find.byType(AvatarWidget));
  expect(shape, findsOneWidget);
  expect(tester.widget<AvatarWidget>(shape).cornerRadiusFactor, 0);
  for (final clip in tester.widgetList<ClipRRect>(
      find.descendant(of: avatar, matching: find.byType(ClipRRect)))) {
    expect(clip.borderRadius, BorderRadius.zero);
  }
}

/// Contract 4.2: no text below 15 px. Every paragraph of text under [scope]
/// (icons aside: their glyph is a paragraph too) has a base size of 15 or
/// more, its spans included.
void _expectTextAtLeast15(WidgetTester tester, Finder scope) {
  final paragraphs =
      find.descendant(of: scope, matching: find.byType(RichText));
  var checked = 0;
  for (final element in paragraphs.evaluate()) {
    // An icon's glyph and an avatar's initials are pictures, not reading text.
    if (element.findAncestorWidgetOfExactType<Icon>() != null ||
        element.findAncestorWidgetOfExactType<AvatarWidget>() != null) {
      continue;
    }
    final paragraph = element.renderObject! as RenderParagraph;
    final root = paragraph.text;
    expect(root.style?.fontSize, isNotNull,
        reason: 'no size on "${root.toPlainText()}"');
    root.visitChildren((span) {
      final size = span.style?.fontSize;
      if (size != null) {
        expect(size, greaterThanOrEqualTo(15),
            reason: '"${root.toPlainText()}" is $size px');
      }
      return true;
    });
    checked++;
  }
  expect(checked, greaterThan(0), reason: 'no text found under $scope');
}

/// The family's loading tiles on a flat surface: a fixed square with no radius
/// (contract 12), in the active role.
void _expectSquareLoading(WidgetTester tester, Finder loading) {
  expect(loading, findsOneWidget);
  expect(tester.widget<InlineLoading>(loading).color,
      KubusColorRoles.of(tester.element(loading)).active);
  final size = tester.getSize(loading);
  expect(size.width, size.height, reason: 'a square, not a strip');
  final clip = find.descendant(of: loading, matching: find.byType(ClipRRect));
  expect(clip, findsOneWidget);
  expect(tester.widget<ClipRRect>(clip).borderRadius, BorderRadius.zero);
  expect(find.descendant(of: loading, matching: find.byType(ClipOval)),
      findsNothing);
}

/// Controls are square (contract 12): the icon button's ink is a square, not
/// Material's circle.
void _expectSquareInk(WidgetTester tester, Finder iconButton) {
  final shape = tester
      .widget<IconButton>(iconButton)
      .style
      ?.shape
      ?.resolve(<WidgetState>{WidgetState.hovered});
  expect(shape, isA<RoundedRectangleBorder>(),
      reason: 'a default IconButton draws a round highlight');
  expect((shape! as RoundedRectangleBorder).borderRadius, BorderRadius.zero);
}

// The second read needs the same public Art sources as the first, independent
// of the device location and caches left by other widget tests.
/// An Art section already loaded with [posts].
Future<CommunityArtDiscoveryProvider> _discoveryOf(List<CommunityPost> posts,
    {bool repeatSources = false}) async {
  final discovery =
      repeatSources ? RepeatArtSources() : CommunityArtDiscoveryProvider();
  await discovery.refresh(_artDiscoverySources(posts));
  return discovery;
}

ArtDiscoverySources _artDiscoverySources(List<CommunityPost> posts) =>
    ArtDiscoverySources(
      artFeed: (lat, lng, radius, {int limit = 30}) async => const [],
      publicPosts: ({int limit = 30}) async => posts,
      artworks: () async => const <Artwork>[],
      exhibitions: (location, radius) async => const <Exhibition>[],
      signals: () async => ArtDiscoverySignals.none,
      selectedArea: () => null,
      mapCenter: () => null,
      deviceLocation: ({required bool prompt}) async => null,
      savedLocation: () async => null,
      saveLocation: (l) async {},
    );

class _SlowThread implements BackendApiService {
  Completer<List<Comment>>? afterSwitch;
  Completer<void>? writeGate;
  bool lost = false;
  int writes = 0;
  final first = Completer<List<Comment>>();
  final refresh = Completer<List<Comment>>();
  int reads = 0;
  Comment row(int n) => Comment(
      id: 'c$n',
      authorId: 'user-9',
      authorWallet: n == 4 ? 'owner-wallet-1' : null,
      authorName: 'Bor',
      content: n == 4 ? 'Fourth' : 'row $n',
      timestamp: DateTime.utc(2020));
  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const [],
    Iterable<String> commentIds = const [],
  }) async =>
      CommunityInteractionStateBatch(comments: {
        for (final id in commentIds)
          id: CommunityEntityInteractionState(
              id: id, isLiked: AccountIdentity.accountKey.isNotEmpty)
      });
  @override
  Future<List<Comment>> getComments(
          {required String postId,
          int page = 1,
          int limit = 50,
          bool allowSnapshot = true,
          void Function()? onSnapshot}) =>
      switch (++reads) {
        1 => first.future,
        2 => refresh.future,
        3 when afterSwitch != null => afterSwitch!.future,
        _ => Future.value([row(1), row(4)])
      };
  @override
  Future<Comment> createComment(
      {required String postId,
      required String content,
      String? parentCommentId}) async {
    writes++;
    await writeGate?.future;
    if (lost) throw TimeoutException('lost');
    return row(4);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NamedReplyThread extends _SlowThread {
  @override
  Comment row(int n) => Comment(
        id: 'c$n',
        authorId: 'reply-user-$n',
        authorName: n == 1 ? 'Maja' : 'Neža',
        content: 'Reply target $n',
        timestamp: DateTime.utc(2026, 12, 1, 10, n),
      );
}

/// Comments that can fail to load, with what they say then.
class _Comments extends CommunityCommentsProvider {
  String? _failure;

  void fail(String? failure) {
    _failure = failure;
    notifyListeners();
  }

  @override
  String? errorForPost(String postId) => _failure;
}

/// A hub whose first page of groups has not answered yet.
class _FirstLoadHub extends CommunityHubProvider {
  @override
  bool get groupsInitialized => false;

  @override
  bool get groupsLoading => true;
}

/// A hub that is loading the next page of groups under the ones it has.
class _PagingHub extends CommunityHubProvider {
  @override
  void showDirectory() {}

  @override
  bool get groupsInitialized => true;

  @override
  bool get groupsLoading => true;

  @override
  List<CommunityGroupSummary> get discoverableGroups =>
      const <CommunityGroupSummary>[
        CommunityGroupSummary(
          id: 'g-river',
          name: 'River walkers',
          isPublic: true,
          ownerWallet: '',
          memberCount: 4,
          isMember: false,
          isOwner: false,
        ),
      ];
}

/// A hub that already holds a group search query.
class _SearchingHub extends CommunityHubProvider {
  _SearchingHub(this.query);

  final String query;

  @override
  String get requestedGroupSearchQuery => query;

  @override
  String get currentGroupSearchQuery => query;
}

/// [finder] inside the Feed's post card.
Finder inCard(Finder finder) =>
    find.descendant(of: find.byType(CommunityPostCard), matching: finder);

class _LinkWallet extends WalletProvider {
  _LinkWallet() : super(deferInit: true);
  String? _address;
  @override
  String? get currentWalletAddress => _address;
  void link() {
    _address = 'linked-wallet';
    notifyListeners();
  }
}

class _RestoreStore extends AuthCredentialStore {
  final token = Completer<String>();
  bool entered = false;
  @override
  Future<String?> readAccess() {
    entered = true;
    return token.future;
  }
}

String _sessionToken() {
  String part(Object json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return "${part({'alg': 'none'})}.${part({
        'user_id': '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f',
        'exp': DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000
      })}.sig";
}

class _PushCounter extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}
