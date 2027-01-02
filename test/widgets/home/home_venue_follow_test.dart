import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/utils/activation_copy.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_mutation_tracker.dart';
import 'package:art_kubus/widgets/institution/institution_follow_button.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

const venue = '98cd5f6f-7a0a-4306-a25e-08e292d647a1';
const account = 'ede38046-ae9d-4c8f-a59f-3e6eeabcb0c1';
http.Response status(bool following) => http.Response(
    jsonEncode({
      'success': true,
      'data': {'following': following}
    }),
    200,
    headers: {'content-type': 'application/json'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;
  setUp(() {
    installEmptySecureStorage();
    api = BackendApiService();
    SharedPreferences.setMockInitialValues({});
    AccountSessionFixture.start(accountId: account);
  });
  tearDown(() {
    AccountSessionFixture.end();
    api.setHttpClient(createPlatformHttpClient());
  });
  testWidgets('a failed read says so and only reads again', (tester) async {
    final methods = <String>[];
    api.setHttpClient(MockClient((request) async {
      // A failed read is also noted elsewhere; only the follow counts here.
      if (!request.url.path.endsWith('/follow')) return status(false);
      methods.add(request.method);
      return methods.length == 1
          ? http.Response('{"success":false}', 500,
              headers: {'content-type': 'application/json'})
          : status(false);
    }));
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(390, 844),
      signedInProfile: qaOwner().copyWith(userId: account, walletAddress: ''),
      child: const Scaffold(
          body: InstitutionFollowButton(
              institutionId: venue, returnRoute: '/en/institutions/$venue')),
    );
    FlutterError.onError = prior;
    await tester.pumpAndSettle();
    expect(find.text('Follow did not load.'), findsOneWidget);
    expect(find.textContaining('Follow venue'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Follow venue'), findsOneWidget);
    expect(methods, ['GET', 'GET']);
  });
  for (final sl in [true, false]) {
    testWidgets(
        'guest sees a venue headline without a replayable follow in ${sl ? "SL" : "EN"}',
        (tester) async {
      AccountSessionFixture.end();
      final pending = PendingActionProvider();
      addTearDown(pending.dispose);
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        locale: Locale(sl ? 'sl' : 'en'),
        size: sl ? const Size(320, 800) : const Size(1440, 900),
        extraProviders: [ChangeNotifierProvider.value(value: pending)],
        child: const Scaffold(
            body: InstitutionFollowButton(
                institutionId: venue, returnRoute: '/en/institutions/$venue')),
      );
      FlutterError.onError = prior;
      expect(errors, isEmpty);
      final l = AppLocalizations.of(
          tester.element(find.byType(InstitutionFollowButton)))!;
      await tester.tap(find.text(l.institutionFollowVenue));
      await tester.pumpAndSettle();
      expect(
          find.text(sl
              ? 'Spremljaj dogodke tega prizorišča'
              : 'See this venue’s events in Following'),
          findsOneWidget);
      expect(
          ActivationCopy.gateTitle(l,
              actionType: PendingActionType.follow,
              targetType: PendingActionTargetType.user,
              fallbackActionLabel: 'follow'),
          l.activationGateFollowTitle);
      expect(
          find.text(
              l.activationGateFollowVenueAgainBody(l.institutionFollowVenue)),
          findsOneWidget);
      expect(find.text(l.introActionBeforeMethod), findsNothing,
          reason: 'the venue choice is not carried through sign-in');
      expect(pending.pending, isNull);
      expect(await const PendingActionService().read(), isNull);
      await tester.tap(find.text(l.activationGateNotNow));
      await tester.pumpAndSettle();
    });
    testWidgets(
        'venue follow uses only the record and refreshes Home in ${sl ? "SL" : "EN"}',
        (tester) async {
      final methods = <String>[];
      api.setHttpClient(MockClient((request) async {
        expect(request.url.path, '/api/institutions/$venue/follow');
        expect(
            request.headers['authorization'], 'Bearer ${api.getAuthToken()}');
        methods.add(request.method);
        return status(request.method == 'PUT');
      }));
      final initial = ProfilePackageMutationTracker.followingRevision.value;
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        size: sl ? const Size(320, 800) : const Size(1440, 900),
        locale: Locale(sl ? 'sl' : 'en'),
        brightness: sl ? Brightness.dark : Brightness.light,
        textScale: sl ? 2 : 1,
        signedInProfile: qaOwner().copyWith(userId: account, walletAddress: ''),
        child: const Scaffold(
            body: InstitutionFollowButton(
                institutionId: venue, returnRoute: '/en/institutions/$venue')),
      );
      FlutterError.onError = prior;
      expect(errors, isEmpty);
      final follow = sl ? 'Sledi prizorišču' : 'Follow venue';
      final unfollow = sl ? 'Nehaj slediti prizorišču' : 'Unfollow venue';
      await tester.tap(find.text(follow));
      await tester.pumpAndSettle();
      expect(
          ProfilePackageMutationTracker.followingRevision.value, initial + 1);
      await tester.tap(find.text(unfollow));
      await tester.pumpAndSettle();
      expect(find.text(follow), findsOneWidget);
      expect(methods, ['GET', 'PUT', 'DELETE']);
      expect(
          ProfilePackageMutationTracker.followingRevision.value, initial + 2);
    });
  }
  testWidgets(
      'a successful venue follow refreshes both private reads on mounted Home',
      (tester) async {
    int events = 0, posts = 0;
    final duplicateCandidate = {
      'id': 'followed-event-once',
      'title': 'Unique fixture event',
      'status': 'published',
      'scheduleStatus': 'scheduled',
      'timeZone': 'Europe/Ljubljana',
      'startsAt': '2030-01-10T14:00:00Z',
      'locationName': 'Fixture venue',
      'city': 'Ljubljana',
    };
    final duplicatePost = {
      'id': 'followed-post-once',
      'content': 'Unique fixture post',
      'createdAt': '2026-12-10T07:00:00Z',
      'author': {'userId': account, 'displayName': 'Fixture author'},
    };
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/institutions/$venue/follow') {
        return status(request.method == 'PUT');
      }
      final isFollowingEvents = path == '/api/institutions/following/events';
      final isFollowingPosts = path == '/api/community/posts/following';
      if (isFollowingEvents) events++;
      if (isFollowingPosts) posts++;
      return http.Response(
          jsonEncode({
            'success': true,
            'events': isFollowingEvents
                ? [
                    {
                      ...duplicateCandidate,
                      'venue': {'id': venue, 'name': 'Fixture venue'},
                      'organizers': [],
                      'followedInstitutionIds': [venue],
                    }
                  ]
                : [],
            'data': isFollowingPosts || path == '/api/community/posts'
                ? [duplicatePost]
                : path == '/api/events'
                    ? {
                        'events': [duplicateCandidate]
                      }
                    : [],
            'pagination': {'nextCursor': null}
          }),
          200,
          headers: {'content-type': 'application/json'});
    }));
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(390, 2400),
      signedInProfile: qaOwner().copyWith(userId: account, walletAddress: ''),
      child: const Scaffold(
          body: Column(children: [
        InstitutionFollowButton(
            institutionId: venue, returnRoute: '/en/institutions/$venue'),
        Expanded(child: HomeScreen()),
      ])),
    );
    FlutterError.onError = prior;
    expect(errors, isEmpty);
    final sections = tester.widget<HomeFlow>(find.byType(HomeFlow)).sections;
    expect(sections.where((item) => item.id == 'follow'), hasLength(1));
    expect(sections.map((item) => item.id), isNot(contains('following')));
    expect(
        find.descendant(
          of: find.byType(HomeFollow),
          matching: find.byType(HomeFollowingSection),
        ),
        findsOneWidget);
    final following = tester
        .element(find.byType(HomeFollowingSection))
        .read<HomeFollowingProvider>();
    following.initialize();
    await tester.pump();
    // The stored block list of a signed-in account is read first.
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect((events, posts), (1, 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Unique fixture post'), findsOneWidget,
        reason:
            'a followed post is kept in Following and filtered from the feed');
    expect(find.text('Unique fixture event'), findsOneWidget,
        reason:
            'a followed event is kept in Following and filtered from the programme');
    await tester.tap(find.text('Follow venue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect((events, posts), (2, 2));
    expect(find.text('Unique fixture post'), findsOneWidget,
        reason: 'the refreshed Home still places the post once');
    expect(find.text('Unique fixture event'), findsOneWidget,
        reason: 'the refreshed Home still places the event once');
    await tester.tap(find.text('Unfollow venue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect((events, posts), (3, 3),
        reason: 'one confirmed unfollow refreshes each private feed once');
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('401 cannot confirm a venue action', () async {
    api.setHttpClient(
        MockClient((_) async => http.Response('{"success":false}', 401)));
    await expectLater(
        api.institutionFollowStatus(account, venue, setFollowing: true),
        throwsA(isA<BackendApiRequestException>()
            .having((e) => e.statusCode, 'status', 401)));
  });
  test('opposite server result never confirms a venue write', () async {
    api.setHttpClient(MockClient((_) async => status(false)));
    await expectLater(
        api.institutionFollowStatus(account, venue, setFollowing: true),
        throwsFormatException);
  });
  test('late reply after account switch cannot advance a cursor', () async {
    final reply = Completer<http.Response>();
    final sent = Completer<void>();
    var calls = 0;
    api.setHttpClient(MockClient((request) async {
      // The next account's own reads are not this one's.
      if (!request.url.path.endsWith('/events')) {
        return http.Response('{}', 404);
      }
      calls++;
      sent.complete();
      return reply.future;
    }));
    final read = api.getHomeFollowedInstitutionEvents();
    final rejected = expectLater(read, throwsA(anything));
    await sent.future;
    AccountSessionFixture.start(accountId: 'another');
    reply.complete(http.Response(
        '{"success":true,"events":[],"pagination":{"nextCursor":"more"}}',
        200));
    await rejected;
    expect(calls, 1);
  });
  test('guest cannot read or change private follows', () async {
    AccountSessionFixture.end();
    var calls = 0;
    api.setHttpClient(MockClient((_) async {
      calls++;
      return status(true);
    }));
    await expectLater(
        api.institutionFollowStatus(account, venue, setFollowing: true),
        throwsA(isA<BackendApiRequestException>()));
    await expectLater(api.getHomeFollowedInstitutionEvents(),
        throwsA(isA<BackendApiRequestException>()));
    expect(calls, 0);
  });
  test('cycles in a private cursor fail closed', () async {
    api.setHttpClient(MockClient((_) async => http.Response(
        '{"success":true,"events":[],"pagination":{"nextCursor":"same"}}',
        200)));
    await expectLater(api.getHomeFollowedInstitutionEvents(cursor: 'same'),
        throwsFormatException);
  });
  group('account-bound venue refresh', () {
    setUp(() {
      api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
      api.bindAuthCoordinator(_Coordinator());
    });
    tearDown(() {
      api.debugSetBrowserSessionForTesting(null);
      api.resetCredentialStoreForTesting();
      api.bindAuthCoordinator(_Coordinator());
    });
    test(
        'same-account refresh before dispatch sends one PUT with the new token',
        () async {
      final browser = _Browser();
      final fresh = browser.tokens.first;
      api.debugSetBrowserSessionForTesting(
          BrowserSessionController(
              api: browser, lock: InProcessBrowserSessionLock()),
          isWeb: () => true);
      api.setAuthTokenForTesting(_Browser.token(0, expired: true));
      final sent = <String?>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/institutions/$venue/follow') {
          return http.Response('{}', 404);
        }
        sent.add(request.headers['authorization']);
        return status(true);
      }));
      expect(
          await api.institutionFollowStatus(account, venue, setFollowing: true),
          isTrue);
      expect(sent, ['Bearer $fresh']);
    });
    test(
        'a rejected GET restores its browser session and resumes the same cursor',
        () async {
      api.setAuthTokenForTesting(null);
      final browser = _Browser();
      api.debugSetBrowserSessionForTesting(
          BrowserSessionController(
              api: browser, lock: InProcessBrowserSessionLock()),
          isWeb: () => true);
      expect(await api.restoreExistingSession(), isTrue);
      final requests = <(String?, String?)>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/institutions/following/events') {
          return http.Response('{}', 404);
        }
        final cursor = request.url.queryParameters['cursor'];
        requests.add((cursor, request.headers['authorization']));
        if (requests.length == 2) {
          return http.Response('{"success":false}', 401);
        }
        return http.Response(
            jsonEncode({
              'success': true,
              'events': [],
              'pagination': {'nextCursor': cursor == null ? 'second' : null}
            }),
            200);
      }));
      await api.getHomeFollowedInstitutionEvents();
      await api.getHomeFollowedInstitutionEvents(cursor: 'second');
      expect(requests, [
        (null, 'Bearer ${browser.tokens.first}'),
        ('second', 'Bearer ${browser.tokens.first}'),
        ('second', 'Bearer ${browser.tokens.last}')
      ]);
    });
    test('same-account token rotation between pages keeps the post cursor',
        () async {
      final fresh = AccountSessionFixture.jwt(
          accountId: account, email: 'new@example.test');
      final cursors = <String?>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/community/posts/following') {
          return http.Response('{}', 404);
        }
        cursors.add(request.url.queryParameters['cursor']);
        if (cursors.length == 1) {
          await api.setAuthToken(fresh);
        } else {
          expect(request.headers['authorization'], 'Bearer $fresh');
        }
        return http.Response(
            jsonEncode({
              'success': true,
              'data': [],
              'pagination': {
                'nextCursor': cursors.length == 1 ? 'second' : null
              }
            }),
            200);
      }));
      final first = await api.getHomeFollowedPosts();
      expect(first.nextCursor, 'second');
      await api.getHomeFollowedPosts(cursor: first.nextCursor);
      expect(cursors, [null, 'second']);
    });
    test('coordinator retries a rejected DELETE only for the same account',
        () async {
      final fresh = AccountSessionFixture.jwt(
          accountId: account, email: 'new@example.test');
      api.bindAuthCoordinator(
          _Coordinator(after: () => api.setAuthToken(fresh)));
      final sent = <String?>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/institutions/$venue/follow') {
          return http.Response('{}', 404);
        }
        sent.add(request.headers['authorization']);
        return sent.length == 1
            ? http.Response('{"success":false}', 401)
            : status(false);
      }));
      expect(
          await api.institutionFollowStatus(account, venue,
              setFollowing: false),
          isFalse);
      expect(sent, hasLength(2));
      expect(sent.last, 'Bearer $fresh');
    });
    for (final change in ['logout', 'switch', 'A-B-A', 'pending']) {
      test('a $change while resolving auth cancels a queued write', () async {
        var sends = 0;
        api.setHttpClient(MockClient((_) async {
          sends++;
          return status(true);
        }));
        Future<int>? pending;
        api.bindAuthCoordinator(_Coordinator(before: () async {
          if (change == 'logout') {
            await api.clearAuth();
            return;
          }
          pending =
              api.setAuthToken(AccountSessionFixture.jwt(accountId: 'another'));
          if (change != 'pending') await pending;
          if (change == 'A-B-A') {
            await api
                .setAuthToken(AccountSessionFixture.jwt(accountId: account));
          }
        }));
        await expectLater(
            api.institutionFollowStatus(account, venue, setFollowing: true),
            throwsA(anything));
        await pending;
        expect(sends, 0);
      });
    }
    test('returning to the same account cannot resume an old venue cursor',
        () async {
      final sent = Completer<void>();
      final reply = Completer<http.Response>();
      final cursors = <String?>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/institutions/following/events') {
          return http.Response('{}', 404);
        }
        cursors.add(request.url.queryParameters['cursor']);
        if (cursors.length == 1) {
          sent.complete();
          return reply.future;
        }
        return http.Response(
            '{"success":true,"events":[],"pagination":{"nextCursor":null}}',
            200);
      }));
      final rejected = expectLater(
          api.getHomeFollowedInstitutionEvents(), throwsA(anything));
      await sent.future;
      await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'another'));
      await api.setAuthToken(AccountSessionFixture.jwt(accountId: account));
      reply.complete(http.Response(
          '{"success":true,"events":[],"pagination":{"nextCursor":"stale"}}',
          200));
      await rejected;
      expect(cursors, [null]);
      await api.getHomeFollowedInstitutionEvents();
      expect(cursors, [null, null]);
    });
    test('an uncertain write is never replayed', () async {
      var sends = 0;
      api.setHttpClient(MockClient((_) async {
        sends++;
        throw http.ClientException('connection dropped');
      }));
      await expectLater(
          api.institutionFollowStatus(account, venue, setFollowing: true),
          throwsA(isA<http.ClientException>()));
      expect(sends, 1);
    });
  });
}

