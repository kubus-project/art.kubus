import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _Row = (Map<String, dynamic> saved, int count, bool done, DateTime? at);

final _utc = DateTime.utc(2026, 3, 17, 12, 30);

// What both saved readers (profile package cache and user cache) must show.
final List<_Row> _rows = <_Row>[
  ({}, 0, false, null),
  ({'currentProgress': 3}, 3, false, null),
  ({'currentProgress': -1}, -1, false, null),
  ({'currentProgress': 3.0}, 3, false, null),
  // Cut off by both: a count not reached is never shown as reached.
  ({'currentProgress': 2.5}, 2, false, null),
  ({'currentProgress': '4'}, 4, false, null),
  ({'currentProgress': ' 4 '}, 4, false, null),
  ({'currentProgress': '4.5'}, 0, false, null),
  ({'currentProgress': 'many'}, 0, false, null),
  ({'currentProgress': true}, 0, false, null),
  ({'currentProgress': 99, 'isCompleted': 'true'}, 99, false, null),
  ({'isCompleted': 1}, 0, false, null),
  ({'isCompleted': true}, 0, true, null),
  ({'completedDate': _utc.toIso8601String()}, 0, false, _utc),
  ({'completedDate': '2026-03-17'}, 0, false, DateTime(2026, 3, 17)),
  ({'completedDate': ''}, 0, false, null),
  ({'completedDate': 'yesterday'}, 0, false, null),
  ({'completedDate': null}, 0, false, null),
  // The server's spellings are not saved ones.
  (
    {'progress': 5, 'is_completed': true, 'completedAt': '2026-03-17'},
    0,
    false,
    null
  ),
];

void _expectRow(AchievementProgress read, _Row row) {
  final (saved, count, done, at) = row;
  expect(read.currentProgress, count, reason: '$saved');
  expect(read.isCompleted, done, reason: '$saved');
  expect(read.completedDate, at, reason: '$saved');
}

Map<String, dynamic> _saved(int index) => <String, dynamic>{
      'achievementId': 'badge$index',
      ..._rows[index].$1,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the saved profile package reads the table', () {
    final package = ProfileCriticalPackage.fromJson(<String, dynamic>{
      'user': <String, dynamic>{'id': 'u'},
      'achievementProgress': <dynamic>[
        for (var i = 0; i < _rows.length; i++) _saved(i),
      ],
    });
    for (var i = 0; i < _rows.length; i++) {
      expect(package.achievementProgress[i].achievementId, 'badge$i');
      _expectRow(package.achievementProgress[i], _rows[i]);
    }
  });

  test('the saved user cache reads the table', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountCacheStore.write(
      'user_cache_v1',
      <String, Object?>{
        'u': <String, Object?>{
          'id': 'u',
          'coverImageUrl': null,
          'cachedAt': DateTime.now().millisecondsSinceEpoch,
          'achievementProgress': <dynamic>[
            for (var i = 0; i < _rows.length; i++) _saved(i),
            <String, dynamic>{'currentProgress': 1},
          ],
        },
      },
      account: AccountCacheStore.owner,
      generation: AccountCacheStore.generation,
    );
    await UserService.initialize();
    final read = UserService.getCachedUser('u')!.achievementProgress;
    // A record without an id is dropped by this reader.
    expect(read, hasLength(_rows.length));
    for (var i = 0; i < _rows.length; i++) {
      expect(read[i].achievementId, 'badge$i');
      _expectRow(read[i], _rows[i]);
    }
  });

  test('the server answer is read with both date spellings', () {
    for (final answer in <Map<String, dynamic>>[
      {
        'achievementCode': 'a',
        'currentProgress': 2.5,
        'isCompleted': ' Yes ',
        'completedAt': _utc.toIso8601String(),
      },
      {
        'achievement_code': 'a',
        'current_progress': '2',
        'is_completed': 1,
        'completed_at': _utc.toIso8601String(),
      },
    ]) {
      final read = AchievementProgress.fromResponse(answer);
      expect(read.achievementId, 'a');
      _expectRow(read, (answer, 2, true, _utc));
      _expectRow(
        AchievementProgress.fromSaved(read.toSaved()),
        (answer, 2, true, _utc),
      );
    }
    // A high count alone awards nothing.
    final full = AchievementProgress.fromResponse(
        {'code': 'a', 'progress': 99, 'isCompleted': 'no'});
    expect(full.isCompleted, isFalse);
    expect(full.currentProgress, 99);
  });
}
