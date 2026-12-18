import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_source_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/spatial_upload_source.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/held_session_credential_store.dart';

const _owner = 'source-owner';
const _sourcesPath = '/api/publications/spatial/drafts/artwork-1/sources';
const _attemptPath =
    '/api/publications/spatial/drafts/artwork-1/reconstructions';
const _unavailable =
    'Sign in to the account that opened this screen to continue.';
const _cancelLabel = 'Cancel reconstruction';
const _expiredMessage =
    'No one checked the covered areas in time, so this attempt was closed. '
    'Choose Retry to start a new attempt.';

http.Response _json(Object data) => http.Response(
      jsonEncode({'success': true, 'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );

// The picker a test gets when it does not choose files: none are chosen.
Future<List<SpatialUploadSource>> _noMedia() async => const [];

// No workspace yet is enough for the screen to be built; the attempt is what
// the test follows. An attempt in processing is active, so the screen polls it.
Map<String, dynamic> get _intake => {
      'maxSourceBytes': 1000,
      'chunkSizeBytes': 100,
      'maxFiles': 5,
      'workspace': null,
    };

Map<String, dynamic> get _processing => {
      'remoteProcessingEnabled': true,
      'reconstruction': {
        'id': 'attempt-1',
        'attempt': 1,
        'state': 'processing',
        'stage': null,
        'cancelRequested': false,
        'problemCode': null,
        'candidateDraftId': null,
        'feedback': null,
        'maskReview': {'required': false},
      },
    };

// An attempt whose review nobody decided in time: it is closed, and the card
// offers Retry, the control the message names.
Map<String, dynamic> get _closedReview => {
      'remoteProcessingEnabled': true,
      'reconstruction': {
        'id': 'attempt-1',
        'attempt': 1,
        'state': 'failed',
        'stage': null,
        'cancelRequested': false,
        'problemCode': 'mask_review_expired',
        'candidateDraftId': null,
        'feedback': null,
        'maskReview': {'required': true, 'state': 'closed'},
      },
    };

void main() {
  final api = BackendApiService();
  var attemptStatus = _processing;

  // Requests complete on real async work, as in the other spatial tests.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  late List<http.Request> requests;
  // Holds the cancel answer until a test releases it, so a session can end
  // while the cancel is in flight.
  Completer<void>? cancelGate;
  var cancelFails = false;

  int attemptReads() => requests
      .where((request) =>
          request.method == 'GET' && request.url.path == _attemptPath)
      .length;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues({});
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(
        accountId: _owner, email: 'owner@example.test'));
    requests = [];
    attemptStatus = _processing;
    cancelGate = null;
    cancelFails = false;
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && request.url.path == _sourcesPath) {
        return _json(_intake);
      }
      if (request.method == 'GET' && request.url.path == _attemptPath) {
        return _json(attemptStatus);
      }
      if (request.method == 'POST' &&
          request.url.path == '$_attemptPath/attempt-1/cancel') {
        if (cancelGate != null) await cancelGate!.future;
        if (cancelFails) return http.Response('{}', 409);
        return _json(attemptStatus['reconstruction'] as Map<String, dynamic>);
      }
      return http.Response('{}', 404);
    }));
  });

  tearDown(() => api.setAuthTokenForTesting(null));

  // [accountKey] is the account the opening screen belongs to. A test opens the
  // screen for the signed-in account unless it says otherwise.
  Future<void> mount(WidgetTester tester,
      {Future<List<SpatialUploadSource>> Function()? pickMedia,
      String? accountKey}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1400);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ArtworkSpatialSourceScreen(
          artworkId: 'artwork-1',
          accountKey: accountKey ?? api.authAccountKey,
          pickMedia: pickMedia ?? _noMedia,
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
  }

  testWidgets('the source permission checkbox remains before managed upload',
      (tester) async {
    await mount(tester);

    expect(
        find.textContaining(
            'The requesting kubus Node can read your original files.'),
        findsOneWidget);
    final checkbox =
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
    expect(checkbox.value, isFalse,
        reason: 'the artist must opt in before choosing source files');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The poll follows an active attempt while the session is the screen's own.
  // Another account's sign-in ends that session and cancels the poll; a same-
  // account commit that supersedes the switch restores the session, and the
  // poll must start again, because its pass finds no session and would not
  // schedule the next one. Without that restart the attempt is never read
  // again while the artist stays on the screen.
  testWidgets(
      'the attempt is followed again once a superseded switch returns the session',
      (tester) async {
    const other = 'someone-else';
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    await mount(tester);
    expect(attemptReads(), 1,
        reason: 'the precondition: the screen read the attempt once on open');

    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await _untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    await settle(tester);
    expect(find.text(_unavailable), findsOneWidget,
        reason: 'the precondition: the switch blanks the screen');

    // The owner signs in again while the other account's save is held. No fake
    // time may pass while that save is held: it has a three second timeout on
    // the same clock, and a timeout ends the session. So the poll is advanced
    // only after the switch has been superseded and stored.
    var restored = false;
    unawaited(api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: _owner, email: 'owner@example.test'))
        .then((_) => restored = true, onError: (_) {}));
    await settle(tester);
    expect(find.text(_unavailable), findsNothing,
        reason: 'the superseded switch shows the screen its content again');

    store.release.complete();
    await _untilTrue(tester, () => restored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    expect(api.authAccountKey, _owner,
        reason: 'the owner is the live account after the superseded switch');

    await tester.pump(const Duration(seconds: 11));
    await settle(tester);
    expect(attemptReads(), 2,
        reason: 'the poll runs again once the session is the screen\'s own');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('polling pauses in the background and refreshes on resume',
      (tester) async {
    await mount(tester);
    expect(attemptReads(), 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 11));
    await settle(tester);
    expect(attemptReads(), 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(attemptReads(), 2);
    await tester.pump(const Duration(seconds: 11));
    await settle(tester);
    expect(attemptReads(), 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'successful refreshes preserve a failed action until another action',
      (tester) async {
    cancelFails = true;
    await mount(tester);
    final failure = find.text(
        'Could not complete the request. Any saved upload progress is kept.');
    await tester.tap(find.text(_cancelLabel));
    await settle(tester);
    expect(attemptReads(), 2, reason: 'cancel refreshed the attempt');
    expect(failure, findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
    await settle(tester);
    expect(attemptReads(), 3);
    expect(failure, findsOneWidget, reason: 'polling cannot erase the error');

    cancelFails = false;
    await tester.tap(find.text(_cancelLabel));
    await settle(tester);
    expect(failure, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The screen is built while another account's sign-in is being stored, so its
  // first read is not made: the session is not its own yet. The owner signs in
  // again, and the attempt is read then, without a tap on Retry.
  testWidgets(
      'an attempt screen built during another account\'s switch is read once the owner signs in again',
      (tester) async {
    const other = 'someone-else';
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await _untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    expect(api.pendingAuthAccountKey, other,
        reason: 'the precondition: the other account is the commit target');

    await mount(tester);
    expect(attemptReads(), 0, reason: 'no attempt is read for another account');
    expect(find.text(_unavailable), findsOneWidget);

    var restored = false;
    unawaited(api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: _owner, email: 'owner@example.test'))
        .then((_) => restored = true, onError: (_) {}));
    await settle(tester);
    expect(attemptReads(), 1,
        reason: 'the owner signed in again: the attempt is read');
    expect(find.text(_unavailable), findsNothing,
        reason: 'and the screen shows its content again');

    store.release.complete();
    await _untilTrue(tester, () => restored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The message names the control that starts the next attempt, so the card
  // must offer that control: the word on the button is the one the message uses.
  testWidgets('a closed review says to choose Retry, and the card offers Retry',
      (tester) async {
    attemptStatus = _closedReview;
    await mount(tester);
    expect(find.text(_expiredMessage), findsOneWidget,
        reason: 'the closed review says what happened');
    expect(find.text('Retry'), findsOneWidget,
        reason: 'the control the message names is on the card');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The busy flag is the screen's own. A cancel that ends while another
  // account is signed in does not refresh the attempt, so only the flag can
  // clear it; left set, the cancel would stay disabled after the switch back.
  testWidgets(
      'a cancel that ends during another account\'s session leaves the cancel usable',
      (tester) async {
    const other = 'someone-else';
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    cancelGate = Completer<void>();
    await mount(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, _cancelLabel));
    await tester.pump();
    await _untilTrue(
        tester,
        () => requests.any((request) =>
            request.method == 'POST' &&
            request.url.path == '$_attemptPath/attempt-1/cancel'),
        reason: 'the cancel reaches the fake backend');

    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await _untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    await settle(tester);
    expect(find.text(_unavailable), findsOneWidget,
        reason: 'the precondition: the switch blanks the screen');

    // The cancel is answered while the other account is signed in, so its
    // finally block runs with no session of the screen's own.
    cancelGate!.complete();
    await settle(tester);

    var restored = false;
    unawaited(api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: _owner, email: 'owner@example.test'))
        .then((_) => restored = true, onError: (_) {}));
    await settle(tester);
    expect(find.text(_unavailable), findsNothing,
        reason: 'the superseded switch shows the screen its content again');
    final cancel = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, _cancelLabel));
    expect(cancel.onPressed, isNotNull,
        reason: 'the cancel ended, so the artist can use it again');

    store.release.complete();
    await _untilTrue(tester, () => restored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A file transfer is waiting for a chunk when another account signs in, and
  // the owner signs in again while that account still holds the live token. The
  // chunk's answer then arrives, and the next chunk must not go out with the
  // other account's token. The transfer checks the session before each write,
  // and the session is the screen's own only while its token is the live one.
  testWidgets(
      'a transfer answered while another account holds the live token sends no further chunk',
      (tester) async {
    final body = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
    final digest = crypto.sha256.convert(body).toString();
    const otherAccount = 'someone-else';
    final otherToken = AccountSessionFixture.jwt(
        accountId: otherAccount, email: 'other@example.test');
    final ownerToken = AccountSessionFixture.jwt(
        accountId: _owner, email: 'owner@example.test');
    final chunkStarted = Completer<void>();
    final chunkGate = Completer<void>();
    final chunks = <http.Request>[];
    Map<String, dynamic> file(int received) => {
          'id': 'file-1',
          'fileName': 'model.ply',
          'sizeBytes': body.length,
          'receivedBytes': received,
          'sha256': digest,
        };
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      if (request.method == 'GET' && path == _sourcesPath) {
        return _json({
          'maxSourceBytes': 1000,
          'chunkSizeBytes': 4,
          'maxFiles': 5,
          'workspace': {'id': 'ws-1', 'revision': 1, 'files': []},
        });
      }
      if (request.method == 'GET' && path == _attemptPath) {
        return _json(attemptStatus);
      }
      if (request.method == 'POST' && path == '$_sourcesPath/ws-1/files') {
        return _json(file(0));
      }
      if (request.method == 'PUT') {
        chunks.add(request);
        if (!chunkStarted.isCompleted) {
          chunkStarted.complete();
          await chunkGate.future;
          return _json(file(4));
        }
        return _json(file(8));
      }
      return http.Response('{}', 404);
    }));

    // No attempt is active: an active attempt disables the choose control.
    attemptStatus = {'remoteProcessingEnabled': true, 'reconstruction': null};
    await mount(tester,
        pickMedia: () async => [
              SpatialUploadSource(
                name: 'model.ply',
                size: body.length,
                read: (start, end) async => body.sublist(start, end),
              ),
            ]);
    await tester.runAsync(() async {
      await tester.tap(find.text('Choose files or resume upload'));
    });
    await _untilTrue(tester, () => chunkStarted.isCompleted,
        reason: 'the first chunk is in flight');
    expect(chunks, hasLength(1),
        reason: 'the precondition: the first chunk is in flight');

    final otherStore = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: otherStore);
    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await _untilTrue(tester, () => otherStore.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    otherStore.release.complete();
    await _untilTrue(
        tester,
        () =>
            api.authAccountKey == otherAccount && !api.hasPendingAccountSwitch,
        reason: 'the other account is stored and live');

    final ownerStore = HeldSessionCredentialStore(ownerToken);
    api.resetCredentialStoreForTesting(store: ownerStore);
    var ownerRestored = false;
    unawaited(api
        .setAuthToken(ownerToken)
        .then((_) => ownerRestored = true, onError: (_) {}));
    await _untilTrue(tester, () => ownerStore.entered.isCompleted,
        reason: "the owner's credential reaches the store");
    expect(api.pendingAuthAccountKey, _owner,
        reason: 'the precondition: the owner is the commit target');
    expect(api.authAccountKey, otherAccount,
        reason: 'the precondition: the other account holds the live token');

    chunkGate.complete();
    await settle(tester);
    expect(chunks, hasLength(1),
        reason: 'no chunk is sent while the other account holds the token');

    ownerStore.release.complete();
    await _untilTrue(tester, () => ownerRestored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The screen belongs to the account that opened it, not to whoever holds the
  // session when its route is built. A screen opened for another account says
  // that its account has to sign in, and reads nothing for the signed-in one.
  testWidgets(
      'a screen opened for another account reads nothing and says to sign in',
      (tester) async {
    await mount(tester, accountKey: 'someone-else');
    final l10n = AppLocalizations.of(
        tester.element(find.byType(ArtworkSpatialSourceScreen)))!;
    expect(find.text(l10n.spatialAccountSignInRequired), findsOneWidget);
    expect(requests, isEmpty,
        reason: 'nothing is read for the signed-in account on this screen');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// Pumps until [done] holds, for at most about five seconds of real time. Each
/// pass runs real time first, so work the test started in its own zone can
/// finish. A future created in the test zone does not resume inside runAsync,
/// so the test polls for the state it waits on instead.
Future<void> _untilTrue(
  WidgetTester tester,
  bool Function() done, {
  required String reason,
}) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump();
  }
  expect(done(), isTrue, reason: reason);
}
