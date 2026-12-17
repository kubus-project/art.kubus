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
  return takeover;
}

void main() {
  // Other tests in this file share the backend singleton, so every test puts
  // back a plain client once it is done.
  tearDown(() => BackendApiService().setHttpClient(http.Client()));

  testWidgets(
    'a 404 for the post is a not-found takeover, not a failed one',
    (tester) async {
      final takeover = await _pumpPost(tester, status: 404);
      addTearDown(takeover.dispose);

      expect(takeover.isResolvedNotFound, isTrue);
      expect(takeover.isFailed, isFalse);
      // A removed post shows the owner's copy, not the failed load, and no retry (ruling 27).
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.text(l10n.postDetailLoadPostFailedMessage), findsNothing);
    },
  );

  testWidgets(
    'another failure of the post read is a failed takeover',
    (tester) async {
      final takeover = await _pumpPost(tester, status: 500);
      addTearDown(takeover.dispose);

      expect(takeover.isFailed, isTrue);
      expect(takeover.isResolvedNotFound, isFalse);
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(find.byType(PublicEntityNotFoundBody), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.text(l10n.postDetailLoadPostFailedMessage), findsOneWidget);
    },
  );
}
