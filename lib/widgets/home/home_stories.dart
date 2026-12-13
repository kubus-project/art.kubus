import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../services/backend_api_service.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../services/share/share_types.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/share_deep_link_navigation.dart';
import '../../utils/user_profile_navigation.dart';
import '../common/kubus_cube.dart';
import '../common/kubus_pressable.dart';
import 'home_flow.dart';
import 'home_parts.dart';
import 'package:provider/provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../services/contextual_auth_gate.dart';
import '../common/kubus_icon.dart';
import 'home_programme.dart';

/// Public events and the signed-in feed use separate reads. A missing follow
/// response must not make unrelated activity appear to come from a follow.
class HomeStories {
  HomeStories({required this.signedIn, required this.wallet});
  final bool signedIn;
  final String wallet;
  final _api = BackendApiService();
  late final events = _api.listEvents(limit: 100).then(
      (rows) => rows.map(KubusEvent.fromJson).where(homeScheduled).toList());
  late final posts = _api.getCommunityPosts();
  late final followed = signedIn
      ? _api.getCommunityPosts(followingOnly: true)
      : Future.value(<CommunityPost>[]);
  late final people = wallet.isEmpty
      ? Future.value(<Map<String, dynamic>>[])
      : _api.getFollowing(walletAddress: wallet, limit: 200);
  late final stories = (people, followed, events).wait;
}

String _field(Map<String, dynamic> row, List<String> fields) {
  for (final k in fields) {
    final value = row[k]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return '';
}

bool homeFollowsEvent(KubusEvent event, List<Map<String, dynamic>> rows) {
  final host = event.host;
  return rows.any((row) {
    final wallet = _field(row, ['walletAddress', 'wallet_address', 'wallet']);
    final account = _field(row, ['userId', 'user_id', 'id']);
    final institution = _field(row, ['institutionId', 'institution_id']);
    return wallet.isNotEmpty && wallet == host?.walletAddress ||
        account.isNotEmpty && account == host?.id ||
        institution.isNotEmpty &&
            event.hasVerifiedVenue &&
            event.venue?.id == institution;
  });
}

class HomeProgrammeChapter extends StatelessWidget {
  const HomeProgrammeChapter(this.data, this.stair, this.retry, this.open,
      {super.key, this.more});
  final HomeStories data;
  final List<KubusCubeItem> stair;
  final VoidCallback retry;
  final ValueChanged<KubusEvent> open;
  final VoidCallback? more;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return FutureBuilder(
        future: data.events,
        builder: (_, snapshot) {
          final events = snapshot.data ?? [];
          final cities = events
              .map((e) => e.city)
              .whereType<String>()
              .where((s) => s.isNotEmpty)
              .toSet();
          return HomeChapter(
              l.homeRailEventsTitle,
              !snapshot.hasData
                  ? HomeMessage(
                      snapshot.hasError
                          ? l.commonSomethingWentWrong
                          : l.commonLoading,
                      retry: snapshot.hasError ? retry : null)
                  : HomeProgramme(events, open,
                      more: more, save: (event) => _EventSave(event)),
              falls: true,
              stair: stair,
              link: cities.length == 1
                  ? Text(cities.first,
                      style: KubusFamilyType.of(context).rowTitle)
                  : null);
        });
  }
}

void _open(BuildContext context, CommunityPost post) =>
    ShareDeepLinkNavigation.open(
        context, ShareDeepLinkTarget(type: ShareEntityType.post, id: post.id));

