import 'dart:async';

import 'package:http/http.dart' as http;

/// Called only after a deferred connector failed to load on the web.
Future<bool> walletReloadRequired(
  Object error, {
  String runningRevision = const String.fromEnvironment('KUBUS_WEB_REVISION'),
}) async {
  // dart2js ran the script's success callback but the expected part hash
  // wasn't registered. A network failure alone never reports this condition.
  if (error is DeferredLoadException &&
      RegExp(r'failed: Success callback invoked but parts? \S+ not loaded\.')
          .hasMatch(error.toString())) {
    return true;
  }
  final revision = RegExp(r'^[a-f0-9]{40}$');
  if (!revision.hasMatch(runningRevision)) return false;
  try {
    final response = await http
        .get(Uri.base.resolve('/kubus-web-revision.txt'))
        .timeout(const Duration(seconds: 4));
    final served = response.body.trim();
    return response.statusCode == 200 &&
        revision.hasMatch(served) &&
        served != runningRevision;
  } catch (_) {
    return false;
  }
}
