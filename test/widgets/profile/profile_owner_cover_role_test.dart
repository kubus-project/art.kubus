import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/detail/profile_identity_block.dart';
import 'package:art_kubus/widgets/profile/profile_cover_field.dart';
import 'package:art_kubus/widgets/profile/profile_identity_hero.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_fixtures.dart';
import '../../support/profile_screen_harness.dart';
import '../../support/verification_fixtures.dart';

Future<void> _pumpOwnerProfile(
  WidgetTester tester, {
  bool userIsArtist = false,
  bool userIsInstitution = false,
  String? approvedRole,
  String? coverImageUrl,
}) async {
  await pumpProfileSurface(
    tester,
    surface: ProfileSurface.mobileOwner,
    user: ProfileFixtures.user(
      isArtist: userIsArtist,
      isInstitution: userIsInstitution,
      coverImageUrl: coverImageUrl,
    ),
    accountVerification: approvedRole == null
        ? null
        : await readyVerificationProvider(
            verificationState(
              accountId: ProfileFixtures.wallet,
              artist: approvedRole == 'artist',
              institutionIds:
                  approvedRole == 'institution' ? const ['inst-1'] : const [],
            ),
          ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  group(
      'mobile owner identity uses the resolved role without a cover placeholder',
      () {
    for (final (label, userIsArtist, userIsInstitution, approvedRole) in const [
      ('ordinary account', false, false, null),
      ('artist flag on currentUser', true, false, null),
      ('institution flag on currentUser', false, true, null),
      (
        'approved artist before currentUser synchronises',
        false,
        false,
        'artist'
      ),
      (
        'approved institution before currentUser synchronises',
        false,
        false,
        'institution'
      ),
    ]) {
      testWidgets(label, (tester) async {
        await _pumpOwnerProfile(
          tester,
          userIsArtist: userIsArtist,
          userIsInstitution: userIsInstitution,
          approvedRole: approvedRole,
        );
        final identity = tester.widget<ProfileIdentityBlock>(
          find.byType(ProfileIdentityBlock),
        );
        expect(identity.isArtist, userIsArtist || approvedRole == 'artist');
        expect(identity.isInstitution,
            userIsInstitution || approvedRole == 'institution');
        expect(find.byType(ProfileCoverField), findsNothing);
        expect(tester.getSize(find.byType(ProfileCoverMedia)).height, 0);
      });
    }
  });

  testWidgets('the authored cover is shown below the separate identity',
      (tester) async {
    const coverUrl = 'https://example.invalid/owner-cover.png';
    await _pumpOwnerProfile(tester, coverImageUrl: coverUrl);
    final hero = find.byType(ProfileIdentityHero);
    final cover = find.byType(ProfileCoverMedia);
    final image = tester.widget<KubusCachedImage>(find.descendant(
      of: cover,
      matching: find.byType(KubusCachedImage),
    ));
    expect(image.imageUrl, coverUrl);
    expect(tester.getTopLeft(cover).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(hero).dy));
    expect(tester.getSize(cover).height, greaterThan(0));
    expect(find.byType(ProfileCoverField), findsNothing);
  });
}
