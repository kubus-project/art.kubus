import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/utils/notification_activity_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RecentActivity activity(String id,
          {Map<String, dynamic> metadata = const <String, dynamic>{}}) =>
      RecentActivity(
        id: id,
        title: id,
        description: '',
        timestamp: DateTime.utc(2026, 4, 6),
        isRead: false,
        category: ActivityCategory.comment,
        metadata: metadata,
      );

  test('Home Updates excludes the account owner action entries', () {
    expect(isNotificationActivity(activity('notice')), isTrue);
    expect(
        isNotificationActivity(activity('user_action_save', metadata: {
          'source': 'user_action',
        })),
        isFalse);
    expect(
        isNotificationActivity(activity('legacy', metadata: {
          'source': 'legacy',
        }).copyWith(actorName: 'You')),
        isFalse);
  });
}
