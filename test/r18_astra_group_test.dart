import 'dart:async';
import 'dart:convert';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/user_action_service.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'file:///G:/kubus-build-089/app-phone-feed-r2/test/support/product_surface_harness.dart';
import 'file:///G:/kubus-build-089/app-phone-feed-r2/test/support/account_session_fixture.dart';

const a = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const b = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';
void main() {
  for (final path in ['reopen', 'detail', 'like', 'late refusal']) {
    testWidgets('group $path', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final requests = <String>[];
      final gate = Completer<http.Response>();
      final api = BackendApiService()..resetCredentialStoreForTesting();
      final private = path == 'detail';
      var switched = false;
      api.setHttpClient(MockClient((r) async {
        final p = r.url.path;
        requests
            .add('${r.method} $p ${r.url.queryParameters["postIds"] ?? ""}');
        http.Response data(Object value) =>
            http.Response(jsonEncode({'success': true, 'data': value}), 200,
                headers: {'content-type': 'application/json'});
        if (p.endsWith('/groups')) {
          return data([
            if (!switched)
              {
                'id': 'g',
                'name': 'River',
                'isPublic': !private,
                'isMember': true
              }
          ]);
        }
        if (p.endsWith('/groups/g/posts')) {
          return data([
            if (!switched)
              {
                'id': 'post-a',
                'content': 'Only for A',
                'groupId': 'g',
                'authorName': 'Painter',
                'authorId': b
              }
          ]);
        }
        if (p.endsWith('/comments')) {
          return data([]);
        }
        if (p.endsWith('/state')) {
          return data({
            'posts': [
              {'id': 'post-a', 'isLiked': false, 'likeCount': 0}
            ]
          });
        }
        if (p.endsWith('/like')) {
          return gate.future;
        }
        return data([]);
      }));
      addTearDown(() {
        api.setHttpClient(http.Client());
        AccountSessionFixture.end();
      });
      final prev = FlutterError.onError;
      try {
        await pumpProductSurface(tester,
            child: GroupFeedScreen(
                group: CommunityGroupSummary(
                    id: 'g',
                    name: 'River',
                    isPublic: !private,
                    ownerWallet: '',
                    memberCount: 1,
                    isMember: true,
                    isOwner: false)),
            size: const Size(390, 1600),
            signedInProfile: UserProfile(
                id: 'profile-a',
                userId: a,
                walletAddress: '',
                username: 'person_a',
                displayName: 'Person A',
                avatar: '',
                bio: '',
                isArtist: false,
                isInstitution: false,
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026)));
      } finally {
        FlutterError.onError = prev;
      }
      Future<void> pump() async {
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump(const Duration(milliseconds: 80));
        }
      }

      await pump();
      final card = tester
          .widget<CommunityPostCard>(find.byType(CommunityPostCard).first);
      if (path == 'reopen') {
        final ctx = tester.element(find.byType(GroupFeedScreen));
        final hub = ctx.read<CommunityHubProvider>();
        final group =
            tester.widget<GroupFeedScreen>(find.byType(GroupFeedScreen)).group;
        card.onOpenComments!();
        await pump();
        await tester.tap(find.byIcon(Icons.arrow_back).first);
        await pump();
        expect(find.byType(PostDetailScreen), findsNothing);
        expect(requests.any((q) => q.startsWith('DELETE')), false);
        final afterBack = hub.groupPosts(group.id).length;
        unawaited(Navigator.of(ctx).push(MaterialPageRoute<void>(
            builder: (_) => GroupFeedScreen(group: group))));
        await pump();
        expect([
          afterBack,
          hub.groupPosts(group.id).length,
          find.byType(CommunityPostCard).evaluate().length
        ], [
          1,
          1,
          1
        ]);
        return;
      } else if (private) {
        card.onOpenComments!();
        await pump();
        expect(find.byType(PostDetailScreen), findsOneWidget);
      } else {
        card.onToggleLike!();
        await pump();
        expect(requests.any((q) => q.contains('/like')), true);
        if (path == 'like') {
          gate.complete(http.Response('{"success":true,"likesCount":1}', 200));
          await pump();
          expect(card.post.isLiked, true);
          final actions = await UserActionService().getRecentActions();
          expect(actions.map((a) => a['type']), contains('like'));
          return;
        }
      }
      requests.clear();
      switched = true;
      AccountSessionFixture.start(accountId: b);
      AccountIdentity.notifyListenersChanged();
      await pump();
      if (private) {
        expect(
            requests.where(
                (q) => q.contains('post-a') || q.contains('/groups/g/posts')),
            isEmpty);
      } else {
        gate.complete(http.Response('{"error":"refused"}', 403));
        await pump();
        expect(find.text('Post liked'), findsNothing);
      }
    });
  }
}
