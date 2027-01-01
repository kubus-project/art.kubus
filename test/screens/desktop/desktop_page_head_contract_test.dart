import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_wallet_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/moderation/my_reports_screen.dart';
import 'package:art_kubus/screens/node/add_node_screen.dart';
import 'package:art_kubus/screens/node/my_nodes_screen.dart';
import '../../support/messages_inbox_fixture.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:art_kubus/widgets/community/community_composer_media_tray.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/share_deep_link_navigation.dart';

import 'package:art_kubus/widgets/community/community_composer_controls.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_composer_layout.dart';
import 'package:art_kubus/widgets/isometric_pulse.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/providers/artwork_ar_config_provider.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/advanced_analytics_screen.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/activity/view_history_screen.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/screens/community/community_group_creation.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/community/profile_posts_screen.dart';
import 'package:art_kubus/screens/community/profile_people_screen.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart' as phone;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop_owner;
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/screens/download_app_screen.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/screens/map_markers/manage_markers_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/web3/artist/artist_analytics.dart';
import 'package:art_kubus/screens/web3/artist/artwork_ar_manager_screen.dart';
import 'package:art_kubus/screens/web3/dao/dao_analytics.dart';
import 'package:art_kubus/screens/web3/institution/event_manager.dart';
import 'package:art_kubus/screens/web3/institution/institution_analytics.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart';
import 'package:art_kubus/widgets/profile/profile_cover_field.dart';
import 'package:art_kubus/widgets/profile/profile_edit_form_body.dart';
import 'package:art_kubus/screens/spatial/prepared_scan_screen.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/screens/art/artwork_edit_screen.dart';
import 'package:art_kubus/screens/events/exhibition_creator_screen.dart';
import 'package:art_kubus/screens/web3/artist/collection_creator.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator.dart';
import 'package:art_kubus/screens/art/collection_settings_screen.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_backup_protection_screen.dart';
import 'package:art_kubus/screens/web3/dao/governance_hub.dart';
import 'package:art_kubus/screens/web3/marketplace/marketplace.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:art_kubus/widgets/home/home_activity.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/account_session_fixture.dart';
import '../../support/product_v5_qa_fixtures.dart';
import '../../support/profile_fixtures.dart';
import '../../support/qa_platform_provider.dart';
import '../../support/qa_font_loader.dart';
import '../../support/semantics_tree.dart';
import '../../support/verification_fixtures.dart';
import '../../support/security_page_fixture.dart';
import '../../support/wide_page.dart';

const _show = Exhibition(
    id: 'show',
    title: 'Shared currents',
    description: 'Works on paper from the river valley.');
const _event = KubusEvent(
    id: 'walk',
    title: 'Winter walk',
    description: 'A guided walk past the riverside murals.',
    locationName: 'Ljubljana riverside',
    city: 'Ljubljana',
    country: 'SI');
const _collection = 'Works on paper';
const _gallery = 'River gallery';

Future<List<Map<String, dynamic>>> _emptyPeoplePage(
  int page, {
  required bool force,
}) async =>
    const <Map<String, dynamic>>[];
const _artist = 'Ana Kovač';

class _AnalyticsConfig extends ConfigProvider {
  @override
  bool get enableAnalytics => true;
}

class _Stats extends StatsProvider {
  @override
  bool get analyticsBuildAvailable => true;
}

class _Collections implements BackendApiService {
  @override
  Future<Map<String, dynamic>> getCollection(String collectionId) async => {
        'id': collectionId,
        'name': _collection,
        'is_public': true,
        'artwork_count': 0,
        'artworks': <dynamic>[],
      };

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoStorageSavedItems extends SavedItemsProvider {
  @override
  Future<void> reconcileVisibleItems(Iterable<SavedItemRecord> items) async {}

  @override
  Future<void> hydrateSavedStatus({
    required SavedItemType type,
    required Iterable<String> ids,
  }) async {}
}

class _SavedInstitutionItems extends _NoStorageSavedItems {
  int count = 1;

  @override
  List<SavedItemRecord> get savedInstitutionItems => [
        if (count > 0)
          SavedItemRecord(
            type: SavedItemType.institution,
            id: 'shell-fixture-institution',
            savedAt: DateTime.utc(2026, 12, 18),
            title: 'Viewport fixture institution',
          ),
      ];

  @override
  int get savedInstitutionsCount => count;

  @override
  int get totalSavedCount => count;

  // The desktop wall reads the whole library through this one call.
  @override
  List<SavedItemRecord> getSavedItems({SavedItemType? type}) =>
      type == null || type == SavedItemType.institution
          ? savedInstitutionItems
          : const <SavedItemRecord>[];

  void clear() {
    count = 0;
    notifyListeners();
  }
}

class _SavedPosts extends _NoStorageSavedItems {
  final List<SavedItemRecord> _posts = [
    for (var index = 0; index < 30; index++)
      SavedItemRecord(
        type: SavedItemType.communityPost,
        id: 'saved-post-$index',
        savedAt: DateTime.utc(2026, 12, 1),
        title: 'Saved post $index',
      ),
  ];

  @override
  bool get isInitialized => true;

  @override
  List<SavedItemRecord> get savedPostItems => _posts;

  @override
  int get savedPostsCount => _posts.length;

  @override
  int get totalSavedCount => _posts.length;

  @override
  List<SavedItemRecord> getSavedItems({SavedItemType? type}) =>
      type == null || type == SavedItemType.communityPost
          ? _posts
          : const <SavedItemRecord>[];

  @override
  bool hasMore(SavedItemType type) => false;
}

class _DesktopShellEnvironment extends StatelessWidget {
  const _DesktopShellEnvironment({
    required this.view,
    required this.locale,
    required this.brightness,
  });

  final ui.FlutterView view;
  final ValueNotifier<Locale> locale;
  final ValueNotifier<Brightness> brightness;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([locale, brightness]),
        builder: (context, _) => Localizations.override(
          context: context,
          locale: locale.value,
          child: Theme(
            data: Theme.of(context).copyWith(brightness: brightness.value),
            child: MediaQuery.fromView(
              view: view,
              child: DesktopShell(),
            ),
          ),
        ),
      );
}

/// The comments card loads comments from its initState, and the provider
/// notifies synchronously there. That is outside this test; comments are not
/// part of the title, so the stub keeps them out of the build.
class _QuietArtworkProvider extends ArtworkProvider {
  @override
  Future<void> loadComments(String artworkId, {bool force = false}) async {}

  @override
  Future<void> incrementViewCount(String artworkId) async {}

  @override
  Future<Artwork?> refreshArtworkDetailMetadata(String artworkId) async =>
      getArtworkById(artworkId);
}

/// The artwork creator reads its draft by id; the sample's id is fixed.
class _Drafts extends ArtworkDraftsProvider {
  final _sample = ArtworkDraftState();

  @override
  ArtworkDraftState? getDraft(String draftId) =>
      draftId == 'shell-draft' ? _sample : super.getDraft(draftId);
}

/// How the server answers in a sample: with its record, never, or with an
/// error. Pages seeded from a provider stay ready in all three.
enum _Read { ready, loading, failed }

class _HeldPinSecurityWallet extends SecurityWallet {
  final Completer<bool> pendingPinRead = Completer<bool>();

  @override
  Future<bool> hasPinOrThrow() {
    reads++;
    return pendingPinRead.future;
  }
}

var _read = _Read.ready;
var _emptyInstitutions = false;

/// One tagged post and its trending tag, for the Community panes.
var _feed = false;
var _longProfilePosts = false;
var _viewerScopedProfilePosts = false;
final List<Map<String, String>> _viewerProfilePostQueries =
    <Map<String, String>>[];
Completer<http.Response>? _heldOwnerProfilePostsPageTwo;
Completer<void>? _ownerProfilePostsPageTwoStarted;

/// Reads held open by [_Read.loading]; answered before the tree goes.
final _held = <Completer<http.Response>>[];
Completer<http.Response>? _heldCreate;
Completer<void>? _createStarted;

Future<http.Response> _fixture(http.Request request) async {
  if (_emptyInstitutions && request.url.path == '/api/institutions') {
    return http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'institutions': <Object?>[],
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
  }
  if (request.method == 'POST' &&
      (request.url.path == '/api/community/posts' ||
          request.url.path == '/api/groups/g1/posts') &&
      _heldCreate != null) {
    if (!(_createStarted?.isCompleted ?? true)) _createStarted!.complete();
    return _heldCreate!.future;
  }
  if (_viewerScopedProfilePosts &&
      request.method == 'GET' &&
      request.url.path == '/api/community/posts') {
    _viewerProfilePostQueries.add(request.url.queryParameters);
    final page = request.url.queryParameters['page'] ?? '1';
    final signedIn = request.headers['Authorization'] != null;
    if (signedIn && page == '2' && _heldOwnerProfilePostsPageTwo != null) {
      final started = _ownerProfilePostsPageTwoStarted;
      if (started != null && !started.isCompleted) started.complete();
      return _heldOwnerProfilePostsPageTwo!.future;
    }
    final rows = signedIn
        ? <Map<String, dynamic>>[
            for (var index = 0; index < 20; index++)
              <String, dynamic>{
                'id': 'owner-post-$index',
                'authorName': 'Maja Novak',
                'authorUsername': 'maja',
                'content': index == 0
                    ? 'Owner page one post.'
                    : 'Owner list row $index.',
                'createdAt': '2026-10-01T10:00:00.000Z',
              },
          ]
        : <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'guest-post-1',
              'authorName': 'Maja Novak',
              'authorUsername': 'maja',
              'content': 'Guest public row.',
              'createdAt': '2026-10-01T10:00:00.000Z',
            },
          ];
    return http.Response(
      jsonEncode(<String, dynamic>{'success': true, 'data': rows}),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
  }
  if (_read == _Read.loading) {
    final held = Completer<http.Response>();
    _held.add(held);
    return held.future;
  }
  if (request.url.path.contains('gone')) return http.Response('{}', 404);
  if (_read == _Read.failed) return http.Response('{}', 500);
  if (_feed) {
    final feed = switch (request.url.path) {
      '/api/community/tags/trending' => [
          {'tag': 'tram', 'count': 3}
        ],
      '/api/community/posts' => [
          for (var index = 0; index < (_longProfilePosts ? 20 : 1); index++)
            {
              'id': index == 0 ? 'tram-post' : 'tram-post-$index',
              'authorName': 'Maja Novak',
              'authorUsername': 'maja',
              'content': index == 0
                  ? 'Night tram mural.'
                  : 'Another night tram post $index.',
              'tags': ['tram'],
              'createdAt': '2026-10-01T10:00:00.000Z'
            }
        ],
      _ => null,
    };
    if (feed != null) {
      return http.Response(jsonEncode({'success': true, 'data': feed}), 200,
          headers: {'content-type': 'application/json'});
    }
  }
  // A saved post shows its words only once its answer is here (N419).
  final savedPost = RegExp(r'^/api/community/posts/saved-post-(\d+)$')
      .firstMatch(request.url.path);
  if (savedPost != null) {
    return http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'data': <String, Object?>{
          'id': 'saved-post-${savedPost[1]}',
          'userId': '00000000-0000-4000-8000-000000000a01',
          'authorName': 'Maja Novak',
          'authorUsername': 'maja',
          'content': 'Saved post ${savedPost[1]}',
          'createdAt': '2026-12-01T10:00:00.000Z',
        },
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
  }
  final data = switch (request.url.path) {
    '/api/institutions' => {
        'institutions': [
          {
            'id': 'venue',
            'name': _gallery,
            'description': 'Exhibitions along the river.',
            'contactEmail': 'info@example.test',
            'website': 'https://example.test',
            'isVerified': true,
            'type': 'gallery',
            'address': 'River lane',
            'latitude': 46.05,
            'longitude': 14.5,
            'imageUrls': <String>[],
            'stats': {
              'totalVisitors': 0,
              'activeEvents': 0,
              'artworkViews': 0,
              'revenue': 0,
              'visitorGrowth': 0,
              'revenueGrowth': 0
            },
            'createdAt': '2026-07-01T10:00:00.000Z'
          }
        ]
      },
    '/api/events' => {
        'data': {'events': <Object>[]}
      },
    '/api/community/posts' => {'data': <Object>[]},
    // Who may change a record is part of reading it.
    '/api/collab/artwork/art-a/members' => {
        'data': {
          'members': [
            {'userId': qaOwner().id, 'role': 'editor'}
          ]
        }
      },
    _ => null,
  };
  if (data == null) return http.Response('{}', 400);
  return http.Response(jsonEncode({'success': true, ...data}), 200,
      headers: {'content-type': 'application/json'});
}

// All thirty audit kinds, including the three conditional narrow destinations.
// A null strip label uses the exact record name. A distinct label exercises
// generic and stale route titles independently of the resolved record.
class _Case {
  const _Case(this.name, this.title, this.page,
      {this.label, this.strip = false});
  final String name, title;
  final Widget page;
  final String? label;
  final bool strip;
}

List<_Case> _cases() => [
      const _Case('ar', 'AR marker', ArtworkArManagerScreen(artworkId: 'art-a'),
          label: 'AR'),
      const _Case('event', 'Winter walk',
          EventDetailScreen(eventId: 'walk', initialEvent: _event)),
      const _Case('event-link', 'Winter walk',
          EventDetailScreen(eventId: 'walk', initialEvent: _event),
          label: 'Details'),
      const _Case(
          'exhibition',
          'Shared currents',
          ExhibitionDetailScreen(
              exhibitionId: 'show', initialExhibition: _show)),
      const _Case(
          'exhibition-map',
          'Shared currents',
          ExhibitionDetailScreen(
              exhibitionId: 'show', initialExhibition: _show, embedded: true),
          label: 'Exhibition'),
      const _Case('invites', 'Invites', InvitesInboxScreen(embedded: true),
          strip: true),
      const _Case('saved', 'Saved', SavedItemsScreen(embedded: true),
          strip: true),
      // The shell opens the desktop page; the phone's stays with the phone.
      const _Case('owner', _artist, desktop_owner.ProfileScreen(),
          label: 'Profile'),
      const _Case(
        'profile-people',
        'Followers',
        ProfilePeopleScreen(
          walletAddress: 'owner',
          kind: ProfilePeopleScreenKind.followers,
          pageLoader: _emptyPeoplePage,
          initialRows: <Map<String, dynamic>>[],
          totalCount: 0,
          prefetchPeople: false,
        ),
      ),
      _Case(
          'profile-posts',
          'Posts',
          ProfilePostsScreen(
              userId: ProfileFixtures.wallet,
              initialCriticalPackage: ProfileFixtures.critical(),
              displayName: _artist,
              embedded: true),
          label: 'Details'),
      _Case(
          'group-feed',
          'Ljubljana makers',
          GroupFeedScreen(
              group: CommunityGroupSummary(
                  id: 'group',
                  name: 'Ljubljana makers',
                  description: 'People who make or follow art together.',
                  isPublic: true,
                  ownerWallet: 'owner',
                  memberCount: 214,
                  isMember: false,
                  isOwner: false),
              embedded: true)),
      const _Case('download', 'View in AR', DownloadAppScreen(),
          label: 'Download'),
      const _Case('shows', 'Exhibitions', ExhibitionListScreen(embedded: true),
          label: 'Exhibitions'),
      const _Case('analytics', 'Figures', ArtistAnalytics(),
          label: 'Analytics'),
      const _Case('dao', 'Figures', DAOAnalytics(embedded: true),
          label: 'Analytics'),
      const _Case('institution-analytics', 'Reach', InstitutionAnalytics(),
          label: 'Reach'),
      const _Case('manager', 'Manage', EventManager(embedded: true),
          label: 'Manage'),
      const _Case('artwork', 'Riverside mural',
          DesktopArtworkDetailScreen(artworkId: 'art-a')),
      const _Case('artwork-link', 'Riverside mural',
          DesktopArtworkDetailScreen(artworkId: 'art-a', showAppBar: true),
          label: 'Details'),
      const _Case('collection', _collection,
          CollectionDetailScreen(collectionId: 'work')),
      const _Case('collection-embedded', _collection,
          CollectionDetailScreen(collectionId: 'work', embedded: true)),
      _Case(
          'post',
          'Post',
          PostDetailScreen(
              post: CommunityPost(
                  id: 'post',
                  authorName: 'Maja Novak',
                  authorUsername: 'maja',
                  content: 'From the atelier.',
                  timestamp: DateTime.utc(2026, 10, 1)))),
      const _Case('institution', _gallery,
          InstitutionDetailScreen(institutionId: 'venue', embedded: true)),
      const _Case('institution-gone', 'Oops',
          InstitutionDetailScreen(institutionId: 'gone', embedded: true)),
      const _Case('markers', 'Markers', ManageMarkersScreen(embedded: true),
          strip: false),
      const _Case('advanced', 'Figures',
          AdvancedAnalyticsScreen(statType: 'Engagement', embedded: true),
          label: 'Analytics'),
      const _Case(
          'settings', 'Settings', DesktopSettingsScreen(embeddedInShell: true)),
      const _Case('history', 'History', ViewHistoryScreen(embedded: true),
          strip: true),
      const _Case('achievements', 'Badges', AchievementsPage()),
      const _Case('desktop-wallet', 'Wallet', DesktopConnectWalletScreen(),
          label: 'Details'),
      const _Case('wallet', 'Connect wallet', ConnectWallet(),
          label: 'Details'),
      const _Case('community', 'Feed', DesktopCommunityScreen(),
          label: 'Details'),
      const _Case('messages', 'Messages', MessagesScreen(), label: 'Details'),
      const _Case(
          'compact-art', 'Riverside mural', ArtDetailScreen(artworkId: 'art-a'),
          label: 'Details'),
    ];

