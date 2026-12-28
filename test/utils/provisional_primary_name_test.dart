import 'package:art_kubus/utils/user_identity_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserIdentityDisplayUtils provisional primary name', () {
    test('keeps a visible display name over a provisional username', () {
      final identity = UserIdentityDisplayUtils.fromProfileMap({
        'displayName': 'Ari Artist',
        'username': 'user_9f3a2b',
      });

      expect(identity.name, 'Ari Artist');
      expect(identity.username, 'user_9f3a2b');
      expect(identity.handle, isNull);
    });

    test('does not use a provisional username as a missing primary name', () {
      final identity = UserIdentityDisplayUtils.fromProfileMap({
        'username': 'user_9f3a2b',
      });

      expect(identity.name, 'Unknown artist');
      expect(identity.username, isNull);
      expect(identity.handle, isNull);
    });

    test(
      'preserves accepted Unicode usernames as primary names and handles',
      () {
        final identity = UserIdentityDisplayUtils.fromProfileMap({
          'username': 'Ren\u00e9e',
        });

        expect(identity.name, 'Ren\u00e9e');
        expect(identity.username, 'Ren\u00e9e');
        expect(identity.handle, '@Ren\u00e9e');
      },
    );

    test('retains a user_ username field beside its visible display name', () {
      final identity = UserIdentityDisplayUtils.fromProfileMap({
        'displayName': 'User Artist',
        'username': 'user_artist',
      });

      expect(identity.name, 'User Artist');
      expect(identity.username, 'user_artist');
      expect(identity.handle, isNull);
    });
  });
}
