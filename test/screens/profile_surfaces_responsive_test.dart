import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/widgets/artist_badge.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/detail/first_view_column.dart';
import 'package:art_kubus/widgets/detail/profile_identity_block.dart';
import 'package:art_kubus/widgets/institution_badge.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:art_kubus/widgets/profile/profile_owner_identity.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart'
    show KubusIslandMetrics;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';
import '../support/qa_font_loader.dart';

/// Direct, authenticated widget coverage for the **real** profile screens.
///
/// Every test below renders an actual screen (not a primitive in isolation and
/// not a loading skeleton) against deterministic fixtures injected through the
/// screens' supported constructor seams.
void main() {
  // The slanted words are measured in their own face.
  setUpAll(QaFontLoader.ensureLoaded);
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'mobile public profile opens an event and Back returns to profile',
      (tester) async {
    const eventTitle = 'Shell event from profile';
    final observer = _CapturingNavigatorObserver();
    final events = _ProfileNavigationEventsProvider();
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(isArtist: true),
      eventsProvider: events,
      artistEvents: const <Map<String, dynamic>>[
        <String, dynamic>{'id': 'profile-event', 'title': eventTitle},
      ],
      navigatorObservers: <NavigatorObserver>[observer],
    );
    final initialPushCount = observer.pushCount;

    await tester.ensureVisible(find.text(eventTitle));
    await tester.tap(find.text(eventTitle));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(observer.pushCount, greaterThan(initialPushCount),
        reason: 'the event opens through the phone Navigator host');
    expect(find.byType(EventDetailScreen), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DesktopSubScreen), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsNothing);
    expect(find.byType(KubusBackSquare), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);

    tester.view.physicalSize = const Size(390, 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DesktopSubScreen), findsNothing);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);

    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EventDetailScreen), findsNothing);
    expect(find.text(eventTitle), findsOneWidget,
        reason: 'phone Back returns to the profile event list');
  });

  const mobileWidths = <double>[320, 360, 390, 393, 412, 430];
  const desktopWidths = <double>[768, 1024, 1200, 1440];

  final variants = <String, User>{
    'ordinary': ProfileFixtures.user(),
    'verified': ProfileFixtures.user(isVerified: true),
    'artist': ProfileFixtures.user(isArtist: true, isVerified: true),
    'institution': ProfileFixtures.user(isInstitution: true),
    'artist+institution': ProfileFixtures.user(
      isArtist: true,
      isInstitution: true,
      isVerified: true,
    ),
    'long name + long handle': ProfileFixtures.user(
      name: 'Ana Kovač Institute for Contemporary Muralism and Practice',
      username: ProfileFixtures.maxLengthUsername,
      isArtist: true,
    ),
    'long alphanumeric handle': ProfileFixtures.user(
      username: ProfileFixtures.longAlphanumericUsername,
    ),
    'following': ProfileFixtures.user(isFollowing: true),
    'no avatar, no cover': ProfileFixtures.user(),
    'avatar + cover': ProfileFixtures.user(
      profileImageUrl: 'https://example.invalid/a.png',
      coverImageUrl: 'https://example.invalid/c.png',
    ),
  };

  group('every profile surface uses its canonical identity', () {
    for (final surface in ProfileSurface.values) {
      testWidgets('$surface renders the shared profile name', (tester) async {
        await pumpProfileSurface(
          tester,
          surface: surface,
          size: _defaultSizeFor(surface),
        );
        expect(
          find.byKey(const ValueKey<String>('profile-opening-name')),
          findsOneWidget,
        );
        // The old shared block is on neither page.
        expect(find.byType(ProfileIdentityBlock), findsNothing);
      });
    }
  });

  group('handle integrity across widths and variants', () {
    for (final entry in variants.entries) {
      for (final width in mobileWidths) {
        testWidgets('mobile public • ${entry.key} @ ${width.toInt()}', (
          tester,
        ) async {
          await pumpProfileSurface(
            tester,
            surface: ProfileSurface.mobilePublic,
            user: entry.value,
            size: Size(width, 900),
          );
          _assertHandleIntegrity(tester, entry.value);
        });
      }

      for (final width in desktopWidths) {
        testWidgets('desktop public • ${entry.key} @ ${width.toInt()}', (
          tester,
        ) async {
          await pumpProfileSurface(
            tester,
            surface: ProfileSurface.desktopPublic,
            user: entry.value,
            size: Size(width, 1000),
          );
          _assertHandleIntegrity(tester, entry.value);
        });

        testWidgets('desktop shell page • ${entry.key} @ ${width.toInt()}', (
          tester,
        ) async {
          await pumpProfileSurface(
            tester,
            surface: ProfileSurface.desktopPublicInShellStack,
            user: entry.value,
            size: Size(width, 1000),
          );
          _assertHandleIntegrity(tester, entry.value);
          _assertHandleDoesNotShareWidthWithActions(tester, entry.value);
        });
      }
    }
  });

  group('wallet fallback identities never render a handle', () {
    testWidgets('mobile public', (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublic,
        user: ProfileFixtures.user(
          username: ProfileFixtures.walletFallbackId,
          name: 'Ana Kovač',
        ),
      );
      expect(find.textContaining('@'), findsNothing);
      expect(find.textContaining('Ana Kovač'), findsWidgets);
    });

    testWidgets('desktop shell page hides provisional user_ identifiers', (
      tester,
    ) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublicInShellStack,
        size: const Size(1024, 900),
        user: ProfileFixtures.user(
          username: ProfileFixtures.provisionalUsername,
          name: 'Ana Kovač',
        ),
      );
      expect(find.textContaining('@'), findsNothing);
    });
  });

  testWidgets('desktop generic profile omits a generic role eyebrow', (
    tester,
  ) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      user: ProfileFixtures.user(),
      size: const Size(1024, 900),
      publicEntityView: true,
    );

    final context = tester.element(_openingIdentity);
    final l10n = AppLocalizations.of(context)!;
    expect(find.text(l10n.userProfileTitle), findsNothing);
    expect(
        _inIdentity(find.textContaining(l10n.peopleRoleArtist)), findsNothing);
    expect(_inIdentity(find.textContaining(l10n.peopleRoleInstitution)),
        findsNothing);
    expect(find.textContaining('· ${l10n.peopleRoleArtist}'), findsNothing);
    expect(
        find.textContaining('· ${l10n.peopleRoleInstitution}'), findsNothing);
  });

  group('canonical public artist identity keeps the shared avatar treatment',
      () {
    for (final (label, surface, size) in <(String, ProfileSurface, Size)>[
      ('mobile', ProfileSurface.mobilePublic, const Size(393, 900)),
      ('desktop', ProfileSurface.desktopPublic, const Size(1440, 1000)),
    ]) {
      testWidgets('$label UUID entry shows avatar and no role eyebrow', (
        tester,
      ) async {
        const avatarUrl = 'https://media.example.test/profiles/damjan.png';
        final profile = ProfileFixtures.user(
          id: '7a7a54a8-8baa-4fc6-bc1c-466b8db9d408',
          name: 'Damjan Stevovic',
          username: 'damjan_stevovic',
          profileImageUrl: avatarUrl,
          isArtist: true,
        );
        await pumpProfileSurface(
          tester,
          surface: surface,
          user: profile,
          publicEntityView: true,
          artistArtworks: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'damjan-work-1',
              'title': 'Profile artwork fixture',
              'artistName': 'turrdl',
              'relationship': 'authored',
            },
          ],
          size: size,
        );

        final avatar =
            tester.widget<AvatarWidget>(find.byType(AvatarWidget).first);
        expect(avatar.avatarUrl, avatarUrl);
        // The role is said once, in words, with no badge or eyebrow beside it.
        expect(find.byType(ArtistBadge), findsNothing);
        final l10n = AppLocalizations.of(
          tester.element(_openingIdentity),
        )!;
        // R76: the roles stand on the line under the name, with the handle.
        expect(_inIdentityMeta(find.textContaining(l10n.peopleRoleArtist)),
            findsOneWidget);
        expect(find.textContaining(l10n.settingsRoleArtistTitle), findsNothing);
        expect(find.text('Profile artwork fixture'), findsWidgets);
      });
    }
  });

  group('locale, theme and text scale', () {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      for (final brightness in Brightness.values) {
        for (final scale in const <double>[1.0, 1.3, 1.6]) {
          testWidgets(
              'mobile public survives ${locale.languageCode}/'
              '${brightness.name}/x$scale', (tester) async {
            await pumpProfileSurface(
              tester,
              surface: ProfileSurface.mobilePublic,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              size: const Size(360, 900),
              user: variants['long name + long handle'],
            );
            _assertHandleIntegrity(
              tester,
              variants['long name + long handle']!,
            );
          });

          testWidgets(
              'desktop shell page survives ${locale.languageCode}/'
              '${brightness.name}/x$scale', (tester) async {
            await pumpProfileSurface(
              tester,
              surface: ProfileSurface.desktopPublicInShellStack,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              size: const Size(1024, 1000),
              user: variants['long name + long handle'],
            );
            _assertHandleIntegrity(
              tester,
              variants['long name + long handle']!,
            );
          });
        }
      }
    }
  });

  group('action hierarchy and geometry', () {
    testWidgets('ordinary phone widths keep identity beside the avatar', (
      tester,
    ) async {
      for (final surface in <ProfileSurface>[
        ProfileSurface.mobileOwner,
        ProfileSurface.mobilePublic,
      ]) {
        for (final width in <double>[320, 360, 393, 412, 430]) {
          await pumpProfileSurface(
            tester,
            surface: surface,
            size: Size(width, 1000),
            user: variants['long name + long handle'],
          );
          if (surface == ProfileSurface.mobilePublic) {
            final avatar = tester.getRect(_publicAvatar);
            final name = tester.getRect(_publicName);
            expect(avatar.left, closeTo(KubusGrid.forWidth(width).gutter, 0.5),
                reason: '$surface width=$width');
            expect(name.left, closeTo(21, 0.5),
                reason: '$surface width=$width');
            expect(name.top, greaterThanOrEqualTo(avatar.bottom),
                reason: '$surface width=$width');
            expectNoUnexpectedRenderErrors();
            continue;
          }
          final avatar = tester.getRect(_ownerAvatar);
          final identity = tester.getRect(_openingIdentity);
          expect(identity.left, 21, reason: '$surface width=$width');
          expect(
            identity.top,
            greaterThanOrEqualTo(avatar.bottom),
            reason: '$surface width=$width',
          );
          expectNoUnexpectedRenderErrors();
        }
      }
    });

    testWidgets('a coverless phone keeps actions above its island', (
      tester,
    ) async {
      for (final size in const <Size>[Size(390, 664), Size(360, 640)]) {
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.mobilePublic,
          size: size,
          user: ProfileFixtures.user(),
        );

        final actions =
            find.byKey(const ValueKey<String>('profile-opening-actions'));
        final islandTop =
            size.height - KubusIslandMetrics.slot(tester.element(actions));
        expect(
          tester.getRect(actions).bottom,
          lessThan(islandTop),
          reason: '${size.width.toInt()} x ${size.height.toInt()}',
        );
      }

      const size = Size(390, 844);
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublic,
        size: size,
        user: ProfileFixtures.user(),
      );
      final portrait = find.byKey(
        const ValueKey<String>('profile-opening-large-portrait'),
      );
      expect(tester.getRect(portrait).width, closeTo(348, 0.5));
    });

    testWidgets('mobile owner and visitor actions follow the identity group', (
      tester,
    ) async {
      for (final surface in <ProfileSurface>[
        ProfileSurface.mobileOwner,
        ProfileSurface.mobilePublic,
      ]) {
        await pumpProfileSurface(
          tester,
          surface: surface,
          size: const Size(393, 1100),
          user: variants['artist'],
        );
        if (surface == ProfileSurface.mobilePublic) {
          final follow = tester.getRect(find.byKey(_followKey));
          final message = tester.getRect(find.byKey(_messageKey));
          final group = <Rect>[
            tester.getRect(_publicAvatar),
            tester.getRect(_publicName),
            tester.getRect(_inIdentityMeta(find.textContaining('@'))),
          ];
          for (final rect in group) {
            expect(follow.top, greaterThan(rect.bottom),
                reason: '$surface actions have their own run');
          }
          expect(follow.left, closeTo(KubusGrid.forWidth(393).gutter, 0.5));
          expect(message.center.dy, closeTo(follow.center.dy, 0.5));
          expect(message.right,
              closeTo(393 - KubusGrid.forWidth(393).gutter, 0.5));
          expectNoUnexpectedRenderErrors();
          continue;
        }
        final actions = find.byType(ProfileOwnerPrimaryActions);
        expect(actions, findsOneWidget, reason: '$surface');
        // R76: the two primary actions share a line when its measure fits.
        final button = tester.getRect(find.descendant(
          of: actions,
          matching: find.byKey(
            const ValueKey<String>('profile-edit-button'),
          ),
        ));
        expect(
          button.top,
          greaterThan(tester.getRect(_openingIdentity).bottom),
          reason: '$surface edit follows the identity',
        );
        expect(button.left, 21, reason: '$surface');
        expect(button.width, closeTo((393 - 42 - 13) / 2, 0.1));
        final preview = tester.getRect(
          find.byKey(const ValueKey<String>('profile-public-view-button')),
        );
        expect(preview.top, closeTo(button.top, 0.1));
        expect(preview.left - button.right, closeTo(13, 0.1));
        expectNoUnexpectedRenderErrors();
      }
    });

    testWidgets('long identity stays legible at 200% on phone widths', (
      tester,
    ) async {
      for (final surface in <ProfileSurface>[
        ProfileSurface.mobileOwner,
        ProfileSurface.mobilePublic,
      ]) {
        for (final width in <double>[320, 360, 393, 412, 430]) {
          await pumpProfileSurface(
            tester,
            surface: surface,
            size: Size(width, 1200),
            textScale: 2.0,
            user: variants['long name + long handle'],
          );
          _assertHandleIntegrity(tester, variants['long name + long handle']!);
          if (surface == ProfileSurface.mobilePublic) {
            // At 200% the visitor's name keeps the full content measure.
            final gutter = KubusGrid.forWidth(width).gutter;
            final avatar = tester.getRect(_publicAvatar);
            final name = tester.getRect(_publicName);
            // Over the whole column where the actions then stand above the
            // island, else smaller, and never under two of its four.
            final actions = tester.getRect(find.byKey(_messageKey));
            final sight = 1200 -
                KubusIslandMetrics.slot(
                    tester.element(find.byKey(_messageKey)));
            if (actions.bottom + (width - 42 - avatar.width) <= sight) {
              expect(avatar.width, width - 42, reason: '$surface width=$width');
            } else {
              expect(
                avatar.width,
                inInclusiveRange(FirstViewColumn.twoColumns(width - 42),
                    FirstViewColumn.threeColumns(width - 42)),
                reason: '$surface width=$width',
              );
            }
            expect(avatar.left, closeTo(gutter, 0.5));
            expect(name.left, closeTo(gutter, 0.5),
                reason: '$surface width=$width at 200%');
            expect(name.top, greaterThanOrEqualTo(avatar.bottom),
                reason: '$surface width=$width at 200%');
            expect(name.right, lessThanOrEqualTo(width - gutter + 0.5));
            for (final key in <Key>[_followKey, _messageKey]) {
              final size = tester.getSize(find.byKey(key));
              expect(size.height, greaterThanOrEqualTo(44));
              expect(size.width, greaterThanOrEqualTo(44));
            }
            expectNoUnexpectedRenderErrors();
            continue;
          }
          final avatar = tester.getRect(_ownerAvatar);
          final identity = tester.getRect(_openingIdentity);
          // Large type stacks the name under the picture, so that no word of
          // it breaks or is cut short.
          expect(
            identity.top,
            greaterThanOrEqualTo(avatar.bottom),
            reason: '$surface width=$width at 200%',
          );
          expectNoUnexpectedRenderErrors();
        }
      }
    });

    testWidgets(
        'desktop identity stays on the person column beside the portrait', (
      tester,
    ) async {
      for (final surface in <ProfileSurface>[
        ProfileSurface.desktopOwner,
        ProfileSurface.desktopPublic,
      ]) {
        await pumpProfileSurface(
          tester,
          surface: surface,
          size: const Size(1024, 1000),
        );
        if (surface == ProfileSurface.desktopPublic) {
          final avatar = tester.getRect(_publicAvatar);
          final identity = tester.getRect(_openingIdentity);
          final geometry = ProfileOpeningGeometry.desktop(width: 1024);
          expect(avatar.left, closeTo(geometry.contentLeft, 0.5));
          // It stands 34 above the opening's foot, as wide as the room beside
          // the upright menu allows, and never higher than 78 on the master.
          expect(avatar.bottom, closeTo(geometry.coverHeight - 34, 0.5));
          expect(avatar.width, closeTo(avatar.height, 0.5));
          expect(avatar.right, closeTo(geometry.coverWidth - 34, 0.5));
          expect(avatar.top, greaterThanOrEqualTo(78 * geometry.scale - 0.5));
          expect(identity.left, closeTo(geometry.personLeft, 0.5));
          expect(identity.right, closeTo(984, 0.5));
          final follow = tester.getRect(find.byKey(_followKey));
          expect(follow.left, greaterThanOrEqualTo(geometry.personLeft));
          expect(avatar.right, lessThan(geometry.personLeft));
          expect(follow.overlaps(avatar), isFalse);
          expectNoUnexpectedRenderErrors();
          continue;
        }
        final avatar = tester.getRect(_ownerAvatar);
        final identity = tester.getRect(_openingIdentity);
        final geometry = ProfileOpeningGeometry.desktop(width: 1024);
        final word = tester.getRect(_ownTitle);
        expect(avatar.left, closeTo(geometry.contentLeft, 0.5));
        expect(word.left, closeTo(geometry.personLeft, 0.5));
        expect(identity.left, closeTo(word.right + 34, 0.5));
        expect(identity.right, closeTo(984, 0.5));
        expectNoUnexpectedRenderErrors();
      }
    });

    testWidgets('a drawn portrait starts 78 down on the 899 master', (
      tester,
    ) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        size: const Size(1440, 1000),
      );
      final avatar = tester.getRect(_publicAvatar);
      final geometry = ProfileOpeningGeometry.desktop(width: 1440);
      expect(avatar.top, closeTo(78 * geometry.scale, 0.5));
      expect(avatar.bottom, closeTo(geometry.coverHeight - 34, 0.5));
      expectNoUnexpectedRenderErrors();
    });

    testWidgets('desktop page actions meet the 44px target without Close', (
      tester,
    ) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublicInShellStack,
        size: const Size(1024, 900),
        user: ProfileFixtures.user()
            .copyWith(walletAddress: ProfileFixtures.wallet),
      );

      final buttons = _headActions;
      expect(buttons, findsAtLeastNWidgets(2));
      expect(find.byTooltip('Close'), findsNothing);
      for (var index = 0; index < buttons.evaluate().length; index++) {
        final size = tester.getSize(buttons.at(index));
        expect(size.width, greaterThanOrEqualTo(44.0));
        expect(size.height, greaterThanOrEqualTo(44.0));
      }
    });

    testWidgets('Follow precedes Message, and both precede statistics', (
      tester,
    ) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublic,
        size: const Size(390, 900),
      );

      final follow = find.byKey(_followKey);
      final message = find.byKey(_messageKey);
      expect(follow, findsOneWidget);
      expect(message, findsOneWidget);
      expect(find.textContaining('Follow'), findsWidgets);
      expect(find.textContaining('Message'), findsWidgets);
      expect(
        tester.getRect(follow).left,
        lessThan(tester.getRect(message).left),
      );

      // Relationship actions sit below the name and above the statistics.
      expect(tester.getRect(follow).top,
          greaterThan(tester.getRect(_publicName).bottom));
      final statistics = tester.getRect(find.byType(ProfileFactsStatistics));
      expect(tester.getRect(follow).bottom, lessThan(statistics.top));
      expect(tester.getRect(message).bottom, lessThan(statistics.top));
    });

    testWidgets('mobile identity exposes its role once, in words', (
      tester,
    ) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublic,
        size: const Size(320, 900),
        user: variants['artist+institution'],
      );
      expect(find.byType(ArtistBadge), findsNothing);
      expect(find.byType(InstitutionBadge), findsNothing);
      expect(find.byKey(const ValueKey<String>('profile-avatar-role-badge')),
          findsNothing);
      final l10n = AppLocalizations.of(
        tester.element(_identityMeta),
      )!;
      final roles = '${l10n.peopleRoleArtist} \u00b7 '
          '${l10n.peopleRoleInstitution}';
      expect(_inIdentityMeta(find.textContaining(roles)), findsOneWidget);
      expect(_inIdentityMeta(find.textContaining(l10n.peopleRoleArtist)),
          findsOneWidget);
      expect(_inIdentityMeta(find.textContaining(l10n.peopleRoleInstitution)),
          findsOneWidget);

      // A screen reader hears the name, that it is verified, and the roles.
      final semantics = tester.ensureSemantics();
      final spoken = tester.getSemantics(_publicName).label;
      expect(spoken, contains(variants['artist+institution']!.name));
      expect(spoken, contains(l10n.peopleVerifiedLabel));
      expect(
          roles.allMatches(tester
              .getSemantics(_inIdentityMeta(find.textContaining(roles)))
              .label),
          hasLength(1));
      semantics.dispose();
      expect(
          find.descendant(
              of: _openingIdentity,
              matching: find.byWidgetPredicate((widget) =>
                  widget is KubusIcon && widget.glyph == KubusGlyph.verified)),
          findsOneWidget);
    });
  });
}

