import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/notification_handler.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'direct-message tap opens Updates without a conversation route ID',
    () {
      final handler = NotificationHandler();
      ResolvedDestination? destination;
      handler.onNavigate = (value) => destination = value;

      handler.handleNotificationPayloadForTesting(
        jsonEncode(<String, Object?>{
          'type': 'direct_message',
          'eventId': 'message-17',
          'actionUrl': 'app://messages/conversation-42',
        }),
      );

      expect(destination?.kind, AppDestination.ordinary);
      expect(destination?.uri.path, notificationUpdatesRoutePath);
      expect(destination?.id, isNull);
      expect(destination?.messageEventId, isNull);
      handler.onNavigate = null;
    },
  );

  test(
    'terminated-app notification tap waits until a route listener attaches',
    () async {
      final service = PushNotificationService();
      const payload = '{"type":"direct_message","conversationId":"c-1"}';
      final received = <String>[];
      void listener(String value) => received.add(value);

      service.queueLaunchTapForTesting(payload);
      expect(received, isEmpty);

      service.addOnNotificationTapListener(listener);
      await Future<void>.delayed(Duration.zero);
      expect(received, <String>[payload]);

      service.removeOnNotificationTapListener(listener);
    },
  );

  test('oversized conversation IDs still open Updates without routing to them',
      () {
    final handler = NotificationHandler();
    final routes = <ResolvedDestination>[];
    handler.onNavigate = routes.add;

    handler.handleNotificationPayloadForTesting(
      jsonEncode(<String, Object?>{
        'type': 'direct_message',
        'conversationId': List<String>.filled(129, 'c').join(),
      }),
    );

    expect(routes, hasLength(1));
    expect(routes.single.uri.path, notificationUpdatesRoutePath);
    expect(routes.single.id, isNull);
    handler.onNavigate = null;
  });
}