Future<void> _pump(WidgetTester tester, double width, Widget child,
    {bool signedIn = false,
    Brightness brightness = Brightness.light,
    List<SingleChildWidget> extraProviders = const [],
    Map<String, WidgetBuilder> routes = const {}}) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final verification = await readyVerificationProvider(verificationState(
      accountId: ProfileFixtures.wallet,
      artist: true,
      institutionIds: ['venue']));
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(tester,
      // Named routes belong to the app's own navigator.
      child: routes.isNotEmpty
          ? child
          : Navigator(
              pages: [
                const MaterialPage<void>(child: SizedBox.shrink()),
                MaterialPage<void>(child: child)
              ],
              onDidRemovePage: (_) {},
            ),
      size: Size(width, 960),
      brightness: brightness,
      signedInProfile: signedIn ? qaOwner() : null,
      routes: routes,
      extraProviders: [
        ChangeNotifierProvider(create: (_) => verification),
        ChangeNotifierProvider<ConfigProvider>(
            create: (_) => _AnalyticsConfig()),
        ChangeNotifierProvider<StatsProvider>(create: (_) => _Stats()),
        ChangeNotifierProvider(create: (_) => AnalyticsFiltersProvider()),
        ChangeNotifierProvider(create: (_) => ArtworkArConfigProvider()),
        ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
        ChangeNotifierProvider<ArtworkDraftsProvider>(create: (_) => _Drafts()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
        ChangeNotifierProvider(create: (_) => SupportCenterProvider()),
        ChangeNotifierProvider(
            create: (_) =>
                KubusNodeProvider(service: KubusNodeService(isWeb: false))),
        ChangeNotifierProvider<PlatformProvider>.value(
          value: qaPlatformProvider(),
        ),
        ChangeNotifierProvider(create: (_) => PortfolioProvider()),
        ChangeNotifierProvider<ArtworkProvider>(
            create: (_) =>
                _QuietArtworkProvider()..seedArtworksForTesting([qaArtwork()])),
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => _NoStorageSavedItems()),
        ChangeNotifierProvider(
            create: (_) => CollectionsProvider(api: _Collections())
              ..seedPublicPresentation(
                  const {'id': 'work', 'title': _collection, 'itemCount': 0})),
        ...extraProviders,
      ]);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  FlutterError.onError = previous;
  expect(errors, isEmpty);
}

Future<void> _dispose(WidgetTester tester) async {
  if (_held.isNotEmpty) {
    _read = _Read.failed;
    for (final held in _held) {
      held.complete(http.Response('{}', 500));
    }
    _held.clear();
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 7));
  SocketService().disconnect();
  await tester.pump(const Duration(seconds: 21));
}

class _OnePhoto extends ImagePickerPlatform {
  List<XFile> get _files => [
        XFile.fromData(
            base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ'
                'AAAADUlEQVR4nGNgYGBgAAAABQABh6FO1AAAAABJRU5ErkJggg=='),
            path: 'river.png',
            mimeType: 'image/png')
      ];

  @override
  Future<XFile?> getImageFromSource(
          {required ImageSource source,
          ImagePickerOptions options = const ImagePickerOptions()}) async =>
      _files.first;

  @override
  Future<List<XFile>> getMultiImageWithOptions(
          {MultiImagePickerOptions options =
              const MultiImagePickerOptions()}) async =>
      _files;
}

class _PendingCommunityHub extends CommunityHubProvider {
  final Completer<CommunityGroupSummary?> creation = Completer();
  bool requested = false;

  @override
  Future<CommunityGroupSummary?> createGroup({
    required String name,
    String? description,
    bool isPublic = true,
    String? coverImage,
  }) {
    requested = true;
    return creation.future;
  }
}

class _OneChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  List<Conversation> get conversations =>
      [Conversation(id: 'talk', title: 'Gallery talk', isGroup: true)];
}

const _institutionRecord = '00000000-0000-4000-8000-000000000001';

Future<void> _pumpDesktopShell(
  WidgetTester tester, {
  CommunityHubProvider? communityHub,
  SavedItemsProvider? savedItemsProvider,
  Widget shellChild = const DesktopShell(),
  double width = 1440,
  ChatProvider? chat,
  List<SingleChildWidget> extraProviders = const [],
  Map<String, WidgetBuilder> routes = const {},
}) async {
  await _pump(
    tester,
    width,
    shellChild,
    routes: routes,
    extraProviders: [
      if (chat != null) ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ChangeNotifierProvider<DeepLinkProvider>(
          create: (_) => DeepLinkProvider()),
      if (communityHub != null)
        ChangeNotifierProvider<CommunityHubProvider>.value(value: communityHub),
      if (savedItemsProvider != null)
        ChangeNotifierProvider<SavedItemsProvider>.value(
            value: savedItemsProvider),
      ...extraProviders,
    ],
  );
}

/// The shell's own frame, the one that carries the rail: Community keeps a
/// second one around its board.
BuildContext _desktopShellContext(WidgetTester tester) =>
    tester.element(find.byWidgetPredicate(
        (widget) => widget is DesktopShellFrame && widget.island != null));

