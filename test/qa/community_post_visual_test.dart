import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/app_mode_provider.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/screens/community/profile_posts_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/community/community_new_posts_banner.dart';
import 'package:art_kubus/widgets/community/community_feed_header.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/community/community_group_card.dart';
import 'package:art_kubus/widgets/community/community_art_discovery_feed.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/home/home_parts.dart' show HomeLink;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../helpers/recording_socket.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/qa_font_loader.dart';

const _postId = 'community-s1-post';
const _profileId = 'community-s1-person';
final _pictures = ProfileImageHttpFixture();

class _PostApi {
  int postReads = 0;
  int completedPostReads = 0;
  int profilePostReads = 0;
  int completedProfilePostReads = 0;
  int? postStatus;
  Completer<http.Response>? pendingPost;

  http.Response _json(Object body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        headers: const {'content-type': 'application/json'},
      );

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (request.method == 'GET' && path == '/api/community/posts/$_postId') {
      postReads++;
      try {
        final pending = pendingPost;
        if (pending != null) return await pending.future;
        if (postStatus case final status?) {
          return _json(<String, Object?>{
            'success': false,
            'error': status == 404 ? 'not found' : 'unavailable',
          }, status);
        }
        return _json(<String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'id': _postId,
            'authorId': _profileId,
            'authorUserId': _profileId,
            'authorName': 'Maja Novak',
            'content': 'The afternoon light reached the last wall.',
            'createdAt': '2026-12-12T12:00:00.000Z',
            'commentCount': 3,
            'mediaUrls': <String>['https://api.kubus.site/uploads/tall.png'],
          },
        });
      } finally {
        completedPostReads++;
      }
    }
    if (request.method == 'GET' && path.endsWith('/comments')) {
      return _json(<String, Object?>{
        'success': true,
        'data': <Map<String, Object?>>[
          <String, Object?>{
            'id': 'community-s1-comment',
            'postId': _postId,
            'authorId': 'community-s1-reply-author',
            'authorName': 'Luka Zupan',
            'content': 'The last light changes the whole room.',
            'createdAt': '2026-12-12T12:05:00.000Z',
          },
          <String, Object?>{
            'id': 'community-s1-comment-2',
            'postId': _postId,
            'authorId': 'community-s1-reply-author-2',
            'authorName': 'Tina Hribar',
            'content': 'It is worth waiting for that light.',
            'createdAt': '2026-12-12T12:06:00.000Z',
          },
          <String, Object?>{
            'id': 'community-s1-comment-3',
            'postId': _postId,
            'authorId': 'community-s1-reply-author-3',
            'authorName': 'Jure Kranjc',
            'content': 'The second change is even better.',
            'createdAt': '2026-12-12T12:07:00.000Z',
          },
        ],
      });
    }
    if (request.method == 'GET' && path == '/api/community/posts') {
      profilePostReads++;
      try {
        return _json(<String, Object?>{
          'success': true,
          'data': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'community-s1-profile-post',
              'authorId': _profileId,
              'authorUserId': _profileId,
              'authorName': 'Maja Novak',
              'content': 'A record from Maja’s posts.',
              'createdAt': '2026-12-12T12:00:00.000Z',
              'commentCount': 2,
              'mediaUrls': <String>['https://api.kubus.site/uploads/tall.png'],
            },
          ],
        });
      } finally {
        completedProfilePostReads++;
      }
    }
    if (request.method == 'GET' &&
        path == '/api/community/interactions/state') {
      return _json(<String, Object?>{
        'success': true,
        'data': <String, Object?>{'posts': <String, Object?>{}},
      });
    }
    return http.Response('{}', 404);
  }
}

Map<String, Object?> _feedPostJson(String id, int index) => <String, Object?>{
      'id': id,
      'authorId': 'community-s2-author-$index',
      'authorUserId': 'community-s2-author-$index',
      'authorName': 'Maja Novak',
      'authorUsername': 'maja',
      'content':
          'A short field note from the studio, number ${index + 1}. The light moved across the room.',
      'createdAt': DateTime.utc(2026, 12, 12, 12, index).toIso8601String(),
      'commentCount': 3,
      'likeCount': 24,
      'mediaUrls': <String>[],
    };

Map<String, Object?> _feedPostVariant(String kind) {
  final post = _feedPostJson('community-s2-$kind', 1);
  switch (kind) {
    case 'one-picture':
      post['mediaUrls'] = <String>['https://api.kubus.site/uploads/tall.png'];
      break;
    case 'several-pictures':
      post['mediaUrls'] = <String>[
        'https://api.kubus.site/uploads/tall.png',
        'https://api.kubus.site/uploads/wide.png',
        'https://api.kubus.site/uploads/detail.png',
      ];
      break;
    case 'repost':
      post['content'] = 'Worth the walk.';
      post['postType'] = 'repost';
      post['originalPostId'] = 'community-s2-original';
      post['originalPost'] = <String, Object?>{
        ..._feedPostJson('community-s2-original', 2),
        'content': 'The light finally reached the far wall at six.',
        'mediaUrls': <String>['https://api.kubus.site/uploads/tall.png'],
      };
      break;
    case 'venue':
      post['content'] = 'A place to return to.';
      post['location'] = <String, Object?>{
        'name': 'Cukrarna',
        'lat': 46.0517,
        'lng': 14.5131,
      };
      break;
  }
  return post;
}

class _FeedApi {
  _FeedApi({List<Map<String, Object?>>? posts})
      : posts = posts ??
            <Map<String, Object?>>[
              _feedPostVariant('text-only'),
              _feedPostVariant('one-picture'),
              _feedPostVariant('several-pictures'),
              _feedPostVariant('repost'),
              _feedPostVariant('venue'),
              for (var index = 5; index < 12; index++)
                _feedPostJson('community-s2-post-$index', index),
            ];

  final List<Map<String, Object?>> posts;
  final List<Map<String, Object?>> groups = <Map<String, Object?>>[
    <String, Object?>{
      'id': 'community-s2-group',
      'name': 'River walkers',
      'description': 'Notes from the river and the rooms beside it.',
      'isPublic': true,
      'ownerWallet': 'community-s2-owner',
      'memberCount': 12,
      'isMember': false,
      'isOwner': false,
    },
  ];
  int postReads = 0;
  int completedPostReads = 0;
  final List<bool> followingOnlyReads = <bool>[];
  int groupReads = 0;
  int completedGroupReads = 0;
  int? postStatus;
  Completer<void>? pendingPosts;
  Map<String, Object?>? incomingPost;

  http.Response _json(Object body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        headers: const {'content-type': 'application/json'},
      );

