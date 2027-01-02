import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop;
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';
import '../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // The saved marks ask for a session first; without this the second page
    // waits for the first one's read.
    FlutterSecureStorage.setMockInitialValues({});
    BackendApiService().resetCredentialStoreForTesting();
  });

  for (final (surface, size) in <(ProfileSurface, Size)>[
    (ProfileSurface.mobileOwner, const Size(390, 5000)),
    (ProfileSurface.desktopOwner, const Size(1440, 5000)),
  ]) {
    testWidgets('$surface without a wallet shows the posts of the account',
        (tester) async {
      const accountId = '10000000-0000-4000-8000-000000000096';
      // A wallet another account left on this device is nobody's here.
      SharedPreferences.setMockInitialValues({
        'wallet_address': ProfileFixtures.wallet,
        'walletAddress': ProfileFixtures.wallet,
      });
      final asked = <Map<String, String>>[];
      final paths = <String>[];
      final api = BackendApiService();
      api.setHttpClient(MockClient((request) async {
        final posts = request.url.path.endsWith('/community/posts');
        if (posts) asked.add(request.url.queryParameters);
        paths.add(request.url.path);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              if (posts && request.url.queryParameters['authorUserId'] != null)
                {
                  'id': 'post-1',
                  'content': 'Written without a wallet',
                  'authorUserId': accountId,
                  'author': {'userId': accountId, 'displayName': 'Ana'},
                  'createdAt': '2026-12-20T10:00:00Z',
                },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(id: accountId, isArtist: true),
        ownerWalletless: true,
        size: size,
      );
      final words = find.text('Written without a wallet');
      for (var i = 0; i < 20 && words.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(words, findsOneWidget);
      expect(asked, isNotEmpty);
      for (final query in asked) {
        expect(query['authorUserId'], accountId);
        expect(query.values, isNot(contains(ProfileFixtures.wallet)));
      }

      // Pulling down reads this account again, not the wallet left behind.
      final again = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator).first)
          .onRefresh();
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await again;
      expect(paths.where((path) => path.contains(ProfileFixtures.wallet)),
          isEmpty);
      expect(paths, contains('/api/profiles/me'));
    });
  }

  // The page is built anew for another account, so no list keeps a last answer.
  for (final (surface, size) in <(ProfileSurface, Size)>[
    (ProfileSurface.mobileOwner, const Size(390, 5000)),
    (ProfileSurface.desktopOwner, const Size(1440, 5000)),
  ]) {
    testWidgets('$surface drops the posts of one account when another signs in',
        (tester) async {
      const first = '10000000-0000-4000-8000-000000000096';
      const second = '10000000-0000-4000-8000-000000000097';
      final held = Completer<void>();
      final api = BackendApiService();
      api.setHttpClient(MockClient((request) async {
        final posts = request.url.path.endsWith('/community/posts');
        final author = request.url.queryParameters['authorUserId'];
        if (posts && author == second) await held.future;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              if (posts && author != null)
                {
                  'id': 'post-$author',
                  'content': author == first
                      ? 'Words of the first'
                      : 'Words of the second',
                  'authorUserId': author,
                  'author': {'userId': author, 'displayName': 'Somebody'},
                  'createdAt': '2026-12-20T10:00:00Z',
                },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      final provider = ProfileProvider();
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(id: first, isArtist: true),
        ownerWalletless: true,
        size: size,
        injectedProfileProvider: provider,
      );
      Future<void> until(Finder words) async {
        for (var i = 0; i < 30 && words.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await until(find.text('Words of the first'));
      expect(find.text('Words of the first'), findsOneWidget);

      final before = provider.currentUser!;
      AccountSessionFixture.start(accountId: second);
      provider.setCurrentUser(before.copyWith(id: second, userId: second));
      AccountIdentity.notifyListenersChanged();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CommunityPostCard), findsNothing,
          reason: 'the second account is still waiting for its own posts');
      held.complete();
      await until(find.text('Words of the second'));
      expect(find.text('Words of the second'), findsOneWidget);
      expect(find.text('Words of the first'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });
  }

  for (final (surface, screenType, size, shown) in <(
    ProfileSurface,
    Type,
    Size,
    int,
  )>[
    (
      ProfileSurface.mobileOwner,
      mobile.ProfileScreen,
      const Size(390, 5000),
      2,
    ),
    (
      ProfileSurface.desktopOwner,
      desktop.ProfileScreen,
      const Size(1440, 5000),
      3,
    ),
  ]) {
    testWidgets('$surface shows the latest posts as in the feed, not all',
        (tester) async {
      final wallet = ProfileFixtures.user().walletAddress ?? '';
      final api = BackendApiService();
      api.setHttpClient(MockClient((request) async {
        final posts = request.url.path.endsWith('/community/posts');
        final data = [
          if (posts)
            for (var i = 0; i < 5; i++)
              {
                'id': 'post-$i',
                'content': 'Door number $i',
                'walletAddress': wallet,
                'authorWallet': wallet,
                'author': wallet,
                'createdAt': DateTime.utc(2026, 12, 20 - i).toIso8601String(),
              },
        ];
        return http.Response(
          jsonEncode({'success': true, 'data': data}),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
      );
      // The posts wait for the saved marks, which are read from the device.
      for (var i = 0;
          i < 20 && find.text('Door number 0').evaluate().isEmpty;
          i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      final screen = find.byType(screenType);
      final l10n = AppLocalizations.of(tester.element(screen))!;

      final cards = find.byWidgetPredicate((w) => w is CommunityPostCard);
      expect(cards, findsNWidgets(shown));
      for (final card in tester.widgetList<CommunityPostCard>(cards)) {
        // R76: the one post card, in its profile row form.
        expect(card.onToggleLike, isNotNull);
        expect(card.onOpenComments, isNotNull);
        expect(card.onRepost, isNotNull);
        expect(card.onShare, isNotNull);
        expect(card.onToggleBookmark, isNotNull);
        expect(card.profileRow, isTrue);
      }
      expect(find.byType(KubusIdentityAvatar), findsNWidgets(shown));
      // The words stand on the title's edge; on desktop "Posts." is in the
      // word column and the words start where pictures start (R76).
      final title = find.byWidgetPredicate(
        (widget) =>
            widget is KubusSquareTitle &&
            widget.title == l10n.userProfilePostsTitle,
      );
      expect(
        tester.getTopLeft(find.text('Door number 0')).dx,
        closeTo(
          surface == ProfileSurface.desktopOwner
              ? ProfileOpeningGeometry.desktop(width: size.width).contentLeft
              : tester.getTopLeft(title).dx,
          1,
        ),
      );
      expect(find.text(l10n.userProfileViewAllPostsLabel), findsOneWidget);
      expect(
        find.descendant(of: screen, matching: find.byIcon(Icons.work_outline)),
        findsNothing,
      );
    });
  }
}
