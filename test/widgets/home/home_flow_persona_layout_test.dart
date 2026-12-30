import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/utils/home/home_quick_action_registry.dart';
import 'package:art_kubus/utils/home/home_quick_action_suggestions.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

UserProfile _profile({bool artist = false, bool institution = false}) =>
    UserProfile(
      id: 'persona-profile',
      userId: 'persona-account',
      walletAddress: '',
      username: 'persona',
      displayName: 'Persona',
      bio: '',
      avatar: '',
      isArtist: artist,
      isInstitution: institution,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'HomeFlow shortcuts render within phone, tablet and desktop bounds',
      (tester) async {
    const roles = <({UserPersona? persona, bool artist, bool institution})>[
      (persona: UserPersona.lover, artist: false, institution: false),
      (persona: UserPersona.creator, artist: true, institution: false),
      (persona: UserPersona.institution, artist: false, institution: true),
      (persona: UserPersona.creator, artist: true, institution: true),
      (persona: null, artist: false, institution: false),
    ];
    SharedPreferences.setMockInitialValues(<String, Object>{});

    for (final width in [320.0, 820.0, 1440.0]) {
      for (final role in roles) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 4000);
        final profile =
            _profile(artist: role.artist, institution: role.institution);
        late List<String> expected;

        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('sl'),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 4000),
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: Builder(builder: (context) {
              final l = AppLocalizations.of(context)!;
              expected = resolveSuggestedQuickActionKeys(role.persona, profile);
              final shortcuts = [
                for (final key in expected)
                  (
                    id: key,
                    label: HomeQuickActionRegistry.of(key).labelKey.resolve(l),
                    child: HomeRow(
                        HomeEntry(
                            HomeQuickActionRegistry.of(key).labelKey.resolve(l),
                            () {},
                            id: key),
                        arrow: true)
                  )
              ];
              return Scaffold(
                body: HomeFlow(
                  owner: 'persona-account',
                  slot: 'quick',
                  shortcutsTitle: l.homeQuickActionsTitle,
                  header: HomeHeader(
                    name: 'Persona',
                    greeting: '',
                    photo: const SizedBox.shrink(),
                    unread: 0,
                    account: () {},
                    search: () {},
                    notifications: () {},
                    settings: () {},
                  ),
                  sections: [
                    (
                      id: 'programme',
                      label: l.homeRailEventsTitle,
                      child: HomeMessage(l.commonLoading)
                    ),
                    (
                      id: 'follow',
                      label: l.homeBoardFollow,
                      child: HomeMessage(l.commonLoading)
                    ),
                    (
                      id: 'you',
                      label: l.commonYou,
                      child: HomeMessage(l.commonLoading)
                    ),
                    (
                      id: 'quick',
                      label: l.homeQuickActionsTitle,
                      child: const SizedBox.shrink()
                    ),
                  ],
                  shortcuts: shortcuts,
                ),
              );
            }),
          ),
        ));
        // The loading marks of the sections never come to rest.
        await tester.pump(const Duration(milliseconds: 600));

        expect(expected, isNotEmpty);
        for (final id in expected) {
          final control = find.byKey(ValueKey<String>('entry:$id'));
          expect(control, findsOneWidget, reason: '$width / $role / $id');
          final rect = tester.getRect(control);
          expect(rect.left, greaterThanOrEqualTo(0),
              reason: '$width / $role / $id');
          expect(rect.right, lessThanOrEqualTo(width),
              reason: '$width / $role / $id');
          expect(rect.height, greaterThanOrEqualTo(44),
              reason: '$width / $role / $id');
        }
        expect(tester.takeException(), isNull, reason: '$width / $role');
      }
    }
    tester.view.reset();
  });

  testWidgets('a long name moves the controls below at 1.3 text scale',
      (tester) async {
    const size = Size(360, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const name = 'MittelmeerMosaikStudio';
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: const MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(1.3),
        ),
        child: Scaffold(
          body: HomeHeader(
            name: name,
            greeting: '',
            unread: 0,
            account: () {},
            search: () {},
            notifications: () {},
            settings: () {},
          ),
        ),
      ),
    ));
    await tester.pump();

    final nameRect = tester.getRect(find.text(name));
    final firstControl = tester.getRect(find.byType(HomeSquare).first);
    expect(firstControl.top, greaterThanOrEqualTo(nameRect.bottom));
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 820.0]) {
    testWidgets('the role sign stands inside the portrait at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      await pumpProductSurface(
        tester,
        size: Size(width, 900),
        child: Scaffold(
          body: HomeHeader(
            name: 'Ana',
            greeting: '',
            photo: const HomeIdentityPortrait(
              subjectId: 'ana',
              displayName: 'Ana',
              isArtist: true,
            ),
            unread: 0,
            account: () {},
            search: () {},
            notifications: () {},
            settings: () {},
          ),
        ),
      );
      final portrait = tester.getRect(find.byType(HomeIdentityPortrait));
      final sign = tester.getRect(
          find.byKey(const ValueKey<String>('profile-avatar-role-badge')));
      expect(portrait.contains(sign.topLeft), isTrue);
      expect(sign.right, lessThanOrEqualTo(portrait.right + .1));
      expect(sign.bottom, lessThanOrEqualTo(portrait.bottom + .1));
      // 40 percent of the picture, never less than 14.
      expect(
        sign.height,
        closeTo(KubusAvatarRoleBadge.heightFor(portrait.width / 2), .1),
      );
    });
  }
}