  Future<http.Response> handle(http.Request request) async {
    if (request.method == 'GET' && request.url.path == '/api/community/posts') {
      postReads++;
      followingOnlyReads.add(
        request.url.queryParameters['followingOnly'] == 'true',
      );
      try {
        final pending = pendingPosts;
        if (pending != null) await pending.future;
        if (postStatus case final status?) {
          return _json(<String, Object?>{
            'success': false,
            'error': 'unavailable',
          }, status);
        }
        final page =
            int.tryParse(request.url.queryParameters['page'] ?? '1') ?? 1;
        final limit =
            int.tryParse(request.url.queryParameters['limit'] ?? '24') ?? 24;
        final start = ((page - 1) * limit).clamp(0, posts.length).toInt();
        final end = (start + limit).clamp(0, posts.length).toInt();
        return _json(<String, Object?>{
          'success': true,
          'data': posts.sublist(start, end),
        });
      } finally {
        completedPostReads++;
      }
    }
    if (request.method == 'GET' && request.url.path == '/api/groups') {
      groupReads++;
      try {
        return _json(<String, Object?>{'success': true, 'data': groups});
      } finally {
        completedGroupReads++;
      }
    }
    if (request.method == 'GET' &&
        request.url.path.startsWith('/api/community/posts/')) {
      return incomingPost == null
          ? _json(<String, Object?>{'success': false}, 404)
          : _json(<String, Object?>{'success': true, 'data': incomingPost});
    }
    if (request.method == 'GET' &&
        request.url.path == '/api/community/interactions/state') {
      return _json(<String, Object?>{
        'success': true,
        'data': <String, Object?>{'posts': <String, Object?>{}},
      });
    }
    return _json(<String, Object?>{'success': true, 'data': <Object?>[]});
  }
}

class _GroupFrameHub extends CommunityHubProvider {
  _GroupFrameHub({
    required this.group,
    required this.posts,
    this.failure,
  });

  final CommunityGroupSummary group;
  final List<CommunityPost> posts;
  String? failure;
  var loadMoreCalls = 0;

  @override
  List<CommunityGroupSummary> get groups => <CommunityGroupSummary>[group];

  @override
  String? get groupsError => null;

  @override
  bool get groupsInitialized => true;

  @override
  bool get hasMoreGroups => false;

  @override
  void showDirectory() {}

  @override
  List<CommunityPost> visibleGroupPosts(
    String id, {
    CommunityInteractionsProvider? interactions,
  }) =>
      posts;

  @override
  bool groupPostsLoading(String id) => false;

  @override
  bool groupPostsHasMore(String id) => false;

  @override
  String? groupPostsError(String id) => failure;

  @override
  Future<void> loadGroupPosts(
    String id, {
    required bool loadMore,
    bool refresh = false,
  }) async {
    if (loadMore) loadMoreCalls++;
    failure = null;
    notifyListeners();
  }
}

CommunityGroupSummary _groupFrameSummary({
  bool isPublic = true,
  bool isMember = false,
  String name = 'Atelier',
}) =>
    CommunityGroupSummary(
      id: 'community-s4-group',
      name: name,
      description: 'A place to make, share, and learn together.',
      coverImage: 'https://api.kubus.site/uploads/detail.png',
      isPublic: isPublic,
      ownerWallet: 'group-owner',
      memberCount: 3,
      isMember: isMember,
      isOwner: false,
    );

Future<void> _pumpGroupFrame(
  WidgetTester tester, {
  required Size size,
  required Locale locale,
  required Brightness brightness,
  required String state,
  String groupName = 'Atelier',
}) async {
  final isPrivate = state == 'private';
  final isMember = state == 'member' || state == 'empty' || state == 'failed';
  final group = _groupFrameSummary(
    isPublic: !isPrivate,
    isMember: isMember,
    name: groupName,
  );
  final hub = _GroupFrameHub(
    group: group,
    posts: state == 'member' || state == 'visitor'
        ? <CommunityPost>[_post()]
        : const <CommunityPost>[],
    failure: state == 'failed' ? 'private response detail' : null,
  );
  addTearDown(hub.dispose);
  final screen = GroupFeedScreen(group: group);
  final l10n = lookupAppLocalizations(locale);
  // A failing expect while the harness holds FlutterError.onError hangs.
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: size.width == 320 ? 2 : 1,
    signedInProfile: isMember ? qaOwner() : null,
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
    ],
    child: Builder(
      builder: (context) => Scaffold(
        backgroundColor: KubusColorRoles.of(context).ground,
        body: size.width >= 1200
            ? _desktop(
                screen,
                title: group.isPublic ? group.name : l10n.commonGroup,
              )
            : screen,
      ),
    ),
    settle: Duration.zero,
  );
  FlutterError.onError = handler;
  expect(errors, isEmpty);
  await _pumpFrames(tester);
  await _precacheVisibleImages(tester);
  expect(tester.takeException(), isNull);
}

/// A page title is painted by [KubusSquareTitle], not set as Text.
Finder _paintedTitle(String title) => find.byWidgetPredicate(
    (widget) => widget is KubusSquareTitle && widget.title == title);

class _FallbackAppModeProvider extends AppModeProvider {
  bool _isFallback = false;

  @override
  bool get isIpfsFallbackMode => _isFallback;

  void enableFallback() {
    _isFallback = true;
    notifyListeners();
  }
}

Future<void> _pumpFeed(
  WidgetTester tester,
  _FeedApi api, {
  required Size size,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool guest = false,
  AppModeProvider? appMode,
  bool awaitPosts = true,
  bool selectForYou = false,
  CommunityArtDiscoveryProvider? discovery,
}) async {
  // A test that draws several states starts each one with a closed page.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  if (guest) {
    AccountIdentity.resetForTesting();
    AccountIdentity.notifyListenersChanged();
    BackendApiService().setAuthTokenForTesting(null);
  }
  BackendApiService().setHttpClient(MockClient(api.handle));
  final previousFlutterErrorHandler = FlutterError.onError;
  late final List<String> errors;
  try {
    errors = await pumpProductSurface(
      tester,
      child: Builder(builder: ShellRoutes.builders[ShellRoutes.community]!),
      size: size,
      locale: locale,
      brightness: brightness,
      textScale: textScale,
      signedInProfile: guest ? null : qaOwner(),
      extraProviders: <SingleChildWidget>[
        if (discovery == null)
          ChangeNotifierProvider(create: (_) => CommunityArtDiscoveryProvider())
        else
          ChangeNotifierProvider<CommunityArtDiscoveryProvider>.value(
            value: discovery,
          ),
        ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
        ChangeNotifierProvider(create: (_) => PresenceProvider()),
        ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
        ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
        ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
        if (appMode != null)
          ChangeNotifierProvider<AppModeProvider>.value(value: appMode),
      ],
      settle: Duration.zero,
    );
  } finally {
    FlutterError.onError = previousFlutterErrorHandler;
  }
  expect(errors, isEmpty);
  if (selectForYou) {
    final context = tester.element(find.byType(CommunityFeedSections));
    await tester.tap(
      find.text(AppLocalizations.of(context)!.communityForYouTab),
    );
    await _pumpFrames(tester);
  }
  if (awaitPosts) await _waitForPosts(tester, api);
  await _pumpFrames(tester);
  if (awaitPosts) await _precacheVisibleImages(tester);
  expect(tester.takeException(), isNull);
}

Future<void> _waitForPosts(WidgetTester tester, _FeedApi api) async =>
    _waitForPostsAfter(tester, api, 0);

