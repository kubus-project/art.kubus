import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/detail/profile_identity_block.dart';
import 'package:art_kubus/widgets/profile/profile_cover_field.dart';
import 'package:art_kubus/widgets/profile/profile_identity_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  test('one cover selection for owner, visitor and public entity', () {
    final owner = UserProfile.fromJson({
      'id': 'row',
      'userId': '  account-42 ',
      'isArtist': true,
      'isInstitution': true,
    });
    final visitor = ProfileFixtures.user(isArtist: true, isInstitution: true)
        .copyWith(userId: 'account-42', profileId: 'row');
    final covers = [
      ProfileCover.owner(owner, isArtist: true, isInstitution: true),
      ProfileCover.visitor(visitor),
      ProfileCover(
          subjectId: 'account-42', isArtist: false, isInstitution: true),
    ];
    for (final cover in covers) {
      expect(cover.subjectId, 'account-42');
      expect(cover.hasMedia, isTrue);
      expect(cover.imageUrl, isNull);
      for (final brightness in Brightness.values) {
        expect(
            cover.drawingFor(brightness), covers.first.drawingFor(brightness));
        expect(cover.drawingFor(brightness), contains('/institution-'));
      }
    }
    expect(
        ProfileCover.visitor(visitor.copyWith(userId: '  ')).subjectId, 'row');
    expect(
        ProfileCover.visitor(visitor.copyWith(userId: '', profileId: ' '))
            .subjectId,
        visitor.id);
    expect(ProfileCover.visitor(ProfileFixtures.user()).hasMedia, isFalse);
  });

  testWidgets('all twelve role covers are bundled with portable transforms',
      (tester) async {
    // The SVG renderer interprets skewY(-30) differently from browsers.
    // The equivalent matrix keeps the artists' brushes in their frames.
    for (final role in ['artist', 'institution']) {
      for (final palette in ['light', 'dark']) {
        for (var slot = 1; slot <= 3; slot++) {
          final asset = 'assets/profile_covers/$role-$slot-$palette.svg';
          final source = await rootBundle.loadString(asset);
          expect(source, contains('viewBox="0 0 480 240"'), reason: asset);
          expect(source, isNot(contains('skewY(')), reason: asset);
        }
      }
    }
  });

  test('cover slots follow the shared UTF-8 FNV-1a rule', () {
    for (final (id, slot) in const [
      (null, 1),
      ('', 1),
      ('id3', 1),
      ('id2', 2),
      ('abc', 3),
      ('šola', 3),
    ]) {
      expect(ProfileCover.variantFor(id), slot, reason: id);
    }
  });

  for (final (surface, width, canonical, dark, institution) in const [
    (ProfileSurface.mobilePublic, 390.0, true, true, false),
    (ProfileSurface.mobilePublic, 390.0, false, false, true),
    (ProfileSurface.desktopPublic, 1440.0, true, false, true),
    (ProfileSurface.desktopPublic, 1440.0, false, true, false),
    (ProfileSurface.desktopOwner, 1440.0, false, false, false),
    (ProfileSurface.desktopOwnerInShell, 1024.0, false, true, true),
  ]) {
    testWidgets('one role cover on $surface canonical=$canonical',
        (tester) async {
      final role = institution ? 'institution' : 'artist';
      final palette = dark ? 'dark' : 'light';
      await pumpProfileSurface(
        tester,
        surface: surface,
        canonicalPublicEntry: canonical,
        brightness: dark ? Brightness.dark : Brightness.light,
        size: Size(width, 900),
        contentWidth:
            surface == ProfileSurface.desktopOwnerInShell ? 720 : null,
        user: ProfileFixtures.user(isArtist: true, isInstitution: institution),
      );
      await tester.pump(const Duration(milliseconds: 600));
      final drawing =
          find.byKey(ValueKey('assets/profile_covers/$role-3-$palette.svg'));
      expect(drawing, findsOneWidget);
      final size = tester.getSize(drawing);
      expect(size.width, greaterThan(0));
      expect(size.aspectRatio, closeTo(2, 0.01));
      expect(tester.takeException(), isNull);
    });
  }

  group('mobile owner uses the resolved role for a missing cover', () {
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
        final role = identity.isArtist || identity.isInstitution;
        expect(find.byType(ProfileCoverField),
            role ? findsOneWidget : findsNothing);
        expect(tester.getSize(find.byType(ProfileCoverMedia)).height,
            role ? greaterThan(0) : isZero);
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