class _Coordinator implements AuthSessionCoordinator {
  _Coordinator({this.before, this.after});
  final Future<void> Function()? before, after;
  @override
  bool get isResolving => before != null;
  @override
  Future<AuthReauthResult?> waitForResolution() async {
    await before?.call();
    return const AuthReauthResult(AuthReauthOutcome.success);
  }

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) async {
    await after?.call();
    return AuthReauthResult(
        after == null ? AuthReauthOutcome.failed : AuthReauthOutcome.success);
  }

  @override
  void reset() {}
}

class _Browser implements BrowserSessionApi {
  static String token(int nonce, {bool expired = false}) {
    final claims = jsonEncode({
      'id': account,
      'sub': account,
      'bsid': 'test-family',
      'nonce': nonce,
      'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 +
          (expired ? -3600 : 3600),
    });
    final body = base64Url.encode(utf8.encode(claims)).replaceAll('=', '');
    return 'header.$body.signature';
  }

  final tokens = [token(1), token(2)];
  int calls = 0;
  @override
  Future<BrowserSessionResult> restore() async => BrowserSessionResult.success({
        'success': true,
        'data': {
          'token': tokens[calls++],
          'user': {'id': account}
        }
      });
  @override
  Future<BrowserSessionResult> issue({required String loginToken}) async =>
      throw UnsupportedError('issue');
  @override
  Future<BrowserSessionResult> logout() async =>
      throw UnsupportedError('logout');
}