Future<void> _waitForPendingPostRead(WidgetTester tester, _FeedApi api) async {
  for (var round = 0; round < 200 && api.postReads == 0; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    api.postReads,
    greaterThan(0),
    reason: 'the loading frame must wait on a started community post read',
  );
  expect(
    api.completedPostReads,
    lessThan(api.postReads),
    reason: 'the loading frame must keep its community post read pending',
  );
}

Future<void> _drainPostResponses(WidgetTester tester, _FeedApi api) async {
  for (var round = 0;
      round < 200 && api.completedPostReads < api.postReads;
      round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
}

Future<void> _waitForPostsAfter(
  WidgetTester tester,
  _FeedApi api,
  int readsBefore,
) async {
  for (var round = 0;
      round < 200 &&
          (api.postReads <= readsBefore ||
              api.completedPostReads < api.postReads);
      round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    api.postReads > readsBefore && api.completedPostReads >= api.postReads,
    isTrue,
    reason: 'the community post read must be asked and answered '
        '(reads=${api.postReads}, completed=${api.completedPostReads}, '
        'before=$readsBefore)',
  );
  await _waitForFeedResolution(tester);
  await _pumpFrames(tester);
}

Future<void> _waitForFeedResolution(WidgetTester tester) async {
  bool resolved() {
    final context = tester.element(find.byType(CommunityFeedSections));
    final l10n = AppLocalizations.of(context)!;
    return find.byType(CommunityPostCard).evaluate().isNotEmpty ||
        find.text(l10n.commonDidNotLoad).evaluate().isNotEmpty ||
        find.text(l10n.communityDiscoverEmptyTitle).evaluate().isNotEmpty ||
        find
            .text(l10n.desktopCommunityEmptyFollowingBody)
            .evaluate()
            .isNotEmpty;
  }

  for (var round = 0; round < 200 && !resolved(); round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    resolved(),
    isTrue,
    reason: 'the community feed must draw its loaded, empty, or failed state',
  );
}

Future<void> _waitForGroupsAfter(
  WidgetTester tester,
  _FeedApi api,
  int readsBefore,
) async {
  for (var round = 0;
      round < 200 &&
          (api.groupReads <= readsBefore ||
              api.completedGroupReads < api.groupReads);
      round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    api.groupReads > readsBefore && api.completedGroupReads >= api.groupReads,
    isTrue,
    reason: 'the community groups read must be asked and answered',
  );
  await _pumpFrames(tester);
}

Future<void> _waitForPostRead(WidgetTester tester, _PostApi api) async {
  for (var round = 0;
      round < 200 &&
          (api.postReads == 0 || api.completedPostReads < api.postReads);
      round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    api.postReads > 0 && api.completedPostReads >= api.postReads,
    isTrue,
    reason: 'the post detail read must be asked and answered',
  );
  await _pumpFrames(tester);
}

Future<void> _waitForProfilePosts(WidgetTester tester, _PostApi api) async {
  for (var round = 0;
      round < 200 &&
          (api.profilePostReads == 0 ||
              api.completedProfilePostReads < api.profilePostReads);
      round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    api.profilePostReads > 0 &&
        api.completedProfilePostReads >= api.profilePostReads,
    isTrue,
    reason: 'the person posts read must be asked and answered',
  );
  await _pumpFrames(tester);
}

Future<void> _precacheVisibleImages(WidgetTester tester) async {
  for (final element in find.byType(Image).evaluate().toList()) {
    final widget = element.widget as Image;
    await tester.runAsync(() => precacheImage(widget.image, element));
  }
  await _pumpFrames(tester);
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var index = 0; index < 4; index++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _selectFeedTab(
  WidgetTester tester, {
  required _FeedApi api,
  required bool following,
}) async {
  final readsBefore = api.postReads;
  final sectionsFinder = find.byType(CommunityFeedSections);
  final context = tester.element(sectionsFinder);
  final l10n = AppLocalizations.of(context)!;
  final targetIndex = following ? 1 : 0;
  final currentIndex =
      tester.widget<CommunityFeedSections>(sectionsFinder).selectedIndex;
  final label =
      following ? l10n.communityFollowingTab : l10n.communityForYouTab;
  if (currentIndex == targetIndex) {
    // Signed-in readers start on Following. Its first page is already held, so
    // selecting the active section must not manufacture a second server read.
    expect(api.postReads, greaterThan(0));
    expect(api.postReads, readsBefore);
    expect(api.followingOnlyReads, contains(following));
    await _waitForFeedResolution(tester);
  } else {
    await tester.tap(find.text(label));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await _waitForPostsAfter(tester, api, readsBefore);
    expect(api.followingOnlyReads, contains(following));
  }
  await _pumpFrames(tester);
  await _precacheVisibleImages(tester);
  expect(
    tester
        .widget<CommunityFeedSections>(find.byType(CommunityFeedSections))
        .selectedIndex,
    following ? 1 : 0,
  );
}

Future<void> _selectSection(
  WidgetTester tester,
  _FeedApi api, {
  required String section,
}) async {
  final postReadsBefore = api.postReads;
  final groupReadsBefore = api.groupReads;
  final context = tester.element(find.byType(CommunityFeedSections));
  final l10n = AppLocalizations.of(context)!;
  final label = switch (section) {
    'for-you' => l10n.communityForYouTab,
    'following' => l10n.communityFollowingTab,
    'groups' => l10n.communityGroupsTab,
    'art' => l10n.communityArtTab,
    _ => throw ArgumentError.value(section, 'section'),
  };
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 40)),
  );
  if (section == 'groups') {
    await _waitForGroupsAfter(tester, api, groupReadsBefore);
  } else if (section == 'for-you' || section == 'following') {
    await _waitForPostsAfter(tester, api, postReadsBefore);
  }
  await _pumpFrames(tester);
  await _precacheVisibleImages(tester);
  expect(
    tester
        .widget<CommunityFeedSections>(find.byType(CommunityFeedSections))
        .selectedIndex,
    switch (section) {
      'for-you' => 0,
      'following' => 1,
      'groups' => 2,
      'art' => 3,
      _ => throw ArgumentError.value(section, 'section'),
    },
  );
}

CommunityPost _post({String authorName = 'Maja Novak'}) => CommunityPost(
      id: _postId,
      authorId: _profileId,
      authorName: authorName,
      authorUsername: 'maja',
      content:
          'The room changed when the afternoon light reached the last wall. '
          'I stayed long enough to see it happen twice.',
      timestamp: DateTime.utc(2026, 12, 12, 12),
      commentCount: 3,
      likeCount: 24,
    );

ProfileCriticalPackage _profilePackage() => ProfileCriticalPackage(
      user: const User(
        id: _profileId,
        userId: _profileId,
        name: 'Maja Novak',
        username: 'maja',
        bio: '',
        followersCount: 48,
        followingCount: 12,
        postsCount: 1,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      ),
      achievementProgress: const [],
      achievementDefinitions: const [],
      publicStats: const {},
      fetchedAt: DateTime.now(),
      isComplete: true,
    );