class HomeFollow extends StatelessWidget {
  const HomeFollow(this.data, this.more, this.retry, this.open, {super.key});
  final HomeStories data;
  final VoidCallback more, retry;
  final ValueChanged<KubusEvent> open;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return FutureBuilder(
        future: data.stories,
        builder: (_, snapshot) {
          final rows = snapshot.data?.$1 ?? [];
          final posts = snapshot.data?.$2 ?? [];
          final events = snapshot.data?.$3
                  .where((e) => homeFollowsEvent(e, rows))
                  .toList() ??
              [];
          final people = <KubusCubeItem>[];
          for (final row in rows) {
            final id = _field(row,
                ['userId', 'user_id', 'walletAddress', 'wallet_address', 'id']);
            final name = _field(
                row, ['displayName', 'display_name', 'username', 'name']);
            if (id.isEmpty || name.isEmpty) continue;
            if (row['isInstitution'] == true || row['is_institution'] == true) {
              people.add(KubusCubeItem.place(
                  label: name,
                  glyph: KubusGlyph.institution,
                  onPressed: () =>
                      UserProfileNavigation.open(context, userId: id)));
            } else {
              people.add(KubusCubeItem.person(
                  label: name,
                  photo: HomePhoto(
                      _field(row, ['avatarUrl', 'avatar_url', 'avatar'])),
                  onPressed: () =>
                      UserProfileNavigation.open(context, userId: id)));
            }
            if (people.length == 3) break;
          }
          return HomeChapter(
              l.homeBoardFollow,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.homeBoardFollowing,
                    style: KubusFamilyType.of(context).smallStrong),
                const SizedBox(height: 13),
                if (snapshot.hasError)
                  HomeMessage(l.commonSomethingWentWrong, retry: retry)
                else if (!snapshot.hasData)
                  HomeMessage(l.commonLoading)
                else if (events.isEmpty && posts.isEmpty)
                  HomeMessage(l.userProfileNoPostsTitle)
                else ...[
                  for (final event in events)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 21),
                        child: HomeRow(HomeEntry(event.title, () => open(event),
                            photo: HomePhoto(event.coverUrl),
                            detail: event.startSchedule == null
                                ? event.locationName
                                : DateFormat.MMMd(l.localeName).format(event
                                    .startSchedule!
                                    .forDisplay(event.scheduleLocation))))),
                  for (final post in posts.take(3))
                    Padding(
                        padding: const EdgeInsets.only(bottom: 21),
                        child: HomeRow(HomeEntry(
                            [post.authorName, post.content].join(' · '),
                            () => _open(context, post),
                            photo:
                                HomePhoto(post.imageUrl ?? post.authorAvatar),
                            detail: DateFormat.E(l.localeName)
                                .format(post.timestamp.toLocal())))),
                ]
              ]),
              stair: people,
              columns: 6,
              link: HomeLink(l.homeBoardFind, more, icon: KubusGlyph.add));
        });
  }
}

class HomeFeed extends StatelessWidget {
  const HomeFeed(this.data, this.retry, this.open, {super.key});
  final ValueChanged<KubusEvent> open;
  final HomeStories data;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return FutureBuilder(
        future: data.posts,
        builder: (_, all) => FutureBuilder(
            future: data.stories,
            builder: (_, following) {
              final hosts = following.data?.$1 ?? [];
              final events = following.data?.$3
                      .where((e) => homeFollowsEvent(e, hosts))
                      .toList() ??
                  <KubusEvent>[];
              final seen = <String>{};
              final posts = [
                ...following.data?.$2 ?? <CommunityPost>[],
                ...all.data ?? <CommunityPost>[]
              ].where((p) => p.id.isNotEmpty && seen.add(p.id)).toList();
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 34,
                  children: [
                    if (all.hasError || following.hasError)
                      HomeMessage(l.commonSomethingWentWrong, retry: retry)
                    else if (posts.isEmpty && events.isEmpty)
                      HomeMessage(all.hasData && following.hasData
                          ? l.userProfileNoPostsTitle
                          : l.commonLoading),
                    for (final event in events)
                      KubusPressable(
                          label: [
                            event.title,
                            DateFormat.yMMMd(l.localeName).format(event
                                .startSchedule!
                                .forDisplay(event.scheduleLocation))
                          ].join(', '),
                          onPressed: () => open(event),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                if (event.coverUrl?.isNotEmpty == true)
                                  AspectRatio(
                                      aspectRatio: 1,
                                      child: HomePhoto(event.coverUrl)),
                                Text(event.title, style: type.rowTitle),
                                Text(
                                    [
                                      DateFormat.yMMMd(l.localeName).format(
                                          event.startSchedule!.forDisplay(
                                              event.scheduleLocation)),
                                      event.venue?.name ?? event.locationName
                                    ].whereType<String>().join(' · '),
                                    style: type.body)
                              ])),
                    for (final p in posts)
                      KubusPressable(
                          label: [p.authorName, p.content].join(', '),
                          onPressed: () => _open(context, p),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                if (p.imageUrl != null)
                                  AspectRatio(
                                      aspectRatio: 1,
                                      child: HomePhoto(p.imageUrl)),
                                Text(p.authorName, style: type.rowTitle),
                                Text(p.content, style: type.body)
                              ]))
                  ]);
            }));
  }
}

class _EventSave extends StatelessWidget {
  const _EventSave(this.event);
  final KubusEvent event;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final saved =
        context.watch<SavedItemsProvider?>()?.isEventSaved(event.id) ?? false;
    return KubusPressable(
        label: [l.commonSave, event.title].join(', '),
        selected: saved,
        onPressed: () async {
          final authenticated = await const ContextualAuthGate()
              .ensureAuthenticated(context,
                  actionLabel: l.commonSave.toLowerCase(),
                  returnRoute: Uri.base.path,
                  actionType: PendingActionType.save,
                  targetType: PendingActionTargetType.event,
                  targetId: event.id,
                  targetLabel: event.title,
                  sourceScreen: 'home_screen');
          if (!authenticated || !context.mounted) return;
          await context.read<SavedItemsProvider>().toggleEventSaved(event.id);
        },
        child: SizedBox.square(
            dimension: 48,
            child: Center(
                child: KubusIcon(KubusGlyph.save,
                    color:
                        saved ? KubusFamilyColors.of(context).active : null))));
  }
}
