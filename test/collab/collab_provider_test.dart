import 'dart:async';

import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

class _FakeCollabApi implements CollabApi {
  @override
  String? getAuthToken() => 'token';

  List<CollabInvite> inbox = <CollabInvite>[];
  Object? listFailure;
  int listCalls = 0;
  Completer<List<CollabInvite>>? listCompleter;
  final List<Completer<List<CollabInvite>>> listQueue =
      <Completer<List<CollabInvite>>>[];
  Completer<void>? acceptCompleter;
  Completer<void>? declineCompleter;

  @override
  Future<List<CollabInvite>> listMyCollabInvites() async {
    listCalls += 1;
    if (listQueue.isNotEmpty) return listQueue.removeAt(0).future;
    final completer = listCompleter;
    if (completer != null) return completer.future;
    final failure = listFailure;
    if (failure != null) throw failure;
    return List<CollabInvite>.from(inbox);
  }

  @override
  Future<void> acceptInvite(String inviteId) {
    final completer = acceptCompleter;
    if (completer == null) {
      inbox = inbox.where((i) => i.id != inviteId).toList(growable: false);
      return Future.value();
    }
    return completer.future.then((_) {
      inbox = inbox.where((i) => i.id != inviteId).toList(growable: false);
    });
  }

  @override
  Future<void> declineInvite(String inviteId) {
    final completer = declineCompleter;
    if (completer == null) {
      inbox = inbox.where((i) => i.id != inviteId).toList(growable: false);
      return Future.value();
    }
    return completer.future.then((_) {
      inbox = inbox.where((i) => i.id != inviteId).toList(growable: false);
    });
  }

  @override
  Future<CollabInvite?> inviteCollaborator(
    String entityType,
    String entityId,
    String invitedIdentifier,
    String role,
  ) {
    throw UnimplementedError();
  }

  Object? collaboratorsFailure;
  Completer<List<CollabMember>>? collaboratorsCompleter;

  @override
  Future<List<CollabMember>> listCollaborators(
      String entityType, String entityId) async {
    final failure = collaboratorsFailure;
    if (failure != null) throw failure;
    final completer = collaboratorsCompleter;
    if (completer != null) return completer.future;
    throw UnimplementedError();
  }

  @override
  Future<void> updateCollaboratorRole(
    String entityType,
    String entityId,
    String memberUserId,
    String role,
  ) {
    throw UnimplementedError();
  }

  @override
  Future<void> removeCollaborator(
      String entityType, String entityId, String memberUserId) {
    throw UnimplementedError();
  }
}

const _inviteToA = CollabInvite(
  id: 'private-to-a',
  entityType: 'artworks',
  entityId: 'artwork-a',
  invitedUserId: 'account-a',
  invitedByUserId: 'owner-a',
  role: 'viewer',
  status: 'pending',
);

const _extraInvite = CollabInvite(
  id: 'stale-extra',
  entityType: 'artworks',
  entityId: 'stale-artwork',
  invitedUserId: 'account-a',
  invitedByUserId: 'owner-a',
  role: 'viewer',
  status: 'pending',
);

