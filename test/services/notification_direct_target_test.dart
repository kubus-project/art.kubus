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

  test('a direct-message alert opens its conversation, as on dev', () {
    final destination = _tap(<String, Object?>{
      'type': 'direct_message',
      'eventId': 'message-17',
      'conversationId': 'conversation-42',
      'actionUrl': 'app://messages/conversation-42',
      notificationDirectTargetKey: true,
    });
    expect(destination?.kind, AppDestination.messages);
    expect(destination?.id, 'conversation-42');
  });

  test('a conversation id over 128 characters is never routed to', () {
    final destination = _tap(<String, Object?>{
      'type': 'direct_message',
      'conversationId': 'c' * 129,
      'actionUrl': 'app://messages/${'c' * 129}',
      notificationDirectTargetKey: true,
    });
    expect(destination?.uri.path, notificationUpdatesRoutePath);
    expect(destination?.id, isNull);
  });

  test('the web click path for a conversation, and never one from data', () {
    final payload = <String, Object?>{
      'type': 'direct_message',
      'conversationId': 'conversation 42',
      'actionUrl': 'app://messages/conversation%2042',
      notificationDirectTargetKey: true,
    };
    expect(directNotificationWebPath(payload),
        '/messages?conversationId=conversation+42');
    final data = notificationWebData(<String, dynamic>{
      ...payload,
      'clickPath': '//evil.com',
    });
    expect(data['clickPath'], '/messages?conversationId=conversation+42');
    final none = notificationWebData(<String, dynamic>{
      'type': 'follower',
      'actionUrl': 'app://user/u-1',
      'clickPath': '/m/anything',
    });
    expect(none.containsKey('clickPath'), isFalse);
  });

  test('hostile click paths are refused', () {
    for (final hostile in <Object?>[
      '/\\evil.com',
      '//evil.com',
      '/\t/evil.com',
      '/\n/evil.com',
      '/ /evil.com',
      'https://evil.com',
      'javascript:alert(1)',
      'evil.com',
      '',
      null,
      42,
    ]) {
      expect(safeNotificationClickPath(hostile), isNull, reason: '$hostile');
    }
    for (final fine in <String>[
      '/m/marker-1',
      '/m/m%201',
      '/messages?conversationId=c-1',
      '/notifications',
    ]) {
      expect(safeNotificationClickPath(fine), fine);
    }
  });

  test('the click handlers compare origins and share the path rule', () {
    final worker = File('web/notification-click/worker.js').readAsStringSync();
    final helper = File('lib/services/notification_show_helper_web.dart')
        .readAsStringSync();
    // The worker holds the same pattern as the Dart rule, and checks that the
    // resolved URL has this origin before it opens anything.
    final jsPattern = notificationClickPathPattern.replaceAll('/', r'\/');
    expect(worker, contains(jsPattern));
    expect(worker, contains('target.origin === self.location.origin'));
    expect(worker, contains("new URL('/notifications', self.location.origin)"));
    expect(helper, contains('.origin == origin'));
    expect(helper, contains('notificationWebData(data)'));
    expect(helper, contains("location.assign('/notifications')"));
  });

  test('a prepared 3D view opens its own page, not Updates or the work', () {
    final destination = _tap(<String, Object?>{
      'type': 'spatial_scan_offered',
      'artworkId': 'art-1',
      'targetId': 'art-1',
      'targetType': 'artwork',
    });
    expect(destination?.kind, AppDestination.preparedScan);
    expect(destination?.id, 'art-1');
    expect(
        directNotificationWebPath(<String, Object?>{
          'type': 'spatial_scan_offered',
          'targetId': 'art-1',
          'targetType': 'artwork',
        }),
        '/prepared-scan/art-1');
  });

  test('the Updates row of a prepared 3D view opens the same page', () {
    final destination = AppDestination.resolve(<String, Object?>{
      'type': 'spatial_scan_offered',
      'data': <String, Object?>{'artworkId': 'art-1'},
      'targetType': 'artwork',
      'targetId': 'art-1',
    });
    expect(destination.kind, AppDestination.preparedScan);
    expect(destination.id, 'art-1');
  });
}
