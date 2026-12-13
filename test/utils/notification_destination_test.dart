import 'dart:convert';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/deep_link_bootstrap_screen.dart';
import 'package:art_kubus/core/shell_entry_screen.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/notification_handler.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/screens/web3/marketplace/marketplace.dart';
import 'package:art_kubus/screens/web3/dao/governance_hub.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/widgets/notifications/kubus_notifications_sheet.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/core/app_initializer.dart';
import 'package:art_kubus/main.dart' show ArtKubus;
import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/settings/availability_node_operator_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/island_harness.dart';

class _Observer extends NavigatorObserver {
  Route<dynamic>? top;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    top = route;
  }
}

void main() {
  for (final lang in ['en', 'sl']) {
    for (final width in [390.0, 1440.0]) {
      testWidgets(
          'one destination for named, pushed and stored links $width $lang',
          (t) async {
        await pumpWithIsland(t, const Scaffold(body: Text('start')),
            size: Size(width, 900), locale: Locale(lang));
        final context = t.element(find.text('start'));
        final phone = width == 390;
        final handler = NotificationHandler();
        addTearDown(() => handler.onNavigate = null);
        final cases = <(AppDestination, String?, Type, List<String>)>[
          (
            AppDestination.post,
            'Aa',
            PostDetailScreen,
            [
              'app://community/posts/Aa?commentId=Other',
              '/community/comments/X?postId=Aa',
              '/comments/X?post_id=Aa'
            ]
          ),
          (
            AppDestination.post,
            'Aa',
            DeepLinkBootstrapScreen,
            [
              'app://posts/Aa',
              '/post/Aa',
              '/p/Aa',
              '/en/posts/Aa',
              '/sl/objave/Aa'
            ]
          ),
          (
            AppDestination.post,
            null,
            ShellEntryScreen,
            [
              '/community',
              '/en/posts',
              '/sl/objave',
              '/comments/Other',
              '/community/comments/Other'
            ]
          ),
          (
            AppDestination.artwork,
            'Aa',
            DeepLinkBootstrapScreen,
            [
              '/a/Aa',
              'app://artwork/Aa',
              'app://artworks/Aa',
              '/en/artworks/Aa',
              '/sl/umetnine/Aa'
            ]
          ),
          (AppDestination.artwork, null, ShellEntryScreen, ['/artwork']),
          (
            AppDestination.event,
            'Aa',
            EventDetailScreen,
            ['app://ar_event/Aa']
          ),
          (
            AppDestination.event,
            null,
            ShellEntryScreen,
            ['app://ar_event', '/events', '/sl/dogodki', '/en/events']
          ),
          (
            AppDestination.event,
            'Aa',
            DeepLinkBootstrapScreen,
            ['/e/Aa', '/event/Aa', '/en/events/Aa', '/sl/dogodki/Aa']
          ),
          (
            AppDestination.profile,
            'Aa',
            DeepLinkBootstrapScreen,
            [
              '/u/Aa',
              'app://user/Aa',
              'app://profile/Aa',
              'app:///users/Aa',
              '/community/profile/Aa',
              '/community/users/Aa',
              '/community/profiles/Aa',
              '/en/profiles/Aa',
              '/sl/profili/Aa'
            ]
          ),
          (
            AppDestination.marker,
            'Aa',
            DeepLinkBootstrapScreen,
            [
              '/m/Aa',
              '/marker/Aa',
              '/markers/Aa?open=claims',
              '/en/map/Aa',
              '/sl/zemljevid/Aa'
            ]
          ),
          (
            AppDestination.exhibition,
            'Aa',
            DeepLinkBootstrapScreen,
            ['/x/Aa', '/en/exhibitions/Aa', '/sl/razstave/Aa']
          ),
          (
            AppDestination.exhibition,
            'Aa',
            ExhibitionDetailScreen,
            ['/exhibition?id=Aa', '/exhibition/Aa']
          ),
          (
            AppDestination.institution,
            'Aa',
            DeepLinkBootstrapScreen,
            [
              'app://institutions/Aa',
              '/en/institutions/Aa',
              '/sl/institucije/Aa'
            ]
          ),
          (
            AppDestination.collection,
            'Aa',
            DeepLinkBootstrapScreen,
            ['/c/Aa', '/collection/Aa', '/en/collections/Aa', '/sl/zbirke/Aa']
          ),
          (
            AppDestination.collectible,
            'Aa',
            DeepLinkBootstrapScreen,
            [
              '/n/Aa',
              '/nft/Aa',
              '/nfts/Aa',
              '/collectible/Aa',
              '/en/collectibles/Aa',
              '/sl/zbirateljski-predmeti/Aa',
              '/?type=nft&id=Aa'
            ]
          ),
          (
            AppDestination.collectible,
            null,
            Marketplace,
            ['/en/collectibles', '/sl/zbirateljski-predmeti', '/mint']
          ),
          (
            AppDestination.ordinary,
            null,
            AvailabilityNodeOperatorScreen,
            [
              '/settings/availability-node/advanced',
              'app://settings/availability-node/advanced',
              '/settings/availability-node/advanced/',
              'app://settings/availability-node/advanced/',
            ]
          ),
          (
            AppDestination.node,
            null,
            KubusNodeScreen,
            [
              'app://wallet/availability-node',
              '/wallet/availability-node',
              '/settings/availability-node',
              'app://settings/availability-node',
              '/kubus-node',
              'availability-node',
              '/availability-node',
              '/node'
            ]
          ),
          (
            AppDestination.connectWallet,
            null,
            phone ? ConnectWallet : DesktopConnectWalletScreen,
            [
              for (final alias in [
                'connect-wallet',
                'wallet_connect',
                'connect_wallet'
              ]) ...['/$alias', 'app://settings/$alias', 'app://$alias']
            ]
          ),
          (
            AppDestination.importWallet,
            null,
            phone ? ConnectWallet : DesktopConnectWalletScreen,
            ['app://settings/import-wallet', '/import-wallet']
          ),
          (
            AppDestination.wallet,
            null,
            WalletHome,
            [
              'app://rewards',
              'app://wallet',
              'app:///wallet',
              'app://staking',
              '/wallet',
              '/rewards'
            ]
          ),
          (
            AppDestination.web3,
            null,
            Scaffold,
            ['app://settings/web3', '/web3']
          ),
          (
            AppDestination.marketplace,
            null,
            Marketplace,
            ['app://trade/T', 'app://auction/Q', '/marketplace', '/editions']
          ),
          (
            AppDestination.governance,
            null,
            GovernanceHub,
            ['/governance', '/dao', '/dao_hub']
          ),
          (
            AppDestination.achievement,
            null,
            AchievementsPage,
            ['app://achievement/A', '/achievements', 'app://challenge/C']
          ),
          (
            AppDestination.invites,
            null,
            InvitesInboxScreen,
            ['app://project/P', 'app://collab/invite/I', '/collab_invite']
          ),
          (
            AppDestination.saved,
            null,
            SavedItemsScreen,
            ['app://collections', '/saved']
          ),
          (
            AppDestination.messages,
            'Aa',
            phone ? MessagesScreen : DesktopCommunityScreen,
            ['app://messages/Aa', '/messages?conversationId=Aa']
          ),
        ];
        for (final (raw, kind, id, screen)
            in <(Map<String, dynamic>, AppDestination, String?, Type)>[
          (
            {
              'type': 'comment',
              'targetType': 'post',
              'entityType': 'artwork',
              'entityId': 'Other',
              'sender': {'id': 'Actor'}
            },
            AppDestination.post,
            null,
            ShellEntryScreen
          ),
          (
            {
              'type': 'community_interaction',
              'post_id': 'Post42',
              'commentId': 'Other'
            },
            AppDestination.post,
            'Post42',
            PostDetailScreen
          ),
          (
            {
              'type': 'comment',
              'actionUrl': 'app://community/comments/Other',
              'postId': 'Post42'
            },
            AppDestination.post,
            'Post42',
            PostDetailScreen
          ),
          (
            {
              'type': 'community_post',
              'targetType': 'post',
              'targetId': 'Post42'
            },
            AppDestination.post,
            'Post42',
            PostDetailScreen
          ),
          (
            {'type': 'ar_event', 'artworkId': 'Other'},
            AppDestination.event,
            null,
            ShellEntryScreen
          ),
          (
            {'type': 'ar_proximity', 'markerId': 'Other'},
            AppDestination.artwork,
            null,
            ShellEntryScreen
          ),
          (
            {
              'type': 'system',
              'payload': jsonEncode({'type': 'ar_event', 'eventId': 'Event42'})
            },
            AppDestination.event,
            'Event42',
            EventDetailScreen
          ),
          (
            {
              'type': 'collab_invite',
              'actionUrl': 'app://collab/invite/I',
              'entityType': 'events',
              'entityId': 'Event42'
            },
            AppDestination.event,
            'Event42',
            EventDetailScreen
          ),
          (
            {
              'type': 'collab_invite',
              'entity_type': 'exhibition',
              'entity_id': 'Ex42'
            },
            AppDestination.exhibition,
            'Ex42',
            ExhibitionDetailScreen
          ),
          (
            {
              'type': 'collab_invite',
              'entityType': 'artwork',
              'entityId': 'Other'
            },
            AppDestination.invites,
            null,
            InvitesInboxScreen
          ),
          (
            {
              'type': 'direct_message',
              'targetType': 'user',
              'targetId': 'Other',
              'eventId': 'Message'
            },
            AppDestination.messages,
            null,
            phone ? MessagesScreen : DesktopCommunityScreen
          ),
          (
            {'type': 'dm', 'conversation_id': 'Chat'},
            AppDestination.messages,
            'Chat',
            phone ? MessagesScreen : DesktopCommunityScreen
          ),
        ]) {
          final destination = AppDestination.resolve(raw);
          expect((destination.kind, destination.id), (kind, id),
              reason: raw.toString());
          expect(ActivityNavigation.screenFor(context, destination).runtimeType,
              screen);
          ResolvedDestination? pushed;
          handler.onNavigate = (d) => pushed = d;
          handler.handleNotificationPayloadForTesting(jsonEncode(raw));
          expect((pushed?.kind, pushed?.id), (kind, id));
        }
        for (final (kind, id, screen, urls) in cases) {
          final allowed = AppConfig.enableWeb3 ||
              !const {
                AppDestination.wallet,
                AppDestination.connectWallet,
                AppDestination.importWallet,
                AppDestination.governance,
                AppDestination.web3,
                AppDestination.marketplace,
                AppDestination.collectible
              }.contains(kind);
          for (final url in urls) {
            final result = AppDestination.resolve(url);
            expect((result.kind, result.id), (kind, id), reason: url);
            if (screen == AvailabilityNodeOperatorScreen) {
              expect(result.uri.path, '/settings/availability-node/advanced',
                  reason: url);
            }
            final route = ArtKubus.buildRoute(RouteSettings(name: url))
                as MaterialPageRoute;
            final page = route.builder(context);
            expect(page.runtimeType, allowed ? screen : AppInitializer,
                reason: url);
            if (page is DeepLinkBootstrapScreen) {
              expect(page.target.id, id, reason: url);
            }
            if (page is ConnectWallet) {
              expect(page.initialStep,
                  kind == AppDestination.importWallet ? 1 : 0);
            }
            if (page is DesktopConnectWalletScreen) {
              expect(page.initialStep,
                  kind == AppDestination.importWallet ? 1 : 0);
            }
            for (final shape in [
              {'actionUrl': url},
              {'action_url': url},
              {
                'metadata': {'actionUrl': url}
              },
              {
                'data': {'action_url': url}
              },
              {
                'payload': {'actionUrl': url}
              },
              {
                'payload': jsonEncode({'actionUrl': url})
              },
            ]) {
              final notice = {'type': 'system', 'id': 'NotAnEntity', ...shape};
              final item = RecentActivity(
                  id: 'notice',
                  title: 'test',
                  description: '',
                  timestamp: DateTime.now(),
                  isRead: false,
                  category: ActivityCategory.system,
                  metadata: notice);
              final stored = AppDestination.resolve(item);
              expect((stored.kind, stored.id), (kind, id), reason: url);
              expect(isActivityAvailable(item), allowed, reason: url);
              expect(KubusNotificationsSheet.isNotificationItem(item), allowed,
                  reason: url);
              ResolvedDestination? pushed;
              handler.onNavigate = (d) => pushed = d;
              handler.handleNotificationPayloadForTesting(jsonEncode(notice));
              expect(pushed == null ? null : (pushed!.kind, pushed!.id),
                  allowed ? (kind, id) : null,
                  reason: url);
            }
          }
        }
      });
    }
  }
  for (final lang in ['en', 'sl']) {
    for (final url in [
      '/en/posts/Post42',
      '/sl/objave/Post42',
      'app://community/posts/Post42',
      'app://ar_event/Event42'
    ]) {
      testWidgets('activity detail $url in $lang', (t) async {
        final observer = _Observer();
        await t.pumpWidget(MaterialApp(
            navigatorObservers: [observer],
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: Text('start'))));
        final c = t.element(find.text('start'));
        final nav = Navigator.of(c);
        final event = url.contains('ar_event');
        final item = RecentActivity(
            id: 'notice',
            title: 'comment',
            description: '',
            timestamp: DateTime.now(),
            isRead: false,
            category: event ? ActivityCategory.ar : ActivityCategory.comment,
            actionUrl: url,
            metadata: event
                ? const {'eventId': 'Event42'}
                : const {'postId': 'Post42'});
        final pending = ActivityNavigation.open(c, item);
        await t.idle();
        final page = (observer.top as MaterialPageRoute).builder(c);
        nav.pop();
        await t.pumpAndSettle();
        expect(await pending, true);
        if (event) {
          expect(
              page,
              isA<EventDetailScreen>()
                  .having((p) => p.eventId, 'event', 'Event42'));
        } else {
          expect(
              page,
              isA<PostDetailScreen>()
                  .having((p) => p.postId, 'post', 'Post42'));
        }
      });
    }
  }
}
