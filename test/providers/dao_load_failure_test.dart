import 'dart:convert';

import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _proposal = <String, dynamic>{
  'id': 'p-1',
  'title': 'Open the winter mural fund',
  'description': 'Allocate a small budget to restore two public murals.',
  'type': 'community',
  'status': 'voting',
  'proposer': 'wallet-proposer',
  'createdAt': '2026-09-01T00:00:00Z',
  'votingEndDate': '2099-01-10T00:00:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final down = <String>{};
  final reads = <String>[];

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    down.clear();
    reads.clear();
    BackendApiService().setHttpClient(MockClient((request) async {
      final list = request.url.pathSegments.last;
      reads.add(list);
      if (down.contains(list)) return http.Response('offline', 503);
      return http.Response(
        jsonEncode(<String, dynamic>{
          'data': [if (list == 'proposals') _proposal],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));
  });

  tearDown(() => BackendApiService().setHttpClient(http.Client()));

  for (final failing in ['votes', 'delegates', 'transactions']) {
    test('$failing that did not load take no proposals along', () async {
      down.add(failing);
      final dao = DAOProvider();
      await dao.refreshData(force: true);

      expect(dao.proposals.single.id, 'p-1');
      expect(dao.loadError, isNotNull);
      for (final list in DaoList.values) {
        expect(dao.readFailed(list), list.name == failing, reason: list.name);
      }
    });
  }

  test('a failed refresh keeps what was read before and says so', () async {
    final dao = DAOProvider();
    await dao.refreshData(force: true);
    expect(dao.loadError, isNull);

    down.addAll(['proposals', 'votes', 'delegates', 'transactions']);
    await dao.refreshData(force: true);
    expect(dao.proposals.single.id, 'p-1');
    expect(DaoList.values.every(dao.readFailed), isTrue);

    down.clear();
    await dao.refreshData(force: true);
    expect(dao.proposals.single.id, 'p-1');
    expect(dao.loadError, isNull);
  });

  test('coming back reads again only while something is missing', () async {
    final dao = DAOProvider();
    down.add('votes');
    await dao.refreshData(force: true);
    down.clear();
    reads.clear();

    await dao.refreshData();
    expect(reads, contains('votes'));
    expect(dao.loadError, isNull);

    reads.clear();
    await dao.refreshData();
    expect(reads, isEmpty);
  });
}
