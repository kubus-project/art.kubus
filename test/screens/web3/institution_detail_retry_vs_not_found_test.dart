import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

const _institutionId = 'wave30-recovery-gallery';
const _institutionName = 'Recovery Gallery';
const _missingInstitutionId = 'wave30-missing-gallery';

Map<String, Object?> _institutionPayload() => {
      'id': _institutionId,
      'name': _institutionName,
      'description': 'A synthetic public institution fixture.',
      'type': 'gallery',
      'address': 'Main Street 1, Ljubljana',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': '',
      'website': 'https://example.test',
      'imageUrls': <String>[],
      'disciplines': [
        {'code': 'painting', 'labelEn': 'Painting', 'labelSl': 'Slikarstvo'},
      ],
      'stats': {
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': false,
      'createdAt': '2026-07-01T10:00:00.000Z',
    };

http.Response _json(Object body, {int statusCode = 200}) => http.Response(
      jsonEncode(body),
      statusCode,
      headers: const <String, String>{'content-type': 'application/json'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets(
    'a temporary detail failure can retry into the real institution record',
    (tester) async {
      var detailRequests = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/institutions') {
          return _json({'success': true, 'institutions': <Object>[]});
        }
        if (request.url.path == '/api/events') {
          return _json({
            'success': true,
            'data': {'events': <Object>[]},
          });
        }
        if (request.url.path == '/api/institutions/$_institutionId') {
          detailRequests++;
          if (detailRequests == 1) {
            return _json({'error': 'temporarily unavailable'}, statusCode: 503);
          }
          return _json({
            'success': true,
            'institution': _institutionPayload(),
          });
        }
        return _json({'error': 'not found'}, statusCode: 404);
      }));

      final renderErrors = await pumpProductSurface(
        tester,
        child: const InstitutionDetailScreen(institutionId: _institutionId),
      );
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(InstitutionDetailScreen)),
      )!;
      expect(detailRequests, 1);
      expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
      expect(find.byType(PublicEntityNotFoundWords), findsNothing);
      expect(find.text(_institutionName), findsNothing);

      await tester.tap(find.text(l10n.commonRetry));
      await tester.pumpAndSettle();

      expect(detailRequests, 2);
      expect(find.text(_institutionName), findsOneWidget);
      expect(find.text(l10n.stateReadFailedTitle), findsNothing);
      expect(find.byType(PublicEntityNotFoundWords), findsNothing);
      expect(renderErrors, isEmpty);
    },
  );

  testWidgets('the API 404 remains the institution not-found state',
      (tester) async {
    var detailRequests = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/institutions') {
        return _json({'success': true, 'institutions': <Object>[]});
      }
      if (request.url.path == '/api/events') {
        return _json({
          'success': true,
          'data': {'events': <Object>[]},
        });
      }
      if (request.url.path == '/api/institutions/$_missingInstitutionId') {
        detailRequests++;
        return _json({'error': 'not found'}, statusCode: 404);
      }
      return _json({'error': 'not found'}, statusCode: 404);
    }));

    final renderErrors = await pumpProductSurface(
      tester,
      child: const InstitutionDetailScreen(
        institutionId: _missingInstitutionId,
      ),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(InstitutionDetailScreen)),
    )!;
    expect(detailRequests, 1);
    expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);
    expect(renderErrors, isEmpty);
  });
}
