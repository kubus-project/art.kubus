import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

BackendApiRequestException _refusal(String? body) => BackendApiRequestException(
      statusCode: 422,
      path: '/api/spatial/reconstructions/attempt-1/mask-review/decisions',
      body: body,
    );

void main() {
  // The machine code a caller compares. Two shapes reach it: the generic error
  // handler's `errorCode`, and the mask review router's `code`, which it uses
  // only for a refusal that names a field. Both must be read, exactly.
  group('BackendApiRequestException.apiCode', () {
    test('reads errorCode, the shape the generic error handler sends', () {
      expect(
        _refusal(
          '{"success":false,"errorCode":"SPATIAL_DRAFT_VARIANTS_NOT_REVIEWED"}',
        ).apiCode,
        'SPATIAL_DRAFT_VARIANTS_NOT_REVIEWED',
      );
    });

    test('reads code, the shape of a mask review refusal that names a field',
        () {
      expect(
        _refusal(
          '{"success":false,"code":"SPATIAL_MASK_REVIEW_DECISION_INVALID","field":"decisionsSha256"}',
        ).apiCode,
        'SPATIAL_MASK_REVIEW_DECISION_INVALID',
      );
    });

    test('prefers errorCode when a body carries both', () {
      expect(
        _refusal('{"errorCode":"FIRST_CODE","code":"SECOND_CODE"}').apiCode,
        'FIRST_CODE',
      );
    });

    test('is null for a body that is not JSON', () {
      expect(_refusal('<html>Bad Gateway</html>').apiCode, isNull);
    });

    test('is null for a missing or blank body', () {
      expect(_refusal(null).apiCode, isNull);
      expect(_refusal('').apiCode, isNull);
      expect(_refusal('   ').apiCode, isNull);
    });

    test('is null for JSON that is not an object', () {
      expect(
          _refusal('["SPATIAL_DRAFT_VARIANTS_NOT_REVIEWED"]').apiCode, isNull);
      expect(_refusal('"SPATIAL_DRAFT_VARIANTS_NOT_REVIEWED"').apiCode, isNull);
    });

    test('is null for an empty, non-string or absent code', () {
      expect(_refusal('{"errorCode":""}').apiCode, isNull);
      expect(_refusal('{"errorCode":42}').apiCode, isNull);
      expect(_refusal('{"code":null}').apiCode, isNull);
      expect(_refusal('{"success":false}').apiCode, isNull);
    });

    test('never reads a message, so a refusal with only text has no code', () {
      expect(
        _refusal(
          '{"success":false,"error":"SPATIAL_DRAFT_VARIANTS_NOT_REVIEWED"}',
        ).apiCode,
        isNull,
      );
    });
  });
}