const _followKey = ValueKey<String>('profile-follow-button');
const _messageKey = ValueKey<String>('profile-message-button');
final Finder _openingIdentity =
    find.byKey(const ValueKey<String>('profile-opening-name'));
final Finder _identityMeta =
    find.byKey(const ValueKey<String>('profile-opening-meta'));

final Finder _ownerAvatar = find.descendant(
  of: find.byType(ProfileOpening),
  matching: find.byType(AvatarWidget),
);

Finder _inIdentity(Finder matching) =>
    find.descendant(of: _openingIdentity, matching: matching);

Finder _inIdentityMeta(Finder matching) =>
    find.descendant(of: _identityMeta, matching: matching);

final Finder _publicAvatar = find.descendant(
  of: find.byType(ProfileOpening),
  matching: find.byType(AvatarWidget),
);
final Finder _publicName =
    _inIdentity(find.byKey(const ValueKey<String>('profile_display_name')));

/// The page's own head actions (close, share, analytics, more).
final Finder _headActions = find.descendant(
    of: find.byType(ProfilePageBody), matching: find.byType(HomeSquare));

class _CapturingNavigatorObserver extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushCount += 1;
    super.didPush(route, previousRoute);
  }
}

class _ProfileNavigationEventsProvider extends EventsProvider {
  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async =>
      KubusEvent(
        id: id,
        title: 'Shell event from profile',
        status: 'published',
      );