Future<void> _openImportWalletFromActivity(WidgetTester tester) async {
  final context = _desktopShellContext(tester);
  final opened = await ActivityNavigation.openDestination(
    context,
    ResolvedDestination(AppDestination.importWallet),
  );
  expect(opened, isTrue);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// The wallet's own page with its three ways, gone on to the import.
Future<void> _openImportFromTheWays(WidgetTester tester) async {
  final opened = await ActivityNavigation.openDestination(
    _desktopShellContext(tester),
    ResolvedDestination(AppDestination.connectWallet),
  );
  expect(opened, isTrue);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await _chooseImport(tester);
}

Future<void> _chooseImport(WidgetTester tester) async {
  expect(_walletChoice(), findsOneWidget);
  final way = find.text('Link existing wallet', findRichText: true);
  await tester.ensureVisible(way);
  await tester.tap(way);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  expect(_walletChoice(), findsNothing);
}

Future<void> _openSavedFromActivity(WidgetTester tester) async {
  final opened = await ActivityNavigation.openDestination(
    _desktopShellContext(tester),
    ResolvedDestination(AppDestination.saved),
  );
  expect(opened, isTrue);
  await tester.pump();
}

Future<bool> _systemBack(WidgetTester tester) =>
    Navigator.of(_desktopShellContext(tester)).maybePop();

void _oneTitle(WidgetTester tester, String title) {
  // A named cover or portrait is an image, not a second spoken heading.
  // Scoped to the hosted page, so that rail labels are not counted.
  final host = find.byType(DesktopSubScreen);
  final names = <String>[];
  void visit(SemanticsNode node) {
    if (node.isInvisible) return;
    final data = node.getSemanticsData();
    if (!node.isMergedIntoParent && !data.flagsCollection.isImage) {
      names.addAll(data.label.split('\n'));
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  if (host.evaluate().isNotEmpty) {
    visit(tester.getSemantics(host));
  } else {
    names.addAll(spokenNodes(tester)
        .where((node) => !node.flagsCollection.isImage)
        .expand((node) => node.label.split('\n')));
  }
  expect(names.where((label) => label == title), hasLength(1),
      reason: 'Spoken titles in $names');
  final square =
      find.byWidgetPredicate((w) => w is KubusSquareTitle && w.title == title);
  final label = find.text(title, findRichText: true);
  final text = host.evaluate().isEmpty
      ? label
      : find.descendant(of: host, matching: label);
  expect(text.evaluate().length + square.evaluate().length, 1,
      reason: 'One visual heading for $title');
}

/// The hosted page has one title and one owner of its head. Where the shell
/// owns it, the family's rising word stands there and never the old strip.
void _expectOneHead(WidgetTester tester, _Case sample) {
  final host = find.byType(DesktopSubScreen);
  expect(host, findsOneWidget);
  expect(
      tester
          .widget<DesktopPagePresentation>(find.descendant(
              of: host, matching: find.byType(DesktopPagePresentation)))
          .owner,
      sample.strip ? DesktopHeadOwner.shell : DesktopHeadOwner.page);
  expect(find.descendant(of: host, matching: find.byType(KubusScreenHeaderBar)),
      findsNothing);
  if (sample.strip) {
    expect(find.descendant(of: host, matching: find.byType(KubusSquareTitle)),
        findsOneWidget);
  }
  _oneTitle(tester, sample.title);
}

const _pictures = {
  'exhibition',
  'event',
  'artwork',
  'collection',
  'institution',
  'profile-posts',
  'group-feed',
  'analytics',
  'settings',
  'edit',
  'updates'
};

/// Pages the app pushes bare or that are not in the audit list above.
List<_Case> _bare() => [
      const _Case('edit', 'Edit', ProfileEditScreen()),
      const _Case('updates', 'Updates', HomeUpdatesScreen()),
      const _Case('activity', 'Activity', ActivityScreen(embedded: true)),
      const _Case('owner-bare', _artist, desktop_owner.ProfileScreen()),
      _Case(
          'person',
          _artist,
          UserProfileScreen(
              userId: 'other',
              initialCriticalPackage: ProfileFixtures.critical())),
      const _Case('person-gone', 'Oops', UserProfileScreen(userId: 'gone')),
      const _Case(
          'post-bare', 'Post', PostDetailScreen(postId: 'missing-post')),
      const _Case('settings-bare', 'Settings',
          DesktopSettingsScreen(embeddedInShell: true)),
      const _Case('security', 'Security', WalletBackupProtectionScreen()),
      _Case('recovery', 'Phrase', MnemonicRevealScreen(onShellExit: (_) {})),
      const _Case('support', 'Support',
          DesktopSubScreen(title: 'Support', child: SupportCenterScreen())),
      const _Case(
          'scan',
          'Scan',
          DesktopSubScreen(
              title: 'Details', child: PreparedScanScreen(artworkId: 'art-a'))),
      const _Case(
          'scan-gone',
          'Oops',
          DesktopSubScreen(
              title: 'Details', child: PreparedScanScreen(artworkId: 'gone'))),
      const _Case(
          'artwork-edit',
          'Edit',
          DesktopSubScreen(
              title: 'Edit',
              child: ArtworkEditScreen(
                  artworkId: 'art-a', chrome: ArtworkEditChrome.workspace))),
      const _Case(
          'artwork-edit-missing',
          'Edit',
          DesktopSubScreen(
              title: 'Edit',
              child: ArtworkEditScreen(
                  artworkId: 'gone', chrome: ArtworkEditChrome.workspace))),
      const _Case(
          'artwork-creator', 'Artwork', ArtworkCreator(draftId: 'shell-draft')),
      const _Case(
          'collection-settings',
          _collection,
          CollectionSettingsScreen(
              collectionIndex: -1,
              collectionName: _collection,
              collectionId: 'work',
              embedded: true)),
      const _Case('exhibition-creator', 'Exhibition',
          ExhibitionCreatorScreen(embedded: true)),
      const _Case('collection-creator', 'Collection',
          CollectionCreator(embedded: true)),
      const _Case('event-creator', 'Event', EventCreator(embedded: true)),
      const _Case('governance', 'Govern',
          DesktopSubScreen(title: 'Details', child: GovernanceHub())),
      const _Case('marketplace', 'Marketplace',
          DesktopSubScreen(title: 'Details', child: Marketplace())),
      const _Case('node', 'Node',
          DesktopSubScreen(title: 'Details', child: KubusNodeScreen())),
      const _Case('reports', 'Reports', MyReportsScreen()),
      const _Case('my-nodes', 'Nodes', MyNodesScreen()),
      const _Case('add-node', 'Add', AddNodeScreen()),
      const _Case('messages-bare', 'Messages', MessagesScreen()),
      const _Case('wallet-home', 'Wallet',
          DesktopSubScreen(title: 'Details', child: WalletHome())),
    ];

/// The audit samples as the app pushes them: inside the titled sub-screen.
Widget _pushedAs(_Case sample) => _bare().any((c) => c.name == sample.name)
    ? sample.page
    : DesktopSubScreen(title: sample.label ?? sample.title, child: sample.page);

_Case _case(String name) =>
    [..._cases(), ..._bare()].firstWhere((c) => c.name == name);

/// The page's own word when its record is gone, drawn from squares.
Finder _goneWord() => find.byWidgetPredicate(
    (widget) => widget is KubusSquareTitle && widget.title.startsWith('Oops'));

/// What the page itself shows in this state. Its name in the shell is often
/// another word than the one it draws.
Finder _stateSays(_Case sample, _Read read) => switch ((sample.name, read)) {
      ('activity', _) => saidOnPage('Discover local art'),
      ('collection-settings', _) => saidOnPage('Collection'),
      ('institution', _Read.failed) => saidOnPage('This did not load.'),
      ('institution', _Read.loading) => saidOnPage('Institution'),
      // Its address answers 404 in both states.
      ('institution-gone', _Read.ready || _Read.failed) =>
        find.textContaining('It may have been removed or made private.'),
      ('institution-gone', _Read.loading) => saidOnPage('Institution'),
      ('marketplace', _) => saidOnPage('Market'),
      ('person-gone', _Read.loading) => find.byType(KubusPageLoading),
      ('post-bare', _Read.loading) => find.byType(InlineLoading),
      ('post-bare', _) => saidOnPage('This did not load.'),
      ('recovery', _) => saidOnPage('Phrase'),
      // Its address answers 404 in both states.
      ('scan-gone', _Read.ready || _Read.failed) => find.descendant(
          of: find.byType(PreparedScanScreen),
          matching: find.byType(PublicEntityNotFoundBody),
        ),
      ('scan-gone', _) => saidOnPage('Your yes'),
      ('scan', _) => saidOnPage('Your yes'),
      _ => saidOnPage(sample.title),
    };

/// The real shell at [width] with [screen] pushed into it.
Future<void> _openInRealShell(
  WidgetTester tester,
  Widget screen, {
  double width = 1440,
  bool signedIn = false,
  bool waitForStable = true,
  Brightness brightness = Brightness.light,
  WalletProvider? walletProvider,
  CommunityHubProvider? communityHub,
}) async {
  tester.view.physicalSize = Size(width, 960);
  tester.view.devicePixelRatio = 1;
  await _pump(
    tester,
    width,
    MediaQuery.fromView(view: tester.view, child: const DesktopShell()),
    signedIn: signedIn,
    brightness: brightness,
    extraProviders: [
      if (walletProvider != null)
        ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
      if (communityHub != null)
        ChangeNotifierProvider<CommunityHubProvider>.value(value: communityHub),
      ChangeNotifierProvider<DeepLinkProvider>(
          create: (_) => DeepLinkProvider()),
    ],
  );
  tester
      .widget<DesktopShellScope>(find.byType(DesktopShellScope))
      .pushScreen(screen);
  if (waitForStable) {
    await _settle(tester);
  } else {
    await tester.pump();
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Exactly one control is called Back, and it is the square on the rail.
void _oneRailBack(WidgetTester tester, {String? reason}) {
  final back = find.byTooltip('Back');
  expect(back, findsOneWidget, reason: reason);
  expect(find.descendant(of: find.byType(KubusUprightIslands), matching: back),
      findsOneWidget,
      reason: reason);
  final rect = tester.getRect(back);
  expect(rect.left, 40, reason: reason);
  expect(rect.size, const Size(56, 48), reason: reason);
  expect(
      spokenNodes(tester).where(
          (node) => node.label == 'Back' && node.flagsCollection.isButton),
      hasLength(1),
      reason: reason);
  expect(find.byIcon(Icons.arrow_back), findsNothing, reason: reason);
  expect(
      find.byWidgetPredicate((w) =>
          w is KubusIcon && w.glyph == KubusGlyph.back && w.quarterTurns == 0),
      findsOneWidget,
      reason: reason);
}

/// No control of the hosted page stands under the rail's Back.
void _expectClearCorner(WidgetTester tester, {String? reason}) {
  final corner = tester.getRect(find.byTooltip('Back'));
  final controls = find.descendant(
      of: find.byType(DesktopHomeSlot),
      matching: find.byWidgetPredicate((w) =>
          w is IconButton ||
          (w is Semantics && w.properties.onTap != null) ||
          (w is InkResponse && w.onTap != null)));
  for (final element in controls.evaluate()) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final rect = MatrixUtils.transformRect(
        box.getTransformTo(null), Offset.zero & box.size);
    // A page-wide tap target is not a control in the corner.
    if (rect.width > 400) continue;
    expect(rect.overlaps(corner), isFalse,
        reason: '$reason: ${element.widget.runtimeType} at $rect');
  }
}

// Opt-in capture uses the same paint layer and local fonts as test/qa.
Future<void> _capture(WidgetTester tester, String name) async {
  final path = Platform.environment['QA_HEAD_SHOTS'];
  if (path == null) return;
  final root = tester.binding.rootElement!.renderObject!;
  final layer = root.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(root.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('$path-$name.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// The first wallet step alone offers the choices; the title stays on every step.
Finder _walletChoice() =>
    find.text('Connect external wallet', findRichText: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('one unwrapping finds the hosted page behind every wrapper', () {
    for (final sample in _cases()) {
      final hosted = KeyedSubtree(
          key: ObjectKey(sample),
          child: PageStorage(
              bucket: PageStorageBucket(),
              child:
                  DesktopSubScreen(title: sample.title, child: sample.page)));
      expect(DesktopShellFrame.hostedPage(hosted), same(sample.page),
          reason: sample.name);
    }
  });

  test('a page that does not centre itself is held to the shared columns', () {
    // On a wide window these stood at the left edge while every other page
    // stood on the centred columns.
    for (final page in const <Widget>[
      AchievementsPage(),
      MessagesScreen(),
      CollectionDetailScreen(collectionId: 'collection'),
    ]) {
      expect(DesktopShellFrame.usesRailBack(page), isTrue, reason: '$page');
      expect(DesktopShellFrame.fillsWindow(page), isFalse, reason: '$page');
    }
  });

  test('the pages that take the window are the ones named here', () {
    // They keep the centred columns themselves; that is measured page by page
    // under "one Back on the rail". Every other page is held by the shell.
    expect(
      {
        for (final sample in [..._cases(), ..._bare()])
          if (DesktopShellFrame.fillsWindow(sample.page)) sample.name,
      },
      {
        'event',
        'event-link',
        'exhibition',
        'exhibition-map',
        'download',
        'artwork',
        'artwork-link',
        'post',
        'post-bare',
        'institution',
        'institution-gone',
        'settings',
        'settings-bare',
        'community',
        'compact-art',
        'scan',
        'scan-gone',
        'governance',
      },
    );
    expect(DesktopShellFrame.fillsWindow(const DesktopMapScreen()), isTrue);
  });

  for (final sample in _cases().where((sample) => const {
        'group-feed',
        'profile-people',
        'profile-posts',
        'advanced',
        'dao',
        'ar',
      }.contains(sample.name))) {
    testWidgets('${sample.name} title stays on grid column one',
        (tester) async {
      await _openInRealShell(tester, _pushedAs(sample),
          signedIn: const {'profile-people', 'ar'}.contains(sample.name));
      try {
        for (final width in <double>[1024, 1280, 1440]) {
          tester.view.physicalSize = Size(width, 960);
          await _settle(tester);
          final title = find.descendant(
            of: find.byWidget(sample.page),
            matching: find.byType(KubusSquareTitle),
          );
          expect(title, findsOneWidget, reason: '$width');
          _oneTitle(tester, sample.title);
          final titleRender =
              tester.renderObject<RenderKubusSquareTitle>(title);
          expect(
            titleRender.localToGlobal(titleRender.wordInkOrigin).dx,
            closeTo(KubusGrid.forWidth(width).titleX, .6),
            reason: '$width',
          );
        }
      } finally {
        await _dispose(tester);
      }
    });
  }

  for (final read in _Read.values) {
    testWidgets('profile posts stay right of the island in ${read.name}',
        (tester) async {
      _read = read;
      final sample = _case('profile-posts');
      await _openInRealShell(tester, _pushedAs(sample));
      try {
        for (final width in <double>[900, 1024, 1280, 1440]) {
          tester.view.physicalSize = Size(width, 960);
          await _settle(tester);
          // The word and what stands in the page's column.
          for (final part in [
            find.descendant(
              of: find.byWidget(sample.page),
              matching: find.byType(KubusSquareTitle),
            ),
            find.text(_artist, findRichText: true).last,
          ]) {
            expect(
              tester.getRect(part).left,
              greaterThan(KubusIslandMetrics.uprightRailLeft(width) +
                  KubusIslandMetrics.thickness),
              reason: '$width, ${read.name}',
            );
          }
        }
      } finally {
        await _dispose(tester);
      }
    });
  }

  for (final inShell in <bool>[false, true]) {
    testWidgets(
        'profile posts use the reading edge and Back its place, shell=$inShell',
        (tester) async {
      _feed = true;
      _longProfilePosts = true;
      final sample = _case('profile-posts');
      if (inShell) {
        await _openInRealShell(tester, _pushedAs(sample));
      } else {
        await _pump(
          tester,
          1440,
          ProfilePostsScreen(
            userId: ProfileFixtures.wallet,
            initialCriticalPackage: ProfileFixtures.critical(),
            displayName: _artist,
          ),
        );
      }
      try {
        for (final width in <double>[1024, 1053, 1054, 1440, 2560]) {
          tester.view.physicalSize = Size(width, 960);
          await _settle(tester);
          final post = find.text('Night tram mural.');
          expect(post, findsOneWidget, reason: '$width populated post');
          final card = find.ancestor(
            of: post,
            matching: find.byType(CommunityPostCard),
          );
          expect(card, findsOneWidget, reason: '$width post card');
          final gridWidth = math.min(width, KubusGrid.widest).toDouble();
          final outside = KubusGrid.outside(width);
          final grid = KubusGrid.forWidth(gridWidth);
          expect(
            tester.getRect(post).left,
            closeTo(outside + grid.readingX, .6),
            reason: '$width first post reading edge',
          );
          final back = find.byTooltip('Back');
          expect(back, findsOneWidget, reason: '$width standalone Back');
          // Where every page has it: over the rail, or on the page's margin.
          expect(
            tester.getRect(back).left,
            closeTo(inShell ? 40 : outside + grid.gutter, .6),
            reason: '$width Back',
          );
          if (width == 2560) {
            final list = find.descendant(
              of: find.byType(ProfilePostsScreen),
              matching: find.byType(CustomScrollView),
            );
            expect(list, findsOneWidget);
            final scroll = tester.state<ScrollableState>(find
                .descendant(
                  of: list,
                  matching: find.byType(Scrollable),
                )
                .first);
            expect(scroll.position.maxScrollExtent, greaterThan(360));
            for (final x in [4.0, 2556.0]) {
              await tester.sendEventToBinding(PointerScrollEvent(
                kind: PointerDeviceKind.mouse,
                position: Offset(x, 400),
                scrollDelta: const Offset(0, 180),
              ));
              await tester.pump();
              expect(scroll.position.pixels, x == 4 ? 180 : 360,
                  reason: '$width shell posts wheel at x=$x');
            }
          }
        }
      } finally {
        _feed = false;
        _longProfilePosts = false;
        await _dispose(tester);
      }
    });
  }

  testWidgets(
      'profile post rows drop across a viewer change and reject a late owner page',
      (tester) async {
    _viewerScopedProfilePosts = true;
    _heldOwnerProfilePostsPageTwo = Completer<http.Response>();
    _ownerProfilePostsPageTwoStarted = Completer<void>();
    await _pump(
      tester,
      1440,
      ProfilePostsScreen(
        userId: ProfileFixtures.wallet,
        initialCriticalPackage: ProfileFixtures.critical(),
      ),
      signedIn: true,
    );
    try {
      await letSessionReadsAnswer(tester);
      for (var frame = 0;
          frame < 20 && find.text('Owner page one post.').evaluate().isEmpty;
          frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Owner page one post.'), findsOneWidget);
      expect(_viewerProfilePostQueries.first['authorWallet'],
          ProfileFixtures.wallet,
          reason: 'the owner list uses the signed-in profile selector');

      for (var step = 0;
          step < 20 && !_ownerProfilePostsPageTwoStarted!.isCompleted;
          step++) {
        await tester.drag(
            find.byType(CustomScrollView).last, const Offset(0, -900));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_ownerProfilePostsPageTwoStarted!.isCompleted, isTrue,
          reason: 'the owner page two request is held before account change');

      final profile = tester
          .element(find.byType(ProfilePostsScreen))
          .read<ProfileProvider>();
      AccountSessionFixture.end();
      profile.signOut();
      await tester.pump();
      await letSessionReadsAnswer(tester);
      for (var frame = 0;
          frame < 20 && find.text('Guest public row.').evaluate().isEmpty;
          frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Owner page one post.'), findsNothing,
          reason: 'the earlier viewer rows are removed immediately');
      expect(find.text('Guest public row.'), findsOneWidget);

      _heldOwnerProfilePostsPageTwo!.complete(
        http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'owner-late-post',
                'authorName': 'Maja Novak',
                'authorUsername': 'maja',
                'content': 'Late owner page response.',
                'createdAt': '2026-10-01T10:00:00.000Z',
              },
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        ),
      );
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Late owner page response.'), findsNothing);
      expect(find.text('Guest public row.'), findsOneWidget);
    } finally {
      _viewerScopedProfilePosts = false;
      _heldOwnerProfilePostsPageTwo = null;
      _ownerProfilePostsPageTwoStarted = null;
      await _dispose(tester);
    }
  });

  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    // A block list read left open by an earlier test would hold back the feed.
    BlockListService().setReadAccountSetOverrideForTesting(null);
    _read = _Read.ready;
    _feed = false;
    _longProfilePosts = false;
    _viewerScopedProfilePosts = false;
    _viewerProfilePostQueries.clear();
    _heldOwnerProfilePostsPageTwo = null;
    _ownerProfilePostsPageTwoStarted = null;
    // The first-visit intro of a web3 page is a route over the whole shell.
    // A request looks at the stored sign-in before it is sent; a read left
    // open by an earlier test would hold it back.
    FlutterSecureStorage.setMockInitialValues({});
    BackendApiService().resetCredentialStoreForTesting();
    // The same holds for the account's stored block list.
    AccountIdentity.resetForTesting();
    SharedPreferences.setMockInitialValues({
      'DAO_onboarding_completed': true,
      'Marketplace_onboarding_completed': true,
    });
    BackendApiService().setHttpClient(MockClient(_fixture));
  });
  tearDown(() => BackendApiService().setHttpClient(createPlatformHttpClient()));

  testWidgets('prepared scan has exactly one Back on the rail at 1440',
      (tester) async {
    await _openInRealShell(
      tester,
      const PreparedScanScreen(artworkId: 'art-a'),
    );
    try {
      _oneRailBack(tester);
      _expectClearCorner(tester);
    } finally {
      await _dispose(tester);
    }
  });

  for (final secondAbove in <bool>[false, true]) {
    testWidgets(
        'a private post closes when the session ends with second route above: $secondAbove',
        (tester) async {
      AccountIdentity.resetForTesting();
      AccountIdentity.setAccountKey('private-post-before');
      final post = CommunityPost(
        id: 'private-post',
        authorName: 'Member',
        content: 'Private group words',
        timestamp: DateTime.utc(2026, 12, 1),
      );
      final page = PostDetailScreen(post: post, isPrivateGroupPost: true);
      try {
        await _openInRealShell(tester, page, signedIn: true);
        expect(find.text(post.content), findsOneWidget);
        if (secondAbove) {
          DesktopShellScope.of(_desktopShellContext(tester))!.pushScreen(
            const DesktopSubScreen(
              title: 'Support',
              child: SupportCenterScreen(),
            ),
          );
          await _settle(tester);
          expect(find.byType(SupportCenterScreen), findsOneWidget);
        }

        AccountIdentity.setAccountKey('');
        await AccountIdentity.notifyChanged();
        await tester.pump();
        await _settle(tester);
        if (secondAbove) {
          await tester.tap(find.byTooltip('Back'));
          await _settle(tester);
        }
        expect(find.byTooltip('Back'), findsOneWidget);
        expect(find.text(post.content), findsNothing);
        expect(find.text('Member'), findsNothing);
        expect(_goneWord(), findsOneWidget);
        expect(
          find.text(lookupAppLocalizations(const Locale('en')).commonOpenMap),
          findsOneWidget,
        );
        expect(find.byType(CommunityPostCard), findsNothing);
        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(find.byWidget(page), findsNothing);
        expect(find.text(post.content), findsNothing);
      } finally {
        await _dispose(tester);
        AccountIdentity.resetForTesting();
      }
    });
  }

  testWidgets('another person signing in takes the private post page away',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('private-post-before');
    final page = PostDetailScreen(
      post: CommunityPost(
        id: 'private-post',
        authorName: 'Member',
        content: 'Private group words',
        timestamp: DateTime.utc(2026, 12, 1),
      ),
      isPrivateGroupPost: true,
    );
    try {
      await _openInRealShell(tester, page, signedIn: true);
      expect(find.text('Private group words'), findsOneWidget);

      AccountIdentity.setAccountKey('private-post-after');
      await AccountIdentity.notifyChanged();
      await tester.pump();
      await _settle(tester);
      expect(find.byWidget(page), findsNothing);
      expect(find.text('Private group words'), findsNothing);
    } finally {
      await _dispose(tester);
      AccountIdentity.resetForTesting();
    }
  });

  testWidgets('prepared scan keeps the centred columns on a very wide window',
      (tester) async {
    await _openInRealShell(
      tester,
      const PreparedScanScreen(artworkId: 'art-a'),
    );
    try {
      Future<Rect> title(double width) async {
        tester.view.physicalSize = Size(width, 960);
        await _settle(tester);
        return tester.getRect(find.descendant(
            of: find.byType(PreparedScanScreen),
            matching: find.byType(KubusSquareTitle)));
      }

      final drawn = await title(1440);
      final wide = await title(2400);
      expect(wide.left, closeTo(drawn.left + 480, .6));
      expect(wide.width, closeTo(drawn.width, .6));
    } finally {
      await _dispose(tester);
    }
  });

  for (final (name, page) in <(String, Widget)>[
    ('prepared scan', const PreparedScanScreen(artworkId: 'gone')),
    (
      'AR manager',
      const ArtworkArManagerScreen(artworkId: 'gone'),
    ),
  ]) {
    testWidgets('$name gone state clears the rail at its width boundary',
        (tester) async {
      _read = _Read.ready;
      await _openInRealShell(tester, page, signedIn: true);
      try {
        final l = lookupAppLocalizations(const Locale('en'));
        final messageStart = l.publicEntityNotFoundMessage.split('. ').first;
        for (final width in <double>[900, 960, 1023, 1024, 1025]) {
          tester.view.physicalSize = Size(width, 500);
          await _settle(tester);
          expect(find.byTooltip('Back'), findsOneWidget, reason: '$width');
          expect(_goneWord(), findsOneWidget, reason: '$width gone title');
          final message = tester.getRect(
            find.textContaining(messageStart, findRichText: true),
          );
          final mapLabel = find.text(l.commonOpenMap);
          final map = find.ancestor(
            of: mapLabel,
            matching: find.byType(TextButton),
          );
          expect(map, findsOneWidget, reason: '$width open map action');
          final railRight = KubusIslandMetrics.uprightRailLeft(width) +
              KubusIslandMetrics.thickness;
          if (width < KubusGrid.desktopFrom) {
            expect(message.left, greaterThan(railRight), reason: '$width');
            expect(
              tester.getRect(map).left,
              greaterThan(railRight),
              reason: '$width',
            );
          } else {
            final reading = KubusGrid.forWidth(width).readingX;
            expect(message.left, closeTo(reading, .6), reason: '$width');
            expect(
              tester.getRect(map).left,
              closeTo(reading, .6),
              reason: '$width',
            );
          }
        }
      } finally {
        await _dispose(tester);
      }
    });
  }

  for (final sample in [..._cases(), ..._bare()]) {
    for (final read in _Read.values) {
      testWidgets('one Back on the rail: ${sample.name} ${read.name}',
          (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        _read = read;
        _emptyInstitutions = sample.name == 'institution-gone';
        final securityWallet = sample.name == 'security'
            ? switch (read) {
                _Read.loading => _HeldPinSecurityWallet(),
                _Read.failed => SecurityWallet(pinReadFails: true),
                _Read.ready => SecurityWallet(),
              }
            : null;
        try {
          await _openInRealShell(tester, _pushedAs(sample),
              walletProvider: securityWallet,
              waitForStable: sample.name != 'security' || read != _Read.loading,
              signedIn: const {
                'ar',
                'owner',
                'owner-bare',
                'advanced',
                'analytics',
                'dao',
                'institution-analytics',
                'edit',
                'updates',
                'activity',
                'artwork-edit',
                'artwork-edit-missing',
                'manager',
                'scan-gone',
              }.contains(sample.name));
          final page = find.byType(DesktopHomeSlot);
          var drawn = <String, ({double left, double width})>{};
          for (final width in [1440.0, 2400.0, 1024.0, 1025.0]) {
            tester.view.physicalSize = Size(width, 960);
            if (sample.name == 'security' && read == _Read.loading) {
              await tester.pump();
            } else {
              await _settle(tester);
            }
            _oneRailBack(tester, reason: '$width');
            _expectClearCorner(tester, reason: '$width');
            final stateAnchor = sample.name == 'security'
                ? switch (read) {
                    _Read.loading => find.descendant(
                        of: page, matching: find.byType(IsometricPulse)),
                    _Read.failed => find.byType(KubusProblemLine),
                    _Read.ready => find
                        .byKey(const ValueKey<String>('security-methods-list')),
                  }
                : _stateSays(sample, read);
            expect(stateAnchor, findsWidgets,
                reason: '$width ${sample.name} ${read.name} state');
            if (sample.name == 'security') {
              final spinner = find.descendant(
                  of: page, matching: find.byType(IsometricPulse));
              final problem = find.descendant(
                  of: page, matching: find.byType(KubusProblemLine));
              final methods = find.descendant(
                of: page,
                matching:
                    find.byKey(const ValueKey<String>('security-methods-list')),
              );
              switch (read) {
                case _Read.loading:
                  expect(spinner, findsOneWidget, reason: '$width loading');
                  expect(problem, findsNothing, reason: '$width loading');
                  expect(methods, findsNothing, reason: '$width loading');
                case _Read.failed:
                  expect(problem, findsWidgets, reason: '$width failed');
                  expect(spinner, findsNothing, reason: '$width failed');
                case _Read.ready:
                  expect(methods, findsOneWidget, reason: '$width ready');
                  expect(problem, findsNothing, reason: '$width ready');
                  expect(spinner, findsNothing, reason: '$width ready');
              }
            }
            if (width == 1440) {
              drawn = columnsOf(
                tester,
                page,
                pageName: sample.name,
                stateName: read.name,
                stateAnchor: stateAnchor,
              );
            }
            if (width == 2400) {
              final wide = columnsOf(
                tester,
                page,
                pageName: sample.name,
                stateName: read.name,
                stateAnchor: stateAnchor,
              );
              // Wallet and passkey rows depend on live state, so compare only elements present at both widths.
              expectCentred(
                drawn,
                wide,
                KubusGrid.outside(width),
                pageName: sample.name,
                stateName: read.name,
                commonOnly: sample.name == 'security',
                requiredCommonKeys: sample.name == 'security'
                    ? <String>{
                        'the title [1]',
                        if (read == _Read.loading) 'the loading sign [1]',
                        if (read != _Read.loading) ...<String>{
                          '"${lookupAppLocalizations(const Locale('en')).securityHubPinLocalLock}" [1]',
                          '"${lookupAppLocalizations(const Locale('en')).securityHubSetPin}" [1]',
                          '"${lookupAppLocalizations(const Locale('en')).securityGroupThisDevice}" [1]',
                          '"${lookupAppLocalizations(const Locale('en')).securityHubBiometricUnlock}" [1]',
                          '"${lookupAppLocalizations(const Locale('en')).settingsAutoLockTileTitle}" [1]',
                        },
                      }
                    : const <String>{},
              );
            }
            if ((sample.name == 'person-gone' ||
                    sample.name == 'institution' ||
                    sample.name == 'institution-gone') &&
                (width == 1024 || width == 1025)) {
              final measured = columnsOf(
                tester,
                page,
                pageName: sample.name,
                stateName: read.name,
                stateAnchor: stateAnchor,
              );
              // What names the page in this state, still there at both widths.
              final anchor = switch ((sample.name, read)) {
                ('institution', _Read.ready) => '"River gallery" [1]',
                ('institution', _Read.failed) => '"This did not load." [1]',
                ('institution', _) => '"Institution" [1]',
                ('institution-gone', _Read.ready || _Read.failed) =>
                  '"${lookupAppLocalizations(const Locale('en')).publicEntityNotFoundMessage.split('. ').first}." [1]',
                ('institution-gone', _) => '"Institution" [1]',
                (_, _Read.loading) => 'the loading sign [1]',
                _ => 'the title [1]',
              };
              expect(measured.keys, contains(anchor),
                  reason: '$width ${sample.name} measured anchor');
              if (read == _Read.ready &&
                  (sample.name == 'person-gone' ||
                      sample.name == 'institution-gone')) {
                final l10n = lookupAppLocalizations(const Locale('en'));
                final message = tester.getRect(
                  find.descendant(
                    of: page,
                    matching: find.textContaining(
                      l10n.publicEntityNotFoundMessage.split('. ').first,
                      findRichText: true,
                    ),
                  ),
                );
                final mapLabel = find.descendant(
                  of: page,
                  matching: find.text(l10n.commonOpenMap),
                );
                final map = find.ancestor(
                  of: mapLabel,
                  matching: find.byType(KubusStateAction),
                );
                // The line on which every family page starts its text.
                final reading = KubusGrid.forWidth(width).readingX;
                expect(message.left, closeTo(reading, .6),
                    reason: '$width ${sample.name} message');
                expect(map, findsOneWidget,
                    reason: '$width ${sample.name} Map target');
                expect(tester.getRect(map).left, closeTo(reading, .6),
                    reason: '$width ${sample.name} map target');
              }
            }
            if (sample.name == 'security' && read != _Read.loading) {
              final l10n = lookupAppLocalizations(const Locale('en'));
              for (final label in <String>[
                l10n.securityHubPinLocalLock,
                l10n.securityHubBiometricUnlock,
                l10n.settingsAutoLockTileTitle,
              ]) {
                expect(
                  find.descendant(
                    of: page,
                    matching: find.byKey(ValueKey<String>(
                      'security-method-${label.toLowerCase()}',
                    )),
                  ),
                  findsOneWidget,
                  reason: '$width ${read.name} $label device row',
                );
              }
              expect(
                find.descendant(
                  of: page,
                  matching: find.text(l10n.securityHubSetPin),
                ),
                findsOneWidget,
                reason: '$width ${read.name} PIN action',
              );
            }
            if (width == 1440 &&
                (sample.name == 'markers' ||
                    read == _Read.ready &&
                        _cases().any((c) => c.name == sample.name))) {
              _expectOneHead(tester, sample);
            }
            if (read == _Read.ready && _pictures.contains(sample.name)) {
              await _capture(tester, '${sample.name}-${width.toInt()}-light');
            }
          }
          await tester.tap(find.byTooltip('Back'));
          await _settle(tester);
          expect(find.byWidget(sample.page), findsNothing);
          expect(find.byTooltip('Back'), findsNothing);
        } finally {
          _emptyInstitutions = false;
          debugDefaultTargetPlatformOverride = null;
          await _dispose(tester);
          if (securityWallet is _HeldPinSecurityWallet &&
              !securityWallet.pendingPinRead.isCompleted) {
            securityWallet.pendingPinRead.complete(false);
            await tester.pump(const Duration(seconds: 7));
          }
          securityWallet?.dispose();
        }
      });
    }
  }

  testWidgets('a security page can leave before its held PIN read returns',
      (tester) async {
    _read = _Read.loading;
    final wallet = _HeldPinSecurityWallet();
    await _openInRealShell(
      tester,
      const WalletBackupProtectionScreen(),
      walletProvider: wallet,
      waitForStable: false,
    );
    expect(find.byType(IsometricPulse), findsOneWidget);

    _read = _Read.failed;
    for (final held in _held) {
      if (!held.isCompleted) held.complete(http.Response('{}', 500));
    }
    _held.clear();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox.shrink());
    wallet.pendingPinRead.complete(false);
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
    wallet.dispose();
    SocketService().disconnect();
  });

  for (final name in ['invites']) {
    testWidgets('the page title stands beside the rail: $name', (tester) async {
      final sample = _case(name);
      await _openInRealShell(tester, _pushedAs(sample));
      try {
        final host = find.byType(DesktopSubScreen);
        final title = find.byWidgetPredicate((w) =>
            w is KubusSquareTitle && w.title == (sample.label ?? sample.title));
        final rect = tester.getRect(title);
        final frame = tester.getRect(host);
        expect(rect.left, frame.left + KubusGrid.forWidth(frame.width).titleX);
        final back = tester.getRect(find.byTooltip('Back'));
        expect(rect.left, greaterThan(back.right));
        expect(rect.top, back.top);
      } finally {
        await _dispose(tester);
      }
    });
  }

  for (final width in [899.0, 900.0]) {
    testWidgets('panel switches Post ownership at $width', (tester) async {
      final child = _case('post').page;
      await _pump(
          tester,
          width,
          KubusIslandScope(
            uprightInset: 0,
            railHasBack: true,
            openPlaces: () {},
            child: DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () {},
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {Widget? content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: true,
              child: DesktopSubScreen(title: 'Post', child: child),
            ),
          ));
      try {
        expect(find.byTooltip('Back'), findsNothing);
        expect(find.byType(KubusScreenHeaderBar), findsNothing);
        _oneTitle(tester, 'Post');
        expect(
            tester
                .widget<DesktopPagePresentation>(
                    find.byType(DesktopPagePresentation))
                .owner,
            width < 900 ? DesktopHeadOwner.shell : DesktopHeadOwner.page);
      } finally {
        await _dispose(tester);
      }
    });
  }

  // Community panes are a step of the page: the rail takes it back first.
  for (final pushed in [false, true]) {
    for (final pane in ['tag-pane-tram', 'post-pane-tram-post']) {
      testWidgets(
          'one Back for a Community pane: $pane on a '
          '${pushed ? "pushed page" : "main place"}', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        _feed = true;
        const community = DesktopCommunityScreen();
        try {
          if (pushed) {
            await _openInRealShell(tester,
                const DesktopSubScreen(title: 'Community', child: community));
          } else {
            tester.view.physicalSize = const Size(1440, 960);
            tester.view.devicePixelRatio = 1;
            await _pumpDesktopShell(tester,
                shellChild: MediaQuery.fromView(
                    view: tester.view,
                    child: const DesktopShell(initialIndex: 2)));
            await _settle(tester);
            expect(find.byTooltip('Back'), findsNothing);
          }
          final l = lookupAppLocalizations(const Locale('en'));
          final open = find.byKey(ValueKey(pane));
          // A pushed page needs a moment more for its feed.
          await _settle(tester);
          await tester.tap(pane.startsWith('tag')
              ? find.descendant(
                  of: find.byKey(const Key('desktop-feed-rail')),
                  matching: find.text('#tram'))
              : find.text('Night tram mural.', findRichText: true).first);
          await _settle(tester);
          expect(open, findsOneWidget);
          expect(find.byTooltip(l.desktopCommunityBackToFeedTooltip),
              findsNothing);
          _oneRailBack(tester);
          await _capture(tester, '$pane-${pushed ? "pushed" : "main"}');
          await tester.tap(find.byTooltip('Back'));
          await _settle(tester);
          expect(open, findsNothing);
          expect(find.byType(DesktopCommunityScreen), findsOneWidget);
          expect(
              find.byTooltip('Back'), pushed ? findsOneWidget : findsNothing);
          if (pushed) {
            await tester.tap(find.byTooltip('Back'));
            await _settle(tester);
            expect(find.byType(DesktopCommunityScreen), findsNothing);
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await _dispose(tester);
        }
      });
    }
  }

  // Messages is a page of its own, list and conversation side by side: one Back
  // leaves it for Community, and a tag feed there is the next step.
  for (final pushed in [false, true]) {
    testWidgets(
        'rail Back leaves Messages for Community, then the tag feed on a '
        '${pushed ? "pushed page" : "main place"}', (tester) async {
      _feed = true;
      const community = DesktopCommunityScreen();
      final chat = <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>(create: (_) => _OneChat()),
      ];
      try {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1;
        await _pump(
            tester,
            1440,
            MediaQuery.fromView(
                view: tester.view,
                child: DesktopShell(initialIndex: pushed ? 0 : 2)),
            extraProviders: [
              ChangeNotifierProvider<DeepLinkProvider>(
                  create: (_) => DeepLinkProvider()),
              ...chat,
            ]);
        await _settle(tester);
        if (pushed) {
          tester
              .widget<DesktopShellScope>(find.byType(DesktopShellScope))
              .pushScreen(
                  const DesktopSubScreen(title: 'Community', child: community));
          await _settle(tester);
          await _settle(tester);
        }
        final l = lookupAppLocalizations(const Locale('en'));
        final tag = find.byKey(const ValueKey('tag-pane-tram'));
        Future<void> openTag() async {
          await tester.tap(find.descendant(
              of: find.byKey(const Key('desktop-feed-rail')),
              matching: find.text('#tram')));
          await _settle(tester);
          expect(tag, findsOneWidget);
        }

        await openTag();
        await tester.tap(find.byTooltip(l.messagesTitle));
        await _settle(tester);
        expect(find.byType(MessagesScreen), findsOneWidget);
        await tester.tap(find.byKey(const Key('inbox_row_talk')));
        await _settle(tester);
        expect(find.byKey(const ValueKey<String>('desktop-thread-talk')),
            findsOneWidget);
        _oneRailBack(tester);

        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(find.byType(MessagesScreen), findsNothing);
        expect(find.byType(DesktopCommunityScreen), findsOneWidget);
        await openTag();
        _oneRailBack(tester);
        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(tag, findsNothing);
      } finally {
        await _dispose(tester);
      }
    });
  }

  // The composer lies over the panes: every Back closes it first, and what was
  // put in does not vanish without a word.
  for (final pushed in [false, true]) {
    testWidgets(
        'Back closes the open composer before a pane on a '
        '${pushed ? "pushed page" : "main place"}', (tester) async {
      _feed = true;
      const community = DesktopCommunityScreen();
      try {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1;
        if (pushed) {
          await _openInRealShell(tester,
              const DesktopSubScreen(title: 'Community', child: community),
              signedIn: true);
        } else {
          await _pump(
              tester,
              1440,
              MediaQuery.fromView(
                  view: tester.view,
                  child: const DesktopShell(initialIndex: 2)),
              signedIn: true,
              extraProviders: [
                ChangeNotifierProvider<DeepLinkProvider>(
                    create: (_) => DeepLinkProvider()),
              ]);
        }
        await _settle(tester);
        await _settle(tester);
        final l = lookupAppLocalizations(const Locale('en'));
        final pane = find.byKey(const ValueKey('tag-pane-tram'));
        final composer = find.byType(CommunityComposerSurface);
        final words =
            find.descendant(of: composer, matching: find.byType(EditableText));
        // A signed-in Community opens on Following, which has no trending rail.
        await tester.tap(find.text(l.communityForYouTab));
        await _settle(tester);
        await tester.tap(find.descendant(
            of: find.byKey(const Key('desktop-feed-rail')),
            matching: find.text('#tram')));
        await _settle(tester);
        expect(pane, findsOneWidget);

        Future<void> open() async {
          await tester.tap(find.byTooltip(l.communityFabNewPost));
          await _settle(tester);
          expect(composer, findsOneWidget);
        }

        Future<void> back() async {
          await tester.tap(find.byTooltip('Back'));
          await _settle(tester);
        }

        // Words are kept, so nothing is asked.
        await open();
        await tester.enterText(words.first, 'Half a thought');
        await back();
        expect(composer, findsNothing);
        expect(pane, findsOneWidget);
        await open();
        expect(find.text('Half a thought'), findsOneWidget);

        // Escape and the system Back are the same step.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await _settle(tester);
        expect(composer, findsNothing);
        expect(pane, findsOneWidget);
        await open();
        await _systemBack(tester);
        await _settle(tester);
        expect(composer, findsNothing);
        expect(pane, findsOneWidget);

        // A place would be thrown away: asked first.
        await open();
        final place = find.descendant(
            of: composer,
            matching:
                find.byTooltip(l.desktopCommunityComposerAddLocationTooltip));
        await tester.ensureVisible(place);
        await tester.pump();
        await tester.tap(place);
        await _settle(tester);
        await tester.enterText(find.byType(EditableText).last, 'River lane');
        // Save wakes up with the first letter (N413).
        await tester.pump();
        await tester.tap(find.text(l.commonSave));
        await _settle(tester);
        await back();
        expect(find.text(l.creatorLeaveTitle), findsOneWidget);
        await tester.tap(find.text(l.creatorKeepEditing));
        await _settle(tester);
        expect(composer, findsOneWidget);
        expect(find.textContaining('River lane'), findsOneWidget);
        // Its own close asks the same.
        await tester.tap(find.byTooltip(l.commonClose).last);
        await _settle(tester);
        expect(find.text(l.creatorLeaveTitle), findsOneWidget);
        await tester.tap(find.text(l.creatorLeave));
        await _settle(tester);
        expect(composer, findsNothing);
        expect(pane, findsOneWidget);

        // While it posts, Back does nothing.
        await open();
        _read = _Read.loading;
        final send = find.descendant(
            of: composer,
            matching: find
                .byKey(const ValueKey<String>('community_composer_submit')));
        await tester.ensureVisible(send);
        await tester.pump();
        await tester.tap(send);
        await tester.pump(const Duration(milliseconds: 300));
        await back();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await _settle(tester);
        expect(composer, findsOneWidget);
        expect(pane, findsOneWidget);
      } finally {
        await _dispose(tester);
      }
    });
  }

  const leaveBody =
      'What you attached and the place will be removed. Your words stay.';

  /// Community as a main place of the real shell, or pushed over Home.
  Future<AppLocalizations> openCommunity(WidgetTester tester,
      {bool pushed = false,
      CommunityHubProvider? communityHub,
      String? initialSearchQuery}) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    if (pushed) {
      await _openInRealShell(
          tester,
          DesktopSubScreen(
              title: 'Community',
              child: DesktopCommunityScreen(
                  initialSearchQuery: initialSearchQuery)),
          signedIn: true,
          communityHub: communityHub);
    } else {
      await _pump(
          tester,
          1440,
          MediaQuery.fromView(
              view: tester.view, child: const DesktopShell(initialIndex: 2)),
          signedIn: true,
          extraProviders: [
            if (communityHub != null)
              ChangeNotifierProvider<CommunityHubProvider>.value(
                  value: communityHub),
            ChangeNotifierProvider<DeepLinkProvider>(
                create: (_) => DeepLinkProvider()),
            ChangeNotifierProvider(
                create: (_) => CommunityArtDiscoveryProvider()),
          ]);
    }
    await _settle(tester);
    await _settle(tester);
    return lookupAppLocalizations(const Locale('en'));
  }

  testWidgets('what a page over the shell says as it closes stays to be read',
      (tester) async {
    await openCommunity(tester, pushed: true);
    try {
      final navigator =
          Navigator.of(tester.element(find.byType(DesktopCommunityScreen)));
      navigator.push(MaterialPageRoute<void>(
        builder: (_) =>
            const Scaffold(body: SizedBox(key: ValueKey<String>('over'))),
      ));
      await _settle(tester);
      ScaffoldMessenger.of(
        tester.element(find.byKey(const ValueKey<String>('over'))),
      ).showKubusSnackBar(const SnackBar(content: Text('Sent.')));
      navigator.pop();
      await _settle(tester);
      expect(find.byKey(const ValueKey<String>('over')), findsNothing);
      expect(find.text('Sent.').hitTestable(), findsOneWidget);
      // The page itself still says its own things in the same place.
      final page = tester.element(find.byType(DesktopCommunityScreen));
      ScaffoldMessenger.of(page)
          .showKubusSnackBar(const SnackBar(content: Text('Saved.')));
      await _settle(tester);
      expect(find.text('Sent.'), findsNothing);
      expect(find.text('Saved.'), findsOneWidget);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('a real shell notice follows the full-window reading edge',
      (tester) async {
    await openCommunity(tester, pushed: true);
    try {
      for (final width in <double>[1563, 1565, 1567]) {
        tester.view.physicalSize = Size(width, 960);
        await _settle(tester);
        final context = tester.element(find.byType(DesktopCommunityScreen));
        ScaffoldMessenger.of(context).showKubusSnackBar(
          const SnackBar(
            content: SizedBox(
              key: ValueKey<String>('wide-review-shell-notice'),
              width: 390,
              height: 48,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        final grid = KubusGrid.forWidth(width);
        final shift = KubusIslandMetrics.pageShift(
          window: width,
          room: width,
          inShell: true,
        );
        expect(
          tester
              .getRect(find.byKey(const ValueKey<String>('kubus_notice')))
              .left,
          closeTo(grid.readingX + shift, .6),
          reason: '$width',
        );
      }
    } finally {
      await _dispose(tester);
    }
  });

  final composer = find.byType(CommunityComposerSurface);
  CommunityHubProvider hubOf(WidgetTester tester) =>
      _desktopShellContext(tester).read<CommunityHubProvider>();

  testWidgets('the Community composer barrier covers the wide window',
      (tester) async {
    final l = await openCommunity(tester, pushed: true);
    tester.view.physicalSize = const Size(2560, 960);
    await _settle(tester);
    await tester.tap(find.byTooltip(l.communityFabNewPost));
    await _settle(tester);
    final composer = find.byType(CommunityComposerSurface);
    expect(composer, findsOneWidget);
    final barrier = find
        .ancestor(of: composer, matching: find.byType(GestureDetector))
        .last;
    expect(tester.getRect(barrier), const Rect.fromLTWH(0, 0, 2560, 960));
    await tester.tapAt(const Offset(200, 480));
    await _settle(tester);
    expect(composer, findsNothing);
    await _dispose(tester);
  });

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await _settle(tester);
  }

  Future<void> openComposer(WidgetTester tester, AppLocalizations l) async {
    await tapAndSettle(tester, find.byTooltip(l.communityFabNewPost));
    expect(composer, findsOneWidget);
  }

  Future<void> addPlace(
      WidgetTester tester, AppLocalizations l, String place) async {
    // A focused field scrolls itself back into view on the next frame.
    await tester.pump(const Duration(milliseconds: 300));
    await tapAndSettle(
        tester,
        find.descendant(
            of: composer,
            matching:
                find.byTooltip(l.desktopCommunityComposerAddLocationTooltip)));
    await tester.enterText(find.byType(EditableText).last, place);
    await tapAndSettle(tester, find.text(l.commonSave));
  }

  Finder words() =>
      find.descendant(of: composer, matching: find.byType(EditableText)).first;

  Finder rail(String label) => find.descendant(
      of: find.byType(KubusUprightIslands),
      matching: find
          .byWidgetPredicate((w) => w is KubusPressable && w.tooltip == label));

  testWidgets('a place left behind is gone from the draft too', (tester) async {
    try {
      final l = await openCommunity(tester);
      await openComposer(tester, l);
      await tester.enterText(words(), 'Half a thought');
      await addPlace(tester, l, 'River lane');
      await tapAndSettle(tester, find.byTooltip(l.commonClose).last);
      expect(find.text(leaveBody), findsOneWidget);
      await tapAndSettle(tester, find.text(l.creatorLeave));
      expect(composer, findsNothing);
      expect(hubOf(tester).draft.locationLabel, isNull);
      await openComposer(tester, l);
      expect(find.textContaining('River lane'), findsNothing);
      expect(find.text('Half a thought'), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip(l.commonClose).last);
      expect(composer, findsNothing);

      // A place only the shared draft holds is asked about as well.
      hubOf(tester).setDraftLocation(null, label: 'Old quay');
      await openComposer(tester, l);
      await tapAndSettle(tester, find.byTooltip(l.commonClose).last);
      expect(find.text(leaveBody), findsOneWidget);
      await tapAndSettle(tester, find.text(l.creatorLeave));
      expect(composer, findsNothing);
      expect(hubOf(tester).draft.locationLabel, isNull);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('the inline composer shows the place, group and subject it posts',
      (tester) async {
    try {
      await openCommunity(tester);
      final hub = hubOf(tester);
      hub.setDraftGroup(const CommunityGroupSummary(
          id: 'g1',
          name: 'River walkers',
          isPublic: true,
          ownerWallet: 'other',
          memberCount: 2,
          isMember: true,
          isOwner: false));
      hub.setDraftSubject(type: 'artwork', id: 'art-a');
      hub.setDraftLocation(null, label: 'Old quay');
      hub.requestComposerOpen();
      await _settle(tester);
      final inline = find.byKey(const Key('desktop-inline-attachments'));
      expect(inline, findsOneWidget);
      final body = find.byType(CommunityComposerFormBody);
      expect(find.descendant(of: body, matching: find.text('River walkers')),
          findsOneWidget);
      expect(find.descendant(of: inline, matching: find.text('Old quay')),
          findsOneWidget);
      expect(
          find.descendant(
              of: body, matching: find.byType(CommunityComposerGroupTarget)),
          findsOneWidget);
      expect(
          find.descendant(
              of: inline,
              matching: find.byType(CommunityComposerSubjectControl)),
          findsOneWidget,
          reason: 'the S5 subject row replaces the old framed attachment card');
    } finally {
      await _dispose(tester);
    }
  });

  for (final pushed in [false, true]) {
    testWidgets(
        'a rail destination asks before the composer loses anything, '
        '${pushed ? "pushed page" : "main place"}', (tester) async {
      try {
        final l = await openCommunity(tester, pushed: pushed);
        final page = find.byType(DesktopCommunityScreen);
        await openComposer(tester, l);
        await tester.enterText(words(), 'Half a thought');
        await addPlace(tester, l, 'River lane');
        await tapAndSettle(tester, rail(KubusPlace.home.label(l)));
        expect(find.text(leaveBody), findsOneWidget);
        await tapAndSettle(tester, find.text(l.creatorKeepEditing));
        expect(composer, findsOneWidget);
        expect(find.textContaining('River lane'), findsOneWidget);
        expect(find.text('Half a thought'), findsOneWidget);

        await tapAndSettle(tester, rail(KubusPlace.home.label(l)));
        await tapAndSettle(tester, find.text(l.creatorLeave));
        expect(composer, findsNothing);
        expect(page, findsNothing);
        expect(hubOf(tester).draft.locationLabel, isNull);
        expect(hubOf(tester).draftBody, 'Half a thought');
      } finally {
        await _dispose(tester);
      }
    });

    testWidgets(
        'words alone never ask and are there on return, '
        '${pushed ? "pushed page" : "main place"}', (tester) async {
      try {
        final l = await openCommunity(tester, pushed: pushed);
        await openComposer(tester, l);
        await tester.enterText(words(), 'Half a thought');
        await tapAndSettle(tester, rail(KubusPlace.home.label(l)));
        expect(find.text(l.creatorLeaveTitle), findsNothing);
        expect(find.byType(DesktopCommunityScreen), findsNothing);
        await tapAndSettle(tester, rail(KubusPlace.community.label(l)));
        await openComposer(tester, l);
        expect(find.text('Half a thought'), findsOneWidget);
      } finally {
        await _dispose(tester);
      }
    });
  }

  testWidgets('pictures ask on every other way the shell takes the composer',
      (tester) async {
    final picker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _OnePhoto();
    try {
      final l = await openCommunity(tester);
      await openComposer(tester, l);
      await tapAndSettle(
          tester,
          find.descendant(
              of: composer,
              matching: find.byTooltip(l.communityComposerMediaAddPhotos)));
      final shell =
          tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
      // A page pushed from elsewhere, such as an opened link.
      shell.pushScreen(const DesktopSubScreen(
          title: 'Support', child: SupportCenterScreen()));
      await _settle(tester);
      expect(find.text(leaveBody), findsOneWidget);
      expect(find.byType(SupportCenterScreen), findsNothing);
      await tapAndSettle(tester, find.text(l.creatorKeepEditing));
      expect(composer, findsOneWidget);
      // A second ask, by route.
      shell.navigateToRoute('/home');
      await _settle(tester);
      expect(find.text(leaveBody), findsOneWidget);
      await tapAndSettle(tester, find.text(l.creatorLeave));
      expect(find.byType(DesktopCommunityScreen), findsNothing);
    } finally {
      ImagePickerPlatform.instance = picker;
      await _dispose(tester);
    }
  });

  test('kept words go with the posted draft and with another person', () {
    AccountIdentity.resetForTesting();
    addTearDown(AccountIdentity.resetForTesting);
    AccountIdentity.setAccountKey('writer');
    final hub = CommunityHubProvider();
    addTearDown(hub.dispose);
    hub.draftBody = 'Half a thought';
    hub.resetDraft();
    expect(hub.draftBody, isEmpty);

    hub.draftBody = 'Half a thought';
    AccountIdentity.setAccountKey('');
    hub.clearAccount();
    expect(hub.draftBody, 'Half a thought',
        reason: 'a session that merely ended keeps the words');
    AccountIdentity.setAccountKey('writer');
    expect(hub.draftBody, 'Half a thought',
        reason: 'the same person finds them again');
    AccountIdentity.setAccountKey('somebody-else');
    expect(hub.draftBody, isEmpty);
  });

  testWidgets('the art drop composer takes the focus after its dialog',
      (tester) async {
    try {
      final l = await openCommunity(tester);
      await tapAndSettle(tester, find.text(l.communityArtTab).first);
      await tapAndSettle(tester, find.byTooltip(l.communityFabNewPost));
      await tapAndSettle(
          tester, find.text(l.desktopCommunityCreateOptionArtDrop));
      final dialog = find.text(l.desktopCommunityArAttachmentsBody);
      expect(dialog, findsOneWidget);
      expect(composer, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(dialog, findsNothing);
      expect(composer, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(composer, findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  // R74 uses one shared Photos link in both desktop composer surfaces.
  Future<void> addPicture(WidgetTester tester, AppLocalizations l) =>
      tapAndSettle(
          tester,
          find.descendant(
              of: composer,
              matching: find.byTooltip(l.communityComposerMediaAddPhotos)));

  DesktopShellScope shellOf(WidgetTester tester) =>
      tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));

  const support =
      DesktopSubScreen(title: 'Support', child: SupportCenterScreen());

  Future<void> withPhoto(
      WidgetTester tester, Future<void> Function() body) async {
    final picker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _OnePhoto();
    try {
      await body();
    } finally {
      ImagePickerPlatform.instance = picker;
      await _dispose(tester);
    }
  }

  testWidgets('two departures in one turn ask once and both happen',
      (tester) async {
    await withPhoto(tester, () async {
      final l = await openCommunity(tester);
      await openComposer(tester, l);
      await addPicture(tester, l);
      final community = find.byType(DesktopCommunityScreen);
      void depart() {
        final shell = shellOf(tester);
        shell.navigateToRoute('/home');
        shell.pushScreen(support);
        shell.openNotifications();
      }

      depart();
      await _settle(tester);
      expect(find.text(leaveBody), findsOneWidget);
      await tapAndSettle(tester, find.text(l.creatorKeepEditing));
      expect(find.text(leaveBody), findsNothing);
      expect(composer, findsOneWidget);
      expect(community, findsOneWidget);
      expect(find.byType(SupportCenterScreen), findsNothing);
      expect(find.byType(HomeUpdatesScreen), findsNothing);
      expect(shellOf(tester).canPop, isFalse);

      depart();
      await _settle(tester);
      expect(find.text(leaveBody), findsOneWidget);
      await tapAndSettle(tester, find.text(l.creatorLeave));
      expect(find.text(leaveBody), findsNothing);
      expect(find.byType(HomeUpdatesScreen), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Back'));
      expect(find.byType(SupportCenterScreen), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Back'));
      expect(find.byType(SupportCenterScreen), findsNothing);
      expect(community, findsNothing);
      expect(find.byType(DesktopHomeSlot), findsOneWidget);
      expect(shellOf(tester).canPop, isFalse);
    });
  });

  testWidgets('a link that arrives while the composer asks waits for it',
      (tester) async {
    await withPhoto(tester, () async {
      final l = await openCommunity(tester);
      await openComposer(tester, l);
      await addPicture(tester, l);
      await tapAndSettle(tester, find.byTooltip(l.commonClose).last);
      expect(find.text(leaveBody), findsOneWidget);
      shellOf(tester).pushScreen(support);
      await _settle(tester);
      expect(find.text(leaveBody), findsOneWidget);
      await tapAndSettle(tester, find.text(l.creatorLeave));
      expect(find.text(leaveBody), findsNothing);
      expect(find.byType(SupportCenterScreen), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Back'));
      expect(find.byType(DesktopCommunityScreen), findsOneWidget);
    });
  });

  testWidgets('a composer taken away while it asks runs nothing twice',
      (tester) async {
    await withPhoto(tester, () async {
      final l = await openCommunity(tester, pushed: true);
      await openComposer(tester, l);
      await addPicture(tester, l);
      final shell = shellOf(tester);
      shell.pushScreen(support);
      final community = shellOf(tester).currentScreenIdentity!;
      await _settle(tester);
      expect(find.text(leaveBody), findsOneWidget);
      shellOf(tester).removeScreen!(community);
      await _settle(tester);
      await tapAndSettle(tester, find.text(l.creatorLeave));
      expect(tester.takeException(), isNull);
      expect(find.byType(SupportCenterScreen), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Back'));
      expect(find.byType(SupportCenterScreen), findsNothing);
      expect(shellOf(tester).canPop, isFalse);
    });
  });

  testWidgets('a page with typed input asks once for two departures',
      (tester) async {
    try {
      await _openInRealShell(
          tester,
          const DesktopSubScreen(
              title: 'Draft',
              child: CreatorUnsavedGuard(dirty: true, child: Text('typed'))));
      final l = lookupAppLocalizations(const Locale('en'));
      void depart() {
        final shell = shellOf(tester);
        shell.navigateToRoute('/home');
        shell.pushScreen(support);
      }

      depart();
      await _settle(tester);
      expect(find.text(l.creatorLeaveTitle), findsOneWidget);
      expect(find.byType(SupportCenterScreen), findsNothing);
      await tapAndSettle(tester, find.text(l.creatorKeepEditing));
      expect(find.text('typed'), findsOneWidget);
      expect(find.byType(SupportCenterScreen), findsNothing);

      depart();
      await _settle(tester);
      expect(find.text(l.creatorLeaveTitle), findsOneWidget);
      await tapAndSettle(tester, find.text(l.creatorLeave));
      expect(find.text(l.creatorLeaveTitle), findsNothing);
      expect(find.byType(SupportCenterScreen), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Back'));
      expect(find.text('typed'), findsNothing);
      expect(shellOf(tester).canPop, isFalse);
    } finally {
      await _dispose(tester);
    }
  });

  for (final type in [ShareEntityType.event, ShareEntityType.institution]) {
    testWidgets('an opened ${type.name} link asks once and keeps Home',
        (tester) async {
      await withPhoto(tester, () async {
        final l = await openCommunity(tester);
        await openComposer(tester, l);
        await addPicture(tester, l);
        unawaited(ShareDeepLinkNavigation.open(_desktopShellContext(tester),
            ShareDeepLinkTarget(type: type, id: _institutionRecord),
            fromOutside: true));
        await _settle(tester);
        expect(find.text(leaveBody), findsOneWidget);
        await tapAndSettle(tester, find.text(l.creatorLeave));
        expect(find.text(leaveBody), findsNothing);
        final page = find.byType(type == ShareEntityType.event
            ? EventDetailScreen
            : InstitutionDetailScreen);
        expect(page, findsOneWidget);
        await tapAndSettle(tester, find.byTooltip('Back'));
        expect(page, findsNothing);
        expect(find.byType(DesktopHomeSlot), findsOneWidget);
        expect(find.byType(DesktopCommunityScreen), findsNothing);
      });
    });
  }

  // Review 5: a pushed Community page and its inline composer.
  Future<AppLocalizations> openInline(WidgetTester tester) async {
    final l = await openCommunity(tester, pushed: true);
    hubOf(tester).requestComposerOpen();
    await _settle(tester);
    return l;
  }

  // The composer inside the page is not the floating composer's surface.
  Finder inlineWords(AppLocalizations l) => find.byWidgetPredicate((w) =>
      w is TextField &&
      w.decoration?.hintText == l.desktopCommunityComposerPromptHint);

  // "Post" is also the name of a category; this is the button that sends.
  Finder sendButton(AppLocalizations l) => find.ancestor(
      of: find.text(l.commonPost),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

  Future<void> startHeldPost(
      WidgetTester tester, AppLocalizations l, String content,
      {bool floating = false}) async {
    _heldCreate = Completer<http.Response>();
    _createStarted = Completer<void>();
    await tester.enterText(floating ? words() : inlineWords(l), content);
    // The button wakes with the frame that shows the words.
    await tester.pump();
    await tester.ensureVisible(sendButton(l));
    await tester.tap(sendButton(l));
    await _settle(tester);
    expect(_createStarted!.isCompleted, isTrue);
  }

  Future<void> finishHeldPost(WidgetTester tester) async {
    if (_heldCreate != null && !_heldCreate!.isCompleted) {
      _heldCreate!.complete(http.Response('{}', 500));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    _heldCreate = null;
    _createStarted = null;
    await _dispose(tester);
  }

  testWidgets('posting clears its shared words if a pushed page is left',
      (tester) async {
    try {
      final l = await openInline(tester);
      await startHeldPost(tester, l, 'Published once');
      expect(hubOf(tester).draftBody, 'Published once');

      // Back refuses while a post is on its way; the page can still be taken
      // away under it, and then the answer comes to a page that is gone.
      Navigator.of(tester.element(find.byType(DesktopCommunityScreen))).pop();
      await _settle(tester);
      expect(find.byType(DesktopCommunityScreen), findsNothing);

      _heldCreate!.complete(http.Response(
        jsonEncode({
          'data': {
            'id': 'posted-once',
            'content': 'Published once',
            'createdAt': '2026-10-01T10:00:00.000Z',
          },
        }),
        201,
        headers: {'content-type': 'application/json'},
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(hubOf(tester).draftBody, isEmpty);
    } finally {
      await finishHeldPost(tester);
    }
  });

  testWidgets('the full composer clears its sent words if its page is gone',
      (tester) async {
    try {
      final l = await openCommunity(tester, pushed: true);
      await openComposer(tester, l);
      await startHeldPost(tester, l, 'Published once', floating: true);
      expect(hubOf(tester).draftBody, 'Published once');

      Navigator.of(tester.element(find.byType(DesktopCommunityScreen))).pop();
      await _settle(tester);
      expect(find.byType(DesktopCommunityScreen), findsNothing);

      _heldCreate!.complete(http.Response(
        jsonEncode({
          'data': {
            'id': 'posted-once',
            'content': 'Published once',
            'createdAt': '2026-10-01T10:00:00.000Z',
          },
        }),
        201,
        headers: {'content-type': 'application/json'},
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(hubOf(tester).draftBody, isEmpty);
    } finally {
      await finishHeldPost(tester);
    }
  });

  testWidgets('review 7: a late post keeps a newer shared draft',
      (tester) async {
    try {
      final l = await openInline(tester);
      await startHeldPost(tester, l, 'Older submission');

      await tester.enterText(inlineWords(l), 'Newer draft');
      await tester.pump();
      final hub = hubOf(tester);
      hub.setDraftGroup(const CommunityGroupSummary(
        id: 'g-new',
        name: 'New group',
        isPublic: true,
        ownerWallet: 'other',
        memberCount: 2,
        isMember: true,
        isOwner: false,
      ));
      hub.setDraftSubject(type: 'artwork', id: 'new-artwork');
      hub.addTag('newer');

      _heldCreate!.complete(http.Response(
        jsonEncode({
          'data': {
            'id': 'older-post',
            'content': 'Older submission',
            'createdAt': '2026-10-01T10:00:00.000Z',
          },
        }),
        201,
        headers: {'content-type': 'application/json'},
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(hub.draftBody, 'Newer draft');
      expect(hub.draft.targetGroup?.id, 'g-new');
      expect(hub.draft.subjectId, 'new-artwork');
      expect(hub.draft.tags, contains('newer'));
      expect(find.byType(DesktopCommunityScreen), findsOneWidget);
    } finally {
      await finishHeldPost(tester);
    }
  });

  testWidgets('a group post clears its shared words if a pushed page is left',
      (tester) async {
    try {
      final l = await openInline(tester);
      hubOf(tester).setDraftGroup(const CommunityGroupSummary(
          id: 'g1',
          name: 'River walkers',
          isPublic: true,
          ownerWallet: 'other',
          memberCount: 2,
          isMember: true,
          isOwner: false));
      await startHeldPost(tester, l, 'Published once');
      expect(hubOf(tester).draftBody, 'Published once');

      // Back refuses while a post is on its way; the page can still be taken
      // away under it, and then the answer comes to a page that is gone.
      Navigator.of(tester.element(find.byType(DesktopCommunityScreen))).pop();
      await _settle(tester);
      expect(find.byType(DesktopCommunityScreen), findsNothing);

      _heldCreate!.complete(http.Response(
        jsonEncode({
          'data': {
            'id': 'group-posted-once',
            'content': 'Published once',
            'createdAt': '2026-10-01T10:00:00.000Z',
          },
        }),
        201,
        headers: {'content-type': 'application/json'},
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(hubOf(tester).draftBody, isEmpty);
    } finally {
      await finishHeldPost(tester);
    }
  });

  testWidgets('a failed create keeps its shared words', (tester) async {
    try {
      final l = await openInline(tester);
      await startHeldPost(tester, l, 'Keep after create failure');
      _heldCreate!.complete(http.Response('{}', 500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(hubOf(tester).draftBody, 'Keep after create failure');
    } finally {
      await finishHeldPost(tester);
    }
  });

  for (final floating in <bool>[false, true]) {
    testWidgets(
        '${floating ? 'full' : 'inline'} composer releases after a session gap',
        (tester) async {
      final owner = qaOwner();
      final accountId = owner.userId ?? owner.id;
      AccountSessionFixture.start(
        accountId: accountId,
        wallet: owner.walletAddress,
      );
      addTearDown(AccountSessionFixture.end);
      try {
        final l = floating
            ? await openCommunity(tester, pushed: true)
            : await openInline(tester);
        if (floating) await openComposer(tester, l);
        await letSessionReadsAnswer(tester);
        await startHeldPost(
          tester,
          l,
          'Desktop words survive the session gap',
          floating: floating,
        );
        final profile = tester
            .element(find.byType(DesktopCommunityScreen))
            .read<ProfileProvider>();

        AccountSessionFixture.end();
        profile.signOut();
        await tester.pump();
        _heldCreate!.complete(http.Response('{}', 500));
        await _settle(tester);
        expect(
            hubOf(tester).draftBody, 'Desktop words survive the session gap');

        AccountSessionFixture.start(
          accountId: accountId,
          wallet: owner.walletAddress,
        );
        profile.setCurrentUser(owner);
        await tester.pump();
        await startHeldPost(
          tester,
          l,
          'Edited desktop words after the gap',
          floating: floating,
        );
        expect(_createStarted!.isCompleted, isTrue,
            reason: 'one fresh Post reaches its create request');
        _heldCreate!.complete(http.Response(
          jsonEncode({
            'data': {
              'id': 'desktop-post-after-gap',
              'content': 'Edited desktop words after the gap',
              'createdAt': '2026-10-01T10:00:00.000Z',
            },
          }),
          201,
          headers: {'content-type': 'application/json'},
        ));
        await _settle(tester);
        expect(hubOf(tester).draftBody, isEmpty);
      } finally {
        await finishHeldPost(tester);
      }
    });
  }

  testWidgets('a failed picture step keeps its shared words', (tester) async {
    final previousRead = _read;
    try {
      await withPhoto(tester, () async {
        final l = await openInline(tester);
        await tester.enterText(inlineWords(l), 'Keep after picture failure');
        await tapAndSettle(
            tester, find.byTooltip(l.communityComposerMediaAddPhotos).first);
        _read = _Read.failed;
        await tapAndSettle(tester, sendButton(l));
        expect(hubOf(tester).draftBody, 'Keep after picture failure');
      });
    } finally {
      _read = previousRead;
    }
  });

  testWidgets('a rail departure during posting explains why it stays',
      (tester) async {
    try {
      final l = await openInline(tester);
      await startHeldPost(tester, l, 'Keep while sending');
      shellOf(tester).navigateToRoute('/home');
      await _settle(tester);
      expect(find.text(l.creatorStillSaving), findsOneWidget);
      expect(find.byType(DesktopCommunityScreen), findsOneWidget);
    } finally {
      await finishHeldPost(tester);
    }
  });

  for (final back in ['rail', 'system', 'browser']) {
    testWidgets('review 7: $back Back keeps a text-only post on the page',
        (tester) async {
      try {
        final l = await openInline(tester);
        await startHeldPost(tester, l, 'Keep while sending');

        if (back == 'rail') {
          await tester.tap(find.byTooltip('Back'));
        } else if (back == 'system') {
          await _systemBack(tester);
        } else {
          await Navigator.of(_desktopShellContext(tester)).maybePop();
        }
        await _settle(tester);

        expect(find.byType(DesktopCommunityScreen), findsOneWidget);
        expect(find.text(l.creatorStillSaving), findsOneWidget);
      } finally {
        await finishHeldPost(tester);
      }
    });
  }

  testWidgets('review 7: Back works again after an inline post fails',
      (tester) async {
    try {
      final l = await openInline(tester);
      await startHeldPost(tester, l, 'Keep after failure');
      _heldCreate!.complete(http.Response('{}', 500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(DesktopCommunityScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      expect(find.byType(DesktopCommunityScreen), findsNothing);
    } finally {
      await finishHeldPost(tester);
    }
  });

  testWidgets('an opened link during posting explains why it stays',
      (tester) async {
    try {
      final l = await openInline(tester);
      await startHeldPost(tester, l, 'Keep while sending');
      unawaited(ShareDeepLinkNavigation.open(
        _desktopShellContext(tester),
        const ShareDeepLinkTarget(
            type: ShareEntityType.event, id: _institutionRecord),
      ));
      await _settle(tester);
      expect(find.text(l.creatorStillSaving), findsOneWidget);
      expect(find.byType(EventDetailScreen), findsNothing);
    } finally {
      await finishHeldPost(tester);
    }
  });

  testWidgets('review 8: each held full composer post explains why it stays',
      (tester) async {
    try {
      final l = await openCommunity(tester, pushed: true);
      await openComposer(tester, l);
      for (final post in ['The first held post', 'The second held post']) {
        await startHeldPost(tester, l, post, floating: true);
        await _systemBack(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(l.creatorStillSaving), findsOneWidget, reason: post);
        // The post fails, so the composer stays open for the next try.
        _heldCreate!.complete(http.Response('{}', 500));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        ScaffoldMessenger.of(_desktopShellContext(tester)).clearSnackBars();
        await _settle(tester);
        expect(find.text(l.creatorStillSaving), findsNothing);
      }
    } finally {
      await finishHeldPost(tester);
    }
  });

  for (final way in ['composer cross', 'outside the composer']) {
    testWidgets('$way during posting explains why it stays', (tester) async {
      try {
        final l = await openCommunity(tester, pushed: true);
        await openComposer(tester, l);
        await startHeldPost(tester, l, 'Keep while sending', floating: true);
        if (way == 'composer cross') {
          await tester.tap(find.byTooltip(l.commonClose).last);
        } else {
          await tester.tapAt(const Offset(300, 480));
        }
        await _settle(tester);
        expect(find.text(l.creatorStillSaving), findsOneWidget);
        expect(words(), findsOneWidget);
      } finally {
        await finishHeldPost(tester);
      }
    });
  }

  for (final way in ['rail', 'system']) {
    testWidgets('$way Back asks before a pushed page drops the pictures',
        (tester) async {
      await withPhoto(tester, () async {
        final l = await openInline(tester);
        await tapAndSettle(
            tester, find.byTooltip(l.communityComposerMediaAddPhotos).first);
        final community = find.byType(DesktopCommunityScreen);
        final tray = find.byType(CommunityComposerMediaTray);
        expect(tray, findsOneWidget);
        Future<void> back() async {
          if (way == 'rail') {
            await tester.tap(find.byTooltip('Back'));
          } else {
            await _systemBack(tester);
          }
          await _settle(tester);
        }

        await back();
        expect(find.text(leaveBody), findsOneWidget);
        await tapAndSettle(tester, find.text(l.creatorKeepEditing));
        expect(tray, findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await _settle(tester);
        expect(tray, findsOneWidget);

        await back();
        expect(find.text(leaveBody), findsOneWidget);
        await tapAndSettle(tester, find.text(l.creatorLeave));
        expect(community, findsNothing);
        expect(find.byType(DesktopHomeSlot), findsOneWidget);
        expect(shellOf(tester).canPop, isFalse);
      });
    });
  }

  testWidgets('a pane takes its step before the pictures are asked about',
      (tester) async {
    _feed = true;
    await withPhoto(tester, () async {
      final l = await openCommunity(tester, pushed: true);
      await tapAndSettle(tester, find.text(l.communityForYouTab));
      await tapAndSettle(
          tester,
          find.descendant(
              of: find.byKey(const Key('desktop-feed-rail')),
              matching: find.text('#tram')));
      // The pane stands beside the board, so the composer opens next to it.
      hubOf(tester).requestComposerOpen();
      await _settle(tester);
      await tapAndSettle(
          tester, find.byTooltip(l.communityComposerMediaAddPhotos).first);
      expect(find.byType(CommunityComposerMediaTray), findsOneWidget);
      final pane = find.byKey(const ValueKey('tag-pane-tram'));
      expect(pane, findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Back'));
      expect(pane, findsNothing);
      expect(find.text(leaveBody), findsNothing);
      await tapAndSettle(tester, find.byTooltip('Back'));
      expect(find.text(leaveBody), findsOneWidget);
      await tapAndSettle(tester, find.text(l.creatorKeepEditing));
      expect(find.byType(CommunityComposerMediaTray), findsOneWidget);
    });
  });

  testWidgets('on Community itself Back closes the inline composer first',
      (tester) async {
    try {
      final l = await openCommunity(tester, pushed: false);
      hubOf(tester).requestComposerOpen();
      await _settle(tester);
      await tester.enterText(inlineWords(l), 'Half a thought');
      await tester.pump();
      await _systemBack(tester);
      await _settle(tester);
      expect(find.byType(DesktopCommunityScreen), findsOneWidget);
      expect(find.text(l.creatorLeaveTitle), findsNothing);
      expect(inlineWords(l), findsNothing);
      hubOf(tester).requestComposerOpen();
      await _settle(tester);
      expect(tester.widget<TextField>(inlineWords(l)).controller!.text,
          'Half a thought');
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets(
      'a new desktop tag Feed does not replay a composer request already answered',
      (tester) async {
    _feed = true;
    final hub = CommunityHubProvider()..requestComposerOpen();
    addTearDown(hub.dispose);

    final first = await openCommunity(
      tester,
      pushed: true,
      communityHub: hub,
    );
    expect(inlineWords(first), findsOneWidget,
        reason: 'the first Feed answers the request that was waiting');

    final second = await openCommunity(
      tester,
      pushed: true,
      communityHub: hub,
      initialSearchQuery: '#mural',
    );
    expect(find.byType(DesktopCommunityScreen), findsOneWidget);
    expect(inlineWords(second), findsNothing);
    await _dispose(tester);
  });

  testWidgets('Back takes the covering composer and leaves the inline one',
      (tester) async {
    try {
      final l = await openCommunity(tester, pushed: false);
      hubOf(tester).requestComposerOpen();
      await _settle(tester);
      expect(inlineWords(l), findsOneWidget);
      final covering = find.byType(CommunityComposerSurface);
      await tapAndSettle(tester, find.byTooltip(l.communityFabNewPost));
      expect(covering, findsOneWidget);
      await _systemBack(tester);
      await _settle(tester);
      expect(covering, findsNothing);
      expect(inlineWords(l), findsOneWidget);
      await _systemBack(tester);
      await _settle(tester);
      expect(inlineWords(l), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('with the last picture taken out Back leaves a pushed page',
      (tester) async {
    await withPhoto(tester, () async {
      final l = await openInline(tester);
      await tapAndSettle(
          tester, find.byTooltip(l.communityComposerMediaAddPhotos).first);
      final tray = tester.widget<CommunityComposerMediaTray>(
          find.byType(CommunityComposerMediaTray).first);
      expect(tray.controller.isNotEmpty, isTrue);
      tray.controller.remove(tray.controller.items.first.id);
      await _settle(tester);
      await _systemBack(tester);
      await _settle(tester);
      expect(find.byType(DesktopCommunityScreen), findsNothing);
    });
  });

  testWidgets('a place survives Back on a pushed page, so it is not asked',
      (tester) async {
    try {
      final l = await openInline(tester);
      hubOf(tester).setDraftLocation(null, label: 'River lane');
      await tapAndSettle(tester,
          find.byTooltip(l.desktopCommunityComposerAddLocationTooltip).first);
      var field = find.byType(EditableText).last;
      expect(tester.widget<EditableText>(field).controller.text, 'River lane');
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(hubOf(tester).draft.locationLabel, 'River lane');
      await tapAndSettle(tester,
          find.byTooltip(l.desktopCommunityComposerAddLocationTooltip).first);
      field = find.byType(EditableText).last;
      expect(tester.widget<EditableText>(field).controller.text, 'River lane');
      await tester.enterText(field, 'River lane');
      await tapAndSettle(tester, find.text(l.commonSave));
      await tapAndSettle(tester, find.byTooltip('Back'));
      expect(find.text(l.creatorLeaveTitle), findsNothing);
      expect(find.byType(DesktopCommunityScreen), findsNothing);
      expect(hubOf(tester).draft.locationLabel, 'River lane');
      shellOf(tester).pushScreen(const DesktopSubScreen(
          title: 'Community', child: DesktopCommunityScreen()));
      await _settle(tester);
      hubOf(tester).requestComposerOpen();
      await _settle(tester);
      expect(
          find.descendant(
              of: find.byKey(const Key('desktop-inline-attachments')),
              matching: find.text('River lane')),
          findsOneWidget);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('leaving Community with a pane open takes its Back along',
      (tester) async {
    _feed = true;
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    await _pumpDesktopShell(tester,
        shellChild: MediaQuery.fromView(
            view: tester.view, child: const DesktopShell(initialIndex: 2)));
    try {
      await _settle(tester);
      await tester.tap(find.descendant(
          of: find.byKey(const Key('desktop-feed-rail')),
          matching: find.text('#tram')));
      await _settle(tester);
      expect(find.byTooltip('Back'), findsOneWidget);
      tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope))
          .navigateToRoute('/home');
      await _settle(tester);
      expect(find.byTooltip('Back'), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('an event still loading shows one plain line over its width',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    _read = _Read.loading;
    try {
      await _openInRealShell(tester, _pushedAs(_case('event')));
      final line = find.byType(LinearProgressIndicator);
      expect(line, findsOneWidget);
      expect(tester.getSize(line),
          Size(tester.getSize(find.byType(EventDetailScreen)).width, 4));
      // Reduced motion: still, and all of it is there.
      expect(tester.widget<LinearProgressIndicator>(line).value, 1);
      await _capture(tester, 'event-loading-1440-light');
    } finally {
      debugDefaultTargetPlatformOverride = null;
      await _dispose(tester);
    }
  });

  testWidgets('the rail Back asks before typed text is lost', (tester) async {
    final sample = _case('edit');
    await _openInRealShell(tester, sample.page, signedIn: true);
    try {
      expect(find.byType(ProfileCoverField), findsOneWidget);
      expect(find.byType(ProfileEditCoverPreview), findsOneWidget);
      // The fields stand below the fold of the cover.
      await tester.scrollUntilVisible(find.byType(EditableText).first, 200,
          scrollable: find
              .descendant(
                  of: find.byWidget(sample.page),
                  matching: find.byType(Scrollable))
              .first);
      await tester.enterText(find.byType(EditableText).first, 'Typed name');
      await tester.pump();
      for (final answer in ['Keep editing', 'Leave']) {
        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(find.text('Leave without saving?'), findsOneWidget);
        await tester.tap(find.text(answer));
        await _settle(tester);
        expect(find.byWidget(sample.page),
            answer == 'Leave' ? findsNothing : findsOneWidget);
      }
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('the rail Back is reached and pressed with the keyboard',
      (tester) async {
    await _openInRealShell(
        tester,
        const DesktopSubScreen(
            title: 'Plain page', child: Text('Plain hosted page')));
    try {
      bool onBack() {
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused == null) return false;
        final box = focused.findRenderObject()! as RenderBox;
        final rect = box.localToGlobal(Offset.zero) & box.size;
        return tester.getRect(find.byTooltip('Back')).contains(rect.center);
      }

      for (var i = 0; i < 3 && !onBack(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(onBack(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(find.text('Plain hosted page'), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('a page opened without the shell keeps its own Back',
      (tester) async {
    await _pump(tester, 1440, const SizedBox(key: Key('entry')));
    final context = tester.element(find.byKey(const Key('entry')));
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const DesktopSubScreen(
            title: 'Plain page', child: Text('Plain hosted page'))));
    await _settle(tester);
    try {
      expect(find.byTooltip('Back'), findsOneWidget);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('Studio opens Invites and Settings as the places they are',
      (tester) async {
    try {
      await _openInRealShell(tester, const ArtistStudio(embedded: true),
          signedIn: true);
      for (final (key, title, place) in [
        ('studio-invites', 'Invites', KubusPlace.invites),
        ('studio-settings', 'Settings', KubusPlace.settings),
      ]) {
        final control = find.byKey(ValueKey<String>(key));
        await tester.ensureVisible(control);
        await tester.pump();
        await tester.tap(control);
        await _settle(tester);
        _oneRailBack(tester, reason: title);
        expect(
            find.byWidgetPredicate(
                (w) => w is KubusSquareTitle && w.title == title),
            findsOneWidget,
            reason: title);
        // The phone's island is not there beside the upright menu.
        expect(
            find.byType(KubusIsland).evaluate().length,
            find
                .descendant(
                    of: find.byType(KubusUprightIslands),
                    matching: find.byType(KubusIsland))
                .evaluate()
                .length,
            reason: title);
        expect(
            tester
                .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
                .selected,
            {place},
            reason: title);
        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(control, findsOneWidget, reason: title);
      }
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets(
      'Activity sends Saved and Invites through the embedded shell hosts',
      (tester) async {
    final pushed = <Widget>[];
    await _pump(
        tester,
        1440,
        DesktopShellScope(
          pushScreen: pushed.add,
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {Widget? content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          child: const SizedBox(key: Key('activity')),
        ));
    final context = tester.element(find.byKey(const Key('activity')));
    for (final kind in [AppDestination.saved, AppDestination.invites]) {
      await ActivityNavigation.openDestination(
          context, ResolvedDestination(kind));
    }
    expect((pushed.first as SavedItemsScreen).embedded, isTrue);
    expect((pushed.last as InvitesInboxScreen).embedded, isTrue);
    await _dispose(tester);
  });

  for (final width in [390.0, 800.0, 899.0, 900.0]) {
    for (final profile in [true, false]) {
      testWidgets('standalone ${profile ? "profile" : "institution"} @ $width',
          (tester) async {
        await _pump(tester, width, const SizedBox(key: Key('entry')));
        final context = tester.element(find.byKey(const Key('entry')));
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => profile
                ? phone.UserProfileScreen(
                    userId: ProfileFixtures.wallet,
                    initialCriticalPackage: ProfileFixtures.critical(),
                    initialExtendedPackageFuture:
                        Future.value(ProfileFixtures.extended()))
                : const InstitutionDetailScreen(institutionId: 'venue')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        try {
          expect(find.byTooltip('Back'), findsOneWidget);
          _oneTitle(tester, profile ? _artist : _gallery);
        } finally {
          await _dispose(tester);
        }
      });
    }
  }
  for (final page in const <Widget>[
    DesktopConnectWalletScreen(),
    ConnectWallet()
  ]) {
    testWidgets(
        'the rail Back returns from a wallet step before popping ${page.runtimeType}',
        (tester) async {
      await _openInRealShell(
          tester, DesktopSubScreen(title: 'Details', child: page));
      try {
        await _chooseImport(tester);
        _oneRailBack(tester);
        // The import action and the step heading share the English label.
        final label = find.text('Import wallet', findRichText: true);
        expect(label, findsNWidgets(2));
        expect(find.descendant(of: find.byType(KubusButton), matching: label),
            findsOneWidget);
        final names =
            spokenNodes(tester).where((node) => node.label == 'Import wallet');
        expect(
            names.where((node) => node.flagsCollection.isButton), hasLength(1));
        expect(names.where((node) => !node.flagsCollection.isButton),
            hasLength(1));
        expect(_walletChoice(), findsNothing);
        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(find.byWidget(page), findsOneWidget);
        expect(_walletChoice(), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(find.byWidget(page), findsNothing);
      } finally {
        await _dispose(tester);
      }
    });
  }

  testWidgets('one system Back closes the import opened from Activity',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      await _openImportWalletFromActivity(tester);
      expect(_walletChoice(), findsNothing);
      expect(find.text('Import wallet', findRichText: true), findsNWidgets(2));

      // The three ways were never shown, so Back does not lead to them.
      await _systemBack(tester);
      await tester.pump();

      expect(find.byType(DesktopConnectWalletScreen), findsNothing);
      expect(find.byType(DesktopSubScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets(
      'system Back returns from the import to the three ways, then closes',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      await _openImportFromTheWays(tester);
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      // The menu beside it says the word too.
      expect(
          find.byWidgetPredicate(
              (w) => w is KubusSquareTitle && w.title == 'Wallet'),
          findsOneWidget);

      await _systemBack(tester);
      await tester.pump();

      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(_walletChoice(), findsOneWidget);
      await _systemBack(tester);
      await tester.pump();

      expect(find.byType(DesktopConnectWalletScreen), findsNothing);
      expect(find.byType(DesktopSubScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('the Web3 activity destination opens the wallet and returns Home',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      final opened = await ActivityNavigation.openDestination(
        _desktopShellContext(tester),
        ResolvedDestination(AppDestination.web3),
      );
      expect(opened, isTrue);
      await tester.pump();
      expect(find.byType(DesktopWalletScreen), findsOneWidget);
      expect(find.byType(DesktopSubScreen), findsNothing);
      // The page hands its Back to the rail after its first frame.
      await tester.pump();
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(DesktopHomeScreen), findsOneWidget);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets(
      'guest wallet rail returns to WalletHome after linked-account sign-in',
      (tester) async {
    final wallet = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting(ProfileFixtures.wallet);
    addTearDown(wallet.dispose);
    addTearDown(AccountSessionFixture.end);
    String? redirectRoute;
    await _pumpDesktopShell(
      tester,
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
      ],
      routes: <String, WidgetBuilder>{
        '/sign-in': (context) {
          redirectRoute = (ModalRoute.of(context)?.settings.arguments
              as Map?)?['redirectRoute'] as String?;
          return Scaffold(
            body: TextButton(
              key: const Key('finish-linked-wallet-sign-in'),
              onPressed: () {
                AccountSessionFixture.start(
                  accountId: qaOwner().userId ?? qaOwner().id,
                  wallet: ProfileFixtures.wallet,
                );
                context.read<ProfileProvider>().setCurrentUser(qaOwner());
                Navigator.of(context)
                    .pushNamedAndRemoveUntil('/wallet', (_) => false);
              },
              child: const Text('Finish linked-wallet sign-in'),
            ),
          );
        },
        '/wallet': (_) => const WalletHome(),
      },
    );
    try {
      tester
          .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
          .onPressed(KubusPlace.wallet);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final l10n = AppLocalizations.of(_desktopShellContext(tester))!;
      await tester.tap(find.text(l10n.activationGateHaveAccount));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(redirectRoute, '/wallet');
      await tester.tap(find.byKey(const Key('finish-linked-wallet-sign-in')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(WalletHome), findsOneWidget);
      expect(
        tester
            .element(find.byType(WalletHome))
            .read<ProfileProvider>()
            .currentUser
            ?.walletAddress,
        ProfileFixtures.wallet,
      );
      final back = AppLocalizations.of(tester.element(find.byType(WalletHome)))!
          .commonBack;
      await tester.tap(find.byTooltip(back));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(WalletHome), findsNothing);
      expect(find.byType(DesktopShell), findsOneWidget);
    } finally {
      await _dispose(tester);
    }
  }, skip: !AppConfig.web3Enabled);

  testWidgets('registered Back handler survives desktop resize',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    await _pumpDesktopShell(
      tester,
      shellChild: MediaQuery.fromView(
        view: tester.view,
        child: const DesktopShell(),
      ),
    );
    try {
      await _openImportFromTheWays(tester);
      tester.view.physicalSize = const Size(1100, 960);
      await tester.pump();

      await _systemBack(tester);
      await tester.pump();

      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(_walletChoice(), findsOneWidget);
      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('system Back closes a hosted page with no step handler first',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      final scope = tester.widget<DesktopShellScope>(
        find.byType(DesktopShellScope),
      );
      scope.pushScreen(
        const DesktopSubScreen(
          title: 'Plain page',
          child: Text('Plain hosted page', key: Key('plain-hosted-page')),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('plain-hosted-page')), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();

      expect(find.byKey(const Key('plain-hosted-page')), findsNothing);
      expect(find.byType(DesktopShell), findsOneWidget);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('with a thread open, the first rail click goes where it says',
      (tester) async {
    final chat = InboxChat(rows: inboxRows());
    addTearDown(chat.dispose);
    await _pumpDesktopShell(tester, width: 1024, chat: chat);
    try {
      DesktopShellScope scope() => tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope).first);
      scope().pushScreen(const MessagesScreen());
      await tester.pump();
      await tester.tap(find.byKey(const Key('inbox_row_c3')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ConversationScreen), findsOneWidget);
      scope().openPlace!(KubusPlace.home);
      await tester.pump();
      expect(find.byType(MessagesScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  {
    testWidgets('rail Back returns from a thread to the list, pushed',
        (tester) async {
      final chat = InboxChat(rows: inboxRows());
      addTearDown(chat.dispose);
      await _pumpDesktopShell(tester, width: 1024, chat: chat);
      try {
        final scope = tester
            .widget<DesktopShellScope>(find.byType(DesktopShellScope).first);
        scope.pushScreen(const MessagesScreen());
        await tester.pump();
        await tester.tap(find.byKey(const Key('inbox_row_c3')));
        await tester.pump(const Duration(seconds: 1));
        tester
            .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
            .onBack!();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(ConversationScreen), findsNothing);
        expect(find.byType(MessagesScreen), findsOneWidget);
        expect(find.byKey(const Key('inbox_row_c3')), findsOneWidget);
      } finally {
        await _dispose(tester);
      }
    });
  }

  Future<void> openThread(WidgetTester tester, double width) async {
    final chat = InboxChat(rows: inboxRows());
    addTearDown(chat.dispose);
    await _pumpDesktopShell(tester, width: width, chat: chat);
    shellOf(tester).pushScreen(const MessagesScreen());
    await tester.pump();
    await tester.tap(find.byKey(const Key('inbox_row_c3')));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> coverAndReturn(WidgetTester tester,
      {Future<void> Function()? meanwhile}) async {
    shellOf(tester).pushScreen(const SizedBox(key: Key('profile_stand_in')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MessagesScreen), findsNothing);
    await meanwhile?.call();
    shellOf(tester).popScreen();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Finder threadOf(String id) =>
      find.byKey(ValueKey<String>('desktop-thread-$id'));

  testWidgets('1440: one rail Back leaves Messages after a row tap',
      (tester) async {
    await openThread(tester, 1440);
    try {
      tester
          .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
          .onBack!();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MessagesScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  for (final width in <double>[1024, 1440]) {
    testWidgets('$width: the open conversation survives a page over Messages',
        (tester) async {
      await openThread(tester, width);
      try {
        await coverAndReturn(tester);
        expect(threadOf('c3'), findsOneWidget);
        // Leaving Messages forgets it.
        shellOf(tester).popScreen();
        await tester.pump(const Duration(seconds: 1));
        shellOf(tester).pushScreen(const MessagesScreen());
        await tester.pump(const Duration(seconds: 1));
        expect(threadOf('c3'), findsNothing);
      } finally {
        await _dispose(tester);
      }
    });
  }

  testWidgets('another account does not get the open conversation back',
      (tester) async {
    await openThread(tester, 1024);
    try {
      await coverAndReturn(tester, meanwhile: () async {
        await tester.runAsync(AccountCacheStore.purge);
      });
      expect(threadOf('c3'), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('the pending group creation guard preserves the real shell page',
      (tester) async {
    final hub = _PendingCommunityHub();
    await _pumpDesktopShell(tester, communityHub: hub);
    try {
      CommunityGroupCreation.open(_desktopShellContext(tester));
      await tester.pump();
      await tester.enterText(
          find.byKey(const ValueKey('community_group_name')), 'River group');
      await tester.pump();
      await tester.tap(find.byType(KubusButton).last);
      await tester.pump();
      expect(hub.requested, isTrue);
      expect(find.byType(CommunityGroupCreation), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(CommunityGroupCreation), findsOneWidget);
      expect(find.text('River group'), findsOneWidget);

      final back = find.byTooltip('Back');
      _oneRailBack(tester);
      await tester.tap(back);
      await tester.pump();
      expect(find.byType(CommunityGroupCreation), findsOneWidget);
    } finally {
      await _dispose(tester);
      if (!hub.creation.isCompleted) hub.creation.complete(null);
    }
  });

  testWidgets(
      'Saved section state survives viewport, theme, locale, and provider rebuilds',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    final savedItems = _SavedInstitutionItems();
    final locale = ValueNotifier(const Locale('en'));
    final brightness = ValueNotifier(Brightness.light);
    addTearDown(savedItems.dispose);
    addTearDown(locale.dispose);
    addTearDown(brightness.dispose);
    await _pumpDesktopShell(
      tester,
      savedItemsProvider: savedItems,
      shellChild: _DesktopShellEnvironment(
        view: tester.view,
        locale: locale,
        brightness: brightness,
      ),
    );
    try {
      await _openSavedFromActivity(tester);
      final savedPage = find.byType(SavedItemsScreen);
      expect(savedPage, findsOneWidget);
      expect(find.text('Viewport fixture institution'), findsOneWidget);
      final savedState = tester.state(savedPage);

      // The desktop wall has one row of filters: the choice is the state.
      Finder heading(String text) =>
          find.descendant(of: savedPage, matching: find.text(text));
      await tester.tap(find.byKey(const ValueKey<String>('saved-filter-3')));
      await tester.pumpAndSettle();
      expect(find.text('Viewport fixture institution'), findsNothing);

      tester.view.physicalSize = const Size(1600, 960);
      await tester.pump();
      expect(
        tester.state(savedPage),
        same(savedState),
        reason: 'desktop resize must preserve the Saved page State',
      );
      expect(find.text('Viewport fixture institution'), findsNothing);

      tester.view.physicalSize = const Size(1100, 960);
      await tester.pump();
      expect(
        tester.state(savedPage),
        same(savedState),
        reason: 'crossing the desktop layout breakpoint must preserve state',
      );
      expect(find.text('Viewport fixture institution'), findsNothing);

      brightness.value = Brightness.dark;
      await tester.pump();
      expect(tester.state(savedPage), same(savedState));

      locale.value = const Locale('sl');
      await tester.pumpAndSettle();
      expect(heading('Dogodki 0'), findsOneWidget);
      expect(find.text('Viewport fixture institution'), findsNothing);
      expect(tester.state(savedPage), same(savedState));

      savedItems.clear();
      await tester.pump();
      expect(tester.state(savedPage), same(savedState));
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('a saved post returns to the same section and scroll position',
      (tester) async {
    final savedItems = _SavedPosts();
    addTearDown(savedItems.dispose);
    await _pumpDesktopShell(tester, savedItemsProvider: savedItems);
    try {
      await _openSavedFromActivity(tester);
      // The posts are read three at a time, each with its block check (N419).
      await _settle(tester);
      final savedPage = find.byType(SavedItemsScreen);
      expect(find.text('Saved post 4'), findsOneWidget);
      final savedState = tester.state(savedPage);
      final scroll = find
          .descendant(of: savedPage, matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(scroll).position;
      final post = find.text('Saved post 4');
      await tester.ensureVisible(post);
      await tester.pump();
      final offset = position.pixels;
      expect(offset, greaterThan(0));
      await tester.tap(post);
      await _settle(tester);
      expect(find.byType(PostDetailScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      expect(tester.state(savedPage), same(savedState));
      expect(position.pixels, closeTo(offset, .6));
      expect(find.text('Saved post 4'), findsOneWidget);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets(
      'system Back uses the top wallet step and preserves the lower one',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      await _openImportWalletFromActivity(tester);
      await _openImportFromTheWays(tester);
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(_walletChoice(), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(_walletChoice(), findsNothing);
      expect(find.text('Import wallet', findRichText: true), findsNWidgets(2));

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('the wallet lights only its own place and has the rail Back',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope))
          .navigateToRoute('/wallet');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(DesktopWalletScreen), findsOneWidget);
      expect(
          tester
              .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
              .selected,
          {KubusPlace.wallet});
      _oneRailBack(tester);

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DesktopWalletScreen), findsNothing);
      expect(find.byTooltip('Back'), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('clearing shell pages removes their handlers and local history',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      final route = ModalRoute.of(_desktopShellContext(tester))!;
      await _openImportWalletFromActivity(tester);
      await _openImportWalletFromActivity(tester);
      expect(route.willHandlePopInternally, isTrue);

      tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope))
          .navigateToRoute('/home');
      await tester.pump();

      expect(find.byType(DesktopSubScreen), findsNothing);
      expect(route.willHandlePopInternally, isFalse);
      expect(
        tester
            .widget<DesktopShellScope>(find.byType(DesktopShellScope))
            .backHandlerCountForTesting,
        0,
      );
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('the rail Back takes an exhibition creator step before leaving',
      (tester) async {
    await _openInRealShell(tester, _pushedAs(_case('exhibition-creator')));
    try {
      final creator = find.byType(ExhibitionCreatorScreen);
      final schedule = lookupAppLocalizations(const Locale('en'))
          .exhibitionCreatorScheduleTitle;
      // The step is only left behind with a title.
      await tester.enterText(
          find
              .descendant(of: creator, matching: find.byType(EditableText))
              .first,
          'River show');
      await tester.pump();
      await tester.tap(find.text(schedule).first);
      await _settle(tester);
      _oneRailBack(tester);
      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      expect(creator, findsOneWidget);
      // The typed title would be lost: the page asks before it goes.
      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      expect(creator, findsOneWidget);
      await tester.tap(
          find.text(lookupAppLocalizations(const Locale('en')).creatorLeave));
      await _settle(tester);
      expect(creator, findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  for (final width in [1024.0, 1440.0]) {
    for (final pageName in ['artwork']) {
      testWidgets(
          'review 7: scrolled $pageName title clears rail Back at $width',
          (tester) async {
        final sample = _case(pageName);
        await _openInRealShell(tester, _pushedAs(sample), width: width);
        try {
          tester.view.physicalSize = Size(width, 200);
          await tester.pump();
          final view = find.descendant(
            of: find.byWidget(sample.page),
            matching: find.byType(CustomScrollView),
          );
          await tester.drag(view, const Offset(0, -80));
          await tester.pump(const Duration(seconds: 1));
          final backFinder = find.byTooltip('Back');
          expect(backFinder, findsOneWidget);

          final title = tester.getRect(find.text(sample.title));
          final back = tester.getRect(backFinder);
          expect(title.top, lessThan(back.bottom));
          expect(title.bottom, greaterThan(back.top));
          expect(title.overlaps(back), isFalse);
          expect(title.left, greaterThanOrEqualTo(back.right + 8 + 13));
        } finally {
          await _dispose(tester);
        }
      });
    }
  }

  testWidgets('the one Back stays while a collection scrolls', (tester) async {
    final sample = _case('collection');
    await _openInRealShell(tester, _pushedAs(sample));
    try {
      final view = find.descendant(
          of: find.byWidget(sample.page), matching: find.byType(ListView));
      final back = tester.getRect(find.byTooltip('Back'));
      await tester.drag(view.first, const Offset(0, -300));
      await tester.pump(const Duration(seconds: 1));
      _oneRailBack(tester);
      expect(tester.getRect(find.byTooltip('Back')), back);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('exhibition @ 1440 dark', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await _openInRealShell(tester, _pushedAs(_case('exhibition')),
          brightness: Brightness.dark);
      expect(Theme.of(tester.element(find.byType(DesktopSubScreen))).brightness,
          Brightness.dark);
      _oneRailBack(tester);
      await _capture(tester, 'exhibition-1440-dark');
    } finally {
      debugDefaultTargetPlatformOverride = null;
      await _dispose(tester);
    }
  });
}
