import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/media_upload_optimizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as image_lib;
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _jpegFixture() {
  final image = image_lib.Image(width: 900, height: 700);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      image.setPixelRgb(
        x,
        y,
        (x * 19 + y * 5) % 256,
        (x * 7 + y * 23) % 256,
        (x * 13 + y * 11) % 256,
      );
    }
  }
  return Uint8List.fromList(image_lib.encodeJpg(image, quality: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('token');
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService()
        .setMediaUploadOptimizerForTesting(const MediaUploadOptimizer());
    BackendApiService().setAuthTokenForTesting(null);
  });

  test('uploadFile sends optimized bytes and compression metadata', () async {
    final original = _jpegFixture();
    late String body;

    BackendApiService().setHttpClient(
      MockClient((request) async {
        expect(request.url.path, '/api/upload');
        body = latin1.decode(request.bodyBytes);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'relativeUrl': '/uploads/cover.jpg'}
          }),
          200,
        );
      }),
    );

    final result = await BackendApiService().uploadFile(
      fileBytes: original,
      fileName: 'cover.jpg',
      fileType: 'image',
      metadata: const <String, String>{'source': 'test'},
      compressionPolicy: const UploadCompressionPolicyDto(
        imageMinBytes: 1,
        maxImageDimension: 180,
        imageQuality: 35,
      ),
    );

    expect(result['uploadedUrl'], '/uploads/cover.jpg');
    expect(
      BackendApiService().lastMultipartTimeoutForTesting,
      AppConfig.uploadRequestTimeout,
    );
    expect(
      BackendApiService().lastMultipartTimeoutForTesting,
      isNot(AppConfig.requestTimeout),
    );
    expect(body, contains('clientCompressionApplied'));
    expect(body, contains('true'));
    expect(body, contains('clientCompressionOriginalBytes'));
    expect(body, contains('clientCompressionFinalBytes'));
  });

  test('uploadFile compress false sends original bytes metadata', () async {
    final original = _jpegFixture();
    late String body;

    BackendApiService().setHttpClient(
      MockClient((request) async {
        body = latin1.decode(request.bodyBytes);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'relativeUrl': '/uploads/original.jpg'}
          }),
          200,
        );
      }),
    );

    await BackendApiService().uploadFile(
      fileBytes: original,
      fileName: 'original.jpg',
      fileType: 'image',
      compress: false,
    );

    expect(body, contains('clientCompressionApplied'));
    expect(body, contains('false'));
    expect(body, contains('disabled_by_caller'));
  });

  test('uploadFile preserves PNG MIME when compression is skipped', () async {
    late String body;

    BackendApiService().setHttpClient(
      MockClient((request) async {
        body = latin1.decode(request.bodyBytes);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'relativeUrl': '/uploads/cover.png'}
          }),
          200,
        );
      }),
    );

    await BackendApiService().uploadFile(
      fileBytes: <int>[0x89, 0x50, 0x4e, 0x47],
      fileName: 'cover.png',
      fileType: 'image/png',
      compressionPolicy: const UploadCompressionPolicyDto(
        imageMinBytes: 1024,
      ),
    );

    expect(body, contains('filename="cover.png"'));
    expect(body.toLowerCase(), contains('content-type: image/png'));
    expect(
      body.toLowerCase(),
      isNot(contains('content-type: application/octet-stream')),
    );
  });

  test('uploadFile forwards normalized target storage to backend', () async {
    late String body;

    BackendApiService().setHttpClient(
      MockClient((request) async {
        body = latin1.decode(request.bodyBytes);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'relativeUrl': '/uploads/model.glb'}
          }),
          200,
        );
      }),
    );

    await BackendApiService().uploadFile(
      fileBytes: <int>[1, 2, 3],
      fileName: 'model.glb',
      fileType: 'model',
      targetStorage: 'both',
      compress: false,
    );

    expect(body, contains('targetStorage'));
    expect(body, contains('hybrid'));
  });

  test('uploadAvatarToProfile sends one request to the configured API host',
      () async {
    final requestHosts = <String>[];

    BackendApiService().setHttpClient(
      MockClient((request) async {
        expect(request.url.path, '/api/profiles/avatars');
        requestHosts.add(request.url.host);
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{'avatar': '/uploads/avatar.png'},
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    final result = await BackendApiService().uploadAvatarToProfile(
      fileBytes: <int>[1, 2, 3],
      fileName: 'avatar.png',
      fileType: 'image/png',
      compress: false,
    );

    expect(result['uploadedUrl'], '/uploads/avatar.png');
    expect(
      BackendApiService().lastMultipartTimeoutForTesting,
      AppConfig.uploadRequestTimeout,
    );
    expect(requestHosts, <String>[Uri.parse(AppConfig.baseApiUrl).host]);
  });

  test('uploads surface a read-only API error after one primary request each',
      () async {
    final requestHosts = <String>[];
    final primaryHost = Uri.parse(AppConfig.baseApiUrl).host;

    BackendApiService().setHttpClient(
      MockClient((request) async {
        requestHosts.add(request.url.host);
        expect(request.url.path, anyOf('/api/upload', '/api/profiles/avatars'));
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': false,
            'error': 'API is not writable',
            'code': 'NODE_NOT_WRITABLE',
            // A server hint cannot choose where an upload is sent.
            'preferredWriteBaseUrl': 'https://other.example.test',
            'nodeApiBaseUrl': 'https://other.example.test',
          }),
          503,
          headers: const <String, String>{
            'content-type': 'application/json',
          },
        );
      }),
    );

    final service = BackendApiService();
    await expectLater(
      service.uploadFile(
        fileBytes: <int>[1, 2, 3],
        fileName: 'cover.png',
        fileType: 'image/png',
        compress: false,
      ),
      throwsA(isA<BackendApiRequestException>()
          .having((error) => error.statusCode, 'statusCode', 503)
          .having(
              (error) => error.body, 'body', contains('NODE_NOT_WRITABLE'))),
    );
    await expectLater(
      service.uploadAvatarToProfile(
        fileBytes: <int>[1, 2, 3],
        fileName: 'avatar.png',
        fileType: 'image/png',
        compress: false,
      ),
      throwsA(isA<BackendApiRequestException>()
          .having((error) => error.statusCode, 'statusCode', 503)
          .having(
              (error) => error.body, 'body', contains('NODE_NOT_WRITABLE'))),
    );
    expect(requestHosts, <String>[primaryHost, primaryHost]);
  });

  test('uploadFile keeps 429 retry behavior', () async {
    var attempts = 0;

    BackendApiService().setHttpClient(
      MockClient((request) async {
        attempts++;
        if (attempts == 1) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': false,
              'error': 'rate limited',
            }),
            429,
            headers: const <String, String>{
              'retry-after': '0',
              'content-type': 'application/json',
            },
          );
        }
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{'relativeUrl': '/uploads/retry.png'},
          }),
          200,
          headers: const <String, String>{
            'content-type': 'application/json',
          },
        );
      }),
    );

    final result = await BackendApiService().uploadFile(
      fileBytes: <int>[1, 2, 3],
      fileName: 'retry.png',
      fileType: 'image/png',
      compress: false,
    );

    expect(result['uploadedUrl'], '/uploads/retry.png');
    expect(attempts, 2);
  });

  test('uploadFile timeout throws without helper retry loop', () async {
    var attempts = 0;

    BackendApiService().setHttpClient(
      MockClient((request) async {
        attempts++;
        throw TimeoutException('upload timed out');
      }),
    );

    await expectLater(
      BackendApiService().uploadFile(
        fileBytes: <int>[1, 2, 3],
        fileName: 'timeout.png',
        fileType: 'image/png',
        compress: false,
      ),
      throwsA(isA<TimeoutException>()),
    );
    expect(attempts, 1);
  });

  test('an upload answer with a null relativeUrl still finds its url',
      () async {
    BackendApiService().setHttpClient(
      MockClient((request) async => http.Response(
            jsonEncode({
              'success': true,
              'data': {'relativeUrl': null, 'url': '/uploads/only-url.jpg'}
            }),
            200,
          )),
    );

    final result = await BackendApiService().uploadFile(
      fileBytes: <int>[1, 2, 3],
      fileName: 'a.bin',
      fileType: 'file',
      compress: false,
    );

    expect(result['uploadedUrl'], '/uploads/only-url.jpg');
  });
}
