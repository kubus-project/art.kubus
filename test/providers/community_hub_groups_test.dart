import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';

const _accountA = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _accountB = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';

Map<String, Object?> _groupJson(
  String id, {
  bool isPublic = true,
  bool isMember = false,
  bool isOwner = false,
  int memberCount = 3,
}) {
  return {
    'id': id,
    'name': 'Group $id',
    'isPublic': isPublic,
    'ownerWallet': '',
    'memberCount': memberCount,
    'isMember': isMember,
    'isOwner': isOwner,
  };
}

http.Response _json(Object body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json'},
    );

http.Response _groupList(List<Map<String, Object?>> rows) => _json({
      'success': true,
      'page': 1,
      'count': rows.length,
      'total': rows.length,
      'data': rows,
    });

String _jwt(String userId) {
  String b64(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 1));
  return '${b64({'alg': 'none'})}.'
      '${b64({
        'user_id': userId,
        'exp': exp.millisecondsSinceEpoch ~/ 1000
      })}.sig';
}

bool _hasAuthorization(http.BaseRequest request) =>
    request.headers.keys.any((k) => k.toLowerCase() == 'authorization');

/// Answers every group request through [handle] and records it.
class _GroupsApi {
  _GroupsApi(this.handle);

  final Future<http.Response> Function(http.Request request) handle;
  final List<http.Request> requests = <http.Request>[];

  late final http.Client client = MockClient((request) async {
    requests.add(request);
    return handle(request);
  });

  int get listRequests => requests
      .where((r) => r.method == 'GET' && r.url.path.endsWith('/api/groups'))
      .length;
}

CommunityHubProvider _hubFor(_GroupsApi api) {
  final backend = BackendApiService()..setHttpClient(api.client);
  return CommunityHubProvider(apiService: backend);
}

