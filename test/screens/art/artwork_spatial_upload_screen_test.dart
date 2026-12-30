import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_review_screen.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_upload_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/spatial_upload_source.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/held_session_credential_store.dart';
import '../../support/semantics_tree.dart';
import '../../support/spatial_page_test_harness.dart';

void main() {
  final api = BackendApiService();
  final body = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
  final digest = sha256.convert(body).toString();
  late String token;
  const draftPath = '/api/publications/spatial/drafts/artwork-1';

  http.Response draft(int offset,
          {bool ready = false, String artwork = 'artwork-1'}) =>
      http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'id': 'draft-1',
            'artworkId': artwork,
            'fileName': 'model.ply',
            'format': 'ply',
            'sizeBytes': body.length,
            'receivedBytes': offset,
            'sha256': digest,
            'chunkSizeBytes': 4,
            'state': ready ? 'ready' : 'uploading',
          },
        }),
        200,
      );

  Widget screen(
          [Uint8List? selected,
          String? posterUrl,
          String artwork = 'artwork-1']) =>
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ArtworkSpatialUploadScreen(
          artworkId: artwork,
          accountKey: api.authAccountKey,
          posterUrl: posterUrl,
          pickFile: () async => SpatialUploadSource(
            name: 'model.ply',
            size: body.length,
            read: (start, end) async => (selected ?? body).sublist(start, end),
          ),
        ),
      );

  Future<void> mountPage(WidgetTester tester, Widget page) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(spatialPageTestHarness(
        accountId: 'spatial-upload-owner',
        child: page,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
  }

  // Hashing and the mock transport complete on real async I/O, so a fixed
  // delay races a loaded test runner. Pump until the outcome is observable.
  Future<void> tapResume(WidgetTester tester, bool Function() done) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('Choose the same file'));
    });
    for (var i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    token = AccountSessionFixture.jwt(accountId: 'spatial-upload-owner');
    api.setAuthTokenForTesting(token);
  });

  tearDown(() => api.setAuthTokenForTesting(null));

  testWidgets('resumes a private draft at the authoritative byte offset',
      (tester) async {
    var chunkRequests = 0;
    api.setHttpClient(MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer $token');
      if (request.method == 'GET') {
        expect(request.url.path, draftPath);
        return draft(4);
      }
      if (request.method == 'POST') {
        expect(request.url.path, draftPath);
        expect(jsonDecode(request.body), {
          'fileName': 'model.ply',
          'format': 'ply',
          'sizeBytes': 8,
          'sha256': digest,
        });
        return draft(4);
      }
      expect(request.method, 'PUT');
      expect(request.url.path, '$draftPath/draft-1/chunks/4');
      expect(request.headers['content-type'], 'application/octet-stream');
      expect(request.bodyBytes, body.sublist(4));
      chunkRequests++;
      return draft(8, ready: true);
    }));

    final complete =
        find.text('Upload complete. This model is saved as a private draft.');
    await mountPage(tester, screen());
    await tapResume(
        tester, () => chunkRequests == 1 && complete.evaluate().isNotEmpty);
    expect(chunkRequests, 1);
    expect(complete, findsOneWidget);
  });

  testWidgets('the draft percentage is spoken once', (tester) async {
    api.setHttpClient(MockClient((request) async => draft(4)));
    final semantics = tester.ensureSemantics();
    await mountPage(tester, screen());
    expect([
      for (final node in spokenNodes(tester))
        if (node.value.contains('%') || node.label.contains('%')) node.value,
    ], [
      '50%'
    ]);
    semantics.dispose();
  });

  testWidgets('a token refresh for the same account does not stop the upload',
      (tester) async {
    installEmptySecureStorage();
    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    var chunkRequests = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'GET') return draft(4);
      if (request.method == 'POST') return draft(4);
      expect(request.method, 'PUT');
      chunkRequests++;
      // A same-account refresh commits while the last chunk is in flight. The
      // upload belongs to the same account, so it must still complete.
      await api.setAuthToken(AccountSessionFixture.jwt(
          accountId: 'spatial-upload-owner', email: 'owner@example.test'));
      return draft(8, ready: true);
    }));

    final complete =
        find.text('Upload complete. This model is saved as a private draft.');
    await mountPage(tester, screen());
    await tapResume(
        tester, () => chunkRequests == 1 && complete.evaluate().isNotEmpty);
    expect(chunkRequests, 1);
    expect(complete, findsOneWidget);
  });

  testWidgets('rejects a same-name, same-size replacement before any write',
      (tester) async {
    api.setHttpClient(MockClient((request) async {
      expect(request.method, 'GET');
      return draft(4);
    }));
    final mismatch =
        find.textContaining('remove the draft to upload a different file');
    await mountPage(tester, screen(Uint8List(body.length)));
    await tapResume(tester, () => mismatch.evaluate().isNotEmpty);
    expect(mismatch, findsOneWidget);
  });

  testWidgets('an unavailable server exposes retry instead of upload',
      (tester) async {
    api.setHttpClient(MockClient((_) async => http.Response('{}', 404)));
    await mountPage(tester, screen());
    expect(find.text('Spatial uploads are unavailable on this server.'),
        findsOneWidget);
    expect(find.text('Choose and upload'), findsNothing);
  });

  testWidgets('hands the artwork poster on to the review screen',
      (tester) async {
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path ==
              '/api/publications/spatial/drafts/artwork-poster') {
        return draft(8, ready: true, artwork: 'artwork-poster');
      }
      // A ready draft's page reads whether it was sent already.
      if (request.method == 'GET' &&
          request.url.path ==
              '/api/publications/spatial/drafts/artwork-poster/draft-1/submission') {
        return http.Response(
            jsonEncode({
              'success': true,
              'data': {'submission': null, 'markers': <Object>[]},
            }),
            200);
      }
      return http.Response('{}', 404);
    }));
    await mountPage(tester,
        screen(null, 'https://example.test/cover.jpg', 'artwork-poster'));
    await tester.runAsync(() async {
      await tester.tap(find.text('Preview and submit'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        tester
            .widget<ArtworkSpatialReviewScreen>(
                find.byType(ArtworkSpatialReviewScreen))
            .posterUrl,
        'https://example.test/cover.jpg');
    // Unmount so the review screen's own work ends with the test.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A chunk is in flight when another account signs in, and the owner signs in
  // again while that account still holds the live token. The chunk's answer
  // then arrives with the other account's token live. The screen must send no
  // further write with that token, the create or a chunk, and it must read the
  // draft again once the owner's session is back rather than keep the progress
  // it never read back. Before the write gates followed the live token, the
  // next chunk was sent under the other account's bearer.
  testWidgets(
      'a chunk answered before the owner is signed in again is not followed by a write',
      (tester) async {
    installEmptySecureStorage();
    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    const otherAccount = 'spatial-upload-other';
    final otherToken = AccountSessionFixture.jwt(
        accountId: otherAccount, email: 'other@example.test');
    final ownerToken = AccountSessionFixture.jwt(
        accountId: 'spatial-upload-owner', email: 'owner@example.test');
    final chunkStarted = Completer<void>();
    final chunkGate = Completer<void>();
    final writes = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'GET') {
        return request.url.path == draftPath
            ? draft(0)
            : http.Response('{}', 404);
      }
      writes.add(request);
      if (request.method == 'POST') return draft(0);
      if (!chunkStarted.isCompleted) {
        chunkStarted.complete();
        await chunkGate.future;
        return draft(4);
      }
      return draft(8, ready: true);
    }));

    await mountPage(tester, screen());
    await tapResume(tester, () => chunkStarted.isCompleted);
    expect(writes.where((r) => r.method == 'PUT'), hasLength(1),
        reason: 'the precondition: the first chunk is in flight');
    final writesBefore = writes.length;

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
    expect(api.pendingAuthAccountKey, 'spatial-upload-owner',
        reason: 'the precondition: the owner is the commit target');
    expect(api.authAccountKey, isEmpty,
        reason: 'the precondition: the other account has left and the owner '
            'is not in yet');

    chunkGate.complete();
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(writes.length, writesBefore,
        reason: 'no write is sent before the owner is signed in again');

    ownerStore.release.complete();
    await _untilTrue(tester, () => ownerRestored,
        reason: 'the owner is stored once the held save has returned');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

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
