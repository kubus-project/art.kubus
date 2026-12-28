import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/community/community_composer_media.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _ObservedComposerMediaController
    extends CommunityComposerMediaController {
  bool disposed = false;

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

class _IdleCommunityHubProvider extends CommunityHubProvider {
  @override
  void showDirectory() {}

  @override
  Future<void> loadGroupPosts(
    String id, {
    required bool loadMore,
    bool refresh = false,
  }) async {}

  @override
  List<CommunityPost> visibleGroupPosts(
    String id, {
    CommunityInteractionsProvider? interactions,
  }) =>
      const <CommunityPost>[];

  @override
  bool groupPostsLoading(String id) => false;
}

void main() {
  testWidgets('group feed disposes its composer media controller',
      (tester) async {
    final hub = _IdleCommunityHubProvider();
    final interactions = CommunityInteractionsProvider();
    final profile = ProfileProvider();
    final composerMedia = _ObservedComposerMediaController();
    addTearDown(hub.dispose);
    addTearDown(interactions.dispose);
    addTearDown(profile.dispose);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
            ChangeNotifierProvider<CommunityInteractionsProvider>.value(
              value: interactions,
            ),
            ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ],
          child: GroupFeedScreen(
            group: const CommunityGroupSummary(
              id: 'synthetic-group',
              name: 'Synthetic group',
              isPublic: true,
              ownerWallet: '',
              memberCount: 0,
              isMember: false,
              isOwner: false,
            ),
            composerMediaController: composerMedia,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());

    expect(composerMedia.disposed, isTrue);
  });

  testWidgets('group composer media survives phone and desktop reflow',
      (tester) async {
    final hub = _IdleCommunityHubProvider();
    final interactions = CommunityInteractionsProvider();
    final profile = ProfileProvider();
    final composerMedia = _ObservedComposerMediaController();
    addTearDown(hub.dispose);
    addTearDown(interactions.dispose);
    addTearDown(profile.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
            ChangeNotifierProvider<CommunityInteractionsProvider>.value(
              value: interactions,
            ),
            ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ],
          child: GroupFeedScreen(
            group: const CommunityGroupSummary(
              id: 'synthetic-group',
              name: 'Synthetic group',
              isPublic: true,
              ownerWallet: '',
              memberCount: 0,
              isMember: true,
              isOwner: false,
            ),
            composerMediaController: composerMedia,
          ),
        ),
      ),
    );
    await tester.pump();

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pump();
    expect(find.byType(GroupFeedScreen), findsOneWidget);
    expect(composerMedia.disposed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(composerMedia.disposed, isTrue);
  });
}
