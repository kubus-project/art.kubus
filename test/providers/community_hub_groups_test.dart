import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/providers/community_session.dart';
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

  test('a late post response cannot clear a newer composer draft', () {
    final hub = CommunityHubProvider();
    addTearDown(hub.dispose);

    hub.setDraftCategory('post');
    final submittedRevision = hub.draftRevision;

    hub.draftBody = 'Next post';
    hub.setDraftSubject(type: 'artwork', id: 'next-artwork');

    expect(hub.resetDraftIfRevision(submittedRevision), isFalse);
    expect(hub.draftBody, 'Next post');
    expect(hub.draft.subjectId, 'next-artwork');

    expect(hub.resetDraftIfRevision(hub.draftRevision), isTrue);
    expect(hub.draftBody, isEmpty);
    expect(hub.draft.subjectId, isNull);
  });

  test('stale group membership calls report account cancellation', () async {
    for (final operation in ['join', 'leave']) {
      AccountIdentity.setAccountKey(_accountA);
      AccountIdentity.notifyListenersChanged();
      final started = Completer<void>();
      final response = Completer<http.Response>();
      final api = _GroupsApi((request) async {
        if (request.method == 'POST' &&
            request.url.path.endsWith('/$operation')) {
          if (!started.isCompleted) started.complete();
          return response.future;
        }
        return _groupList([
          _groupJson('g-open', isMember: operation == 'leave'),
        ]);
      });
      final hub = _hubFor(api);
      try {
        await hub.loadGroups(loadMore: false);
        var notifications = 0;
        hub.addListener(() => notifications++);
        final pending = hub.changeMembership(hub.groups.single);
        await started.future;

        AccountIdentity.setAccountKey(_accountB);
        AccountIdentity.notifyListenersChanged();
        final notificationsAfterReset = notifications;
        response.complete(_json({
          'data': _groupJson('g-open', isMember: operation == 'join'),
        }));

        await expectLater(
          pending,
          throwsA(isA<CommunitySessionChanged>()),
          reason: '$operation must not complete normally for the old account',
        );
        expect(hub.groups, isEmpty);
        expect(notifications, notificationsAfterReset);
      } finally {
        if (!response.isCompleted) {
          response.complete(_json({'data': _groupJson('g-open')}));
        }
        hub.dispose();
      }
    }
  });

  test('disposed hub rejects late refresh and composer mutations', () async {
    final api = _GroupsApi((_) async => _groupList([_groupJson('g-open')]));
    final hub = _hubFor(api);
    await hub.loadGroups(loadMore: false);
    final requestCountAtDispose = api.requests.length;
    final categoryAtDispose = hub.draft.category;
    hub.dispose();

    hub.setDraftCategory('after-dispose');
    hub.requestComposerOpen(presetCategory: 'after-dispose');
    hub.removeGroupPost('g-open', 'stale-post');
    await hub.loadGroups(loadMore: false, refresh: true);
    await hub.loadGroupPosts('g-open', loadMore: false, refresh: true);
    await hub.loadArtFeed(
      latitude: 46.05,
      longitude: 14.5,
      loadMore: false,
      refresh: true,
    );

    expect(api.requests, hasLength(requestCountAtDispose));
    expect(hub.draft.category, categoryAtDispose);
  });

  test('r18 2 a new private prefix moves the nineteenth public row to page two',
      () async {
    BackendApiService().setAuthTokenForTesting(null);
    final api = _GroupsApi((request) async {
      final page = int.parse(request.url.queryParameters['page']!);
      final limit = int.parse(request.url.queryParameters['limit']!);
      final signedIn = _hasAuthorization(request);
      final rows = [
        if (signedIn)
          for (final id in ['private1', 'private2'])
            _groupJson(id, isMember: true, isPublic: false),
        for (var i = 1; i <= 19; i++)
          _groupJson('public$i', isMember: signedIn && i == 19)
      ];
      return _groupList(rows.skip((page - 1) * limit).take(limit).toList());
    });
    final hub = _hubFor(api);
    addTearDown(hub.dispose);
    await hub.loadGroups(loadMore: false, search: 'river');
    expect(hub.hasMoreGroups, isFalse);
    BackendApiService().setAuthTokenForTesting(_jwt(_accountA));
    hub.showDirectory();
    await Future<void>.delayed(Duration.zero);
    expect(hub.groups.map((g) => g.id),
        ['private1', 'private2', for (var i = 1; i <= 18; i++) 'public$i']);
    expect(hub.hasMoreGroups, isTrue);
    await hub.loadGroups(loadMore: true);
    expect(hub.groups.last.id, 'public19');
    expect(hub.groups.last.isMember, isTrue);
    expect(api.listRequests, 3);
  });

  test('r18 7 posting from outside the group still requires its first read',
      () async {
    final api = _GroupsApi((request) async {
      final created = {'id': 'new', 'content': 'Mine'};
      if (request.method == 'POST') {
        return _json({'data': created}, status: 201);
      }
      if (request.url.path.endsWith('/posts')) {
        return _json({
          'data': [
            created,
            {'id': 'prior', 'content': 'Existing post'}
          ]
        });
      }
      return _groupList([_groupJson('g', isMember: true)]);
    });
    final hub = _hubFor(api);
    addTearDown(hub.dispose);
    await hub.submitGroupPost('g', content: 'Mine');
    hub.visibleGroupPosts('g');
    await Future<void>.delayed(Duration.zero);
    expect(
        api.requests
            .where((r) => r.method == 'GET' && r.url.path.endsWith('/posts')),
        hasLength(1));
    expect(hub.groupPosts('g').map((p) => p.id), ['new', 'prior']);
  });

  test(
      'r20 1 account change clears the unmounted directory and retries page one',
      () async {
    AccountIdentity.setAccountKey('');
    BackendApiService().setAuthTokenForTesting(null);
    final gate = Completer<void>();
    var failReplacement = true;
    final api = _GroupsApi((r) async {
      final page = int.parse(r.url.queryParameters['page']!);
      final limit = int.parse(r.url.queryParameters['limit']!);
      if (_hasAuthorization(r) && page == 1 && failReplacement) {
        await gate.future;
        return _json({}, status: 403);
      }
      return _groupList([
        for (var i = 0; i < limit; i++)
          _groupJson('p$page-$i', isMember: _hasAuthorization(r))
      ]);
    });
    final hub = _hubFor(api);
    addTearDown(hub.dispose);
    await hub.loadGroups(loadMore: false, search: 'tree');
    await hub.loadGroups(loadMore: true);
    final requestsBeforeSwitch = api.listRequests;
    BackendApiService().setAuthTokenForTesting(_jwt(_accountA));
    AccountIdentity.setAccountKey(_accountA);
    expect(hub.groups, isEmpty);
    final replacement = hub.loadGroups(loadMore: false, refresh: true);
    expect(hub.groupsLoading, isTrue);
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    await replacement;
    expect(api.listRequests, requestsBeforeSwitch + 1);
    expect(hub.groups, isEmpty);
    expect(hub.groupsError, isNotNull);
    failReplacement = false;
    await hub.retryGroups();
    expect(api.listRequests, requestsBeforeSwitch + 2);
    expect(hub.groups, hasLength(20));
    expect(hub.groupsError, isNull);
    await hub.loadGroups(loadMore: true);
    expect(api.requests.last.url.queryParameters['page'], '2');
  });

  test('r20 1 sign-in clears the directory and thread before one reload',
      () async {
    AccountIdentity.setAccountKey('');
    BackendApiService().setAuthTokenForTesting(null);
    final gate = Completer<void>();
    final reads = <String>[];
    var holdReplacement = false;
    final api = _GroupsApi((request) async {
      final path = request.url.path;
      reads.add(path);
      if (holdReplacement &&
          (path.endsWith('/comments') || path.endsWith('/groups'))) {
        await gate.future;
      }
      if (path.endsWith('/comments')) {
        return _json({
          'data': [
            {'id': 'one', 'content': 'Public'}
          ]
        });
      }
      if (path.endsWith('/state')) {
        return _json({
          'data': {
            'comments': [
              {'id': 'one', 'isLiked': true}
            ]
          }
        });
      }
      return _groupList(
          [_groupJson('g', isMember: _hasAuthorization(request))]);
    });
    final hub = _hubFor(api);
    final comments = CommunityCommentsProvider();
    addTearDown(hub.dispose);
    addTearDown(comments.dispose);
    await hub.loadGroups(loadMore: false, search: 'river');
    await comments.loadComments('post');
    hub.setDraftCategory('review');
    BackendApiService().setAuthTokenForTesting(_jwt(_accountA));
    AccountIdentity.setAccountKey(_accountA);
    expect(hub.groups, isEmpty);
    expect(hub.draft.category, 'review',
        reason: 'a guest who signs in keeps the post they were writing');
    expect(comments.commentsForPost('post'), isEmpty);
    holdReplacement = true;
    final groups = hub.loadGroups(loadMore: false, refresh: true);
    final thread = comments.loadComments('post');
    await Future<void>.delayed(Duration.zero);
    expect(hub.groups, isEmpty);
    expect(comments.commentsForPost('post'), isEmpty);
    expect(reads.where((s) => s.endsWith('/groups')), hasLength(2));
    expect(reads.where((s) => s.endsWith('/comments')), hasLength(2));
    gate.complete();
    await Future.wait([groups, thread]);
    expect(hub.groups.single.isMember, isTrue);
    expect(hub.draft.category, 'review');
    expect(comments.commentsForPost('post').single.isLiked, isTrue);
    expect(reads.where((s) => s.endsWith('/state')), hasLength(1));
    expect(hub.currentGroupSearchQuery, isEmpty);
    AccountIdentity.setAccountKey(_accountB);
    AccountIdentity.notifyListenersChanged();
    expect(comments.commentsForPost('post'), isEmpty);
  });

  test('r20 1 restored account reloads only the first directory page',
      () async {
    AccountIdentity.setAccountKey('');
    BackendApiService().setAuthTokenForTesting(null);
    final api = _GroupsApi((request) async {
      final page = int.parse(request.url.queryParameters['page']!);
      final limit = int.parse(request.url.queryParameters['limit']!);
      final member = _hasAuthorization(request);
      return _groupList([
        if (member) _groupJson('own', isOwner: true, isPublic: false),
        for (var i = 0; i < 120; i++) _groupJson('g$i', isMember: member),
      ].skip((page - 1) * limit).take(limit).toList());
    });
    final hub = _hubFor(api);
    addTearDown(hub.dispose);
    for (var i = 0; i < 6; i++) {
      await hub.loadGroups(loadMore: i != 0);
    }
    expect(hub.groups, hasLength(120));
    BackendApiService().setAuthTokenForTesting(_jwt(_accountA));
    AccountIdentity.setAccountKey(_accountA);
    expect(hub.groups, isEmpty);
    hub.showDirectory();
    await Future<void>.delayed(Duration.zero);
    expect(hub.groups, hasLength(20));
    expect(hub.joinedGroups.map((row) => row.id), contains('own'));
    expect(hub.groups.any((row) => row.id == 'g118'), isFalse);
    expect(api.requests.last.url.queryParameters['page'], '1');
    await hub.loadGroups(loadMore: true);
    expect(api.requests.last.url.queryParameters['page'], '2');
  });

  test('a guest GET already dispatched gets one background membership lookup',
      () async {
    BackendApiService().setAuthTokenForTesting(null);
    final started = Completer<void>();
    final gate = Completer<void>();
    final api = _GroupsApi((request) async {
      if (!started.isCompleted) {
        started.complete();
        await gate.future;
      }
      return _groupList(
          [_groupJson('river', isMember: _hasAuthorization(request))]);
    });
    final hub = _hubFor(api);
    addTearDown(hub.dispose);
    final first = hub.loadGroups(loadMore: false);
    await started.future;
    BackendApiService().setAuthTokenForTesting(_jwt(_accountA));
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    await first;
    hub.showDirectory();
    await Future<void>.delayed(Duration.zero);
    expect(api.requests.map(_hasAuthorization), [false, true]);
    expect(hub.groups.single.isMember, isTrue);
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

  test('confirmed group returns before the directory refresh', () async {
    final refresh = Completer<http.Response>();
    final started = Completer<void>();
    var reads = 0;
    final api = _GroupsApi((request) async {
      if (request.method == 'POST') {
        return _json({'data': _groupJson('lake')}, status: 201);
      }
      if (++reads == 1) return _groupList([]);
      started.complete();
      return refresh.future;
    });
    final hub = _hubFor(api);
    addTearDown(hub.dispose);
    await hub.loadGroups(loadMore: false, search: 'lake');
    String? id;
    final sent = hub.createGroup(name: 'lake').then((group) => id = group?.id);
    await started.future;
    await Future<void>.delayed(Duration.zero);
    final atConfirmation = id;
    refresh.complete(_groupList([_groupJson('lake')]));
    await sent;
    await Future<void>.delayed(Duration.zero);
    expect(atConfirmation, 'lake');
    expect(hub.groups.single.id, 'lake');
  });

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
    await Future<void>.delayed(Duration.zero);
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

      await hub.changeMembership(hub.groups.single);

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

      await hub.changeMembership(hub.groups.single);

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

      await expectLater(
        hub.changeMembership(hub.groups.single),
        throwsA(anything),
      );

      expect(hub.joinedGroups, isEmpty);
      expect(hub.discoverableGroups.single.id, 'g-open');
      expect(hub.discoverableGroups.single.isMember, isFalse);
      expect(hub.discoverableGroups.single.memberCount, 3);
    });
  });

  test('membership keeps its captured group when the directory refreshes',
      () async {
    final leaveResponse = Completer<http.Response>();
    final leaveStarted = Completer<void>();
    var listCalls = 0;
    var leaveCalls = 0;
    final api = _GroupsApi((request) async {
      if (request.method == 'POST' && request.url.path.endsWith('/leave')) {
        leaveCalls += 1;
        leaveStarted.complete();
        return leaveResponse.future;
      }
      if (request.method == 'GET' && request.url.path.endsWith('/api/groups')) {
        listCalls += 1;
        return _groupList([
          _groupJson(
            listCalls == 1 ? 'g-open' : 'g-other',
            isMember: listCalls == 1,
          ),
        ]);
      }
      return _groupList(const []);
    });
    final hub = _hubFor(api);
    addTearDown(hub.dispose);
    await hub.loadGroups(loadMore: false);

    final leaving = hub.changeMembership(hub.groups.single);
    await leaveStarted.future;
    await hub.loadGroups(refresh: true, loadMore: false, search: 'other');
    leaveResponse.complete(_json({'data': _groupJson('g-open')}));
    await leaving;

    final leaveRequest = api.requests.singleWhere(
      (request) => request.url.path.endsWith('/g-open/leave'),
    );
    expect(leaveCalls, 1);
    expect(leaveRequest.method, 'POST');
    expect(hub.groups.map((g) => g.id), ['g-other']);
  });

  for (final joining in [true, false]) {
    test(
        'a directory read sent before '
        '${joining ? 'joining' : 'leaving'} does not undo it', () async {
      final stale = Completer<http.Response>();
      var reads = 0;
      final api = _GroupsApi((request) async {
        if (request.method == 'POST') {
          return _json({'data': _groupJson('g-open', isMember: joining)});
        }
        reads++;
        if (reads == 2) return stale.future;
        return _groupList([
          _groupJson('g-open', isMember: reads == 1 ? !joining : joining),
        ]);
      });
      final hub = _hubFor(api);
      addTearDown(hub.dispose);
      await hub.loadGroups(loadMore: false);
      final early = hub.loadGroups(refresh: true, loadMore: false);

      await hub.changeMembership(hub.groups.single);
      stale.complete(_groupList([_groupJson('g-open', isMember: !joining)]));
      await early;
      await pumpEventQueue();

      expect(reads, 3);
      expect(hub.groups.single.isMember, joining);
    });
  }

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
      final started = Completer<void>();
      final gate = Completer<void>();
      final api = _GroupsApi((_) async {
        started.complete();
        await gate.future;
        return _groupList([_groupJson('g-a-joined', isMember: true)]);
      });
      final hub = _hubFor(api);
      addTearDown(hub.dispose);

      final pending = hub.loadGroups(loadMore: false);
      await started.future;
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
