import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
