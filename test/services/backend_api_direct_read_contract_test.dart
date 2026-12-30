import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService();
    await PublicFallbackService().resetForTesting();
    PublicFallbackService().bindHttpClient(
      MockClient((_) async => http.Response('offline', 503)),
    );
  });

  tearDown(() {
    api.setHttpClient(MockClient((_) async => http.Response('', 200)));
    api.setAuthTokenForTesting(null);
  });

  test('signed-in owner reads carry the session for private-aware public data',
      () async {
    final token = AccountSessionFixture.jwt(accountId: 'owner-a');
    api.setAuthTokenForTesting(token);
    final seen = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      seen.add(request);
      final path = request.url.path;
      if (path.startsWith('/api/community/followers/')) {
        return http.Response('{"data":[{"userId":"private-follower"}]}', 200);
      }
      if (path.startsWith('/api/community/following/')) {
        return http.Response('{"data":[{"userId":"private-following"}]}', 200);
      }
      if (path == '/api/presence/batch') {
        return http.Response('{"data":[]}', 200);
      }
      if (path.endsWith('/stats')) {
        return http.Response('{"data":{"followers":3}}', 200);
      }
      if (path.startsWith('/api/achievements/stats/')) {
        return http.Response('{"stats":{"unlocked":4}}', 200);
      }
      if (path.endsWith('/artworks')) {
        return http.Response('{"data":[],"relationship":"authored"}', 200);
      }
      if (path.endsWith('/collectibles')) {
        return http.Response('{"data":{"collectibles":[]}}', 200);
      }
      if (path == '/api/artworks/private-artwork') {
        return http.Response(
          '{"data":{"id":"private-artwork","title":"Private work",'
          '"created_at":"2026-01-01T00:00:00Z"}}',
          200,
        );
      }
      if (path == '/api/community/posts/private-post') {
        return http.Response(
          '{"data":{"id":"private-post","content":"Owner post",'
          '"createdAt":"2026-01-01T00:00:00Z"}}',
          200,
        );
      }
      if (path == '/api/community/art-feed') {
        return http.Response('{"data":[]}', 200);
      }
      if (path == '/api/art-markers' ||
          path.startsWith('/api/art-markers/by-artwork/')) {
        return http.Response('{"data":[]}', 200);
      }
      if (path.endsWith('/comments')) {
        return http.Response('{"success":true,"comments":[]}', 200);
      }
      if (path.endsWith('/likes')) {
        return http.Response('{"data":[]}', 200);
      }
      if (path.endsWith('/artworks')) {
        return http.Response('{"data":[]}', 200);
      }
      return http.Response('Not Found', 404);
    }));

    expect(
        (await api.getFollowers(walletAddress: 'owner-wallet'))
            .single['userId'],
        'private-follower');
    expect(
        (await api.getFollowing(walletAddress: 'owner-wallet'))
            .single['userId'],
        'private-following');
    expect((await api.getPresenceBatch(<String>['owner-wallet']))['success'],
        true);
    expect((await api.getUserStats('owner-wallet'))['followers'], 3);
    expect((await api.getAchievementStats('owner-wallet'))['unlocked'], 4);
    await api.getProfileArtworks(
      'owner-wallet',
      relationship: 'authored',
      includeAuth: true,
    );
    await api.getWalletCollectibleIndex('owner-wallet');
    await api.getArtistArtworks('owner-wallet');
    await api.getArtwork('private-artwork');
    await api.getArtworkComments(artworkId: 'private-artwork');
    await api.getCommunityPostById('private-post');
    await api.getCommunityArtFeed(latitude: 46, longitude: 14);
    await api.getComments(postId: 'private-post');
    await api.getPostLikes('private-post');
    await api.getCommentLikes('private-comment');
    await api.getNearbyArtMarkers(
      latitude: 46,
      longitude: 14,
      allowSnapshot: false,
    );
    await api.getArtMarkersByArtworkOrThrow('private-artwork');

    expect(seen, isNotEmpty);
    expect(
      seen.every(
          (request) => request.headers['Authorization'] == 'Bearer $token'),
      isTrue,
      reason: 'private-aware reads must carry the current owner session',
    );
  });

  test('guest public reads do not send a session', () async {
    api.setAuthTokenForTesting(null);
    final seen = <String?>[];
    api.setHttpClient(MockClient((request) async {
      seen.add(request.headers['Authorization']);
      if (request.url.path.endsWith('/stats')) {
        return http.Response('{"data":{}}', 200);
      }
      return http.Response('{"data":[]}', 200);
    }));

    await api.getFollowers(walletAddress: 'guest-visible-wallet');
    await api.getFollowing(walletAddress: 'guest-visible-wallet');
    await api.getPresenceBatch(<String>['guest-visible-wallet']);
    await api.getUserStats('guest-visible-wallet');
    await api.getAchievementStats('guest-visible-wallet');
    await api.getWalletCollectibleIndex('guest-visible-wallet');
    await api.getProfileArtworks(
      'guest-visible-wallet',
      relationship: 'authored',
      includeAuth: true,
    );
    await api.getArtistArtworks('guest-visible-wallet');
    await api.getCommunityArtFeed(latitude: 46, longitude: 14);
    await api.getNearbyArtMarkers(
      latitude: 46,
      longitude: 14,
      allowSnapshot: false,
    );
    await api.getArtMarkersByArtworkOrThrow('guest-visible-artwork');

    expect(seen, isNotEmpty);
    expect(seen, everyElement(isNull));
  });

  test('a DAO 404 stays empty while other read failures propagate', () async {
    final reads = <Future<List<Map<String, dynamic>>> Function()>[
      api.getDAOProposals,
      api.getDAOVotes,
      api.getDAODelegates,
      api.getDAOTransactions,
    ];
    api.setHttpClient(MockClient((_) async => http.Response('missing', 404)));
    for (final read in reads) {
      expect(await read(), isEmpty);
    }

    api.setHttpClient(MockClient((_) async => http.Response('offline', 503)));
    for (final read in reads) {
      await expectLater(read(), throwsA(isA<Exception>()));
    }
  });

  test(
      'owner post preview and paging use their own session; public view stays anonymous',
      () async {
    const wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
    const visitorWallet = '11111111111111111111111111111111';
    const accountId = '22222222-2222-4222-8222-222222222222';
    const visitorAccountId = '33333333-3333-4333-8333-333333333333';
    final requests = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts') requests.add(request);
      return http.Response('{"data":[]}', 200,
          headers: const {'content-type': 'application/json'});
    }));

    final walletToken = AccountSessionFixture.jwt(
      accountId: 'wallet-owner',
      wallet: wallet,
    );
    api.setAuthTokenForTesting(walletToken);
    await api.getCommunityPosts(page: 1, authorWallet: wallet);
    await api.getCommunityPosts(page: 2, authorWallet: wallet);
    await api.getCommunityPosts(page: 1, authorWallet: visitorWallet);

    final walletlessToken = AccountSessionFixture.jwt(accountId: accountId);
    api.setAuthTokenForTesting(walletlessToken);
    await api.getCommunityPosts(page: 1, authorUserId: accountId);
    await api.getCommunityPosts(page: 2, authorUserId: accountId);
    await api.getCommunityPosts(page: 1, authorUserId: visitorAccountId);

    // The own page can already have an authenticated request in flight. Its
    // Public view remains a separate anonymous request for either author key.
    await api.getCommunityPosts(
      page: 1,
      authorWallet: wallet,
      publicOnly: true,
    );
    await api.getCommunityPosts(
      page: 2,
      authorUserId: accountId,
      publicOnly: true,
    );

    expect(requests, hasLength(8));
    expect(
      requests.take(2).map((request) => request.headers['Authorization']),
      everyElement('Bearer $walletToken'),
    );
    expect(requests[2].headers['Authorization'], isNull);
    expect(
      requests
          .skip(3)
          .take(2)
          .map((request) => request.headers['Authorization']),
      everyElement('Bearer $walletlessToken'),
    );
    expect(requests[5].headers['Authorization'], isNull);
    expect(
      requests.skip(6).map((request) => request.headers['Authorization']),
      everyElement(isNull),
    );
    expect(
      requests.map((request) => request.url.queryParameters['page']),
      <String?>['1', '2', '1', '1', '2', '1', '1', '2'],
    );
    expect(requests[0].url.queryParameters['authorWallet'], wallet);
    expect(requests[2].url.queryParameters['authorWallet'], visitorWallet);
    expect(requests[3].url.queryParameters['authorUserId'], accountId);
    expect(requests[5].url.queryParameters['authorUserId'], visitorAccountId);
  });

  test('owner counts and Public view stay separate in either open order',
      () async {
    const wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
    final token = AccountSessionFixture.jwt(
      accountId: 'stats-owner',
      wallet: wallet,
    );
    api.setAuthTokenForTesting(token);
    addTearDown(StatsApiService.resetCacheForTesting);

    for (final ownerFirst in const <bool>[true, false]) {
      StatsApiService.resetCacheForTesting();
      final requests = <http.Request>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/stats/user/$wallet') {
          requests.add(request);
          final ownerRead = request.headers['Authorization'] != null;
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'counters': <String, int>{'followers': ownerRead ? 7 : 2},
              },
            }),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }));

      final stats = StatsApiService(api: api);
      Future<int?> ownPage() async => (await stats.fetchOwnerSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: const ['followers'],
          ))
              .countFor('followers');
      Future<int?> publicView() async => (await stats.fetchSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: const ['followers'],
            scope: 'public',
          ))
              .countFor('followers');

      final counts = ownerFirst
          ? <int?>[await ownPage(), await publicView()]
          : <int?>[await publicView(), await ownPage()];

      expect(counts, ownerFirst ? <int?>[7, 2] : <int?>[2, 7]);
      expect(requests, hasLength(2));
      expect(
        requests.map((request) => request.headers['Authorization']),
        ownerFirst
            ? <String?>['Bearer $token', null]
            : <String?>[null, 'Bearer $token'],
      );
    }
  });

  test(
      'AUTH_UNAVAILABLE retries a public likes list once without a session; other 503 does not',
      () async {
    final token = AccountSessionFixture.jwt(accountId: 'likes-owner');
    api.setAuthTokenForTesting(token);
    final authUnavailableReaders = <String?>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/community/posts/public-post/likes') {
        return http.Response('{}', 404);
      }
      final auth = request.headers['Authorization'];
      authUnavailableReaders.add(auth);
      if (auth != null) {
        return http.Response(
          '{"success":false,"errorCode":"AUTH_UNAVAILABLE"}',
          503,
        );
      }
      return http.Response('{"data":[]}', 200,
          headers: const {'content-type': 'application/json'});
    }));

    expect(await api.getPostLikes('public-post'), isEmpty);
    expect(authUnavailableReaders, <String?>['Bearer $token', null]);

    final unrelatedReaders = <String?>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/community/posts/other-post/likes') {
        return http.Response('{}', 404);
      }
      unrelatedReaders.add(request.headers['Authorization']);
      return http.Response(
        '{"success":false,"errorCode":"DATABASE_UNAVAILABLE"}',
        503,
      );
    }));
    Object? unrelatedFailure;
    try {
      await api.getPostLikes('other-post');
    } catch (error) {
      unrelatedFailure = error;
    }

    expect(unrelatedFailure, isNotNull);
    expect(unrelatedReaders, <String?>['Bearer $token']);
  });

  test('expired optional session retries the followers read once as a guest',
      () async {
    api.setAuthTokenForTesting('expired-session');
    final authHeaders = <String?>[];
    api.setHttpClient(MockClient((request) async {
      // The renewal of the session is asked at its own address.
      if (!request.url.path.startsWith('/api/community/')) {
        return http.Response('{"success":false}', 401);
      }
      authHeaders.add(request.headers['Authorization']);
      if (authHeaders.length == 1) {
        return http.Response('{"success":false}', 401);
      }
      return http.Response('{"data":[{"userId":"public-follower"}]}', 200);
    }));

    final rows = await api.getFollowers(walletAddress: 'public-wallet');

    expect(authHeaders, <String?>['Bearer expired-session', null]);
    expect(rows.single['userId'], 'public-follower');
  });

  test('comment lists retry one auth refusal without the optional session',
      () async {
    final token = AccountSessionFixture.jwt(accountId: 'comment-reader');
    AccountSessionFixture.start(accountId: 'comment-reader');
    api.setAuthTokenForTesting(token);
    final artworkHeaders = <String?>[];
    final postHeaders = <String?>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/artworks/art-1/comments') {
        artworkHeaders.add(request.headers['Authorization']);
        if (request.headers['Authorization'] == 'Bearer $token') {
          return http.Response(
            '{"success":false,"errorCode":"AUTH_REQUIRED"}',
            401,
          );
        }
        return http.Response('{"success":true,"data":[]}', 200);
      }
      if (request.url.path == '/api/community/posts/post-1/comments') {
        postHeaders.add(request.headers['Authorization']);
        if (request.headers['Authorization'] == 'Bearer $token') {
          return http.Response(
            '{"success":false,"errorCode":"AUTH_REQUIRED"}',
            401,
          );
        }
        return http.Response('{"success":true,"comments":[]}', 200);
      }
      return http.Response('{}', 404);
    }));

    expect(await api.getArtworkComments(artworkId: 'art-1'), isEmpty);
    expect(artworkHeaders, <String?>['Bearer $token', null]);

    // The first refusal may end the optional session; begin the same account
    // again so the post-list case proves its own authenticated retry.
    AccountSessionFixture.start(accountId: 'comment-reader');
    api.setAuthTokenForTesting(token);
    expect(await api.getComments(postId: 'post-1'), isEmpty);

    expect(postHeaders, <String?>['Bearer $token', null]);
  });

  test('account changes do not join an earlier account follower request',
      () async {
    final tokenA = AccountSessionFixture.jwt(accountId: 'owner-a');
    final tokenB = AccountSessionFixture.jwt(accountId: 'owner-b');
    final responseA = Completer<http.Response>();
    final seen = <String?>[];
    api.setAuthTokenForTesting(tokenA);
    api.setHttpClient(MockClient((request) {
      final auth = request.headers['Authorization'];
      seen.add(auth);
      if (auth == 'Bearer $tokenA') return responseA.future;
      return Future.value(http.Response(
        '{"data":[{"userId":"owner-b-private"}]}',
        200,
      ));
    }));

    final first = api.getFollowers(walletAddress: 'same-wallet');
    await Future<void>.delayed(Duration.zero);
    api.setAuthTokenForTesting(tokenB);
    final second = await api.getFollowers(walletAddress: 'same-wallet');
    responseA.complete(http.Response(
      '{"data":[{"userId":"owner-a-private"}]}',
      200,
    ));
    await expectLater(first, throwsA(isA<StateError>()));

    expect(seen, <String?>['Bearer $tokenA', 'Bearer $tokenB']);
    expect(second.single['userId'], 'owner-b-private');
  });

  for (final (name, status) in <(String, int)>[
    ('followers rate limit', 429),
    ('followers outage', 503),
    ('following rate limit', 429),
    ('following outage', 503),
  ]) {
    test('$name keeps the typed status and Retry-After', () async {
      final wallet = 'wallet-${name.replaceAll(' ', '-')}';
      api.setHttpClient(MockClient((_) async => http.Response(
            '{"success":false}',
            status,
            headers: const {
              'content-type': 'application/json; charset=utf-8',
              'retry-after': '10',
            },
          )));

      final read = name.startsWith('followers')
          ? api.getFollowers(walletAddress: wallet)
          : api.getFollowing(walletAddress: wallet);

      await expectLater(
        read,
        throwsA(isA<BackendApiRequestException>()
            .having((error) => error.statusCode, 'statusCode', status)
            .having((error) => error.retryAfter, 'retryAfter',
                const Duration(seconds: 10))),
      );
    });
  }

  for (final kind in ['followers', 'following']) {
    test('equal pending $kind reads share one request', () async {
      final response = Completer<http.Response>();
      var calls = 0;
      api.setHttpClient(MockClient((_) {
        calls += 1;
        return response.future;
      }));

      final first = kind == 'followers'
          ? api.getFollowers(walletAddress: 'wallet-a', page: 2)
          : api.getFollowing(walletAddress: 'wallet-a', page: 2);
      final second = kind == 'followers'
          ? api.getFollowers(walletAddress: 'wallet-a', page: 2)
          : api.getFollowing(walletAddress: 'wallet-a', page: 2);
      await Future<void>.delayed(Duration.zero);

      expect(calls, 1);
      response.complete(http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <Object?>[
            <String, Object?>{'userId': 'person-a'}
          ],
        }),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      ));

      expect(await first, await second);
    });
  }

  test('unsupported hybrid sorting does not retry the Orbit mirror', () async {
    final requests = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      // The error report about the refusal is not a second read.
      if (request.method == 'GET') requests.add(request);
      return http.Response('{"success":false}', 503);
    }));

    await expectLater(api.getCommunityPosts(sort: 'hybrid'), throwsA(anything));

    expect(requests, hasLength(1));
    expect(requests.single.url.queryParameters['source'], isNull);
  });

  test('Retry-After takes precedence over a longer response window', () async {
    var calls = 0;
    api.setHttpClient(MockClient((_) async {
      calls += 1;
      if (calls == 1) {
        return http.Response(
          '{"success":false,"windowMs":15000}',
          429,
          headers: const {
            'content-type': 'application/json; charset=utf-8',
            'retry-after': '1',
          },
        );
      }
      return http.Response(
        '{"success":true,"data":[]}',
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    }));

    await expectLater(api.getCommunityPosts(), throwsA(anything));
    await Future<void>.delayed(const Duration(milliseconds: 1150));
    await api.getCommunityPosts();

    expect(calls, 2,
        reason: 'the header wait expires before the longer response window');
  });

  test('direct following reads retain the Retry-After cooldown', () async {
    var calls = 0;
    api.setHttpClient(MockClient((_) async {
      calls += 1;
      if (calls == 1) {
        return http.Response(
          '{"success":false,"windowMs":15000}',
          429,
          headers: const {
            'content-type': 'application/json; charset=utf-8',
            'retry-after': '1',
          },
        );
      }
      return http.Response(
        '{"success":true,"data":[]}',
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    }));

    await expectLater(
      api.getFollowing(walletAddress: 'wallet-a'),
      throwsA(isA<BackendApiRequestException>()),
    );
    await expectLater(
      api.getFollowing(walletAddress: 'wallet-a'),
      throwsA(isA<BackendApiRequestException>()
          .having((error) => error.statusCode, 'statusCode', 429)
          .having(
              (error) => error.retryAfter?.inMilliseconds,
              'retryAfterMilliseconds',
              allOf(greaterThan(0), lessThanOrEqualTo(1000)))),
    );
    expect(calls, 1,
        reason: 'the direct read shares the common one-second cooldown');
  });
}
