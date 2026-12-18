import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/screens/home_metrics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RecentActivity activity(String id, ActivityCategory category) =>
      RecentActivity(
        id: id,
        title: id,
        description: '',
        timestamp: DateTime.utc(2026),
        category: category,
        isRead: true,
      );

  test('stats milestones use recorded achievements and rewards only', () {
    final milestones = homeStatsMilestones([
      activity('achievement-1', ActivityCategory.achievement),
      activity('reward-1', ActivityCategory.reward),
      activity('comment-1', ActivityCategory.comment),
      activity('system-1', ActivityCategory.system),
    ]);

    expect(milestones.map((item) => item.id), ['achievement-1', 'reward-1']);
  });
}