Widget _desktop(Widget child, {String title = 'Post'}) => Builder(
      builder: (context) => ColoredBox(
        color: KubusColorRoles.of(context).ground,
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {Widget? content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: true,
          child: DesktopSubScreen(title: title, child: child),
        ),
      ),
    );

Future<void> _pumpPost(
  WidgetTester tester,
  _PostApi api, {
  required Size size,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  CommunityPost? post,
  PostDetailInitialAction? initialAction,
  bool settle = true,
  UserProfile? signedInProfile,
}) async {
  BackendApiService().setHttpClient(MockClient(api.handle));
  final screen = PostDetailScreen(
    post: post,
    postId: post == null ? _postId : null,
    initialAction: initialAction,
  );
  final previousFlutterErrorHandler = FlutterError.onError;
  late final List<String> errors;
  try {
    errors = await pumpProductSurface(
      tester,
      size: size,
      locale: locale,
      brightness: brightness,
      textScale: textScale,
      signedInProfile: signedInProfile,
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: KubusColorRoles.of(context).ground,
          body: size.width >= 1200 ? _desktop(screen) : screen,
        ),
      ),
    );
  } finally {
    // The product-surface harness installs a collecting handler. Restore the
    // test binding before any assertion can throw and strand the next case.
    FlutterError.onError = previousFlutterErrorHandler;
  }
  expect(errors, isEmpty);
  if (settle && post == null) {
    await _waitForPostRead(tester, api);
  }
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  final pumps = settle ? 4 : 1;
  for (var i = 0; i < pumps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (settle) await _precacheVisibleImages(tester);
  expect(tester.takeException(), isNull);
}

UserProfile _ownerProfile() => UserProfile(
      id: _profileId,
      userId: _profileId,
      username: 'maja',
      displayName: 'Maja Novak',
      bio: '',
      avatar: '',
      walletAddress: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

Future<void> _refreshArtDiscovery(
  CommunityArtDiscoveryProvider provider,
) async {
  await provider.refresh(
    ArtDiscoverySources(
      artFeed: (latitude, longitude, radius, {int limit = 30}) async =>
          const <CommunityPost>[],
      publicPosts: ({int limit = 30}) async => <CommunityPost>[
        CommunityPost(
          id: 'community-s2-art-post',
          authorName: 'Ana Umetnica',
          content: 'A new work beside the river.',
          timestamp: DateTime.utc(2026, 12, 12, 12),
          mediaUrls: const <String>['https://api.kubus.site/uploads/wide.png'],
          tags: const <String>['river'],
          category: 'art_drop',
        ),
      ],
      artworks: () async => const <Artwork>[],
      exhibitions: (location, radius) async => const <Exhibition>[],
      signals: () async => ArtDiscoverySignals.none,
      selectedArea: () => null,
      mapCenter: () => null,
      deviceLocation: ({required bool prompt}) async => null,
      savedLocation: () async => null,
      saveLocation: (location) async {},
      now: () => DateTime.utc(2026, 12, 24),
    ),
  );
}

Future<CommunityArtDiscoveryProvider> _s3ArtDiscovery({
  bool withLocation = true,
  bool withPictures = true,
  bool withWorks = true,
  int workCount = 2,
  bool withExhibition = true,
  bool withPost = true,
  bool failed = false,
}) async {
  final provider = CommunityArtDiscoveryProvider();
  final location = withLocation
      ? const ArtDiscoveryLocation(
          latitude: 46.05,
          longitude: 14.51,
          source: ArtDiscoveryLocationSource.mapCenter,
        )
      : null;
  _s3Sources[provider] = ArtDiscoverySources(
    artFeed: (latitude, longitude, radius, {int limit = 30}) async {
      if (failed) throw StateError('art feed unavailable');
      return const <CommunityPost>[];
    },
    publicPosts: ({int limit = 30}) async {
      if (failed) throw StateError('public posts unavailable');
      if (!withPost) return const <CommunityPost>[];
      return <CommunityPost>[
        CommunityPost(
          id: 'community-s3-post',
          authorName: 'Ana Umetnica',
          content: 'A new work beside the river.',
          timestamp: DateTime.utc(2026, 12, 24, 12),
          tags: const <String>['river'],
          category: 'art_drop',
        ),
      ];
    },
    artworks: () async {
      if (failed) throw StateError('artworks unavailable');
      if (!withWorks) return const <Artwork>[];
      return <Artwork>[
        for (var index = 0; index < workCount; index++)
          Artwork(
            id: 'community-s3-work-$index',
            title: const [
              'Light over water',
              'A room for rain',
              'Between two banks',
            ][index],
            artist: const ['Mira Novak', 'Tomaž Zupan', 'Nika Kranjc'][index],
            description: '',
            imageUrl: withPictures
                ? 'https://api.kubus.site/uploads/artwork.png'
                : '',
            position: LatLng(46.051 + index * 0.001, 14.51),
            rewards: 0,
            createdAt: DateTime.utc(2026, 12, 24, 12),
          ),
      ];
    },
    exhibitions: (area, radius) async {
      if (failed) throw StateError('exhibitions unavailable');
      if (!withExhibition) return const <Exhibition>[];
      return <Exhibition>[
        Exhibition(
          id: 'community-s3-exhibition',
          title: 'River rooms',
          status: 'published',
          coverUrl: withPictures
              ? 'https://api.kubus.site/uploads/exhibition.png'
              : null,
          locationName: 'Cukrarna',
          startsAt: DateTime.utc(2026, 12, 20),
          endsAt: DateTime.utc(2027, 1, 20),
          createdAt: DateTime.utc(2026, 12, 20),
        ),
      ];
    },
    signals: () async {
      if (failed) throw StateError('signals unavailable');
      return ArtDiscoverySignals.none;
    },
    selectedArea: () => null,
    mapCenter: () => location,
    deviceLocation: ({required bool prompt}) async => null,
    savedLocation: () async => null,
    saveLocation: (location) async {},
    now: () => DateTime.utc(2026, 12, 24, 13),
  );
  return provider;
}

/// What each S3 provider reads. It is read after the page is mounted: signing
/// in the test person starts a new session, which empties the provider.
final Expando<ArtDiscoverySources> _s3Sources = Expando<ArtDiscoverySources>();

Future<void> _pumpS3ArtTab(
  WidgetTester tester,
  CommunityArtDiscoveryProvider discovery, {
  required Size size,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  final api = _FeedApi(posts: const <Map<String, Object?>>[]);
  await _pumpFeed(
    tester,
    api,
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    discovery: discovery,
  );
  await _selectSection(tester, api, section: 'art');
  await discovery.refresh(_s3Sources[discovery]!);
  await _pumpFrames(tester);
  await _precacheVisibleImages(tester);
  expect(tester.takeException(), isNull);
}

Finder _artScrollable() => find
    .descendant(
      of: find.byType(CommunityArtDiscoveryFeed),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _scrollArtTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _artScrollable());
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.4);
  await _pumpFrames(tester);
  await _precacheVisibleImages(tester);
}

