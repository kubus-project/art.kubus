import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/achievement_preview_data_state.dart';
import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/achievements.dart' as backend;
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/attestation_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/attestation_badge_panel.dart';
import 'package:art_kubus/widgets/common/kubus_flat_panel.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:art_kubus/widgets/home/home_parts.dart' show HomeLink;
import 'package:art_kubus/widgets/profile/profile_achievements_preview_section.dart';
import 'package:art_kubus/widgets/profile/profile_badges_verification_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/account_session_fixture.dart';
import '../helpers/secure_storage_absent.dart';

class _EmptyReadyTaskProvider extends TaskProvider {
  @override
  bool get hasBackendAchievementDefinitions => true;

  @override
  List<backend.AchievementDefinition> get achievementDefinitions =>
      const <backend.AchievementDefinition>[];

  @override
  List<AchievementProgress> get achievementProgress =>
      const <AchievementProgress>[];
}

Widget _localizedHarness(
  Widget child, {
  AttestationProvider? attestationProvider,
  ProfileProvider? profileProvider,
  TaskProvider? taskProvider,
  Locale locale = const Locale('en'),
  double textScale = 1,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => attestationProvider ?? AttestationProvider(),
      ),
      ChangeNotifierProvider(
        create: (_) => profileProvider ?? ProfileProvider(),
      ),
      ChangeNotifierProvider(create: (_) => taskProvider ?? TaskProvider()),
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  installEmptySecureStorage();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('empty profile recognition does not draw an attestation heading',
      (tester) async {
    await tester.pumpWidget(
      _localizedHarness(
        const Column(
          children: [
            ProfileBadgesVerificationSection(),
            ProfileAchievementsPreviewSection(
              mode: ProfileAchievementsPreviewMode.ownProfile,
            ),
          ],
        ),
      ),
    );

    expect(find.text('Profile badges'), findsNothing);
    expect(find.text('Badges'), findsOneWidget);
    expect(find.byType(EmptyStateCard), findsNothing);
    expect(
      tester.getSize(find.byType(ProfileBadgesVerificationSection)),
      Size.zero,
    );
    expect(
      find.ancestor(
        of: find.text('Badges'),
        matching: find.byType(AttestationBadgePanel),
      ),
      findsNothing,
    );
  });

  testWidgets('earned profile recognition uses flat family rows',
      (tester) async {
    const wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
    AccountSessionFixture.start(accountId: 'badge-account', wallet: wallet);
    addTearDown(AccountSessionFixture.end);
    final profileProvider = ProfileProvider()
      ..setCurrentUser(
        UserProfile(
          id: 'badge-account',
          userId: 'badge-account',
          walletAddress: wallet,
          username: 'badge_user',
          displayName: 'Badge User',
          bio: '',
          avatar: '',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      );
    final attestationProvider = AttestationProvider();
    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/attestations/me') {
          return http.Response(
            '{"data":{"attestations":[{"id":"visit-1","type":"attendance","subjectType":"event","subjectId":"event-1","status":"issued","usage":[],"mint":{"status":"minted"},"metadata":{}}]}}',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );
    attestationProvider.bindAuthContext(
      identityOwner: profileProvider,
      walletAddress: wallet,
    );

    await tester.pumpWidget(
      _localizedHarness(
        const ProfileBadgesVerificationSection(),
        profileProvider: profileProvider,
        attestationProvider: attestationProvider,
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.profileBadgesVerificationTitle), findsOneWidget);
    expect(find.textContaining(l10n.recognitionBadgePanelAttendance),
        findsOneWidget);
    expect(
      find.textContaining(l10n.recognitionBadgePanelMinted),
      findsOneWidget,
    );
    expect(find.byType(KubusFlatPanel), findsNothing);
    expect(find.byType(KubusIcon), findsNWidgets(2));
    final heading = tester.widget<Text>(
      find.text(l10n.profileBadgesVerificationTitle),
    );
    expect(
      heading.style,
      KubusFamilyType.of(tester.element(
        find.text(l10n.profileBadgesVerificationTitle),
      )).section,
    );
  });

  testWidgets('a failed public read shows only the failure and optional retry',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      _localizedHarness(
        ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.publicProfile,
          dataState: AchievementPreviewDataState.unavailable,
          showWhenEmpty: false,
          onRetry: () => retries += 1,
        ),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.profileAchievementsPreviewTitle), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.profileAchievementsPreviewSubtitle), findsNothing);
    expect(find.text(l10n.commonViewAll), findsNothing);
    expect(find.byType(HomeLink), findsOneWidget);
    expect(find.byType(EmptyStateCard), findsNothing);
    expect(find.byType(Icon), findsNothing);
    expect(find.byType(TextButton), findsNothing);

    await tester.tap(find.widgetWithText(HomeLink, l10n.commonRetry));
    expect(retries, 1);
  });

  testWidgets('a public failure without a retry callback leaves one sentence',
      (tester) async {
    await tester.pumpWidget(
      _localizedHarness(
        const ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.publicProfile,
          dataState: AchievementPreviewDataState.unavailable,
        ),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.profileAchievementsPreviewTitle), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.byType(HomeLink), findsNothing);
  });

  testWidgets('an answered empty achievement read has one plain description',
      (tester) async {
    await tester.pumpWidget(
      _localizedHarness(
        const ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.publicProfile,
        ),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.userProfileAchievementsEmptyDescription),
        findsOneWidget);
    expect(find.text(l10n.profileAchievementsPreviewSubtitle), findsNothing);
    expect(find.byType(EmptyStateCard), findsNothing);
  });

  testWidgets('own empty achievements keep View all as a family text link',
      (tester) async {
    await tester.pumpWidget(
      _localizedHarness(
        const ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.ownProfile,
        ),
        taskProvider: _EmptyReadyTaskProvider(),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(
      find.text(l10n.userProfileAchievementsEmptyDescription),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(HomeLink, l10n.commonViewAll),
      findsOneWidget,
    );
    expect(find.byType(EmptyStateCard), findsNothing);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('wallet attestation copy is not achievement copy',
      (tester) async {
    await tester.pumpWidget(
      _localizedHarness(
        Builder(
          builder: (context) {
            final l10n = AppLocalizations.of(context)!;
            return AttestationBadgePanel(
              title: l10n.walletBadgesVerificationTitle,
              subtitle: l10n.walletBadgesVerificationSubtitle,
            );
          },
        ),
      ),
    );

    expect(find.text('Wallet badges'), findsOneWidget);
    expect(find.text('Badges'), findsNothing);
  });

  testWidgets('public profile preview uses backend reward fixture data',
      (tester) async {
    await tester.pumpWidget(
      _localizedHarness(
        const ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.publicProfile,
          publicDefinitions: [
            backend.AchievementDefinition(
              code: 'backend_badge',
              title: 'Backend Milestone',
              description: 'Uses backend reward config',
              category: 'community',
              rarity: 'rare',
              requiredCount: 1,
              kub8Reward: 9,
            ),
          ],
          publicProgress: [
            AchievementProgress(
              achievementId: 'backend_badge',
              currentProgress: 1,
              isCompleted: true,
            ),
          ],
        ),
      ),
    );

    expect(find.text('Backend Milestone'), findsOneWidget);
    expect(find.text('+9 KUB8'), findsOneWidget);
  });

  testWidgets('public profile loading does not humanize achievement codes',
      (tester) async {
    await tester.pumpWidget(
      _localizedHarness(
        const ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.publicProfile,
          dataState: AchievementPreviewDataState.loading,
          publicProgress: [
            AchievementProgress(
              achievementId: 'first_post',
              currentProgress: 1,
              isCompleted: true,
            ),
          ],
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey<String>('profile-achievements-loading')),
      findsOneWidget,
    );
    expect(find.text('First post'), findsNothing);
    expect(find.text('first_post'), findsNothing);
  });

  testWidgets('public progress-only fallback stays subdued and stable',
      (tester) async {
    await tester.pumpWidget(
      _localizedHarness(
        const ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.publicProfile,
          dataState: AchievementPreviewDataState.fallback,
          publicProgress: [
            AchievementProgress(
              achievementId: 'first_post',
              currentProgress: 1,
              isCompleted: true,
            ),
          ],
        ),
      ),
    );

    expect(find.text('Milestone recorded'), findsOneWidget);
    expect(find.text('First post'), findsNothing);
    expect(find.textContaining('KUB8'), findsNothing);
  });

  testWidgets('own profile waits for backend achievement definitions',
      (tester) async {
    BackendApiService().setAuthTokenForTesting('token');
    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path.endsWith('/api/achievements/me')) {
          return http.Response(
            '{"success":true,"definitions":[{"code":"backend_milestone","title":"Backend Milestone","description":"Loaded from backend","category":"community","rarity":"rare","requiredCount":1,"kub8Reward":7}],"progress":[{"achievementCode":"backend_milestone","currentProgress":1,"requiredCount":1,"isCompleted":true}],"unlocked":[],"totalKub8Earned":7}',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );

    final taskProvider = TaskProvider();
    await tester.pumpWidget(
      _localizedHarness(
        const ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.ownProfile,
        ),
        taskProvider: taskProvider,
      ),
    );

    expect(
      find.byKey(const ValueKey<String>('profile-achievements-loading')),
      findsOneWidget,
    );
    expect(find.text('First post'), findsNothing);

    await taskProvider.refreshAchievementsForCurrentUser();
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('Backend Milestone'), findsOneWidget);
    expect(find.text('+7 KUB8'), findsOneWidget);
    expect(find.byType(HomeLink), findsOneWidget);
  });

  testWidgets('failed own read shows Retry and retries the task read once',
      (tester) async {
    BackendApiService().setAuthTokenForTesting('token');
    var reads = 0;
    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path.endsWith('/api/achievements/me')) {
          reads += 1;
          if (reads == 1) return http.Response('{}', 503);
          return http.Response(
            '{"success":true,"definitions":[{"code":"backend_milestone","title":"Backend Milestone","description":"Loaded from backend","category":"community","rarity":"rare","requiredCount":1,"kub8Reward":7}],"progress":[{"achievementCode":"backend_milestone","currentProgress":1,"requiredCount":1,"isCompleted":true}],"unlocked":[],"totalKub8Earned":7}',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );

    final taskProvider = TaskProvider();
    await tester.pumpWidget(
      _localizedHarness(
        const ProfileAchievementsPreviewSection(
          mode: ProfileAchievementsPreviewMode.ownProfile,
        ),
        taskProvider: taskProvider,
      ),
    );
    await taskProvider.refreshAchievementsForCurrentUser();
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.profileAchievementsPreviewTitle), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.profileAchievementsPreviewSubtitle), findsNothing);
    expect(find.text(l10n.commonViewAll), findsNothing);
    expect(find.byType(HomeLink), findsOneWidget);
    expect(find.byType(EmptyStateCard), findsNothing);
    expect(reads, 1);

    await tester.tap(find.widgetWithText(HomeLink, l10n.commonRetry));
    // The successful retry can show InlineLoading briefly; keep pumps bounded.
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(reads, 2);
    expect(find.text('Backend Milestone'), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
  });
}