void main() {
  test('a late invite inbox response is discarded after account change',
      () async {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.setAccountKey('account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final api = _FakeCollabApi()
      ..listCompleter = Completer<List<CollabInvite>>();
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    final refresh = provider.refreshInvites(showLoadingIndicator: false);
    AccountIdentity.setAccountKey('account-b');
    api.listCompleter!.complete(const <CollabInvite>[_inviteToA]);
    await refresh;

    expect(provider.invitesInbox, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('collab_known_invite_ids_v1'), isNull);
  });

  for (final accept in <bool>[true, false]) {
    test(
        '${accept ? 'accept' : 'decline'} keeps loading for a newer visible read',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      AccountIdentity.resetForTesting();
      AccountIdentity.setAccountKey('account-a');
      addTearDown(AccountIdentity.resetForTesting);
      final olderActionRead = Completer<List<CollabInvite>>();
      final visibleReadAnswer = Completer<List<CollabInvite>>();
      final api = _FakeCollabApi()
        ..acceptCompleter = accept ? Completer<void>() : null
        ..declineCompleter = accept ? null : Completer<void>()
        ..listQueue.addAll(<Completer<List<CollabInvite>>>[
          olderActionRead,
          visibleReadAnswer,
        ]);
      final provider = CollabProvider(api: api);
      addTearDown(provider.dispose);

      final action = accept
          ? provider.acceptInvite(_inviteToA.id)
          : provider.declineInvite(_inviteToA.id);
      if (accept) {
        api.acceptCompleter!.complete();
      } else {
        api.declineCompleter!.complete();
      }
      for (var index = 0; index < 5 && api.listCalls == 0; index++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(api.listCalls, 1);
      final visibleRead = provider.refreshInvites(
        showLoadingIndicator: true,
        notifyOnNew: false,
      );
      expect(api.listCalls, 2);

      olderActionRead.complete(const <CollabInvite>[]);
      await action;
      expect(provider.isLoading, isTrue);

      visibleReadAnswer.complete(const <CollabInvite>[]);
      await visibleRead;
      expect(provider.isLoading, isFalse);
      expect(provider.invitesInbox, isEmpty);
    });
  }

  for (final silentFinishesFirst in <bool>[false, true]) {
    for (final silentFails in <bool>[false, true]) {
      test(
          'silent invite ${silentFails ? 'failure' : 'empty read'} preserves visible loading ownership; '
          'silent first=$silentFinishesFirst', () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        AccountIdentity.resetForTesting();
        AccountIdentity.setAccountKey('account-a');
        addTearDown(AccountIdentity.resetForTesting);
        final visible = Completer<List<CollabInvite>>();
        final silent = Completer<List<CollabInvite>>();
        final api = _FakeCollabApi()
          ..listQueue.addAll(<Completer<List<CollabInvite>>>[
            visible,
            silent,
          ]);
        final provider = CollabProvider(api: api);
        addTearDown(provider.dispose);

        final visibleRead = provider.refreshInvites(
          showLoadingIndicator: true,
          notifyOnNew: false,
        );
        final silentRead = provider.refreshInvites(
          showLoadingIndicator: false,
          notifyOnNew: false,
        );
        if (silentFinishesFirst) {
          if (silentFails) {
            silent.completeError(StateError('silent read failed'));
          } else {
            silent.complete(const <CollabInvite>[]);
          }
          await silentRead;
          visible.complete(const <CollabInvite>[_inviteToA]);
          await visibleRead;
        } else {
          visible.complete(const <CollabInvite>[_inviteToA]);
          await visibleRead;
          if (silentFails) {
            silent.completeError(StateError('silent read failed'));
          } else {
            silent.complete(const <CollabInvite>[]);
          }
          await silentRead;
        }

        expect(provider.isLoading, isFalse);
        expect(provider.invitesInbox, isEmpty);
        expect(provider.invitesError != null, silentFails);
      });
    }
  }

  test('A to B to A cannot replace the fresh accepted invite inbox', () async {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final oldA = Completer<List<CollabInvite>>();
    final freshA = Completer<List<CollabInvite>>();
    final api = _FakeCollabApi()
      ..listQueue.addAll(<Completer<List<CollabInvite>>>[oldA, freshA]);
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    final staleRead = provider.refreshInvites(showLoadingIndicator: true);
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    AccountIdentity.setAccountKey('account-a');
    AccountIdentity.notifyListenersChanged();
    final currentRead = provider.refreshInvites(showLoadingIndicator: true);
    freshA.complete(const <CollabInvite>[]);
    await currentRead;
    oldA.complete(const <CollabInvite>[_inviteToA]);
    await staleRead;

    expect(provider.invitesInbox, isEmpty);
    expect(provider.error, isNull);
    expect(provider.isLoading, isFalse);
    for (var index = 0; index < 8; index++) {
      await Future<void>.delayed(Duration.zero);
    }
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('collab_known_invite_ids_v1'),
        isNot(contains('private-to-a')));
  });

  test('an old inbox poll cannot restore an accepted invitation', () async {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final oldPoll = Completer<List<CollabInvite>>();
    final api = _FakeCollabApi()..inbox = const <CollabInvite>[_inviteToA];
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);
    await provider.initialize(refresh: true);

    api.listQueue.add(oldPoll);
    final staleRead = provider.refreshInvites(showLoadingIndicator: false);
    api.acceptCompleter = Completer<void>();
    final accepted = provider.acceptInvite(_inviteToA.id);
    api.acceptCompleter!.complete();
    await accepted;
    expect(provider.invitesInbox, isEmpty);

    oldPoll.complete(const <CollabInvite>[_inviteToA]);
    await staleRead;
    expect(provider.invitesInbox, isEmpty);
  });

  test('a failed accept restores one row after invalidating an older poll',
      () async {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final oldPoll = Completer<List<CollabInvite>>();
    final api = _FakeCollabApi()..inbox = const <CollabInvite>[_inviteToA];
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);
    await provider.initialize(refresh: true);

    api.listQueue.add(oldPoll);
    final staleRead = provider.refreshInvites(showLoadingIndicator: false);
    api.acceptCompleter = Completer<void>();
    final action = provider.acceptInvite(_inviteToA.id);
    final actionFailure = expectLater(action, throwsA(anything));
    api.acceptCompleter!.completeError(StateError('accept failed'));
    await actionFailure;
    expect(provider.invitesInbox.where((invite) => invite.id == _inviteToA.id),
        hasLength(1));

    oldPoll.complete(const <CollabInvite>[_inviteToA, _extraInvite]);
    await staleRead;
    expect(provider.invitesInbox.where((invite) => invite.id == _inviteToA.id),
        hasLength(1));
    expect(provider.invitesInbox, isNot(contains(_extraInvite)));
  });

  for (final accept in <bool>[true, false]) {
    test(
        'successful ${accept ? 'accept' : 'decline'} removes a row returned by a poll before a failed refresh',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      AccountIdentity.resetForTesting();
      AccountIdentity.setAccountKey('account-a');
      addTearDown(AccountIdentity.resetForTesting);
      final oldPoll = Completer<List<CollabInvite>>();
      final api = _FakeCollabApi()
        ..inbox = const <CollabInvite>[_inviteToA]
        ..acceptCompleter = accept ? Completer<void>() : null
        ..declineCompleter = accept ? null : Completer<void>();
      final provider = CollabProvider(api: api);
      addTearDown(provider.dispose);
      await provider.initialize(refresh: true);

      api.listQueue.add(oldPoll);
      final action = accept
          ? provider.acceptInvite(_inviteToA.id)
          : provider.declineInvite(_inviteToA.id);
      final staleRead = provider.refreshInvites(
        showLoadingIndicator: false,
        notifyOnNew: false,
      );
      oldPoll.complete(const <CollabInvite>[_inviteToA, _extraInvite]);
      await staleRead;
      expect(provider.invitesInbox, contains(_extraInvite));

      api.listFailure = StateError('follow-up read failed');
      if (accept) {
        api.acceptCompleter!.complete();
      } else {
        api.declineCompleter!.complete();
      }
      await action;

      expect(provider.invitesInbox, isNot(contains(_inviteToA)));
      expect(provider.invitesInbox, contains(_extraInvite));
      expect(provider.invitesError, isNotNull);
    });
  }

  test('a decline that fails after an account change restores nothing',
      () async {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.setAccountKey('account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final api = _FakeCollabApi()
      ..inbox = const <CollabInvite>[_inviteToA]
      ..declineCompleter = Completer<void>();
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);
    await provider.initialize(refresh: true);

    final decline = provider.declineInvite(_inviteToA.id);
    final settled = expectLater(decline, completes);
    AccountIdentity.setAccountKey('account-b');
    api.declineCompleter!.completeError(StateError('refused'));
    await settled;

    expect(provider.invitesInbox, isEmpty);
    expect(provider.error, isNull);
  });

  test('late collaborator reads do not populate another account cache',
      () async {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.setAccountKey('account-a');
    addTearDown(() => AccountIdentity.setAccountKey(''));
    final members = Completer<List<CollabMember>>();
    final api = _FakeCollabApi()..collaboratorsCompleter = members;
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    final read = provider.loadCollaborators(
      'events',
      'event-1',
      showLoadingIndicator: false,
    );
    AccountIdentity.setAccountKey('account-b');
    members.complete(const <CollabMember>[
      CollabMember(userId: 'account-a-member', role: 'viewer'),
    ]);
    await read;

    expect(provider.collaboratorsFor('events', 'event-1'), isEmpty);
  });

  test('CollabProvider keeps the typed invite load failure, then clears it',
      () async {
    SharedPreferences.setMockInitialValues({});
    const unauthorized = BackendApiRequestException(
      statusCode: 401,
      path: '/api/collab/invites',
      body: 'jwt expired',
    );
    final api = _FakeCollabApi()..listFailure = unauthorized;
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    await provider.initialize(refresh: true);
    // The caught object survives (status intact) for classification.
    expect(provider.invitesError, same(unauthorized));

    api.listFailure = const BackendApiRequestException(
      statusCode: 503,
      path: '/api/collab/invites',
    );
    await provider.refreshInvites();
    expect(
      provider.invitesError,
      isA<BackendApiRequestException>()
          .having((error) => error.statusCode, 'statusCode', 503),
    );

    api.listFailure = null;
    await provider.refreshInvites();
    expect(provider.invitesError, isNull);
    expect(provider.error, isNull);
  });

  test('CollabProvider acceptInvite removes invite before API completes',
      () async {
    SharedPreferences.setMockInitialValues({});

    const invite = CollabInvite(
      id: 'invite_1',
      entityType: 'exhibitions',
      entityId: '11111111-1111-4111-8111-111111111111',
      invitedUserId: 'user_1',
      invitedByUserId: 'user_2',
      role: 'viewer',
      status: 'pending',
    );

    final api = _FakeCollabApi()
      ..inbox = <CollabInvite>[invite]
      ..acceptCompleter = Completer<void>();

    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    await provider.initialize(refresh: true);
    expect(provider.pendingInviteCount, 1);

    final future = provider.acceptInvite(invite.id);
    expect(provider.pendingInviteCount, 0);
    expect(provider.isLoading, true);

    api.acceptCompleter!.complete();
    await future;

    expect(provider.pendingInviteCount, 0);
    expect(provider.isLoading, false);
  });

  test('CollabProvider restores an optimistic invite after a typed failure',
      () async {
    SharedPreferences.setMockInitialValues({});

    const invite = CollabInvite(
      id: 'invite_failed',
      entityType: 'artworks',
      entityId: '33333333-3333-4333-8333-333333333333',
      invitedUserId: 'user_1',
      invitedByUserId: 'user_2',
      role: 'editor',
      status: 'pending',
    );
    const requestError = BackendApiRequestException(
      statusCode: 503,
      path: '/api/collab/invites/invite_failed/accept',
      body: 'temporarily unavailable',
    );
    final api = _FakeCollabApi()
      ..inbox = <CollabInvite>[invite]
      ..acceptCompleter = Completer<void>();
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    await provider.initialize(refresh: true);
    final future = provider.acceptInvite(invite.id);
    final expectation = expectLater(
      future,
      throwsA(
        isA<BackendApiRequestException>()
            .having((error) => error.statusCode, 'statusCode', 503),
      ),
    );
    expect(provider.pendingInviteCount, 0);

    api.acceptCompleter!.completeError(requestError);
    await expectation;

    expect(provider.pendingInviteCount, 1);
    expect(provider.invitesInbox.single.id, invite.id);
    expect(provider.error, contains('temporarily unavailable'));
    expect(provider.isLoading, false);
  });

  test('CollabProvider declineInvite removes invite before API completes',
      () async {
    SharedPreferences.setMockInitialValues({});

    const invite = CollabInvite(
      id: 'invite_2',
      entityType: 'events',
      entityId: '22222222-2222-4222-8222-222222222222',
      invitedUserId: 'user_1',
      invitedByUserId: 'user_2',
      role: 'editor',
      status: 'pending',
    );

    final api = _FakeCollabApi()
      ..inbox = <CollabInvite>[invite]
      ..declineCompleter = Completer<void>();

    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    await provider.initialize(refresh: true);
    expect(provider.pendingInviteCount, 1);

    final future = provider.declineInvite(invite.id);
    expect(provider.pendingInviteCount, 0);
    expect(provider.isLoading, true);

    api.declineCompleter!.complete();
    await future;

    expect(provider.pendingInviteCount, 0);
    expect(provider.isLoading, false);
  });

  test('a background collaborator refresh keeps its failure and throws nothing',
      () async {
    SharedPreferences.setMockInitialValues({});
    final api = _FakeCollabApi()
      ..collaboratorsFailure = const BackendApiRequestException(
        statusCode: 503,
        path: '/api/collab/artwork/a1/members',
      );
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    // Unlike loadCollaborators, this is safe to fire without awaiting.
    await provider.refreshCollaboratorsInBackground('artwork', 'a1');

    expect(provider.error, isNotNull);
    expect(provider.isLoading, isFalse);
  });

  group('the invite inbox follows the signed-in account, not a wallet', () {
    const invite = CollabInvite(
      id: 'invite_1',
      entityType: 'exhibitions',
      entityId: '11111111-1111-4111-8111-111111111111',
      invitedUserId: 'e10d1421-019f-481a-8065-637f1fad53ed',
      invitedByUserId: 'user_2',
      role: 'viewer',
      status: 'pending',
    );

    // Signed in is a live session behind the held profile.
    setUp(() => AccountSessionFixture.start(
        accountId: 'e10d1421-019f-481a-8065-637f1fad53ed'));
    tearDown(AccountSessionFixture.end);

    UserProfile profile({String wallet = '', String id = 'profile-1'}) =>
        UserProfile(
          id: id,
          userId: 'e10d1421-019f-481a-8065-637f1fad53ed',
          walletAddress: wallet,
          username: 'artist',
          displayName: 'Artist',
          bio: '',
          avatar: '',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );

    Future<CollabProvider> bind(_FakeCollabApi api, ProfileProvider p) async {
      final provider = CollabProvider(api: api);
      addTearDown(provider.dispose);
      provider.bindProfileProvider(p);
      // initialize() runs unawaited from the bind; let it finish.
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      return provider;
    }

    test('a walletless signed-in artist loads their invites', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _FakeCollabApi()..inbox = <CollabInvite>[invite];

      final provider =
          await bind(api, ProfileProvider()..setCurrentUser(profile()));

      expect(provider.pendingInviteCount, 1);
    });

    test('a wallet artist still loads their invites', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _FakeCollabApi()..inbox = <CollabInvite>[invite];

      final provider = await bind(
        api,
        ProfileProvider()
          ..setCurrentUser(
            profile(wallet: 'ArtistWallet111111111111111111111111111111111'),
          ),
      );

      expect(provider.pendingInviteCount, 1);
    });

    test('a walletless profile row id is not an account identity', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _FakeCollabApi()..inbox = <CollabInvite>[invite];
      final row = UserProfile(
        id: 'e10d1421-019f-481a-8065-637f1fad53ed',
        walletAddress: '',
        username: 'artist',
        displayName: 'Artist',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

      final provider = await bind(api, ProfileProvider()..setCurrentUser(row));

      expect(provider.pendingInviteCount, 0);
    });

    test('a guest has no inbox', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _FakeCollabApi()..inbox = <CollabInvite>[invite];

      final provider = await bind(api, ProfileProvider());

      expect(provider.pendingInviteCount, 0);
    });

    test('a locally invented profile id is not an identity', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _FakeCollabApi()..inbox = <CollabInvite>[invite];
      final placeholder = UserProfile(
        id: 'profile_e10d1421',
        walletAddress: '',
        username: 'artist',
        displayName: 'Artist',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

      final provider =
          await bind(api, ProfileProvider()..setCurrentUser(placeholder));

      expect(provider.pendingInviteCount, 0);
    });
  });
}