Future<void> _scrollArtToEnd(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.drag(_artScrollable(), const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await _pumpFrames(tester);
  await _precacheVisibleImages(tester);
}

Future<void> _capture(
  WidgetTester tester,
  String folder,
  String name,
  Size size,
) async {
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$folder/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void _communityVisualTest(
  String description,
  Future<void> Function(WidgetTester tester) body,
) {
  testWidgets(description, (tester) async {
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider =
        () => _pictures.createHttpClient(null);
    try {
      await body(tester);
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final folder = Platform.environment['KUBUS_COMMUNITY_S1_FRAMES'];
  if (folder == null) {
    test(
      'community S1 frames',
      () {},
      skip: 'Set KUBUS_COMMUNITY_S1_FRAMES to the S1 frame folder.',
    );
    return;
  }

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    await _pictures.prepare();
    _pictures.registerImage(
      'detail.png',
      await _pictures.imageBytes(width: 720, height: 540),
    );
    _pictures.registerImage(
      'artwork.png',
      await _pictures.imageBytes(width: 720, height: 900),
    );
    _pictures.registerImage(
      'exhibition.png',
      await _pictures.imageBytes(width: 720, height: 540),
    );
    Directory(folder).createSync(recursive: true);
  });
  setUp(() async {
    final fallback = PublicFallbackService();
    await fallback.resetForTesting();
    fallback.bindHttpClient(MockClient((_) async => http.Response('', 503)));
    AccountIdentity.resetForTesting();
    AccountIdentity.notifyListenersChanged();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('test-token');
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });
  tearDown(() async {
    try {
      SocketService().disconnect();
    } finally {
      BackendApiService()
        ..setAuthTokenForTesting(null)
        ..setHttpClient(http.Client());
      await PublicFallbackService().resetForTesting();
    }
  });

  const views = <(String, Size, Locale, Brightness)>[
    ('390-en-light', Size(390, 844), Locale('en'), Brightness.light),
    ('390-en-dark', Size(390, 844), Locale('en'), Brightness.dark),
    ('390-sl-light', Size(390, 844), Locale('sl'), Brightness.light),
    ('390-sl-dark', Size(390, 844), Locale('sl'), Brightness.dark),
    ('1440-en-light', Size(1440, 900), Locale('en'), Brightness.light),
    ('1440-en-dark', Size(1440, 900), Locale('en'), Brightness.dark),
    ('1440-sl-light', Size(1440, 900), Locale('sl'), Brightness.light),
    ('1440-sl-dark', Size(1440, 900), Locale('sl'), Brightness.dark),
  ];
  for (final (name, size, locale, brightness) in views) {
    _communityVisualTest('post and replies $name', (tester) async {
      final api = _PostApi();
      await _pumpPost(
        tester,
        api,
        size: size,
        locale: locale,
        brightness: brightness,
      );
      final context = tester.element(find.byType(CommunityPostCard));
      final l10n = AppLocalizations.of(context)!;
      expect(
        find.text('3'),
        findsOneWidget,
        reason: 'the comment action uses the server count',
      );
      expect(
        find.text(l10n.commonCommentsCount(3)),
        findsOneWidget,
        reason: 'Replies uses the same server count',
      );
      await _capture(tester, folder, 'post-$name', size);
    });
  }

  for (final width in const [390.0, 900.0, 1440.0, 2400.0]) {
    for (final following in const [false, true]) {
      _communityVisualTest(
        'S2 ${following ? "Following" : "For you"} feed at ${width.toInt()}',
        (tester) async {
          final size = Size(width, width >= 1200 ? 900 : 844);
          final api = _FeedApi();
          await _pumpFeed(tester, api, size: size);
          await _selectFeedTab(tester, api: api, following: following);
          await _capture(
            tester,
            folder,
            'feed-${following ? "following" : "for-you"}-${width.toInt()}-en-light',
            size,
          );
        },
      );
    }
  }

  for (final kind in const [
    'text-only',
    'one-picture',
    'several-pictures',
    'repost',
    'venue',
  ]) {
    _communityVisualTest('S2 post fixture: $kind', (tester) async {
      const size = Size(390, 844);
      final api = _FeedApi(
        posts: <Map<String, Object?>>[_feedPostVariant(kind)],
      );
      final imageRequestsBefore = _pictures.requests;
      await _pumpFeed(tester, api, size: size);
      if (kind == 'text-only') {
        expect(
          find.textContaining('field note from the studio'),
          findsOneWidget,
        );
        expect(find.byType(CommunityPostMediaCarousel), findsNothing);
      } else if (kind == 'one-picture' || kind == 'several-pictures') {
        final carousel = find.byType(CommunityPostMediaCarousel);
        expect(carousel, findsOneWidget);
        expect(
          tester.widget<CommunityPostMediaCarousel>(carousel).mediaUrls.length,
          kind == 'one-picture' ? 1 : 3,
        );
        expect(_pictures.requests, greaterThan(imageRequestsBefore));
      } else if (kind == 'repost') {
        expect(find.text('Worth the walk.'), findsOneWidget);
        expect(
          find.text('The light finally reached the far wall at six.'),
          findsOneWidget,
        );
        expect(_pictures.requests, greaterThan(imageRequestsBefore));
      } else {
        expect(find.text('Cukrarna'), findsOneWidget);
      }
      await _capture(tester, folder, 'feed-post-$kind', size);
    });
  }

  _communityVisualTest('S2 Groups and Art show their returned rows', (
    tester,
  ) async {
    const size = Size(390, 844);
    final api = _FeedApi();
    final discovery = CommunityArtDiscoveryProvider();
    addTearDown(discovery.dispose);
    await _pumpFeed(tester, api, size: size, discovery: discovery);

    await _selectSection(tester, api, section: 'groups');
    expect(find.text('River walkers'), findsOneWidget);
    final groupCard = find.byType(CommunityGroupCard);
    expect(groupCard, findsOneWidget);
    for (final glyph in [KubusGlyph.add]) {
      expect(
        find.descendant(
          of: groupCard,
          matching: find.byWidgetPredicate(
            (widget) => widget is KubusIcon && widget.glyph == glyph,
          ),
        ),
        findsOneWidget,
        reason: 'Groups uses the family $glyph glyph',
      );
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('community-group-search-field')),
        matching: find.byWidgetPredicate(
          (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.search,
        ),
      ),
      findsOneWidget,
    );
    await _capture(tester, folder, 'feed-groups-390-en-light', size);

    await _refreshArtDiscovery(discovery);
    await _selectSection(tester, api, section: 'art');
    expect(find.text('A new work beside the river.'), findsOneWidget);
    await _capture(tester, folder, 'feed-art-390-en-light', size);
  });

  const artViews = <(String, Size, Locale, Brightness)>[
    ('390-en-light', Size(390, 844), Locale('en'), Brightness.light),
    ('390-en-dark', Size(390, 844), Locale('en'), Brightness.dark),
    ('390-sl-light', Size(390, 844), Locale('sl'), Brightness.light),
    ('390-sl-dark', Size(390, 844), Locale('sl'), Brightness.dark),
    ('1440-en-light', Size(1440, 900), Locale('en'), Brightness.light),
    ('1440-en-dark', Size(1440, 900), Locale('en'), Brightness.dark),
    ('1440-sl-light', Size(1440, 900), Locale('sl'), Brightness.light),
    ('1440-sl-dark', Size(1440, 900), Locale('sl'), Brightness.dark),
  ];
  for (final (name, size, locale, brightness) in artViews) {
    _communityVisualTest('S3 Art wall $name', (tester) async {
      final discovery = await _s3ArtDiscovery(
        workCount: size.width >= 1200 ? 3 : 2,
      );
      addTearDown(discovery.dispose);
      await _pumpS3ArtTab(
        tester,
        discovery,
        size: size,
        locale: locale,
        brightness: brightness,
      );

      expect(find.byType(ArtworkWall), findsOneWidget);
      final wall = tester.getRect(find.byType(ArtworkWall));
      expect(
        ArtworkWall.columnsFor(wall.width),
        size.width >= 1200 ? 3 : 2,
        reason: 'the shared wall uses the accepted phone or desktop geometry',
      );
      expect(find.text('Light over water'), findsOneWidget);
      expect(find.text('Mira Novak'), findsOneWidget);
      if (size.width >= 1200) {
        // One reading column: the wall stands on the edge of the post's words.
        expect(
          wall.left,
          tester.getRect(find.text('A new work beside the river.')).left,
        );
      }
      await _capture(tester, folder, 'art-$name', size);

      // The ranked rows follow the wall, below the first screen.
      await _scrollArtTo(tester, find.text('River rooms'));
      expect(find.text('River rooms'), findsOneWidget);
      await _capture(tester, folder, 'art-$name-exhibition', size);
      await _scrollArtTo(tester, find.text('A new work beside the river.'));
      expect(find.text('A new work beside the river.'), findsOneWidget);
      await _scrollArtToEnd(tester);
      await _capture(tester, folder, 'art-$name-end', size);
    });
  }

  _communityVisualTest('S3 Art without artwork pictures uses wall drawings', (
    tester,
  ) async {
    const size = Size(390, 844);
    final discovery = await _s3ArtDiscovery(withPictures: false);
    addTearDown(discovery.dispose);
    await _pumpS3ArtTab(tester, discovery, size: size);
    expect(
      find.byKey(
        const ValueKey<String>(
          'artwork-wall-drawing:community-s3-work-0:light',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey<String>(
          'artwork-wall-drawing:community-s3-work-1:light',
        ),
      ),
      findsOneWidget,
    );
    await _capture(tester, folder, 'art-no-pictures', size);
  });

  _communityVisualTest('S3 Art failed and empty states', (tester) async {
    const size = Size(390, 844);
    final failed = await _s3ArtDiscovery(failed: true);
    addTearDown(failed.dispose);
    await _pumpS3ArtTab(tester, failed, size: size);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CommunityArtDiscoveryFeed)),
    )!;
    expect(failed.error, isNotNull);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    await _capture(tester, folder, 'art-failed', size);

    final empty = await _s3ArtDiscovery(
      withWorks: false,
      withExhibition: false,
      withPost: false,
    );
    addTearDown(empty.dispose);
    await _pumpS3ArtTab(tester, empty, size: size);
    expect(empty.error, isNull);
    expect(find.text(l10n.communityArtDiscoveryEmptyTitle), findsOneWidget);
    expect(find.text(l10n.commonRefresh), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsNothing);
    await _capture(tester, folder, 'art-empty', size);
  });

  _communityVisualTest('S3 Art without a location offers the location action', (
    tester,
  ) async {
    const size = Size(390, 844);
    final discovery = await _s3ArtDiscovery(withLocation: false);
    addTearDown(discovery.dispose);
    await _pumpS3ArtTab(tester, discovery, size: size);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CommunityArtDiscoveryFeed)),
    )!;
    expect(discovery.location, isNull);
    expect(find.text(l10n.communityArtDiscoverySubtitlePublic), findsOneWidget);
    expect(find.text(l10n.communityArtDiscoveryUseMyLocation), findsOneWidget);
    await _capture(tester, folder, 'art-no-location', size);
  });

  _communityVisualTest('S3 Art at 320 with Slovene text at 2.0', (
    tester,
  ) async {
    const size = Size(320, 844);
    final discovery = await _s3ArtDiscovery();
    addTearDown(discovery.dispose);
    await _pumpS3ArtTab(
      tester,
      discovery,
      size: size,
      locale: const Locale('sl'),
      textScale: 2,
    );
    await _capture(tester, folder, 'art-320-sl-2x', size);
    await _scrollArtTo(tester, find.byType(ArtworkWall));
    expect(
      ArtworkWall.columnsFor(
        tester.getRect(find.byType(ArtworkWall)).width,
        textScale: 2,
      ),
      1,
    );
    expect(tester.takeException(), isNull);
    await _capture(tester, folder, 'art-320-sl-2x-wall', size);
    await _scrollArtTo(tester, find.text('River rooms'));
    await _capture(tester, folder, 'art-320-sl-2x-exhibition', size);
    await _scrollArtToEnd(tester);
    expect(tester.takeException(), isNull);
    await _capture(tester, folder, 'art-320-sl-2x-end', size);
  });

  for (final (view, size, locale, brightness) in views) {
    _communityVisualTest('S4 Groups directory frame $view', (tester) async {
      final api = _FeedApi();
      await _pumpFeed(
        tester,
        api,
        size: size,
        locale: locale,
        brightness: brightness,
      );
      if (size.width >= 1200) {
        // The desktop page reads the directory with its sidebar, so the tab
        // may have nothing left to ask.
        final l10n = lookupAppLocalizations(locale);
        await tester.tap(find.text(l10n.desktopCommunityTabGroups).first);
        for (var i = 0;
            i < 200 && find.byType(CommunityGroupCard).evaluate().isEmpty;
            i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 5)));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await _pumpFrames(tester);
        await _precacheVisibleImages(tester);
      } else {
        await _selectSection(tester, api, section: 'groups');
      }
      expect(find.byType(CommunityGroupCard), findsOneWidget);
      await _capture(tester, folder, 's4-directory-$view', size);
    });

    for (final state in const <String>[
      'member',
      'visitor',
      'private',
      'empty',
      'failed',
    ]) {
      _communityVisualTest('S4 group $state frame $view', (tester) async {
        await _pumpGroupFrame(
          tester,
          size: size,
          locale: locale,
          brightness: brightness,
          state: state,
        );
        final groupName = _paintedTitle('Atelier');
        if (state == 'private') {
          expect(groupName, findsNothing);
          expect(find.text('Atelier'), findsNothing);
          expect(
              find.text(lookupAppLocalizations(locale)
                  .communityCreateGroupPrivateHint),
              findsOneWidget);
        } else {
          expect(groupName, findsOneWidget);
        }
        if (state == 'failed') {
          expect(find.text(lookupAppLocalizations(locale).commonDidNotLoad),
              findsOneWidget);
          expect(find.text(lookupAppLocalizations(locale).commonRetry),
              findsOneWidget);
        }
        await _capture(tester, folder, 's4-group-$state-$view', size);
      });
    }

    _communityVisualTest('S4 long group name frame $view', (tester) async {
      const name = 'Atelier in the old riverside halls';
      await _pumpGroupFrame(
        tester,
        size: size,
        locale: locale,
        brightness: brightness,
        state: 'member',
        groupName: name,
      );
      expect(_paintedTitle(name), findsOneWidget);
      await _capture(tester, folder, 's4-group-long-name-$view', size);
    });
  }

  _communityVisualTest('S4 directory at 320px with 2x Slovene text',
      (tester) async {
    const size = Size(320, 844);
    final api = _FeedApi();
    await _pumpFeed(
      tester,
      api,
      size: size,
      locale: const Locale('sl'),
      brightness: Brightness.dark,
      textScale: 2,
    );
    await _selectSection(tester, api, section: 'groups');
    await _capture(tester, folder, 's4-directory-320-sl-2x-dark', size);
  });

  _communityVisualTest('S4 group at 320px with a long name and 2x Slovene text',
      (tester) async {
    const size = Size(320, 844);
    const name = 'Atelier in the old riverside halls';
    await _pumpGroupFrame(
      tester,
      size: size,
      locale: const Locale('sl'),
      brightness: Brightness.dark,
      state: 'member',
      groupName: name,
    );
    expect(_paintedTitle(name), findsOneWidget);
    await _capture(tester, folder, 's4-group-long-name-320-sl-2x-dark', size);
  });

  for (final brightness in Brightness.values) {
    _communityVisualTest('S2 Slovene ${brightness.name} feed frame', (
      tester,
    ) async {
      const size = Size(390, 844);
      await _pumpFeed(
        tester,
        _FeedApi(),
        size: size,
        brightness: brightness,
        locale: const Locale('sl'),
      );
      await _capture(
        tester,
        folder,
        'feed-for-you-390-sl-${brightness.name}',
        size,
      );
    });
  }

  _communityVisualTest('S2 English dark feed frame', (tester) async {
    const size = Size(390, 844);
    await _pumpFeed(
      tester,
      _FeedApi(),
      size: size,
      brightness: Brightness.dark,
    );
    await _capture(tester, folder, 'feed-for-you-390-en-dark', size);
  });

  _communityVisualTest('S2 narrow Slovene feed at 2.0 text scale', (
    tester,
  ) async {
    const size = Size(320, 844);
    await _pumpFeed(
      tester,
      _FeedApi(),
      size: size,
      locale: const Locale('sl'),
      textScale: 2,
    );
    await _capture(tester, folder, 'feed-for-you-320-sl-2x', size);
  });

  _communityVisualTest('phone feed actions use family glyphs', (tester) async {
    await _pumpFeed(tester, _FeedApi(), size: const Size(390, 844));
    final card = find.byType(CommunityPostCard).first;
    for (final glyph in [
      KubusGlyph.like,
      KubusGlyph.comment,
      KubusGlyph.repost,
      KubusGlyph.share,
      KubusGlyph.save,
      KubusGlyph.more,
    ]) {
      expect(
        find.descendant(
          of: card,
          matching: find.byWidgetPredicate(
            (widget) => widget is KubusIcon && widget.glyph == glyph,
          ),
        ),
        findsOneWidget,
        reason: '$glyph is drawn in the family set',
      );
    }
    for (final icon in [
      Icons.favorite_border,
      Icons.comment_outlined,
      Icons.repeat,
      Icons.share_outlined,
      Icons.bookmark_border,
      Icons.more_horiz,
    ]) {
      expect(
        find.descendant(of: card, matching: find.byIcon(icon)),
        findsNothing,
        reason: '$icon is not used in the phone feed card',
      );
    }
  });

  _communityVisualTest('S2 feed loading, empty and failed frames', (
    tester,
  ) async {
    const size = Size(390, 844);
    final pending = _FeedApi()..pendingPosts = Completer<void>();
    final pendingRead = pending.pendingPosts!;
    try {
      await _pumpFeed(
        tester,
        pending,
        size: size,
        guest: true,
        awaitPosts: false,
        selectForYou: true,
      );
      await _waitForPendingPostRead(tester, pending);
      await _capture(tester, folder, 'feed-loading', size);
    } finally {
      if (!pendingRead.isCompleted) pendingRead.complete();
      await _drainPostResponses(tester, pending);
    }
    await _waitForPosts(tester, pending);
    await _pumpFrames(tester);
    await _precacheVisibleImages(tester);
    expect(find.byType(CommunityPostCard), findsWidgets);

    final empty = _FeedApi(posts: <Map<String, Object?>>[]);
    await _pumpFeed(tester, empty, size: size, guest: true, selectForYou: true);
    expect(find.byType(CommunityPostCard), findsNothing);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CommunityFeedSections)),
    )!;
    expect(find.text(l10n.communityDiscoverEmptyTitle), findsOneWidget);
    final emptyTitle = tester.getRect(
      find.text(l10n.communityDiscoverEmptyTitle),
    );
    final invitationLink = tester.getRect(
      find.byKey(const ValueKey<String>('contribution_flat_link')),
    );
    expect(emptyTitle.left, closeTo(21, .01));
    expect(emptyTitle.top - invitationLink.bottom, closeTo(21, .01));
    await _capture(tester, folder, 'feed-empty', size);

    final failed = _FeedApi()..postStatus = 503;
    await _pumpFeed(
      tester,
      failed,
      size: size,
      guest: true,
      selectForYou: true,
    );
    expect(find.byType(CommunityPostCard), findsNothing);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    await _capture(tester, folder, 'feed-failed', size);
  });

  _communityVisualTest('S2 offline and guest feed frames', (tester) async {
    const size = Size(390, 844);
    final offline = _FeedApi();
    final appMode = _FallbackAppModeProvider();
    await _pumpFeed(tester, offline, size: size, appMode: appMode);
    appMode.enableFallback();
    await _pumpFrames(tester);
    expect(find.byType(CommunityPostCard), findsWidgets);
    expect(
      find.text(
        AppLocalizations.of(
          tester.element(find.byType(CommunityFeedSections)),
        )!
            .commonOffline,
      ),
      findsOneWidget,
    );
    await _capture(tester, folder, 'feed-offline', size);

    final guest = _FeedApi();
    await _pumpFeed(tester, guest, size: size, guest: true);
    expect(find.byType(CommunityPostCard), findsWidgets);
    expect(find.byType(CommunityFeedComposerEntry), findsOneWidget);
    await _capture(tester, folder, 'feed-guest', size);
  });

  _communityVisualTest('S2 feed search and buffered new-post banner frames', (
    tester,
  ) async {
    const size = Size(390, 844);
    await _pumpFeed(tester, _FeedApi(), size: size);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CommunityFeedSections)),
    )!;
    await tester.tap(find.byTooltip(l10n.commonSearch));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField).last, 'studio light');
    for (var index = 0; index < 4; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(CommunityPostCard), findsWidgets);
    expect(find.text('studio light'), findsOneWidget);
    await _capture(tester, folder, 'feed-search', size);

    final api = _FeedApi()
      ..incomingPost = _feedPostJson('community-s2-incoming', 99);
    final socket = RecordingSocket();
    SocketService()
      ..debugAttachSocketForTesting(socket)
      ..debugRegisterHandlersForTesting();
    await _pumpFeed(tester, api, size: size);
    await tester.ensureVisible(find.byType(CommunityPostCard).last);
    await tester.pump();
    socket.fire('community:new_post', <String, Object?>{
      'id': 'community-s2-incoming',
    });
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    for (var index = 0; index < 4; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(CommunityNewPostsBanner), findsOneWidget);
    await _capture(tester, folder, 'feed-new-posts-banner', size);
    SocketService().debugAttachSocketForTesting(null);
  });

  _communityVisualTest('post at 320 with Slovene text at 2.0', (tester) async {
    const size = Size(320, 844);
    await _pumpPost(
      tester,
      _PostApi(),
      size: size,
      locale: const Locale('sl'),
      textScale: 2,
    );
    await _capture(tester, folder, 'post-320-sl-2x', size);
  });

  _communityVisualTest('post loading', (tester) async {
    const size = Size(390, 844);
    final api = _PostApi()..pendingPost = Completer<http.Response>();
    await _pumpPost(tester, api, size: size, settle: false);
    await _capture(tester, folder, 'post-loading', size);
    api.pendingPost!.complete(
      api._json(<String, Object?>{
        'success': true,
        'data': <String, Object?>{'id': _postId, 'content': 'Loaded'},
      }),
    );
    await _waitForPostRead(tester, api);
    await _precacheVisibleImages(tester);
  });

  for (final status in const [503, 404]) {
    _communityVisualTest(status == 404 ? 'post gone' : 'post failed', (
      tester,
    ) async {
      const size = Size(390, 844);
      final api = _PostApi()..postStatus = status;
      await _pumpPost(tester, api, size: size);
      if (status == 503) {
        expect(find.text('This did not load.'), findsOneWidget);
        final retry = find.byType(HomeLink);
        expect(retry, findsOneWidget);
        expect(tester.widget<HomeLink>(retry).ink, isFalse);
        final retryText = tester.widget<Text>(
          find.descendant(of: retry, matching: find.byType(Text)),
        );
        expect(retryText.style?.decoration, TextDecoration.underline);
        expect(
          retryText.style?.decorationColor,
          KubusColorRoles.of(tester.element(retry)).active,
        );
      } else {
        expect(find.text('This did not load.'), findsNothing);
        expect(find.text('Retry'), findsNothing);
      }
      await _capture(
        tester,
        folder,
        status == 404 ? 'post-gone' : 'post-failed',
        size,
      );
    });
  }

  _communityVisualTest('post with a long author name', (tester) async {
    const size = Size(390, 844);
    await _pumpPost(
      tester,
      _PostApi(),
      size: size,
      post: _post(
        authorName: 'Maja Novak, Center za sodobno umetnost in raziskovanje',
      ),
    );
    await _capture(tester, folder, 'post-long-name', size);
  });

  _communityVisualTest('post edit and danger zone', (tester) async {
    const size = Size(390, 844);
    await _pumpPost(
      tester,
      _PostApi(),
      size: size,
      post: _post(),
      initialAction: PostDetailInitialAction.edit,
      signedInProfile: _ownerProfile(),
    );
    expect(find.text('Danger zone'), findsOneWidget);
    await _capture(tester, folder, 'post-edit-danger-zone', size);
  });

  _communityVisualTest('post with the comment keyboard open', (tester) async {
    const size = Size(390, 844);
    await _pumpPost(tester, _PostApi(), size: size, post: _post());
    await tester.tap(find.byType(TextField).last);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pump();
    await _capture(tester, folder, 'post-keyboard-open', size);
  });

  for (final width in const [390.0, 1440.0, 2400.0]) {
    _communityVisualTest('person posts ${width.toInt()}', (tester) async {
      final size = Size(width, width >= 1200 ? 900 : 844);
      final api = _PostApi();
      BackendApiService().setHttpClient(MockClient(api.handle));
      final screen = ProfilePostsScreen(
        userId: _profileId,
        displayName: 'Maja Novak',
        embedded: width >= 1200,
        initialCriticalPackage: _profilePackage(),
      );
      final previousFlutterErrorHandler = FlutterError.onError;
      late final List<String> errors;
      try {
        errors = await pumpProductSurface(
          tester,
          size: size,
          child: width >= 1200 ? _desktop(screen, title: 'Maja Novak') : screen,
        );
      } finally {
        FlutterError.onError = previousFlutterErrorHandler;
      }
      expect(errors, isEmpty);
      await _waitForProfilePosts(tester, api);
      await _precacheVisibleImages(tester);
      expect(find.byType(KubusGlassAppBarBackdrop), findsNothing);
      final card = tester.widget<CommunityPostCard>(
        find.byType(CommunityPostCard),
      );
      expect(find.byType(CommunityPostCard), findsOneWidget);
      if (width < 1200) {
        expect(
          card.flatFeed,
          isTrue,
          reason: 'the phone history uses the flat Feed row',
        );
        final media = tester.getRect(find.byType(CommunityPostMediaCarousel));
        final heading = tester.getRect(find.text('Posts'));
        expect(heading.left, closeTo(21, .01));
        expect(
          media.left,
          closeTo(heading.left, .01),
          reason: 'the posts stand under the name',
        );
        expect(width - media.right, closeTo(21, .01));
      }
      if (width >= 1200) {
        final roles = KubusColorRoles.of(
          tester.element(find.byType(ProfilePostsScreen)),
        );
        expect(
          find.descendant(
            of: find.byType(ProfilePostsScreen),
            matching: find.byWidgetPredicate(
              (widget) => widget is Material && widget.color == roles.ground,
            ),
          ),
          findsOneWidget,
          reason: 'the standalone person post page paints its family ground',
        );
        expect(
          find.byKey(const Key('page_back')),
          findsOneWidget,
          reason: 'the shell owns the one Back control',
        );
        expect(
          find.byType(AppBar),
          findsNothing,
          reason: 'the page does not add a second Back row',
        );
        final frame = tester.getRect(
          find.byKey(const ValueKey<String>('profile-posts-page-frame')),
        );
        expect(frame.width, 1440);
        expect(frame.left, closeTo((width - 1440) / 2, .01));
        expect(card.desktopFeed, isTrue);
        final media = tester.getRect(find.byType(CommunityPostMediaCarousel));
        expect(media.left, closeTo(frame.left + 500, .01));
        expect(media.width, closeTo(554, .01));
      }
      expect(tester.takeException(), isNull);
      await _capture(tester, folder, 'person-posts-${width.toInt()}', size);
    });
  }
}
