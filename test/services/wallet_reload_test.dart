import 'dart:async';

import 'package:art_kubus/services/wallet_reload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const running = '0123456789abcdef0123456789abcdef01234567';
  const next = '89abcdef0123456789abcdef0123456789abcdef';
  final blocked =
      DeferredLoadException('Loading wallet.part.js failed: network error');

  test('a blocked connector requires reload only for a changed web revision',
      () async {
    for (final (status, body, expected) in [
      (200, running, false),
      (200, '$next\n', true),
      (200, '<html>error</html>', false),
      (503, next, false),
      (0, '', false),
    ]) {
      Uri? requestUrl;
      final reload = await http.runWithClient(
        () => walletReloadRequired(blocked, runningRevision: running),
        () => MockClient((request) async {
          requestUrl = request.url;
          if (status == 0) throw http.ClientException('offline');
          return http.Response(body, status);
        }),
      );
      expect(requestUrl, Uri.base.resolve('/kubus-web-revision.txt'));
      expect(reload, expected);
    }
  });

  test(
      'the deferred loader detected incompatible bytes even without a revision',
      () async {
    final incompatible = DeferredLoadException(
      'Loading wallet.part.js failed: Success callback invoked but part wallet.part.js not loaded.\nContext: ',
    );
    expect(await walletReloadRequired(incompatible, runningRevision: ''), true);
    expect(await walletReloadRequired(blocked, runningRevision: ''), false);
  });
}
