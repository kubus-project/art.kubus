import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('works the answer leaves out are gone, not a read failure', () async {
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      expect(request.url.path, '/api/artworks');
      expect(request.url.queryParameters['ids'], 'gone-artwork');
      return http.Response(
        '{"success":true,"data":[]}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    }));
    final provider = ArtworkProvider(backendApi: api);
    addTearDown(provider.dispose);
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    var failures = 0;

    final missing = await provider.fetchArtworksByIds(
      const ['gone-artwork'],
      onReadFailure: () => failures++,
    );

    expect(missing, {'gone-artwork'});
    expect(failures, 0);
  });
}
