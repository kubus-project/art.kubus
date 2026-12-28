import 'package:art_kubus/features/web3/web3_entry_gate.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/achievements.dart' as backend;
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/services/achievement_service.dart';
import 'package:art_kubus/widgets/profile/profile_achievements_preview_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_profile_test_helpers.dart';

const _web3Codes = <String>[
  'first_nft_mint',
  'nft_collector',
  'nft_trader',
  'first_trade',
  'smart_trader',
  'market_master',
];

backend.AchievementDefinition _definition(
  String code,
  String title,
  String description,
  String category,
) =>
    backend.AchievementDefinition(
      code: code,
      title: title,
      description: description,
      category: category,
      rarity: 'common',
      kub8Reward: 25,
    );

// The server's own rows, web3 first so that a preview limit cannot hide a leak.
final _serverDefinitions = <backend.AchievementDefinition>[
  _definition('first_nft_mint', 'NFT Creator', 'Minted your first NFT', 'nft'),
  _definition('nft_collector', 'NFT Collector', 'Own 10 NFTs', 'nft'),
  _definition('nft_trader', 'NFT Trader', 'Completed 5 NFT trades', 'trading'),
  // Renamed in the app's own words: only code or category tell.
  _definition('market_master', 'Market Master', 'Completed 100 trades', 'x'),
  _definition('later_one', 'Busy Season', 'A full season', 'trading'),
  _definition('edition_collector', 'Edition Collector', 'Five', 'editions'),
  _definition('first_post', 'First Post', 'Your first post', 'community'),
  _definition('art_supporter', 'Art Supporter', 'Supported 10 artists', 'x'),
];

const _completed = <AchievementProgress>[
  AchievementProgress(
    achievementId: 'nft_collector',
    currentProgress: 10,
    isCompleted: true,
  ),
  AchievementProgress(
    achievementId: 'first_post',
    currentProgress: 1,
    isCompleted: true,
  ),
];

class _SeededTasks extends TaskProvider {
  // Earned on the server: a store build still says nothing about it.
  @override
  double get totalKub8Earned => 40;

  @override
  bool get hasBackendAchievementDefinitions => true;

  @override
  AchievementHydrationStatus get achievementHydrationStatus =>
      AchievementHydrationStatus.ready;

  @override
  List<backend.AchievementDefinition> get achievementDefinitions =>
      _serverDefinitions;

  @override
  List<AchievementProgress> get achievementProgress => _completed;

  @override
  Future<void> refreshAchievementsForCurrentUser() async {}
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(900, 3000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<TaskProvider>(create: (_) => _SeededTasks()),
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => ProfileProvider(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: child is AchievementsPage
            ? child
            : Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void _expectOnlyOrdinary(WidgetTester tester) {
  for (final hidden in const <String>[
    'NFT Creator',
    'NFT Collector',
    'NFT Trader',
    'Market Master',
    'Busy Season',
    'Edition Collector',
  ]) {
    expect(find.textContaining(hidden), findsNothing, reason: hidden);
  }
  expect(find.textContaining('KUB8'), findsNothing);
  expect(find.textContaining('First post'), findsWidgets);
  expect(find.textContaining('Art supporter'), findsWidgets);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  storeProfileTest('every built-in achievement is on the right side', () {
    for (final definition in AchievementService.achievementDefinitions.values) {
      expect(
        Web3EntryGate.canShowAchievement(
          definition.id,
          title: definition.title,
          description: definition.description,
        ),
        !_web3Codes.contains(definition.id),
        reason: definition.id,
      );
    }
    expect(
        Web3EntryGate.canShowAchievement(' achievement:NFT_Trader '), isFalse);
  });

  storeProfileTest('an alert that names a web3 achievement is not handled', () {
    for (final payload in const <Map<String, dynamic>>[
      <String, dynamic>{'achievementId': 'market_master'},
      <String, dynamic>{'achievement_code': 'smart_trader'},
      <String, dynamic>{'code': 'first_trade'},
      <String, dynamic>{
        'data': <String, dynamic>{'achievementCode': 'nft_trader'},
      },
      <String, dynamic>{'achievementId': 'new_one', 'category': 'trading'},
      <String, dynamic>{
        'data': <String, dynamic>{
          'achievementId': 'new_two',
          'achievementTitle': 'NFT Patron',
        },
      },
    ]) {
      expect(
        Web3EntryGate.canHandleNotificationType(
          'notification:achievement',
          payload: payload,
        ),
        isFalse,
        reason: '$payload',
      );
    }
    expect(
      Web3EntryGate.canHandleNotificationType(
        'achievement',
        // As the server writes it: every message names the KUB8 reward.
        payload: const <String, dynamic>{
          'title': 'Achievement Unlocked!',
          'message': 'You unlocked "First Post" and earned 5 KUB8 tokens!',
          'category': 'art',
          'data': <String, dynamic>{
            'achievementId': 'first_post',
            'achievementTitle': 'First Post',
            'tokenReward': 5,
          },
        },
      ),
      isTrue,
    );
    expect(
      Web3EntryGate.canHandleNotificationType(
        'comment',
        payload: const <String, dynamic>{'title': 'My wallet', 'code': 'nft'},
      ),
      isTrue,
      reason: 'what a person writes never decides',
    );
  });

  storeProfileWidgetTest('the achievements page lists no web3 achievement',
      (tester) async {
    await _pump(tester, const AchievementsPage());
    _expectOnlyOrdinary(tester);
    expect(tester.takeException(), isNull);
  });

  storeProfileWidgetTest('the own profile previews no web3 achievement',
      (tester) async {
    await _pump(
      tester,
      const ProfileAchievementsPreviewSection(
        mode: ProfileAchievementsPreviewMode.ownProfile,
      ),
    );
    _expectOnlyOrdinary(tester);
  });

  storeProfileWidgetTest('a public profile previews no web3 achievement',
      (tester) async {
    await _pump(
      tester,
      ProfileAchievementsPreviewSection(
        mode: ProfileAchievementsPreviewMode.publicProfile,
        publicDefinitions: _serverDefinitions,
        publicProgress: _completed,
      ),
    );
    _expectOnlyOrdinary(tester);
  });
}
