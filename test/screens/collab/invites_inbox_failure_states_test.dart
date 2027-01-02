import 'dart:async';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Invite list API that fails with whatever [failure] holds, or returns
/// [inbox]. Only the inbox calls are exercised here.
class _ScriptedCollabApi implements CollabApi {
  Object? failure;
  List<CollabInvite> inbox = const <CollabInvite>[];
  int listCalls = 0;
  int acceptCalls = 0;
  Completer<void>? acceptAnswer;
  final List<Completer<List<CollabInvite>>> listAnswers =
      <Completer<List<CollabInvite>>>[];

  @override
  String? getAuthToken() => 'token';

  @override
  Future<List<CollabInvite>> listMyCollabInvites() async {
    listCalls++;
    if (listAnswers.isNotEmpty) return listAnswers.removeAt(0).future;
    final error = failure;
    if (error != null) throw error;
    return List<CollabInvite>.from(inbox);
  }

  @override
  Future<void> acceptInvite(String inviteId) {
    acceptCalls += 1;
    return acceptAnswer?.future ?? Future<void>.value();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _Account extends ProfileProvider {
  bool arriving = true;
  bool unread = false;
  int readAgain = 0;

  @override
  bool get isAccountArriving => arriving;

  @override
  bool get isAccountUnread => unread;

  @override
  void readAccountAgain() => readAgain++;

  void changed() => notifyListeners();
}

const _invite = CollabInvite(
  id: 'inv-1',
  entityType: 'exhibitions',
  entityId: 'ex-1',
  invitedUserId: 'u-me',
  invitedByUserId: 'u-ana',
  role: 'editor',
  status: 'pending',
);

BackendApiRequestException _status(int code) => BackendApiRequestException(
      statusCode: code,
      path: '/api/collab/invites',
      // Raw backend text that must never reach the screen.
      body: '{"error":"raw-backend-detail $code"}',
    );

Future<(CollabProvider, _ScriptedCollabApi, List<String>)> _pumpInbox(
  WidgetTester tester, {
  Size size = const Size(390, 800),
  double textScale = 1,
  Locale locale = const Locale('en'),
  Object? failure,
  List<CollabInvite> inbox = const <CollabInvite>[],
  List<Completer<List<CollabInvite>>> listAnswers =
      const <Completer<List<CollabInvite>>>[],
  ProfileProvider? account,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final api = _ScriptedCollabApi()
    ..failure = failure
    ..inbox = inbox
    ..listAnswers.addAll(listAnswers);
  final provider = CollabProvider(api: api);
  addTearDown(provider.dispose);
  _live.add(provider);
  final pushed = <String>[];
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    ChangeNotifierProvider<CollabProvider>.value(
      value: provider,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeProvider().lightTheme,
        onGenerateRoute: (settings) {
          pushed.add(settings.name ?? '');
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('sign-in route')),
          );
        },
        home: Builder(
          builder: (context) => MultiProvider(
            providers: [
              ChangeNotifierProvider<MainTabProvider>(
                create: (_) => MainTabProvider(),
              ),
              if (account != null)
                ChangeNotifierProvider<ProfileProvider>.value(value: account),
            ],
            child: KubusIslandScope(
              uprightInset: 0,
              openPlaces: () {},
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const InvitesInboxScreen(embedded: true),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: KubusIslandMetrics.bottomGap(context),
                    child: Center(
                      child: KubusIsland(
                        entries: [
                          for (final place in KubusPlace.main)
                            KubusIslandEntry(
                              place: place,
                              label: place.name,
                              selected: place == KubusPlace.invites,
                            ),
                        ],
                        onPressed: (_) {},
                        onOpen: () {},
                        semanticLabel: 'Main navigation',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // Post-frame refresh, then the async failure settles.
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return (provider, api, pushed);
}

final List<CollabProvider> _live = <CollabProvider>[];

/// A load starts the provider's real invite polling timer; stop it before
/// flutter_test verifies that no timers are pending (teardown runs later).
void _inboxTest(String description, Future<void> Function(WidgetTester) body) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } finally {
      for (final provider in _live) {
        provider.stopInvitePolling();
      }
      _live.clear();
    }
  });
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(InvitesInboxScreen)))!;

void _expectNoRawFailureText() {
  expect(find.textContaining('raw-backend-detail'), findsNothing);
  expect(find.textContaining('BackendApiRequestException'), findsNothing);
  expect(find.textContaining('SocketException'), findsNothing);
  expect(find.textContaining('Invites temporarily unavailable'), findsNothing);
}

void main() {
  for (final size in const [Size(390, 800), Size(1440, 900)]) {
    testWidgets('the invitations wait for the account and read it again $size',
        (tester) async {
      final account = _Account();
      addTearDown(account.dispose);
      await _pumpInbox(tester, size: size, account: account);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(KubusSectionLoading), findsOneWidget);
      expect(find.byType(KubusEmptyState), findsNothing);

      account
        ..arriving = false
        ..unread = true
        ..changed();
      await tester.pump();
      expect(find.byType(KubusSectionLoading), findsNothing);
      expect(find.byType(KubusEmptyState), findsNothing);
      expect(find.text('This did not load.'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(account.readAgain, 1);

      // The control: an account that is there and has none.
      account
        ..unread = false
        ..changed();
      await tester.pump();
      expect(find.byType(KubusEmptyState), findsOneWidget);
    });
  }

  group('invite inbox failure taxonomy', () {
    _inboxTest('401 renders authentication with a Sign in action',
        (tester) async {
      final (provider, _, pushed) =
          await _pumpInbox(tester, failure: _status(401));
      final l10n = _l10n(tester);
      expect(provider.invitesError, isA<BackendApiRequestException>());
      expect(find.text(l10n.stateAuthTitle), findsOneWidget);
      expect(find.text(l10n.stateNetworkTitle), findsNothing);
      expect(find.text(l10n.commonRetry), findsNothing);
      _expectNoRawFailureText();

      await tester.tap(find.text(l10n.commonSignIn));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(pushed, contains('/sign-in'));
    });

    // Review 1, finding 13: every failure but a refused session is the
    // family's one line with Retry (R61.1).
    _inboxTest('403 is the one line with Retry', (tester) async {
      await _pumpInbox(tester, failure: _status(403));
      final l10n = _l10n(tester);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      expect(find.text(l10n.commonSignIn), findsNothing);
      _expectNoRawFailureText();
    });

    _inboxTest('503 is the one line with Retry that reloads', (tester) async {
      final (provider, api, _) =
          await _pumpInbox(tester, failure: _status(503));
      final l10n = _l10n(tester);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      _expectNoRawFailureText();

      final before = api.listCalls;
      api.failure = null;
      await tester.tap(find.text(l10n.commonRetry));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(api.listCalls, before + 1);
      expect(provider.invitesError, isNull);
      expect(find.text(l10n.commonDidNotLoad), findsNothing);
      expect(find.text(l10n.collabEmptyTitle), findsOneWidget);
    });

    for (final (name, failure) in const [
      ('socket', 'Connection refused'),
      ('host lookup', 'Failed host lookup: api.kubus.site'),
    ]) {
      _inboxTest('a $name failure is the one line with Retry', (tester) async {
        await _pumpInbox(tester, failure: SocketException(failure));
        final l10n = _l10n(tester);
        expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        expect(find.text(l10n.commonRetry), findsOneWidget);
        _expectNoRawFailureText();
      });
    }

    _inboxTest('empty inbox stays the empty state, not an error',
        (tester) async {
      final (provider, _, _) = await _pumpInbox(tester);
      final l10n = _l10n(tester);
      expect(provider.invitesError, isNull);
      expect(find.text(l10n.collabEmptyTitle), findsOneWidget);
      expect(find.byType(KubusEmptyState), findsOneWidget);
      // The action is named after the page it opens.
      expect(l10n.collabEmptyAction, 'Open Community');
      expect(find.text(l10n.collabEmptyAction), findsOneWidget);
      expect(find.text(l10n.stateNetworkTitle), findsNothing);
    });

    _inboxTest('a silent read cannot leave the visible empty inbox loading',
        (tester) async {
      final visible = Completer<List<CollabInvite>>();
      final silent = Completer<List<CollabInvite>>();
      final (provider, api, _) = await _pumpInbox(
        tester,
        listAnswers: <Completer<List<CollabInvite>>>[visible, silent],
      );
      expect(api.listCalls, 1);
      final silentRead = provider.refreshInvites(
        showLoadingIndicator: false,
        notifyOnNew: false,
      );
      expect(api.listCalls, 2);

      silent.complete(const <CollabInvite>[]);
      await silentRead;
      visible.complete(const <CollabInvite>[_invite]);
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      final l10n = _l10n(tester);
      expect(provider.isLoading, isFalse);
      expect(provider.invitesInbox, isEmpty);
      expect(find.text(l10n.collabEmptyTitle), findsOneWidget);
      expect(find.text(l10n.collabEmptyAction), findsOneWidget);
      expect(find.byType(KubusEmptyState), findsOneWidget);
    });

    for (final fail in <bool>[false, true]) {
      _inboxTest(
        'a stale ${fail ? 'failed' : 'successful'} accept shows no notice',
        (tester) async {
          AccountIdentity.resetForTesting();
          AccountIdentity.setAccountKey('invite-account-a');
          addTearDown(AccountIdentity.resetForTesting);
          final answer = Completer<void>();
          final (provider, api, _) = await _pumpInbox(
            tester,
            inbox: const <CollabInvite>[_invite],
          );
          api.acceptAnswer = answer;
          await tester.tap(find.text('Accept'));
          for (var frame = 0; frame < 5 && api.acceptCalls == 0; frame++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
          expect(api.acceptCalls, 1);

          AccountIdentity.setAccountKey('invite-account-b');
          AccountIdentity.notifyListenersChanged();
          if (fail) {
            answer.completeError(StateError('old account failure'));
          } else {
            answer.complete();
          }
          for (var frame = 0; frame < 8; frame++) {
            await tester.pump(const Duration(milliseconds: 50));
          }

          final l10n = _l10n(tester);
          expect(find.text(l10n.collabAcceptedToast), findsNothing);
          expect(find.text(l10n.collabAcceptFailedToast), findsNothing);
          expect(provider.error, isNull);
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final scale in const <double>[1, 1.3, 2]) {
      _inboxTest('the empty action uses the actual page space at scale $scale',
          (tester) async {
        await _pumpInbox(
          tester,
          size: const Size(360, 669),
          textScale: scale,
        );
        final l10n = _l10n(tester);
        final action = find.text(l10n.collabEmptyAction);
        expect(action, findsOneWidget);
        if (scale == 1) {
          final island = tester.getRect(find.byType(KubusIsland));
          expect(tester.getRect(action).bottom, lessThanOrEqualTo(island.top));
          expect(action.hitTestable(), findsOneWidget);
        } else {
          await tester.ensureVisible(action);
          await tester.pump();
          expect(action.hitTestable(), findsOneWidget);
        }
        await tester.tap(action);
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }

    _inboxTest('loaded invites stay visible; a later 403 is the one line',
        (tester) async {
      final (provider, api, _) =
          await _pumpInbox(tester, inbox: const <CollabInvite>[_invite]);
      final l10n = _l10n(tester);
      expect(find.byType(InviteRow), findsOneWidget);

      api.failure = _status(403);
      await provider.refreshInvites();
      await tester.pump();
      expect(find.byType(InviteRow), findsOneWidget);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.stateNetworkTitle), findsNothing);
      _expectNoRawFailureText();
    });
  });
}
