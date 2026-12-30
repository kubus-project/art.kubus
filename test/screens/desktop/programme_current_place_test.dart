import 'package:art_kubus/screens/activity/advanced_analytics_screen.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/community/profile_posts_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

const _own = '00000000-0000-4000-8000-000000000001';
final _me = UserProfile(
  id: _own,
  userId: _own,
  walletAddress: '',
  username: 'me',
  displayName: 'Me',
  bio: '',
  avatar: '',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  for (final (name, page, place) in const <(String, Widget, KubusPlace)>[
    ('event', EventDetailScreen(eventId: 'event-1'), KubusPlace.map),
    (
      'exhibition',
      ExhibitionDetailScreen(exhibitionId: 'exhibition-1'),
      KubusPlace.map
    ),
    (
      'artwork',
      DesktopArtworkDetailScreen(artworkId: 'artwork-1'),
      KubusPlace.map
    ),
    (
      'collection',
      CollectionDetailScreen(collectionId: 'collection-1'),
      KubusPlace.map
    ),
    ('help', SupportCenterScreen(), KubusPlace.profile),
    (
      'figures',
      AdvancedAnalyticsScreen(
        statType: 'views',
        initialContext: AnalyticsExperienceContext.profile,
      ),
      KubusPlace.profile
    ),
    ('badges', AchievementsPage(), KubusPlace.profile),
    ('messages', MessagesScreen(), KubusPlace.community),
    ('post', PostDetailScreen(postId: 'post-1'), KubusPlace.community),
    ('updates', HomeUpdatesScreen(), KubusPlace.notifications),
    (
      'posts of a person',
      ProfilePostsScreen(userId: 'ana'),
      KubusPlace.community
    ),
    ('own posts', ProfilePostsScreen(userId: _own), KubusPlace.profile),
    (
      'own posts as others see them',
      ProfilePostsScreen(userId: _own, publicOnly: true),
      KubusPlace.profile
    ),
  ]) {
    testWidgets('16 the rail marks ${place.name} over the $name page',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final links = DeepLinkProvider();
      addTearDown(links.dispose);
      final prior = FlutterError.onError;
      await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        extraProviders: [ChangeNotifierProvider.value(value: links)],
        signedInProfile: name.startsWith('own') ? _me : null,
        child: const DesktopShell(),
      );
      var scope =
          tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
      // What a shared link does: Home beneath, the page on top.
      scope.pushScreen(DesktopSubScreen(title: name, child: page));
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      FlutterError.onError = prior;
      expect(
        tester
            .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
            .selected,
        {place},
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
    });
  }
}
