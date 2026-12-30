import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import '../../support/product_surface_harness.dart';

const _postId = 'post-public-1';

/// Renders a public post entry whose post read answers [status] and returns the
/// takeover provider it signals.
Future<PublicEntityTakeoverProvider> _pumpPost(
  WidgetTester tester, {
  required int status,
}) async {
  final takeover = PublicEntityTakeoverProvider()
    ..seed(
      initialUri: Uri.parse('/en/posts/$_postId'),
      target: ShareDeepLinkTarget(
        type: ShareEntityType.post,
        id: _postId,
        localeCode: 'en',
      ),
    );
  BackendApiService().setHttpClient(
    MockClient(
      (request) async => http.Response(
        '{"success":false,"error":"not available"}',
        status,
        headers: const {'content-type': 'application/json'},
      ),
    ),
  );

  // pumpProductSurface restores FlutterError.onError itself. This test keeps
  // the screen's own error handling and reads the outcome after the settle.
  final prior = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: const PostDetailScreen(postId: _postId),
    extraProviders: [
      ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
        value: takeover,
      ),
    ],
  );
  FlutterError.onError = prior;
  await letSessionReadsAnswer(tester);
  return takeover;
}

void main() {
  // Other tests in this file share the backend singleton, so every test puts
  // back a plain client once it is done.
  tearDown(() => BackendApiService().setHttpClient(http.Client()));

  testWidgets('a 404 for the post is a not-found takeover, not a failed one', (
    tester,
  ) async {
    final takeover = await _pumpPost(tester, status: 404);
    addTearDown(takeover.dispose);

    expect(takeover.isResolvedNotFound, isTrue);
    expect(takeover.isFailed, isFalse);
    // A removed post shows the owner's copy, not the failed load, and no retry (ruling 27).
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text(l10n.postDetailLoadPostFailedMessage), findsNothing);
  });

  testWidgets('another failure of the post read is a failed takeover', (
    tester,
  ) async {
    final takeover = await _pumpPost(tester, status: 500);
    addTearDown(takeover.dispose);

    expect(takeover.isFailed, isTrue);
    expect(takeover.isResolvedNotFound, isFalse);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(PublicEntityNotFoundWords), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
  });

  testWidgets('a failed post read says it did not load and Retry reads again', (
    tester,
  ) async {
    var postReads = 0;
    var retryStarted = false;
    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/api/community/posts/$_postId') {
          postReads++;
          if (!retryStarted) {
            return http.Response(
              '{"success":false,"error":"unavailable"}',
              500,
              headers: const {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '{"success":true,"data":{"id":"$_postId",'
            '"authorName":"Ana","content":"Loaded after retry",'
            '"createdAt":"2026-12-20T12:00:00.000Z"}}',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/community/posts/$_postId/comments') {
          return http.Response(
            '{"success":true,"data":[]}',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );
    final takeover = PublicEntityTakeoverProvider()
      ..seed(
        initialUri: Uri.parse('/en/posts/$_postId'),
        target: ShareDeepLinkTarget(
          type: ShareEntityType.post,
          id: _postId,
          localeCode: 'en',
        ),
      );
    addTearDown(takeover.dispose);

    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const PostDetailScreen(postId: _postId),
      extraProviders: [
        ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
          value: takeover,
        ),
      ],
    );
    FlutterError.onError = prior;
    await letSessionReadsAnswer(tester);
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    final readsBeforeRetry = postReads;
    expect(readsBeforeRetry, greaterThan(0));
    expect(takeover.isFailed, isTrue);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.postDetailLoadPostFailedMessage), findsNothing);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text('Loaded after retry'), findsNothing);

    final retry = find.text(l10n.commonRetry);
    final gesture = await tester.startGesture(tester.getCenter(retry));
    // Keep every automatic or duplicate initial read failing. The answer only
    // changes once this press is in progress, before the tap is delivered.
    retryStarted = true;
    await gesture.up();
    await letSessionReadsAnswer(tester);
    await tester.pumpAndSettle();

    expect(postReads, greaterThan(readsBeforeRetry));
    expect(find.text('Loaded after retry'), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
