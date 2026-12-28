import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/utils/notification_activity_filter.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:provider/provider.dart';
import '../../support/product_surface_harness.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recent extends RecentActivityProvider {
  _Recent(this.records);
  final List<RecentActivity> records;

  @override
  List<RecentActivity> get activities => records;

  @override
  bool get isLoading => false;

  @override
  bool get initialized => true;

  @override
  String? get error => null;

  @override
  Future<void> refresh({bool force = false}) async {}
}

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

  testWidgets('Home Updates renders notifications and filters user actions',
      (tester) async {
    final provider = _Recent([
      RecentActivity(
        id: 'notice',
        title: 'A notification',
        description: 'A real update',
        timestamp: DateTime.utc(2026, 4, 6),
        isRead: false,
        category: ActivityCategory.comment,
      ),
      RecentActivity(
        id: 'user_action_save',
        title: 'An own saved item',
        description: 'Saved by you',
        timestamp: DateTime.utc(2026, 4, 6),
        isRead: false,
        category: ActivityCategory.comment,
        metadata: const {'source': 'user_action'},
      ),
    ]);
    final errors = await pumpProductSurface(
      tester,
      child: const HomeUpdatesScreen(),
      // Updates belong to an account: a guest sees the way to sign in instead.
      signedInProfile: UserProfile(
        id: 'profile-updates-owner',
        userId: 'updates-owner',
        walletAddress: '',
        username: 'updates-owner',
        displayName: 'Updates owner',
        bio: '',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );
    await tester.pumpAndSettle();

    expect(errors, isEmpty);
    expect(find.text('A notification'), findsOneWidget);
    expect(find.text('An own saved item'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
