import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;
  const blockedWallet = '0x1111111111111111111111111111111111111111';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
    api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <Object?>[
              <String, Object?>{
                'id': 'blocked-post',
                'content': 'Hidden from this account',
                'createdAt': '2026-12-10T07:00:00Z',
                'author': <String, Object?>{
                  'userId': '11111111-2222-4333-8444-555555555555',
                  'walletAddress': blockedWallet,
                  'displayName': 'Blocked author',
                },
              },
              <String, Object?>{
                'id': 'visible-post',
                'content': 'Visible to this account',
                'createdAt': '2026-12-10T06:00:00Z',
                'author': <String, Object?>{
                  'userId': 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
                  'walletAddress': '0x0000000000000000000000000000000000000def',
                  'displayName': 'Visible author',
                },
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        '{"success":true,"data":[]}',
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    }));
  });

  tearDown(() {
    BlockListService().setReadAccountSetOverrideForTesting(null);
    AccountSessionFixture.end();
    api.setHttpClient(MockClient((_) async => http.Response('', 200)));
  });

  testWidgets('Home follows the current account block list immediately',
      (tester) async {
    AccountSessionFixture.start(accountId: 'viewer-account-a');
    await BlockListService().blockWallet(blockedWallet);
    final stories =
        HomeStories(signedIn: true, wallet: '', backendApiService: api);

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: HomeFeed(stories, () {}, stories.retryPosts),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Hidden from this account'), findsNothing);
    expect(find.text('Visible to this account'), findsOneWidget);

    AccountSessionFixture.start(accountId: 'viewer-account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();
    expect(find.text('Hidden from this account'), findsOneWidget,
        reason: 'account A blocks must not leak into account B');

    await BlockListService().blockWallet(blockedWallet);
    await tester.pumpAndSettle();
    expect(find.text('Hidden from this account'), findsNothing,
        reason: 'a new local block removes an already loaded Home post');

    await BlockListService().unblockWallet(blockedWallet);
    await tester.pumpAndSettle();
    expect(find.text('Hidden from this account'), findsOneWidget,
        reason: 'unblocking restores the already loaded Home post');
  });

  testWidgets(
      'Home waits for a successful block-list read before fetching posts',
      (tester) async {
    AccountSessionFixture.start(accountId: 'home-block-read-retry');
    var blockReads = 0;
    BlockListService().setReadAccountSetOverrideForTesting((_) async {
      blockReads++;
      if (blockReads == 1) throw StateError('store unavailable');
      return <String>{};
    });
    var postReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts') {
        postReads++;
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <Object?>[
              <String, Object?>{
                'id': 'retry-visible-post',
                'content': 'Visible after retry',
                'createdAt': '2026-12-10T07:00:00Z',
                'author': <String, Object?>{'displayName': 'Visible author'},
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        '{"success":true,"data":[]}',
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    }));
    final stories =
        HomeStories(signedIn: true, wallet: '', backendApiService: api);

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: HomeFeed(stories, () {}, stories.retryPosts),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(HomeFeed)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text('Visible after retry'), findsNothing);
    expect(postReads, 0,
        reason: 'the post request waits behind the failed safety read');

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();

    expect(blockReads, 2);
    expect(postReads, 1);
    expect(find.text('Visible after retry'), findsOneWidget);
  });
}
