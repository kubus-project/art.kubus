import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/collaboration_panel.dart';
import 'package:art_kubus/widgets/draft_collaboration_invite_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../support/account_session_fixture.dart';

class _MutableProfile extends ProfileProvider {
  _MutableProfile(this._user);

  UserProfile? _user;

  @override
  bool get isSignedIn => _user != null;

  @override
  UserProfile? get currentUser => _user;

  void setUser(UserProfile? user) {
    _user = user;
    notifyListeners();
  }
}

class _DeferredCollab extends CollabProvider {
  _DeferredCollab(this.responses);

  final List<Completer<List<CollabMember>>> responses;
  final List<(String, String)> reads = <(String, String)>[];
  final Map<String, List<CollabMember>> _members =
      <String, List<CollabMember>>{};
  int _nextResponse = 0;

  @override
  Future<List<CollabMember>> loadCollaborators(
    String entityType,
    String entityId, {
    bool refresh = true,
    bool showLoadingIndicator = true,
  }) {
    reads.add((entityType, entityId));
    return responses[_nextResponse++].future.then((members) {
      _members['$entityType:$entityId'] = members;
      return members;
    });
  }

  @override
  List<CollabMember> collaboratorsFor(String entityType, String entityId) =>
      _members['$entityType:$entityId'] ?? const <CollabMember>[];
}

class _InvitingCollab extends CollabProvider {
  final List<String> invited = <String>[];

  @override
  Future<List<CollabMember>> loadCollaborators(
    String entityType,
    String entityId, {
    bool refresh = true,
    bool showLoadingIndicator = true,
  }) async =>
      const <CollabMember>[];

  @override
  Future<CollabInvite?> inviteCollaborator({
    required String entityType,
    required String entityId,
    required String invitedIdentifier,
    required String role,
  }) async {
    invited.add(invitedIdentifier);
    return null;
  }
}

