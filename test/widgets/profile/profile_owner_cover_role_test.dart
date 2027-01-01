import 'dart:convert';

import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/profile/profile_cover_field.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../support/profile_fixtures.dart';
import '../../support/profile_image_http_fixture.dart';
import '../../support/profile_screen_harness.dart';
import '../../support/verification_fixtures.dart';

Future<void> _pumpOwnerProfile(
  WidgetTester tester, {
  bool userIsArtist = false,
  bool userIsInstitution = false,
  String? approvedRole,
  String? coverImageUrl,
}) async {
  // Packet 3.3 point 5 draws the role only for an account known to have no
  // work, so every read answers with an empty list.
  final api = BackendApiService();
  api.setHttpClient(legacyProfileClient((request) async {
    final relationship = request.url.queryParameters['relationship'];
    final author = request.url.queryParameters['authorProfileId'];
    return http.Response(
      jsonEncode({
        'data': const <Object>[],
        if (relationship != null) 'relationship': relationship,
        if (author != null) 'appliedFilters': {'authorProfileId': author},
        'pagination': {'total': 0},
      }),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }));
  addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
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
    testWidgets(
        'role drawing is not a profile cover on $surface canonical=$canonical',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: surface,
        publicEntityView: canonical,
        brightness: dark ? Brightness.dark : Brightness.light,
        size: Size(width, 900),
        contentWidth:
            surface == ProfileSurface.desktopOwnerInShell ? 720 : null,
        user: ProfileFixtures.user(isArtist: true, isInstitution: institution),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.byKey(const ValueKey<String>('profile-opening-cover')),
        findsNothing,
      );
      expect(
          find.byKey(const ValueKey<String>('profile-opening-large-portrait')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('a role never fills a missing profile cover', () {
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
        // R76: role drawings remain available to the edit preview, but the
        // profile opening uses its large portrait until a cover is uploaded.
        final l10n = AppLocalizations.of(
          tester.element(
            find.byKey(const ValueKey<String>('profile-opening-meta')),
          ),
        )!;
        final artist = userIsArtist || approvedRole == 'artist';
        final institution = userIsInstitution || approvedRole == 'institution';
        expect(
            find.byKey(
                const ValueKey<String>('profile-opening-large-portrait')),
            findsOneWidget);
        expect(
            find.byType(ProfileCoverField, skipOffstage: false), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('profile-opening-cover')),
          findsNothing,
        );
        // R76: the role stands on one line with the handle.
        expect(
          find.textContaining(
              institution ? l10n.peopleRoleInstitution : l10n.peopleRoleArtist),
          artist || institution ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  testWidgets('an uploaded cover occupies the shared opening plate',
      (tester) async {
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(fixture.prepare);
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    try {
      const coverUrl = 'https://media.example.test/wide.png';
      await _pumpOwnerProfile(tester, coverImageUrl: coverUrl);
      final image = tester.widget<KubusCachedImage>(
        find.byKey(ValueKey<String>('profile-opening-cover-image:$coverUrl')),
      );
      expect(image.imageUrl, coverUrl);
      expect(find.byType(ProfilePortraitPlate), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('profile-edit-button')),
          findsOneWidget);
      expect(find.byType(ProfileCoverField, skipOffstage: false), findsNothing);
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  });
}
