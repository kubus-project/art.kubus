import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

/// Builds the signed-in profile used by spatial page tests for [accountId].
UserProfile spatialPageTestProfile(String accountId) => UserProfile(
      id: 'spatial-profile-$accountId',
      userId: accountId,
      walletAddress: '',
      username: 'spatial-test',
      displayName: 'Spatial test',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2025),
      updatedAt: DateTime.utc(2026),
    );

/// Gives family pages the shell providers read by KubusPhoneIsland.
///
/// [accountId] must match the test's live BackendApiService session so account
/// checks and the island describe the same signed-in person.
Widget spatialPageTestHarness({
  required String accountId,
  required Widget child,
  ProfileProvider? profileProvider,
}) {
  final providers = <SingleChildWidget>[];
  if (profileProvider == null) {
    providers.add(
      ChangeNotifierProvider<ProfileProvider>(
        create: (_) => ProfileProvider()
          ..setCurrentUser(spatialPageTestProfile(accountId)),
      ),
    );
  } else {
    providers.add(
      ChangeNotifierProvider<ProfileProvider>.value(
        value: profileProvider,
      ),
    );
  }
  providers.addAll(<SingleChildWidget>[
    ChangeNotifierProvider<NotificationProvider>(
      create: (_) => NotificationProvider(),
    ),
    ChangeNotifierProvider<CollabProvider>(
      create: (_) => CollabProvider(),
    ),
  ]);
  return MultiProvider(providers: providers, child: child);
}

/// Scrolls a target into view and lays out that scroll before tapping it.
Future<void> tapSpatialControl(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
}

/// A spatial page has the family head (one title, one Back), none of the stock
/// boxes and at most one filled action.
void expectFamilyPage() {
  for (final type in [AppBar, Card, ListTile]) {
    expect(find.byType(type), findsNothing);
  }
  expect(find.byWidgetPredicate((widget) => widget is Chip), findsNothing);
  expect(find.byType(KubusSquareTitle), findsOneWidget);
  expect(find.byKey(const Key('page_back')), findsOneWidget);
  final filled = find.byWidgetPredicate((widget) =>
      widget is KubusButton && widget.variant == KubusButtonVariant.primary);
  expect(filled.evaluate().length, lessThanOrEqualTo(1));
}
