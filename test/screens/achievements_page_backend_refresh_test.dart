import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import '../helpers/secure_storage_absent.dart';

void main() {
  installEmptySecureStorage();
  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('AchievementsPage refresh displays backend progress and KUB8',
      (tester) async {
    BackendApiService().setAuthTokenForTesting('token');
    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path.endsWith('/api/achievements/me')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'definitions': [
                {
                  'code': 'first_post',
                  'title': 'First Post',
                  'description': 'Created your first community post',
                  'category': 'community',
                  'rarity': 'common',
                  'requiredCount': 1,
                  'kub8Reward': 5,
                }
              ],
              'progress': [
                {
                  'achievementCode': 'first_post',
                  'currentProgress': 1,
                  'requiredCount': 1,
                  'isCompleted': true,
                }
              ],
              'unlocked': [
                {
                  'code': 'first_post',
                  'title': 'First Post',
                  'description': 'Created your first community post',
                  'category': 'community',
                  'rarity': 'common',
                  'kub8Reward': 5,
                  'rewardCurrency': 'KUB8',
                }
              ],
              'totalKub8Earned': 5,
            }),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );

    // The head and the first series, all on screen.
    tester.view
      ..physicalSize = const Size(800, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TaskProvider()),
          // The phone island of the page reads both.
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const AchievementsPage(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('First post'), findsOneWidget);
    expect(find.text('KUB8 earned from badges: 5'), findsOneWidget);
    // The badge's own reward is said on the opened badge.
    await tester.ensureVisible(find.byKey(const Key('badge_first_post')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('badge_first_post')));
    await tester.pumpAndSettle();
    expect(find.text('+5 KUB8'), findsOneWidget);
  });

  testWidgets(
      'an unlocked achievement without a KUB8 reward never shows +0 KUB8',
      (tester) async {
    BackendApiService().setAuthTokenForTesting('token');
    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path.endsWith('/api/achievements/me')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'definitions': [
                {
                  'code': 'first_walk',
                  'title': 'First Walk',
                  'description': 'Visited your first artwork',
                  'category': 'discovery',
                  'rarity': 'common',
                  'requiredCount': 1,
                  'kub8Reward': 0,
                },
                {
                  'code': 'art_explorer',
                  'title': 'Art Explorer',
                  'description': 'Visit ten artworks',
                  'category': 'discovery',
                  'rarity': 'common',
                  'requiredCount': 10,
                  'kub8Reward': 0,
                },
              ],
              'progress': [
                {
                  'achievementCode': 'first_walk',
                  'currentProgress': 1,
                  'requiredCount': 1,
                  'isCompleted': true,
                },
                {
                  'achievementCode': 'art_explorer',
                  'currentProgress': 3,
                  'requiredCount': 10,
                  'isCompleted': false,
                },
              ],
              'unlocked': const <Object>[],
              'totalKub8Earned': 0,
            }),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TaskProvider()),
          // The phone island of the page reads both.
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const AchievementsPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // No date is recorded: none is written, and the state is still spoken.
    expect(find.text('Unlocked'), findsNothing);
    expect(
        find.bySemanticsLabel('First Walk. Earned. Common.'), findsOneWidget);
    expect(find.text('+0 KUB8'), findsNothing);
    expect(find.text('3 of 10'), findsOneWidget);
    expect(find.byKey(const Key('badges_earned')), findsOneWidget);
    expect(find.text('of 2'), findsOneWidget);
  });
}
