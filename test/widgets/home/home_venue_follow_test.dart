import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/utils/activation_copy.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_mutation_tracker.dart';
import 'package:art_kubus/widgets/institution/institution_follow_button.dart';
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
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/institutions/$venue/follow') {
        return status(request.method == 'PUT');
      }
      if (path == '/api/institutions/following/events') events++;
      if (path == '/api/community/posts/following') posts++;
      return http.Response(
          jsonEncode({
            'success': true,
            'events': [],
            'data': path == '/api/events' ? {'events': []} : [],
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
    expect((events, posts), (1, 1));
    await tester.tap(find.text('Follow venue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect((events, posts), (2, 2));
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
    api.setHttpClient(MockClient((request) {
      calls++;
      sent.complete();
      return reply.future;
    }));
    final read = api.followedVenueEvents(account, maxPages: 2);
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
    await expectLater(api.followedVenueEvents(account, maxPages: 1),
        throwsA(isA<BackendApiRequestException>()));
    expect(calls, 0);
  });
  test('cycles in a private cursor fail closed', () async {
    api.setHttpClient(MockClient((_) async => http.Response(
        '{"success":true,"events":[],"pagination":{"nextCursor":"same"}}',
        200)));
    await expectLater(
        api.followedVenueEvents(account, maxPages: 3), throwsFormatException);
  });
}