  @override
  Future<EventPoapStatus?> fetchEventPoap(
    String eventId, {
    bool force = false,
  }) async =>
      null;

  @override
  Future<List<Exhibition>> loadEventExhibitions(
    String eventId, {
    bool refresh = true,
    int limit = 50,
    int offset = 0,
  }) async =>
      const <Exhibition>[];

  @override
  Future<void> recordEventView(String id, {String? source}) async {}
}

Size _defaultSizeFor(ProfileSurface surface) {
  switch (surface) {
    case ProfileSurface.mobilePublic:
    case ProfileSurface.mobileOwner:
    case ProfileSurface.mobilePublicInShellStack:
      return const Size(390, 900);
    case ProfileSurface.desktopPublic:
    case ProfileSurface.desktopOwner:
    case ProfileSurface.desktopOwnerInShell:
    case ProfileSurface.desktopPublicInShellStack:
      return const Size(1280, 1000);
  }
}

/// The handle, when the fixture has a displayable one, must be present, whole,
/// and free of ellipsis truncation.
void _assertHandleIntegrity(WidgetTester tester, User user) {
  expectNoUnexpectedRenderErrors();

  final expected = '@${user.username}';
  // R76: the handle opens one line with the roles, "@handle \u00b7 Artist".
  final finder = find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        widget.data != null &&
        (widget.data == expected ||
            widget.data!.startsWith('$expected \u00b7 ')),
  );
  expect(finder, findsWidgets, reason: 'expected the full handle $expected');

  for (final element in finder.evaluate()) {
    final text = element.widget as Text;
    expect(
      text.overflow,
      isNot(TextOverflow.ellipsis),
      reason: 'the primary profile handle must never be ellipsized',
    );
  }

  // The complete handle must also reach assistive technology.
  final semantics = tester.getSemantics(finder.first);
  expect(semantics.label, contains(expected));
}

/// No utility action may overlap the handle's horizontal band.
void _assertHandleDoesNotShareWidthWithActions(WidgetTester tester, User user) {
  final handleFinder = find.text('@${user.username}');
  if (handleFinder.evaluate().isEmpty) return;

  final handle = tester.getRect(handleFinder.first);
  final actions = _headActions;
  expect(actions, findsWidgets);

  // Where the identity's words start: actions on the same line must stand
  // wholly in the column before them, so they take none of the handle's width.
  final words = tester.getRect(_publicName).left;
  for (var index = 0; index < actions.evaluate().length; index++) {
    final rect = tester.getRect(actions.at(index));
    final verticallyOverlaps =
        rect.top < handle.bottom && rect.bottom > handle.top;
    expect(
      verticallyOverlaps && rect.right > words,
      isFalse,
      reason: 'utility actions must not sit on the handle line '
          '(handle=$handle, actions=$rect)',
    );
  }
}

/// R76: "Works." and "Posts." are slanted words too; the page's own title
/// is the one that is its first heading.
final Finder _ownTitle = find.byWidgetPredicate(
  (widget) => widget is ProfileSlantedWord && widget.headingLevel == 1,
);
