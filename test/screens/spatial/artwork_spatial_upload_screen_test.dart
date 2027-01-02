import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_review_screen.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_upload_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/spatial_review_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/held_session_credential_store.dart';
import '../../support/spatial_page_test_harness.dart';

const _artworkId = 'artwork-for-upload';
const _draftPath = '/api/publications/spatial/drafts/$_artworkId';
const _sourcesPath = '$_draftPath/sources';
const _owner = 'upload-owner';

http.Response _ok(Object? data) => http.Response(
      jsonEncode({'success': true, 'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );

void main() {
  late BackendApiService api;

  late List<http.Request> requests;
  var draftReads = 0;
  var sourceReads = 0;
  var draftReadStatus = 200;
  Object? draftReadData;
  Map<String, dynamic>? submissionReply;

  setUp(() {
    api = BackendApiService();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: _owner));
    requests = [];
    draftReads = 0;
    sourceReads = 0;
    draftReadStatus = 200;
    draftReadData = null;
    submissionReply = null;
  });

  tearDown(() => api.setAuthTokenForTesting(null));

  test('only information_required or no submission allows another submit', () {
    expect(spatialReviewCanSubmitAgain(null), isTrue,
        reason: 'a candidate without a submission is ready to submit');
    expect(
        spatialReviewCanSubmitAgain(<String, dynamic>{
          'state': 'information_required',
        }),
        isTrue,
        reason: 'changes requested leave the form editable');
    for (final state in <String>[
      'withdrawn',
      'publishing',
      'failed',
      'published',
      'pending_verification',
      'held',
      'unknown',
    ]) {
      expect(spatialReviewCanSubmitAgain(<String, dynamic>{'state': state}),
          isFalse,
          reason: '$state cannot be submitted again in this review');
    }
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  // Pumps until [done] holds, for at most about five seconds of real time. A
  // future created in the test zone does not resume inside runAsync, so the
  // test polls for the state it waits on.
  Future<void> untilTrue(
    WidgetTester tester,
    bool Function() done, {
    required String reason,
  }) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(done(), isTrue, reason: reason);
  }

  // [accountKey] is the account the opening screen belongs to. A test opens the
  // screen for the signed-in account unless it says otherwise.
  Future<void> mount(WidgetTester tester, {String? accountKey}) async {
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && request.url.path == _draftPath) {
        draftReads += 1;
        return draftReadStatus == 200
            ? _ok(draftReadData)
            : http.Response('{}', draftReadStatus);
      }
      if (request.method == 'GET' &&
          request.url.path == '$_draftPath/draft-1/submission') {
        return _ok(submissionReply ?? <String, dynamic>{});
      }
      if (request.method == 'GET' && request.url.path == _sourcesPath) {
        sourceReads += 1;
        return http.Response('{}', 404);
      }
      return http.Response('{}', 404);
    }));
    await tester.runAsync(() async {
      await tester.pumpWidget(spatialPageTestHarness(
        accountId: _owner,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => ArtworkSpatialUploadScreen(
                        artworkId: _artworkId,
                        accountKey: accountKey ?? api.authAccountKey,
                        pickFile: () async => null,
                      ),
                    ),
                  ),
                  child: const Text('open upload'),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open upload'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
  }

  // The screen is built while another account's sign-in is being stored: the
  // owner's session has ended and the commit target is the other account.
  // Nothing may be read for the other account, and the screen must not be left
  // at loading when the owner signs in again. The draft and the source check
  // are read for the owner as soon as the owner's session is stored. Before the fix the phase stayed at
  // loading and the source check never ran again.
  testWidgets(
      'a screen built during another account\'s switch reads its draft once the owner signs in again',
      (tester) async {
    const other = 'someone-else';
    FlutterSecureStorage.setMockInitialValues({});
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    expect(api.pendingAuthAccountKey, other,
        reason: 'the precondition: the other account is the commit target');
    expect(api.authAccountKey, isEmpty,
        reason: "another account's sign-in ends the owner's session first");

    await mount(tester, accountKey: _owner);
    expect(draftReads, 0, reason: 'no draft is read for another account');
    expect(sourceReads, 0, reason: 'no source check runs for another account');
    expect(find.text('Loading the spatial draft…'), findsNothing);

    var restored = false;
    unawaited(api
        .setAuthToken(AccountSessionFixture.jwt(accountId: _owner))
        .then((_) => restored = true, onError: (_) {}));
    await settle(tester);
    expect(draftReads, 0, reason: 'nothing is read before a session is stored');

    store.release.complete();
    await untilTrue(tester, () => restored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);

    expect(draftReads, 1, reason: 'the draft is read for the owner');
    expect(sourceReads, 1, reason: 'the source check runs for the owner');
    expect(find.text('Loading the spatial draft…'), findsNothing,
        reason: 'the screen is not left at loading');
    expect(find.text('Choose and upload'), findsOneWidget,
        reason: 'the owner can choose a file once the draft is read');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The screen belongs to the account that opened it, not to whoever holds the
  // session when its route is built. A screen opened for another account says
  // that its account has to sign in, and reads no draft and no source check.
  testWidgets(
      'a screen opened for another account reads nothing and says to sign in',
      (tester) async {
    await mount(tester, accountKey: 'someone-else');
    final l10n = AppLocalizations.of(
        tester.element(find.byType(ArtworkSpatialUploadScreen)))!;
    expect(find.text(l10n.spatialAccountSignInRequired), findsOneWidget);
    expect(draftReads, 0, reason: 'no draft is read for the signed-in account');
    expect(sourceReads, 0,
        reason: 'no source check runs for the signed-in account');
    expect(requests, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failed draft read says it did not load and offers Retry',
      (tester) async {
    draftReadStatus = 500;
    await mount(tester);

    expect(find.text('This did not load.'), findsOneWidget);
    expect(
        find.text(
            'Could not complete the request. Any saved upload progress is kept.'),
        findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an unavailable draft does not offer Retry', (tester) async {
    draftReadStatus = 404;
    await mount(tester);

    expect(find.text('Spatial uploads are unavailable on this server.'),
        findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a submitted draft has its submission status and no Remove',
      (tester) async {
    draftReadData = <String, dynamic>{
      'id': 'draft-1',
      'artworkId': _artworkId,
      'origin': 'upload',
      'fileName': 'model.ply',
      'format': 'ply',
      'sizeBytes': 4,
      'receivedBytes': 4,
      'sha256': List<String>.filled(64, 'a').join(),
      'state': 'ready',
      'chunkSizeBytes': 4,
    };
    submissionReply = <String, dynamic>{
      'submission': <String, dynamic>{
        'id': 'submission-1',
        'revision': 1,
        'state': 'published',
        'deliveryState': 'published',
      },
    };
    await mount(tester);

    expect(find.text('Published'), findsOneWidget);
    expect(find.text('Preview and submit'), findsNothing,
        reason: 'a published model has nothing left to submit');
    expect(find.text('Open the review'), findsOneWidget);
    expect(find.text('Remove private draft'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the upload page is a family page', (tester) async {
    await mount(tester);
    expectFamilyPage();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('changes requested keeps Preview and submit', (tester) async {
    draftReadData = <String, dynamic>{
      'id': 'draft-1',
      'artworkId': _artworkId,
      'origin': 'upload',
      'fileName': 'model.ply',
      'format': 'ply',
      'sizeBytes': 4,
      'receivedBytes': 4,
      'sha256': List<String>.filled(64, 'a').join(),
      'state': 'ready',
      'chunkSizeBytes': 4,
    };
    submissionReply = <String, dynamic>{
      'submission': <String, dynamic>{
        'id': 'submission-1',
        'revision': 2,
        'state': 'information_required',
        'deliveryState': 'information_required',
      },
    };
    await mount(tester);

    expect(find.text('Preview and submit'), findsOneWidget,
        reason: 'the review accepts an updated submission');
    expect(find.text('Open the review'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('withdrawn submission opens its existing review', (tester) async {
    draftReadData = <String, dynamic>{
      'id': 'draft-1',
      'artworkId': _artworkId,
      'origin': 'upload',
      'fileName': 'model.ply',
      'format': 'ply',
      'sizeBytes': 4,
      'receivedBytes': 4,
      'sha256': List<String>.filled(64, 'a').join(),
      'state': 'ready',
      'chunkSizeBytes': 4,
    };
    submissionReply = <String, dynamic>{
      'submission': <String, dynamic>{
        'id': 'submission-1',
        'revision': 2,
        'state': 'withdrawn',
        'deliveryState': 'published',
      },
    };
    await mount(tester);

    expect(find.text('Open the review'), findsOneWidget);
    expect(find.text('Preview and submit'), findsNothing);
    await tester.tap(find.text('Open the review'));
    // The first frame of a new page is laid out unseen.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ArtworkSpatialReviewScreen), findsOneWidget,
        reason: 'withdrawn is read-only and the existing review still opens');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
