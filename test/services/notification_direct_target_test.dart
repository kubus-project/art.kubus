import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/notification_direct_target.dart';
import 'package:art_kubus/services/notification_handler.dart';
import 'package:flutter_test/flutter_test.dart';

ResolvedDestination? _tap(Map<String, Object?> payload) {
  final handler = NotificationHandler();
  ResolvedDestination? destination;
  handler.onNavigate = (value) => destination = value;
  handler.handleNotificationPayloadForTesting(jsonEncode(payload));
  handler.onNavigate = null;
  return destination;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a nearby-artwork alert opens its marker, not Updates', () {
    final destination = _tap(<String, Object?>{
      'type': 'ar_proximity',
      'markerId': 'marker-7',
      'artworkId': 'artwork-3',
      'actionUrl': 'app://artwork/artwork-3',
    });
    expect(destination?.kind, AppDestination.marker);
    expect(destination?.id, 'marker-7');
    expect(destination?.uri.path, isNot(notificationUpdatesRoutePath));
  });

  test('a nearby-artwork alert with no marker id falls back to Updates', () {
    for (final id in <Object?>[null, '', '  ', 'x' * 129]) {
      final destination = _tap(<String, Object?>{
        'type': 'ar_proximity',
        'markerId': id,
      });
      expect(destination?.uri.path, notificationUpdatesRoutePath);
      expect(destination?.id, isNull);
    }
  });

  test('alerts that have a row still open Updates', () {
    for (final payload in <Map<String, Object?>>[
      {'type': 'direct_message', 'conversationId': 'c-1'},
      {'type': 'follower', 'userId': 'u-1', 'actionUrl': 'app://user/u-1'},
      {
        'type': 'nft_minting',
        'artworkId': 'a-1',
        'actionUrl': 'app://artwork/a-1'
      },
      {'type': 'trading', 'tradeId': 't-1', 'actionUrl': 'app://trade/t-1'},
    ]) {
      final destination = _tap(payload);
      expect(destination?.uri.path, notificationUpdatesRoutePath,
          reason: '$payload');
      expect(destination?.id, isNull);
    }
  });

  test('alerts made only on this device keep their own target', () {
    final minting = _tap(<String, Object?>{
      'type': 'nft_minting',
      'artworkId': 'a-1',
      'status': 'success',
      'actionUrl': 'app://artwork/a-1',
      notificationDirectTargetKey: true,
    });
    expect(minting?.id, 'a-1');
    expect(minting?.uri.path, isNot(notificationUpdatesRoutePath));

    final trading = _tap(<String, Object?>{
      'type': 'trading',
      'tradeId': 't-1',
      'actionUrl': 'app://trade/t-1',
      notificationDirectTargetKey: true,
    });
    expect(trading?.kind, AppDestination.marketplace);
  });

  test('web clicks: the marker path for nearby alerts, Updates otherwise', () {
    expect(
      directNotificationWebPath(
          <String, Object?>{'type': 'ar_proximity', 'markerId': 'm 1'}),
      '/m/m%201',
    );
    expect(
      directNotificationWebPath(<String, Object?>{
        'type': 'follower',
        'actionUrl': 'app://user/u-1',
      }),
      isNull,
    );
    expect(
      directNotificationWebPath(<String, Object?>{
        'type': 'ar_proximity',
        'markerId': '',
      }),
      isNull,
    );
  });

  test('the web click handlers carry the target path and keep the default', () {
    final worker = File('web/notification-click/worker.js').readAsStringSync();
    final helper = File('lib/services/notification_show_helper_web.dart')
        .readAsStringSync();
    expect(worker, contains('clickPath'));
    expect(worker, contains("new URL('/notifications', self.location.origin)"));
    expect(helper, contains("'clickPath'"));
    expect(helper, contains("location.assign('/notifications')"));
  });
}
