import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  Future<void> pumpFollowing(
    WidgetTester tester, {
    required HomeFollowingStatus postStatus,
    required HomeFollowingStatus eventStatus,
    required VoidCallback onCommunity,
    required VoidCallback onRetry,
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        theme: ThemeData.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routes: {
          '/sign-in': (context) => const Scaffold(body: Text('Sign-in route')),
        },
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeFollowingContent(
              posts: HomeFollowingState<CommunityPost>(postStatus),
              events: HomeFollowingState<FollowedInstitutionEventDto>(
                eventStatus,
              ),
              onRetryPosts: onRetry,
              onRetryEvents: onRetry,
              onOpenCommunity: onCommunity,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final (language, size, label) in [
    ('en', const Size(1440, 900), 'Sign in'),
    ('sl', const Size(390, 844), 'Prijava'),
  ]) {
    testWidgets('both guest actions open account sign-in in $language',
        (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var communityOpens = 0;
      await pumpFollowing(
        tester,
        postStatus: HomeFollowingStatus.guest,
        eventStatus: HomeFollowingStatus.guest,
        onCommunity: () => communityOpens++,
        onRetry: () {},
        locale: Locale(language),
      );

      final actions = find.widgetWithText(TextButton, label);
      expect(actions, findsNWidgets(2));
      for (var index = 0; index < 2; index++) {
        await tester.ensureVisible(actions.at(index));
        await tester.tap(actions.at(index));
        await tester.pumpAndSettle();
        final destination = find.text('Sign-in route');
        expect(destination, findsOneWidget);
        final context = tester.element(destination);
        expect(ModalRoute.of(context)!.settings.arguments,
            {'redirectRoute': '/main'});
        Navigator.of(context).pop();
        await tester.pumpAndSettle();
      }
      expect(communityOpens, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty lists stay distinct from hidden and retryable failures',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var retries = 0;
    await pumpFollowing(
      tester,
      postStatus: HomeFollowingStatus.empty,
      eventStatus: HomeFollowingStatus.failure,
      onCommunity: () {},
      onRetry: () => retries++,
    );

    expect(find.text('No posts from followed creators'), findsOneWidget);
    expect(find.text('Following could not load'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('disabled event feed is represented without a retry action',
      (tester) async {
    await pumpFollowing(
      tester,
      postStatus: HomeFollowingStatus.empty,
      eventStatus: HomeFollowingStatus.hidden,
      onCommunity: () {},
      onRetry: () {},
    );

    expect(find.text('No posts from followed creators'), findsOneWidget);
    expect(find.text('Events from institutions you follow'), findsOneWidget);
    expect(
      find.text('Institution events are not available right now.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Sign in'), findsNothing);
  });

  testWidgets('Home opens the Following view and continues the event cursor',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = BackendApiService();
    final provider = HomeFollowingProvider(api: api);
    addTearDown(() {
      provider.dispose();
      api
        ..setAuthTokenForTesting(null)
        ..setHttpClient(http.Client());
    });
    final eventCursors = <String?>[];
    api.setHttpClient(MockClient((request) async {
      final isEvent = request.url.path == '/api/institutions/following/events';
      final cursor = request.url.queryParameters['cursor'];
      if (isEvent) eventCursors.add(cursor);
      return http.Response(
        jsonEncode({
          'success': true,
          if (isEvent)
            'events': [
              {
                'id': cursor == null ? 'opening' : 'talk',
                'title': cursor == null ? 'Opening' : 'Gallery talk',
                'startsAt': '2030-01-10T14:00:00Z',
                'scheduleStatus': 'scheduled',
                'venue': {'id': 'venue', 'name': 'Gallery venue'},
                'organizers': [],
                'followedInstitutionIds': ['venue'],
              },
            ]
          else
            'data': [],
          'pagination': {
            'nextCursor': isEvent && cursor == null ? 'next' : null
          },
        }),
        200,
      );
    }));

    await tester.runAsync(() async {
      final ready = Completer<void>();
      void listener() {
        if (!ready.isCompleted &&
            provider.events.status == HomeFollowingStatus.ready) {
          ready.complete();
        }
      }

      provider.addListener(listener);
      api.setAuthTokenForTesting(
          AccountSessionFixture.jwt(accountId: 'viewer'));
      provider.initialize();
      try {
        await ready.future.timeout(const Duration(seconds: 3));
      } finally {
        provider.removeListener(listener);
      }
    });
    var communityOpens = 0;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeFollowingSection(
              onOpenCommunity: () => communityOpens++,
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('View all'));
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);
    expect(find.textContaining('Gallery venue'), findsOneWidget);
    final more = find.text('Show more');
    await tester.ensureVisible(more);
    await tester.runAsync(() async {
      await tester.tap(more);
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(find.text('Gallery talk'), findsOneWidget);
    expect(eventCursors, [null, 'next']);
    expect(communityOpens, 0);
  });
}
