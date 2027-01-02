import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

const _token = 'kubus_node_made_for_the_first_person';

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// The reads and writes asked of the server, as "METHOD last-path-segment".
  late List<String> asked;
  late Completer<void> release;
  late Completer<void> reached;

  /// A provider whose server holds the [held] request until [release], and
  /// fails the token list when [listFails].
  AvailabilityOperatorProvider provider(
      {String? held, bool listFails = false}) {
    asked = <String>[];
    release = Completer<void>();
    reached = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      final name = '${request.method} ${request.url.pathSegments.last}';
      asked.add(name);
      if (name == held) {
        reached.complete();
        await release.future;
      }
      if (name == 'POST operator-tokens') {
        return _json({
          'data': {'token': _token, 'record': <String, Object>{}},
        });
      }
      if (listFails && name == 'GET operator-tokens') return _json({}, 500);
      return _json({'data': <String, Object>{}});
    }));
    final made = AvailabilityOperatorProvider();
    addTearDown(made.dispose);
    return made;
  }

  void anotherPersonSignsIn() {
    AccountSessionFixture.end();
    AccountSessionFixture.start(accountId: 'second');
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    AccountSessionFixture.start(accountId: 'first');
  });
  tearDown(AccountSessionFixture.end);

  Future<CreatedAvailabilityOperatorToken> create(
          AvailabilityOperatorProvider operator) =>
      operator.createToken(
          label: 'Node', walletAddress: 'wallet', expiresInDays: 30);

  for (final held in ['GET operator-tokens', 'GET operator-dashboard']) {
    test('a token is not returned once its account left during $held',
        () async {
      final operator = provider(held: held);
      final result = expectLater(create(operator), throwsStateError);
      await reached.future;
      anotherPersonSignsIn();
      release.complete();
      await result;

      // Nothing is read for the request that was left behind.
      expect(asked.last, held);
    });
  }

  test('the same account keeps its token when only the refresh fails',
      () async {
    final operator = provider(listFails: true);

    expect((await create(operator)).token, _token);
    expect(asked, contains('GET operator-tokens'));
  });

  test('a revoke is not followed by a read for the next account', () async {
    final operator = provider(held: 'DELETE token-1');
    final done =
        operator.revokeToken(tokenId: 'token-1', walletAddress: 'wallet');
    await reached.future;
    anotherPersonSignsIn();
    release.complete();
    await done;

    expect(asked, ['DELETE token-1']);
  });
}