UserProfile _profile(String accountId) => UserProfile(
      id: accountId,
      userId: accountId,
      walletAddress: 'wallet-$accountId',
      username: accountId,
      displayName: accountId,
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

CollabMember _member(String id, String label) => CollabMember(
      userId: id,
      role: 'viewer',
      user: UserSummaryDto(id: id, username: label, displayName: label),
    );

class _Answer extends CollabProvider {
  _Answer(this.members, {this.kept = const <CollabMember>[], Object? error})
      : _failure = error;

  /// Null: the read fails.
  final List<CollabMember>? members;

  /// What an earlier read left behind.
  final List<CollabMember> kept;

  final Object? _failure;

  @override
  String? get error => _failure?.toString();

  @override
  Future<List<CollabMember>> loadCollaborators(
    String entityType,
    String entityId, {
    bool refresh = true,
    bool showLoadingIndicator = true,
  }) async {
    final failure = _failure;
    if (failure != null) throw failure;
    return members ?? (throw StateError('read failed'));
  }

  @override
  List<CollabMember> collaboratorsFor(String entityType, String entityId) =>
      members ?? kept;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final api = BackendApiService();
  final l10n = lookupAppLocalizations(const Locale('en'));

  setUp(() {
    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'account-a'));
  });

  tearDown(() {
    api.setAuthTokenForTesting(null);
  });

  for (final (words, members, role, embedded, shown, refusedStatus) in [
    (
      'a visitor, nobody listed',
      const <CollabMember>[],
      null,
      false,
      false,
      null
    ),
    ('a visitor, the read failed', null, null, false, true, null),
    ('a visitor, one listed', [_member('m', 'Ana')], null, false, true, null),
    (
      'the owner, nobody listed',
      const <CollabMember>[],
      'owner',
      false,
      true,
      null
    ),
    ('the owner, the read failed', null, 'owner', false, true, null),
    ('inside a section', const <CollabMember>[], null, true, false, null),
    for (final status in [401, 403, 404])
      ('a visitor was refused with $status', null, null, false, false, status),
  ]) {
    testWidgets('the panel ${shown ? 'speaks' : 'is quiet'}: $words',
        (tester) async {
      final collab = _Answer(
        members,
        error: refusedStatus == null
            ? null
            : BackendApiRequestException(
                statusCode: refusedStatus,
                path: '/api/collab/collections/collection-a/members',
                body: '{}'),
      );
      final profile = _MutableProfile(_profile('account-a'));
      addTearDown(() {
        profile.dispose();
        collab.dispose();
      });
      await tester.pumpWidget(MultiProvider(
        providers: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: CollaborationPanel(
                entityType: 'events',
                entityId: 'event-a',
                myRole: role,
                embedded: embedded,
              ),
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
      final texts = find.descendant(
          of: find.byType(CollaborationPanel), matching: find.byType(Text));
      expect(texts, shown ? findsWidgets : findsNothing);
      expect(tester.getSize(find.byType(CollaborationPanel)).height,
          shown ? greaterThan(0) : 0);
      final failedRead = members == null && refusedStatus == null;
      expect(find.text(l10n.stateReadFailedTitle),
          failedRead ? findsOneWidget : findsNothing);
      expect(find.text(l10n.commonRetry),
          failedRead ? findsOneWidget : findsNothing);
    });
  }

  testWidgets(
      'a successful empty visitor read removes the section heading and refresh',
      (tester) async {
    final collab = _Answer(const <CollabMember>[]);
    final profile = _MutableProfile(_profile('account-a'));
    var hidden = false;
    addTearDown(() {
      profile.dispose();
      collab.dispose();
    });
    await tester.pumpWidget(MultiProvider(
      providers: <SingleChildWidget>[
        ChangeNotifierProvider<CollabProvider>.value(value: collab),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!hidden) const Text('Collaborators'),
                CollaborationPanel(
                  entityType: 'artworks',
                  entityId: 'artwork-empty',
                  embedded: true,
                  onSuccessfulEmpty: () => setState(() => hidden = true),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('Collaborators'), findsNothing);
    expect(find.byTooltip(l10n.commonRefresh), findsNothing);
    expect(find.text(l10n.collabPanelNoCollaborators), findsNothing);
  });

  testWidgets('someone known to manage may retry after a failed read',
      (tester) async {
    final collab = _Answer(null, kept: [
      const CollabMember(
        userId: 'account-a',
        role: 'admin',
        user: UserSummaryDto(
          id: 'account-a',
          username: 'account-a',
          displayName: 'account-a',
          walletAddress: 'wallet-account-a',
        ),
      ),
    ]);
    final profile = _MutableProfile(_profile('account-a'));
    addTearDown(() {
      profile.dispose();
      collab.dispose();
    });
    await tester.pumpWidget(MultiProvider(
      providers: <SingleChildWidget>[
        ChangeNotifierProvider<CollabProvider>.value(value: collab),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: CollaborationPanel(
                entityType: 'collections', entityId: 'collection-a'),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
  });

  testWidgets(
      'late collaborator answers are dropped after the record and account change',
      (tester) async {
    final oldRecord = Completer<List<CollabMember>>();
    final oldAccount = Completer<List<CollabMember>>();
    final newAccount = Completer<List<CollabMember>>();
    final collab = _DeferredCollab(<Completer<List<CollabMember>>>[
      oldRecord,
      oldAccount,
      newAccount,
    ]);
    final profile = _MutableProfile(_profile('account-a'));
    final entityId = ValueNotifier<String>('event-a');
    addTearDown(() {
      entityId.dispose();
      profile.dispose();
      collab.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ValueListenableBuilder<String>(
              valueListenable: entityId,
              builder: (context, id, _) => SingleChildScrollView(
                child: CollaborationPanel(
                  entityType: 'events',
                  entityId: id,
                  myRole: 'viewer',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(collab.reads, hasLength(1));

    entityId.value = 'event-b';
    await tester.pump();
    await tester.pump();
    expect(collab.reads, hasLength(2));
    expect(collab.reads[1].$2, 'event-b');

    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'account-b'));
    profile.setUser(_profile('account-b'));
    await tester.pump();
    await tester.pump();
    expect(collab.reads, hasLength(3));
    expect(collab.reads[2].$2, 'event-b');

    oldRecord
        .complete(<CollabMember>[_member('old-record', 'Old record member')]);
    await tester.pump();
    expect(find.text('Old record member'), findsNothing);
    expect(find.text(l10n.collabPanelNoCollaborators), findsNothing);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);

    oldAccount.completeError(StateError('old account read failed'));
    await tester.pump();
    expect(find.text('Old record member'), findsNothing);
    expect(find.text(l10n.collabPanelNoCollaborators), findsNothing);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);

    newAccount.complete(<CollabMember>[
      _member('new-account', 'New account member'),
    ]);
    await tester.pump();
    await tester.pump();
    expect(find.text('New account member'), findsOneWidget);
    expect(find.text('Old record member'), findsNothing);
    expect(find.text(l10n.collabPanelNoCollaborators), findsNothing);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);
  });

  testWidgets('an invitation says "sent" only to a username', (tester) async {
    api.setHttpClient(MockClient((_) async => http.Response('[]', 200)));
    addTearDown(() => api.setHttpClient(http.Client()));
    final collab = _InvitingCollab();
    final profile = _MutableProfile(_profile('account-a'));
    addTearDown(() {
      profile.dispose();
      collab.dispose();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: CollaborationPanel(
                entityType: 'events',
                entityId: 'event-a',
                myRole: 'owner',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> invite(String who) async {
      await tester.enterText(find.byType(TextField).first, who);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.text(l10n.commonSend));
      await tester.tap(find.text(l10n.commonSend));
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await invite('someone@example.org');
    expect(find.text(l10n.collabInviteByAddressSent(1)), findsOneWidget);
    expect(find.text(l10n.collabPanelInviteSent), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    for (var frame = 0; frame < 3; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(l10n.collabInviteByAddressSent(1)), findsNothing);

    await invite('@someone');
    expect(find.text(l10n.collabPanelInviteSent), findsOneWidget);
    expect(collab.invited, <String>['someone@example.org', 'someone']);
  });

  for (final (panel, child) in const <(String, Widget)>[
    (
      'the members panel',
      CollaborationPanel(
          entityType: 'events', entityId: 'event-a', myRole: 'owner')
    ),
    (
      'a new artwork',
      DraftCollaborationInvitePanel(draftId: 'draft', invites: [])
    ),
  ]) {
    testWidgets(
        'people to invite come from the full search too, never late: $panel',
        (tester) async {
      final late = Completer<http.Response>();
      addTearDown(() => api.setHttpClient(http.Client()));
      http.Response found(String name) => http.Response(
          jsonEncode({
            'success': true,
            'results': {
              'profiles': [
                {'username': name, 'displayName': '$name Example'}
              ]
            },
          }),
          200,
          headers: {'content-type': 'application/json'});
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/search/suggestions') {
          return http.Response('{"suggestions":[]}', 200);
        }
        if (request.url.path != '/api/search') return http.Response('[]', 200);
        return request.url.queryParameters['q'] == 'ana'
            ? found('ana')
            : late.future;
      }));
      final collab = _InvitingCollab();
      final profile = _MutableProfile(_profile('account-a'));
      final drafts = ArtworkDraftsProvider();
      addTearDown(() {
        drafts.dispose();
        profile.dispose();
        collab.dispose();
      });
      await tester.pumpWidget(MultiProvider(
        providers: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ChangeNotifierProvider<ArtworkDraftsProvider>.value(value: drafts),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ));
      await tester.pumpAndSettle();
      Future<void> type(String words) async {
        await tester.enterText(find.byType(TextField).first, words);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await type('@ana');
      expect(find.text('ana Example'), findsOneWidget);

      await type('luka');
      await type('');
      expect(find.text('ana Example'), findsNothing);
      late.complete(found('luka'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('luka Example'), findsNothing);

      api.setHttpClient(MockClient((_) async => http.Response('{}', 500)));
      await type('nina');
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      await type('');
      expect(find.text(l10n.commonDidNotLoad), findsNothing);
    });
  }
}
