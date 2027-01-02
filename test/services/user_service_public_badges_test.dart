import 'dart:convert';

import 'package:art_kubus/models/achievements.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/widgets/achievement/badge_board.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';

/// A public profile: whether a badge was given is the server's word.
void main() {
  installEmptySecureStorage();
  setUp(() => SharedPreferences.setMockInitialValues(const {}));
  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  const definition = {
    'code': 'art_critic',
    'title': 'Art Critic',
    'description': 'Leave comments',
    'category': 'community',
    'rarity': 'common',
    'requiredCount': 5,
    'kub8Reward': 10,
  };

  Future<UserAchievementSummaryResult> read({
    List<Object> unlocked = const [],
  }) {
    BackendApiService().setHttpClient(MockClient((request) async {
      if (!request.url.path.contains('/api/achievements/users/')) {
        return http.Response('{}', 404);
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'definitions': [definition],
          'progress': [
            {
              'achievementCode': 'art_critic',
              'currentProgress': 7,
              'requiredCount': 5,
              'isCompleted': false,
            },
          ],
          'unlocked': unlocked,
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }));
    return UserService.loadPublicAchievementSummaryResult(
      'WalletBadge111111111111111111111111111111111',
    );
  }

  test('both loaders read the same rows the same way', () async {
    const rows = <Map<String, dynamic>>[
      {'achievementCode': 'zero', 'currentProgress': 0},
      {'achievementCode': 'part', 'currentProgress': 2.8},
      {'achievementCode': 'no', 'currentProgress': 4, 'isCompleted': false},
      {'achievementCode': 'one', 'currentProgress': 1, 'isCompleted': 1},
      {'achievementCode': 'bare'},
      {'achievementCode': 'open', 'currentProgress': 2.8},
    ];
    const unlocked = [
      {'code': 'part', 'unlockedAt': '2026-05-25T00:00:00.000Z'},
    ];
    BackendApiService().setHttpClient(MockClient((request) async {
      return http.Response(
        jsonEncode({
          'success': true,
          'definitions': [
            for (final row in rows)
              {...definition, 'code': row['achievementCode']},
          ],
          'progress': rows,
          'unlocked': unlocked,
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }));
    final summary = await UserService.loadPublicAchievementSummaryResult(
      'WalletBadge111111111111111111111111111111111',
    );
    final answer = UserAchievementsSummary.fromJson(const {'progress': rows});

    expect(
      [for (final r in answer.progress) (r.currentProgress, r.isCompleted)],
      [(0, false), (2, false), (4, false), (1, true), (0, false), (2, false)],
    );
    // The profile adds the unlocked entry and fills a given badge's target.
    expect(
      [for (final r in summary.progress) (r.currentProgress, r.isCompleted)],
      [(0, false), (5, true), (4, false), (5, true), (0, false), (2, false)],
    );
  });

  test('a full count the server gave no badge for is not a badge given',
      () async {
    final result = await read();
    expect(result.progress.single.isCompleted, isFalse);
    final badge =
        BadgeBoard.from(result.definitions, result.progress).badges.single;
    expect(badge.recorded, isFalse);
  });

  test('a badge given counts, also beside an open count', () async {
    final result = await read(unlocked: const [
      {'code': 'art_critic', 'unlockedAt': '2026-05-25T00:00:00.000Z'},
    ]);
    expect(result.progress.single.isCompleted, isTrue);
    expect(result.progress.single.completedDate, DateTime.utc(2026, 5, 25));
    final badge =
        BadgeBoard.from(result.definitions, result.progress).badges.single;
    expect(badge.recorded, isTrue);
    expect(badge.earned, isTrue);
  });
}
