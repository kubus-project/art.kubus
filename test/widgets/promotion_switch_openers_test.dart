import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const openers = <String>[
    'lib/screens/events/event_detail_screen.dart',
    'lib/screens/events/exhibition_detail_screen.dart',
    'lib/screens/web3/artist/artist_studio.dart',
    'lib/screens/web3/artist/artist_portfolio_screen.dart',
    'lib/screens/web3/institution/institution_hub.dart',
  ];

  for (final path in openers) {
    test('$path checks the promotion switch before opening the builder', () {
      final source = File(path).readAsStringSync();
      final call = source.indexOf('showPromotionBuilderSheet(');

      expect(call, greaterThanOrEqualTo(0));
      final start = call > 1200 ? call - 1200 : 0;
      expect(
        source.substring(start, call),
        contains('isOpen'),
        reason: 'The builder call must stay behind the server switch.',
      );
    });
  }

  test('closed request history stays in the Studio and institution Hub', () {
    final studio =
        File('lib/screens/web3/artist/artist_studio.dart').readAsStringSync();
    final hub = File('lib/screens/web3/institution/institution_hub.dart')
        .readAsStringSync();

    expect(studio, contains('promotionRequestsOnly'));
    expect(studio, contains('requestsOnly: true'));
    expect(hub, contains('hasOwnPromotionRequests'));
    expect(hub, contains('requestsOnly: true'));

    for (final path in <String>[
      'lib/screens/events/event_detail_screen.dart',
      'lib/screens/events/exhibition_detail_screen.dart',
      'lib/screens/web3/artist/artist_portfolio_screen.dart',
    ]) {
      expect(
          File(path).readAsStringSync(), isNot(contains('requestsOnly: true')));
    }
  });
}
