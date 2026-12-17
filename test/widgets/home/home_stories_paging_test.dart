import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json'},
    );

Map<String, dynamic> event(int index) => {
      'id': 'event-$index',
      'title': 'Event $index',
      'status': 'published',
      'scheduleStatus': 'scheduled',
      'timeZone': 'Europe/Ljubljana',
      'startsAt': '2099-01-01T10:00',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
    api = BackendApiService();
  });

  tearDown(() {
    AccountSessionFixture.end();
    api.setHttpClient(createPlatformHttpClient());
  });

  test('Home reads every event page through the stated bound', () async {
    final eventOffsets = <String>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/events') {
        final offset = request.url.queryParameters['offset']!;
        eventOffsets.add(offset);
        final rows = offset == '0' ? List.generate(100, event) : [event(100)];
        return jsonResponse({
          'success': true,
          'data': {'events': rows}
        });
      }
      if (request.url.path == '/api/community/posts') {
        return jsonResponse({'success': true, 'data': []});
      }
      return jsonResponse({'success': true, 'data': []});
    }));

    final stories =
        HomeStories(signedIn: false, wallet: '', backendApiService: api);
    final page = await stories.events;

    expect(page.rows, hasLength(101));
    expect(page.hasMore, isFalse);
    expect(eventOffsets, ['0', '100']);
  });

  test('walletless followed authors and events match by account ID', () {
    const followedAccountId = '11111111-2222-4333-8444-555555555555';
    final post = CommunityPost(
      id: 'followed-post',
      authorId: followedAccountId,
      authorWallet: '',
      authorName: 'Followed account',
      content: 'A post',
      timestamp: DateTime.utc(2026),
    );
    final followed = homeWalletlessFollowRows([post]);
    const event = KubusEvent(
      id: 'followed-event',
      title: 'An event',
      host: UserSummaryDto(
          id: followedAccountId, displayName: 'Followed account'),
    );

    expect(followed.single['userId'], followedAccountId);
    expect(homeFollowsEvent(event, followed), isTrue);
  });

  test(
      'wallet follows are paged and walletless follows use the live account feed',
      () async {
    final followOffsets = <String>[];
    final followingFeedRequests = <http.Request>[];
    final walletlessFeedRequests = <http.Request>[];
    String? walletToken;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/following/wallet-a') {
        followOffsets.add(request.url.queryParameters['offset']!);
        final start = request.url.queryParameters['offset'] == '0' ? 0 : 200;
        final count = start == 0 ? 200 : 1;
        return jsonResponse({
          'success': true,
          'data': List.generate(
              count,
              (index) => {
                    'userId': 'followed-${start + index}',
                    'displayName': 'Followed ${start + index}',
                  }),
        });
      }
      if (request.url.path == '/api/community/posts') {
        if (request.url.queryParameters['followingOnly'] == 'true') {
          followingFeedRequests.add(request);
          if (request.headers['authorization'] != 'Bearer $walletToken') {
            walletlessFeedRequests.add(request);
          }
          return jsonResponse({'success': true, 'data': []});
        }
        return jsonResponse({'success': true, 'data': []});
      }
      return jsonResponse({'success': true, 'data': []});
    }));

    AccountSessionFixture.start(accountId: 'account-a', wallet: 'wallet-a');
    walletToken = api.getAuthToken();
    final walletStories = HomeStories(
        signedIn: true,
        wallet: 'wallet-a',
        accountId: 'account-a',
        backendApiService: api);
    final walletPage = await walletStories.people;
    await walletStories.followedPosts;
    expect(walletPage.rows, hasLength(201));
    expect(walletPage.hasMore, isFalse);
    expect(followOffsets, ['0', '200']);

    AccountSessionFixture.start(accountId: 'walletless-account');
    final walletlessToken = api.getAuthToken();
    final walletlessStories = HomeStories(
        signedIn: true,
        wallet: '',
        accountId: 'walletless-account',
        backendApiService: api);
    await walletlessStories.followedPosts;

    expect(followingFeedRequests, hasLength(2));
    expect(walletlessFeedRequests, hasLength(1));
    expect(walletlessFeedRequests.single.headers['authorization'],
        'Bearer $walletlessToken');
    expect(
      walletlessFeedRequests.single.url.queryParameters,
      containsPair('followingOnly', 'true'),
    );
    expect(walletlessStories.accountId, 'walletless-account');
  });

  testWidgets('a failed Home programme read shows a part retry',
      (tester) async {
    var eventReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/events') {
        eventReads++;
        if (eventReads == 1) {
          return jsonResponse({'success': false, 'error': 'unavailable'}, 404);
        }
        return jsonResponse({
          'success': true,
          'data': {
            'events': [
              {
                'id': 'retried-event',
                'title': 'Retried event',
                'status': 'published',
                'scheduleStatus': 'scheduled',
                'timeZone': 'Europe/Ljubljana',
                // An offset-free runner clock can be yesterday in Ljubljana.
                'startsAt': DateTime.now().toUtc().toIso8601String(),
              }
            ]
          }
        });
      }
      return jsonResponse({'success': true, 'data': []});
    }));

    final stories =
        HomeStories(signedIn: false, wallet: '', backendApiService: api);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => HomeProgrammeChapter(
              stories,
              const [],
              () {
                stories.retryEvents();
                setState(() {});
              },
              (_) {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeProgrammeChapter)))!;

    expect(find.text(l10n.commonSomethingWentWrong), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(eventReads, 1);

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();

    expect(eventReads, 2);
    expect(find.text('Retried event'), findsOneWidget);
  });
}
