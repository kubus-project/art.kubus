import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/collaboration_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
