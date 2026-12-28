import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/community/profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop;
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      2,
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
        expect(card.profileRow, isTrue);
      }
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
