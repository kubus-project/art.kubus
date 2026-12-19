import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web notification click routes are in the interactive manifest',
      () async {
    final manifest = jsonDecode(
      await File('web/web_interactive_routes.json').readAsString(),
    ) as Map<String, dynamic>;
    final worker =
        await File('web/notification-click/worker.js').readAsString();
    final inPageHandler =
        await File('lib/services/notification_show_helper_web.dart')
            .readAsString();

    final workerRoutes = RegExp(r"new URL\(\s*'(/[^']+)'\s*,")
        .allMatches(worker)
        .map((match) => match[1]!);
    final inPageRoutes = RegExp(r"location\.assign\(\s*'(/[^']+)'\s*\)")
        .allMatches(inPageHandler)
        .map((match) => match[1]!);
    final clickRoutes = <String>{...workerRoutes, ...inPageRoutes};

    expect(workerRoutes, isNotEmpty,
        reason: 'the service worker notification click route must be found');
    expect(inPageRoutes, isNotEmpty,
        reason: 'the in-page notification click route must be found');

    final manifestRoutes = (manifest['routes'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map((route) => route['path'] as String)
        .toSet();
    for (final route in clickRoutes) {
      expect(
        manifestRoutes,
        contains(route),
        reason: 'notification click route $route must be refresh-safe',
      );
    }
  });
}
