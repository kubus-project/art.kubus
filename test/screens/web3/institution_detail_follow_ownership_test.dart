import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

const _institutionId = 'inst-follow-ownership';
const _linkedUserId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _followPath = '/api/community/follow/account/$_linkedUserId';
const _statusPath = '$_followPath/status';

http.Response _response(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

Map<String, Object?> _institution() => <String, Object?>{
      'id': _institutionId,
      'name': 'City Museum',
      'description': 'A synthetic venue for follow ownership checks.',
      'type': 'museum',
      'kind': 'museum',
      'address': 'Main Street 1, 1000 Ljubljana',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': '',
      'website': '',
      'stats': <String, Object?>{
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': true,
      'createdAt': '2026-07-01T10:00:00.000Z',
      'verifiedAccountProfile': <String, Object?>{
        'profileId': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
        'userId': _linkedUserId,
        'username': 'citymuseum',
        'displayName': 'City Museum',
      },
    };

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets(
      'a late follow result from viewer A cannot unlock viewer B follow',
      (tester) async {
    final firstRequestArrived = Completer<void>();
    final secondRequestArrived = Completer<void>();
    final firstResponse = Completer<http.Response>();
    final secondResponse = Completer<http.Response>();
    var followRequests = 0;

    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/institutions') {
        return _response({
          'success': true,
          'institutions': [_institution()],
        });
      }
      if (path == _statusPath) {
        return _response({'success': true, 'isFollowing': false});
      }
      if (path == _followPath && request.method == 'POST') {
        followRequests++;
        if (followRequests == 1) {
          if (!firstRequestArrived.isCompleted) {
            firstRequestArrived.complete();
          }
          return firstResponse.future;
        }
        if (followRequests == 2) {
          if (!secondRequestArrived.isCompleted) {
            secondRequestArrived.complete();
          }
          return secondResponse.future;
        }
      }
      return _response(<String, Object?>{'events': <Object>[]});
    }));

    final profileProvider = ProfileProvider();
    addTearDown(profileProvider.dispose);
    final viewerA = qaOwner();
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      // What follows the record opening (R77) starts under the fold.
      size: const Size(390, 2400),
      profileProvider: profileProvider,
      signedInProfile: viewerA,
      child: const InstitutionDetailScreen(institutionId: _institutionId),
    );
    FlutterError.onError = prior;
    expect(errors, isEmpty);
    expect(find.text('Follow account'), findsOneWidget);

    await tester.ensureVisible(find.text('Follow account'));
    await tester.pump();
    await tester.tap(find.text('Follow account'));
    await tester.pump();
    await tester.runAsync(
      () => firstRequestArrived.future.timeout(const Duration(seconds: 5)),
    );
    await tester.pump();
    expect(followRequests, 1);

    const viewerBId = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
    final viewerB = viewerA.copyWith(
      id: viewerBId,
      userId: viewerBId,
    );
    AccountSessionFixture.start(
      accountId: viewerBId,
      wallet: viewerB.walletAddress,
    );
    profileProvider.setCurrentUser(viewerB);
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await tester.pump();
    expect(find.text('Follow account'), findsOneWidget,
        reason: 'viewer B has a separate follow relation');

    await tester.ensureVisible(find.text('Follow account'));
    await tester.pump();
    await tester.tap(find.text('Follow account'));
    await tester.pump();
    await tester.runAsync(
      () => secondRequestArrived.future.timeout(const Duration(seconds: 5)),
    );
    await tester.pump();
    expect(followRequests, 2);
    expect(
      tester
          .widget<KubusSquareButton>(
              find.byKey(const ValueKey('institution-account-follow')))
          .onPressed,
      isNull,
      reason: 'viewer B owns the active follow request',
    );

    firstResponse.complete(_response({
      'success': true,
      'isFollowing': true,
      'changed': true,
      'followCreated': true,
      'targetUserId': _linkedUserId,
    }));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final followButton =
        find.byKey(const ValueKey('institution-account-follow'));
    expect(tester.widget<KubusSquareButton>(followButton).onPressed, isNull);
    await tester.ensureVisible(followButton);
    await tester.pump();
    await tester.tap(followButton);
    await tester.pump();
    expect(followRequests, 2,
        reason: 'viewer A completion cannot unlock viewer B active action');

    secondResponse.complete(_response({
      'success': true,
      'isFollowing': true,
      'changed': true,
      'followCreated': true,
      'targetUserId': _linkedUserId,
    }));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(followRequests, 2);
  });
}