void main() {
  installEmptySecureStorage();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey(_accountA);
    BackendApiService()
      ..setPreferredWalletAddress(null, persist: false)
      ..setAuthTokenForTesting(_jwt(_accountA));
  });

  tearDown(() {
    AccountIdentity.setAccountKey('');
    BackendApiService()
      ..setAuthTokenForTesting(null)
      ..setPreferredWalletAddress(null, persist: false);
  });

  for (final action in ['load', 'search', 'refresh', 'page']) {
    for (final failure in [
      'refused',
      'lost',
      'unavailable',
      'malformed',
      'non-object',
      'late'
    ]) {
      test('directory $action preserves matching data on $failure', () async {
        final gate = Completer<http.Response>();
        final started = Completer<void>();
        var fail = false;
        final api = _GroupsApi((_) async {
          if (!fail) {
            return _groupList(List.generate(20, (i) => _groupJson('g$i')));
          }
          switch (failure) {
            case 'refused':
              return _json({}, status: 403);
            case 'lost':
              throw TimeoutException('lost');
            case 'unavailable':
              return _json({}, status: 503);
            case 'malformed':
              return _json({'success': false});
            case 'non-object':
              return _json({
                'success': true,
                'data': [null]
              });
            default:
              if (!started.isCompleted) started.complete();
              return gate.future;
          }
        });
        final hub = _hubFor(api);
        addTearDown(hub.dispose);
        if (action != 'load') {
          await hub.loadGroups(loadMore: false, search: 'river');
        }
        fail = true;
        final result = hub.loadGroups(
            loadMore: action == 'page',
            refresh: action == 'refresh',
            search: action == 'search' ? 'mural' : null);
        if (failure == 'late') {
          await started.future;
          AccountIdentity.setAccountKey(_accountB);
          AccountIdentity.notifyListenersChanged();
          gate.complete(_json({}, status: 500));
        }
        await result;
        expect(hub.groupsLoading, isFalse);
        if (failure == 'late') {
          expect(hub.groupsError, isNull);
          expect(hub.requestedGroupSearchQuery, isEmpty);
          expect(hub.discoverableGroups, isEmpty);
        } else {
          expect(hub.groupsError, isNotNull);
          expect(hub.discoverableGroups, hasLength(action == 'load' ? 0 : 20));
          expect(hub.currentGroupSearchQuery, action == 'load' ? '' : 'river');
          fail = false;
          await hub.loadGroups(
              loadMore: action == 'page', refresh: action != 'page');
          expect(hub.groupsError, isNull);
          expect(api.requests.last.url.queryParameters['page'],
              action == 'page' ? '2' : '1');
          expect(
              hub.currentGroupSearchQuery,
              action == 'search'
                  ? 'mural'
                  : action == 'load'
                      ? ''
                      : 'river');
        }
      });
    }
  }

  for (final failure in ['refused', 'lost', 'malformed']) {
    test('comment load and refresh recover after $failure', () async {
      var fail = true;
      final api = _GroupsApi((_) async {
        if (!fail) {
          return _json({
            'data': [
              {'id': 'one', 'content': 'Saved'}
            ]
          });
        }
        if (failure == 'lost') throw TimeoutException('lost');
        return _json({'success': false},
            status: failure == 'refused' ? 403 : 200);
      });
      final provider = CommunityCommentsProvider(
          api: BackendApiService()..setHttpClient(api.client));
      addTearDown(provider.dispose);
      for (final refresh in [false, true]) {
        fail = true;
        await provider.loadComments('post', force: refresh);
        expect(provider.errorForPost('post'), isNotNull);
        expect(provider.commentsForPost('post'), hasLength(refresh ? 1 : 0));
        fail = false;
        await provider.loadComments('post');
        expect(provider.errorForPost('post'), isNull);
        expect(provider.commentsForPost('post').single.content, 'Saved');
      }
    });
  }

  test('late group creation supersedes an older matching search', () async {
    final old = Completer<http.Response>();
    final started = Completer<void>();
    final api = _GroupsApi((request) async {
      if (request.method == 'POST') {
        return _json({'data': _groupJson('lake', isMember: true)}, status: 201);
      }
      if (!started.isCompleted) {
        started.complete();
        return old.future;
      }
      return _groupList([_groupJson('lake', isMember: true)]);
    });
    final hub = _hubFor(api);
    addTearDown(hub.dispose);
    final pending = hub.loadGroups(loadMore: false, search: 'lake');
    await started.future;
    final creation = hub.createGroup(name: 'Group lake');
    await Future<void>.delayed(Duration.zero);
    old.complete(_groupList([]));
    await pending;
    await creation;
    expect(api.listRequests, 2);
    expect(hub.currentGroupSearchQuery, 'lake');
    expect(hub.groups.single.id, 'lake');
  });

  for (final change in ['account', 'refused', 'search', 'matching']) {
    test('late group creation respects current $change', () async {
      final gate = Completer<http.Response>();
      final api = _GroupsApi((request) async {
        if (request.method == 'POST') return gate.future;
        return _groupList([_groupJson('river')]);
      });
      final hub = _hubFor(api);
      addTearDown(hub.dispose);
      final creation = hub.createGroup(name: 'Group lakes');
      final switched = change == 'account' || change == 'refused';
      if (switched) {
        AccountIdentity.setAccountKey(_accountB);
        AccountIdentity.notifyListenersChanged();
      }
      await hub.loadGroups(
          loadMore: false, search: change == 'search' ? 'river' : '');
      gate.complete(change == 'refused'
          ? _json({}, status: 403)
          : _json({'data': _groupJson('lakes', isMember: true)}, status: 201));
      final result = await creation;
      expect(result?.id, switched ? null : 'lakes');
      expect(hub.groups.map((g) => g.id),
          [if (change == 'matching') 'lakes', 'river']);
    });
  }

  group('group directory split', () {
    test('public groups not joined are discoverable; joined and owned are not',
        () async {
      final api = _GroupsApi((_) async => _groupList([
            _groupJson('g-open'),
            _groupJson('g-joined', isMember: true),
            _groupJson('g-private', isPublic: false),
            _groupJson('g-owned', isOwner: true),
          ]));
      final hub = _hubFor(api);
      addTearDown(hub.dispose);

      await hub.loadGroups(loadMore: false);

      expect(hub.discoverableGroups.map((g) => g.id), ['g-open']);
      expect(hub.joinedGroups.map((g) => g.id), ['g-joined', 'g-owned']);
    });

    test(
        'the list request carries the session token so membership is per caller',
        () async {
      final api = _GroupsApi((_) async => _groupList(const []));
      final hub = _hubFor(api);
      addTearDown(hub.dispose);

      await hub.loadGroups(loadMore: false);

      expect(_hasAuthorization(api.requests.single), isTrue);
    });
  });

  group('joining a public group', () {
    test(
        'success moves the group to the joined list with the new count, without a reload',
        () async {
      final api = _GroupsApi((request) async {
        if (request.method == 'POST') {
          return _json({
            'success': true,
            'joined': true,
            'message': 'Joined',
            'data': _groupJson('g-open', isMember: true, memberCount: 4),
          });
        }
        return _groupList([_groupJson('g-open')]);
      });
      final hub = _hubFor(api);
      addTearDown(hub.dispose);
      await hub.loadGroups(loadMore: false);
      expect(hub.discoverableGroups.map((g) => g.id), ['g-open']);

      await hub.joinGroup('g-open');

      expect(hub.discoverableGroups, isEmpty);
      expect(hub.joinedGroups.single.id, 'g-open');
      expect(hub.joinedGroups.single.isMember, isTrue);
      expect(hub.joinedGroups.single.memberCount, 4);
      expect(api.listRequests, 1);
      final join = api.requests.last;
      expect(join.method, 'POST');
      expect(join.url.path, endsWith('/api/groups/g-open/join'));
    });

    test('a success with no group row still makes the caller a counted member',
        () async {
      final api = _GroupsApi((request) async {
        if (request.method == 'POST') {
          return _json({'success': true, 'joined': true, 'message': 'Joined'});
        }
        return _groupList([_groupJson('g-open', memberCount: 3)]);
      });
      final hub = _hubFor(api);
      addTearDown(hub.dispose);
      await hub.loadGroups(loadMore: false);

      await hub.joinGroup('g-open');

      expect(hub.discoverableGroups, isEmpty);
      expect(hub.joinedGroups.single.isMember, isTrue);
      expect(hub.joinedGroups.single.memberCount, 4);
    });

    test('a failed join leaves the group discoverable and reports the failure',
        () async {
      final api = _GroupsApi((request) async {
        if (request.method == 'POST') {
          return _json({'success': false, 'error': 'Forbidden'}, status: 403);
        }
        return _groupList([_groupJson('g-open', memberCount: 3)]);
      });
      final hub = _hubFor(api);
      addTearDown(hub.dispose);
      await hub.loadGroups(loadMore: false);

      await expectLater(hub.joinGroup('g-open'), throwsA(anything));

      expect(hub.joinedGroups, isEmpty);
      expect(hub.discoverableGroups.single.id, 'g-open');
      expect(hub.discoverableGroups.single.isMember, isFalse);
      expect(hub.discoverableGroups.single.memberCount, 3);
    });
  });

  group('account switch', () {
    test('signing in as another account shows none of the previous groups',
        () async {
      final api = _GroupsApi((_) async => _groupList([
            _groupJson('g-a-joined', isMember: true),
            _groupJson('g-a-open'),
          ]));
      final hub = _hubFor(api);
      addTearDown(hub.dispose);
      await hub.loadGroups(loadMore: false);
      expect(hub.groups, hasLength(2));

      AccountIdentity.setAccountKey(_accountB);
      AccountIdentity.notifyListenersChanged();

      expect(hub.groups, isEmpty);
      expect(hub.joinedGroups, isEmpty);
      expect(hub.discoverableGroups, isEmpty);
      expect(hub.groupsInitialized, isFalse);
      expect(hub.currentGroupSearchQuery, isEmpty);
    });

    test('a change within the same account keeps the loaded groups', () async {
      final api = _GroupsApi((_) async => _groupList([_groupJson('g-a')]));
      final hub = _hubFor(api);
      addTearDown(hub.dispose);
      await hub.loadGroups(loadMore: false);

      AccountIdentity.notifyListenersChanged();

      expect(hub.groups.map((g) => g.id), ['g-a']);
      expect(hub.groupsInitialized, isTrue);
    });

    test('a list response for the previous account is dropped after the switch',
        () async {
      final gate = Completer<void>();
      final api = _GroupsApi((_) async {
        await gate.future;
        return _groupList([_groupJson('g-a-joined', isMember: true)]);
      });
      final hub = _hubFor(api);
      addTearDown(hub.dispose);

      final pending = hub.loadGroups(loadMore: false);
      AccountIdentity.setAccountKey(_accountB);
      AccountIdentity.notifyListenersChanged();
      gate.complete();
      await pending;

      expect(hub.groups, isEmpty);
      expect(hub.groupsInitialized, isFalse);
      expect(hub.groupsLoading, isFalse);
    });
  });
}
