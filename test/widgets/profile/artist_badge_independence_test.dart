import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_fixtures.dart';
import '../../support/profile_screen_harness.dart';

// The artist role marks an artist capability; the verified seal marks separately evidenced
// identity. A walletless approved artist must show the first without the second, and neither may
// depend on a wallet being linked.
void main() {
  group('the artist role is independent of identity verification', () {
    for (final (label, isArtist, isVerified) in const <(String, bool, bool)>[
      ('an unverified artist shows the role and no verified seal', true, false),
      ('a verified non-artist shows the seal and no artist role', false, true),
      ('a generic profile shows neither', false, false),
    ]) {
      testWidgets(label, (tester) async {
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.mobilePublic,
          user: ProfileFixtures.user(
            isArtist: isArtist,
            isVerified: isVerified,
          ),
        );
        final meta = find.byKey(const ValueKey<String>('profile-opening-meta'));
        final l10n = AppLocalizations.of(tester.element(meta))!;
        expect(
          find.descendant(
              of: meta, matching: find.textContaining(l10n.peopleRoleArtist)),
          isArtist ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('profile_verified_seal')),
          isVerified ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  group('public profile payload of a walletless artist', () {
    // Shape returned by GET /api/profiles/:id for an approved, walletless, unverified artist.
    const payload = <String, dynamic>{
      'id': '8c03b35a-a4d6-4c08-95fc-503c879fbc45',
      'userId': 'e10d1421-019f-481a-8065-637f1fad53ed',
      'walletAddress': null,
      'username': 'damjan_stevovic',
      'displayName': 'Damjan Stevović',
      'isArtist': true,
      'isVerified': false,
      'isInstitution': false,
    };

    test('keeps isArtist true with no wallet (camelCase and snake_case)', () {
      final camel = UserProfile.fromJson(payload);
      expect(camel.isArtist, isTrue);
      expect(camel.walletAddress, isEmpty);
      expect(camel.userId, 'e10d1421-019f-481a-8065-637f1fad53ed');

      final snake = UserProfile.fromJson(<String, dynamic>{
        'id': payload['id'],
        'user_id': payload['userId'],
        'username': payload['username'],
        'display_name': payload['displayName'],
        'is_artist': true,
      });
      expect(snake.isArtist, isTrue);
      expect(snake.walletAddress, isEmpty);
    });

    test('a generic profile stays generic', () {
      final generic = UserProfile.fromJson(<String, dynamic>{
        ...payload,
        'isArtist': false,
      });
      expect(generic.isArtist, isFalse);
    });
  });
}
