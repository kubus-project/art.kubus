import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/utils/home/home_quick_action_registry.dart';
import 'package:art_kubus/utils/home/home_quick_action_suggestions.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
        await tester.pumpAndSettle();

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

  testWidgets('the support footer retries only after a read failure',
      (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final failed in [false, true]) {
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: HomeFlow(
            owner: 'guest',
            slot: 'quick',
            shortcutsTitle: 'Quick actions',
            header: const SizedBox.shrink(),
            refreshFailed: failed,
            refresh: () {},
            sections: const [
              (id: 'support', label: 'Support', child: SizedBox.shrink()),
            ],
            shortcuts: const [],
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Refresh'), findsNothing);
      expect(find.text('Retry'), failed ? findsOneWidget : findsNothing);
    }
  });
}
