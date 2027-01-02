import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountId = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _validAuthToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsInVzZXJfaWQiOiI2ZjFjMWQyZS0zYTRiLTRjNWQtOGU5Zi0wYTFiMmMzZDRlNWYifQ.'
    'signature';

/// A post by an account that has no wallet: the DTO carries a null wallet and
/// the account id under author.userId.
Map<String, Object?> _walletlessPostPayload({required String id}) {
  return <String, Object?>{
    'id': id,
    'content': 'Posted without a wallet',
    'createdAt': '2026-11-15T10:00:00.000Z',
    'walletAddress': null,
    'userId': _accountId,
    'author': <String, Object?>{
      'userId': _accountId,
      'walletAddress': null,
      'displayName': 'Walletless Author',
      'username': 'walletless_author',
      'avatarUrl': null,
      'roles': <String, bool>{'artist': false, 'institution': false},
    },
    'stats': <String, int>{
      'likes': 0,
      'comments': 0,
      'shares': 0,
      'views': 0,
    },
    'isLiked': false,
    'isBookmarked': false,
  };
}

http.Response _jsonResponse(Map<String, Object?> payload) {
  return http.Response(
    jsonEncode(payload),
    200,
    headers: const <String, String>{'content-type': 'application/json'},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(_validAuthToken);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test(
      'a post with a null wallet parses under its author account and stays in the list',
      () async {
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/community/posts') {
        return http.Response('Unexpected request', 500);
      }
      return _jsonResponse(<String, Object?>{
        'data': <Object?>[
          _walletlessPostPayload(id: '11111111-1111-4111-8111-111111111111'),
        ],
      });
    }));

    final posts = await BackendApiService().getCommunityPosts(
      page: 1,
      limit: 24,
      surface: 'discover',
      sort: 'recent',
    );

    expect(posts, hasLength(1),
        reason: 'a walletless post is not filtered out');
    final post = posts.single;
    expect(post.id, '11111111-1111-4111-8111-111111111111');
    expect(post.content, 'Posted without a wallet');
    expect(post.authorId, _accountId);
    expect(post.authorIdentityData.userId, _accountId);
    expect(post.authorName, 'Walletless Author');
    expect(post.authorUsername, 'walletless_author');
  });

  test('the raw list helper drops invalid IDs once per page and keeps shape',
      () {
    final debugLines = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) debugLines.add(message);
    };
    addTearDown(() => debugPrint = previousDebugPrint);

    final valid = <String, Object?>{'id': '  valid-id  '};
    final notAMap = 'unchanged shape error';
    final kept = filterRowsWithNonEmptyStringIds(
      <dynamic>[
        valid,
        <String, Object?>{},
        <String, Object?>{'id': 42},
        <String, Object?>{'id': '  '},
        <String, Object?>{
          'id': <String>['bad']
        },
        notAMap,
      ],
      'test page 1',
    );

    expect(kept, <dynamic>[valid, notAMap]);
    expect(debugLines, hasLength(1));
    expect(debugLines.single, contains('dropped 4'));

    expect(
      filterRowsWithNonEmptyStringIds(
        <dynamic>[
          <String, Object?>{'id': 'clean-id'}
        ],
        'test page 2',
      ),
      <dynamic>[
        <String, Object?>{'id': 'clean-id'}
      ],
    );
    expect(debugLines, hasLength(1), reason: 'clean pages write no line');
  });

  test('Community pages keep valid rows when malformed raw IDs are present',
      () async {
    final missingId = _walletlessPostPayload(id: '')..remove('id');
    final nonStringId = _walletlessPostPayload(id: '')..['id'] = 42;
    final blankId = _walletlessPostPayload(id: '');
    final responses = <List<Object?>>[
      <Object?>[
        missingId,
        nonStringId,
        blankId,
        _walletlessPostPayload(id: 'valid-a'),
        _walletlessPostPayload(id: 'valid-b'),
      ],
      <Object?>[_walletlessPostPayload(id: 'clean-page')],
    ];
    final requestPages = <String?>[];
    var rawPageCount = -1;
    final debugLines = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) debugLines.add(message);
    };
    addTearDown(() => debugPrint = previousDebugPrint);
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/community/posts') {
        return http.Response('Unexpected request', 500);
      }
      requestPages.add(request.url.queryParameters['page']);
      return _jsonResponse(<String, Object?>{
        'data': responses.removeAt(0),
      });
    }));

    final posts = await BackendApiService().getCommunityPosts(
      page: 1,
      limit: 24,
      surface: 'discover',
      sort: 'recent',
      onRawPageCount: (count) => rawPageCount = count,
    );

    expect(posts.map((post) => post.id), ['valid-a', 'valid-b']);
    expect(rawPageCount, 5,
        reason: 'page progress sees the five-row raw server page');
    expect(posts, hasLength(2),
        reason: 'malformed Community rows are dropped before strict parsing');
    expect(debugLines, hasLength(1));
    expect(debugLines.single, contains('community posts page 1'));
    expect(debugLines.single, contains('dropped 3'));

    final cleanPage = await BackendApiService().getCommunityPosts(
      page: 2,
      limit: 24,
      surface: 'discover',
      sort: 'recent',
    );
    expect(cleanPage.single.id, 'clean-page');
    expect(requestPages, ['1', '2']);
    expect(debugLines, hasLength(1), reason: 'clean page 2 writes no line');
  });

  test('art and group post lists filter IDs and report raw page counts',
      () async {
    final missingId = _walletlessPostPayload(id: '')..remove('id');
    final nonStringId = _walletlessPostPayload(id: '')..['id'] = 42;
    final blankId = _walletlessPostPayload(id: '');
    final requests = <String>[];
    final pageNumbers = <String?>[];
    final rawPageCounts = <int>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url.path);
      pageNumbers.add(request.url.queryParameters['page']);
      // The art feed takes the caller's size, a group's posts the default.
      expect(request.url.queryParameters['limit'],
          request.url.path == '/api/community/art-feed' ? '4' : '30');
      return _jsonResponse(<String, Object?>{
        'data': <Object?>[
          missingId,
          nonStringId,
          blankId,
          _walletlessPostPayload(id: 'valid-post'),
        ],
      });
    }));

    final artPosts = await BackendApiService().getCommunityArtFeed(
      latitude: 46.05,
      longitude: 14.5,
      limit: 4,
      page: 3,
      onRawPageCount: rawPageCounts.add,
    );
    final groupPosts = await BackendApiService().getGroupPosts(
      'group-1',
      page: 7,
      onRawPageCount: rawPageCounts.add,
    );

    expect(requests, ['/api/community/art-feed', '/api/groups/group-1/posts']);
    expect(pageNumbers, ['3', '7']);
    expect(artPosts.map((post) => post.id), ['valid-post']);
    expect(groupPosts.map((post) => post.id), ['valid-post']);
    expect(rawPageCounts, [4, 4]);
  });

  test('profile posts use the same raw-ID transport filter', () async {
    final missingId = _walletlessPostPayload(id: '')..remove('id');
    final nonStringId = _walletlessPostPayload(id: '')..['id'] = 42;
    var rawPageCount = -1;
    final debugLines = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) debugLines.add(message);
    };
    addTearDown(() => debugPrint = previousDebugPrint);
    BackendApiService().setHttpClient(MockClient((request) async {
      expect(request.url.path, '/api/community/posts');
      expect(request.url.queryParameters['authorWallet'], 'profile-wallet');
      return _jsonResponse(<String, Object?>{
        'data': <Object?>[
          missingId,
          nonStringId,
          _walletlessPostPayload(id: ''),
          _walletlessPostPayload(id: 'profile-a'),
          _walletlessPostPayload(id: 'profile-b'),
        ],
      });
    }));

    final posts = await BackendApiService().getCommunityPosts(
      authorWallet: 'profile-wallet',
      limit: 24,
      onRawPageCount: (count) => rawPageCount = count,
    );

    expect(posts.map((post) => post.id), ['profile-a', 'profile-b']);
    expect(rawPageCount, 5);
    expect(debugLines, hasLength(1));
    expect(debugLines.single, contains('dropped 3'));
  });

  test('single post payloads keep the strict dev ID cast', () async {
    BackendApiService().setHttpClient(MockClient((request) async {
      expect(request.url.path, '/api/community/posts/requested-id');
      return _jsonResponse(<String, Object?>{
        'data': _walletlessPostPayload(id: '')..['id'] = 42,
      });
    }));

    await expectLater(
      BackendApiService().getCommunityPostById('requested-id'),
      throwsA(isA<TypeError>()),
    );
  });
}
