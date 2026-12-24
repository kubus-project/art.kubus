import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Gives family pages the shell providers read by KubusPhoneIsland.
///
/// [accountId] must match the test's live BackendApiService session so account
/// checks and the island describe the same signed-in person.
Widget spatialPageTestHarness({
  required String accountId,
  required Widget child,
}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => ProfileProvider()
            ..setCurrentUser(
              UserProfile(
                id: 'spatial-profile-$accountId',
                userId: accountId,
                walletAddress: '',
                username: 'spatial-test',
                displayName: 'Spatial test',
                bio: '',
                avatar: '',
                createdAt: DateTime.utc(2025),
                updatedAt: DateTime.utc(2026),
              ),
            ),
        ),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(
          create: (_) => CollabProvider(),
        ),
      ],
      child: child,
    );

/// Scrolls a target into view and lays out that scroll before tapping it.
Future<void> tapSpatialControl(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
}
