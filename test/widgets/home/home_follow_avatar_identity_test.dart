import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _account = 'cafed00d-0000-4000-8000-0123456789ab';
const _profile = 'deadbeef-0000-4000-8000-0123456789ab';
const _wallet = '0x1111111111111111111111111111111111111111';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Follow and profile payloads share the canonical fallback identity', () {
    final follow = homeFollowIdentity(
      const <String, dynamic>{
        'user_id': _account,
        'wallet_address': _wallet,
        'display_name': 'Teja Golob',
      },
      fallbackLabel: 'Unknown user',
    );
    final profile = ProfileIdentityData.fromProfileMap(
      const <String, dynamic>{
        'id': _profile,
        'userId': _account,
        'walletAddress': _wallet,
        'displayName': 'Teja Golob',
      },
      fallbackLabel: 'Unknown user',
    );

    expect(follow.navigationIdentifier, profile.navigationIdentifier);
    expect(follow.walletSeed, profile.walletSeed);
    expect(follow.avatarUrl, isNull);
  });

  test('Follow identity keeps a real photo while normalizing its fallback', () {
    const photo = 'https://images.example.test/teja.png';
    final identity = homeFollowIdentity(
      const <String, dynamic>{
        'userId': _account,
        'walletAddress': _wallet,
        'displayName': 'Teja Golob',
        'avatarUrl': photo,
      },
      fallbackLabel: 'Unknown user',
    );

    expect(identity.avatarUrl, photo);
    final portrait = HomeIdentityPortrait.fromIdentity(identity);
    expect(portrait.subjectId, _account);
    expect(portrait.wallet, _wallet);
    expect(portrait.avatarUrl, photo);
  });

  testWidgets('equivalent Follow and profile identities draw the same fallback',
      (tester) async {
    final follow = homeFollowIdentity(
      const <String, dynamic>{
        'userId': _account,
        'walletAddress': _wallet,
        'displayName': 'Teja Golob',
      },
      fallbackLabel: 'Unknown user',
    );
    final profile = ProfileIdentityData.fromProfileMap(
      const <String, dynamic>{
        'id': _profile,
        'userId': _account,
        'walletAddress': _wallet,
        'displayName': 'Teja Golob',
      },
      fallbackLabel: 'Unknown user',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            HomeIdentityPortrait.fromIdentity(follow),
            KubusIdentityAvatar.fromIdentity(
              profile,
              fetchMissingAvatar: false,
              enableProfileNavigation: false,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    final portraits = tester
        .widgetList<DefaultPortrait>(find.byType(DefaultPortrait))
        .toList();
    expect(portraits, hasLength(2));
    expect(
        portraits.map((portrait) => portrait.subjectId), [_account, _account]);
  });
}
