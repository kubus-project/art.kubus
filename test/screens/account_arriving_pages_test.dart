import 'package:art_kubus/features/analytics/analytics_blocked_copy.dart';
import 'package:art_kubus/features/analytics/analytics_capability_resolver.dart';
import 'package:art_kubus/features/analytics/analytics_presets.dart';
import 'package:art_kubus/features/analytics/unified_analytics_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/web3/institution/institution_reach_screen.dart';
import 'package:art_kubus/widgets/home/home_parts.dart' show HomeSquare;
import 'package:art_kubus/widgets/home/home_updates.dart';
import 'package:art_kubus/widgets/institution/institution_follow_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_entries.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/profile/absent_own_profile.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

/// On a slow connection an account's profile takes seconds. Until it is there
/// no page may speak to a signed-in person as to a guest (N351). Nor may it
/// when that read failed: it offers to read again (N354).
enum _Stage { arriving, unread, signedIn, guest }

class _Account extends ProfileProvider {
  _Account(this._stage);

  _Stage _stage;
  int readAgain = 0;

  @override
  bool get isAccountProfileHydrationPending => _stage == _Stage.arriving;

  @override
  bool get isAccountUnread => _stage == _Stage.unread;

  @override
  bool get isSignedIn => _stage == _Stage.signedIn;

  @override
  void readAccountAgain() => readAgain++;

  void becomes(_Stage stage) {
    _stage = stage;
    notifyListeners();
  }
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  final guestWords = <String>[
    l10n.commonSignIn,
    l10n.communityUpdatesSignIn,
    l10n.badgesSignedOutTitle,
    l10n.settingsPageGuest,
    l10n.settingsPageSignin,
    l10n.analyticsBlockedWalletRequiredDescription,
    // Where no wallet can be connected.
    AnalyticsBlockedCopy.description(
        l10n, AnalyticsBlockedReason.analyticsUnavailable),
    l10n.homeFollowGuest,
    l10n.homeGuestNotCounted,
    l10n.authSignInToContinue,
  ];

  List<String> spoken() => [
        for (final words in guestWords)
          if (find
              .text(words, findRichText: true, skipOffstage: false)
              .evaluate()
              .isNotEmpty)
            words,
      ];

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, Widget page, Size size,
      ProfileProvider profile) async {
    const place = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(place, (_) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(place, null));
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      profileProvider: profile,
      extraProviders: [
        ChangeNotifierProvider.value(value: links),
        ChangeNotifierProvider(create: (_) => AnalyticsFiltersProvider()),
      ],
      child: Material(child: page),
    );
    FlutterError.onError = prior;
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ErrorWidget, skipOffstage: false), findsNothing);
  }

  const phone = Size(390, 3000);
  const wide = Size(1440, 3000);
  final pages = <String, (Widget, Size)>{
    'Updates': (const HomeUpdatesScreen(), phone),
    'Updates, wide': (const HomeUpdatesScreen(), wide),
    'Badges': (const AchievementsPage(), phone),
    'Settings': (const SettingsScreen(), phone),
    'Settings, wide': (const SettingsScreen(desktop: true), wide),
    'Figures': (
      const UnifiedAnalyticsScreen(presetKind: AnalyticsPresetKind.profile),
      phone
    ),
    'Home': (const HomeScreen(), phone),
    'Home, wide': (const DesktopHomeScreen(), wide),
    'Reach': (const InstitutionReachScreen(embedded: false), phone),
  };

  for (final MapEntry(key: name, value: (page, size)) in pages.entries) {
    testWidgets('$name says nothing to a guest while the account arrives',
        (tester) async {
      final account = _Account(_Stage.arriving);
      addTearDown(account.dispose);
      await open(tester, page, size, account);
      expect(spoken(), isEmpty);

      // Nobody came: the same page asks for the sign-in now.
      account.becomes(_Stage.guest);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(spoken(), isNotEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
    });
  }

  for (final MapEntry(key: name, value: (page, size)) in pages.entries) {
    testWidgets('$name reads an account again that did not load',
        (tester) async {
      final account = _Account(_Stage.unread);
      addTearDown(account.dispose);
      await open(tester, page, size, account);
      expect(spoken(), isEmpty);
      expect(find.text(l10n.commonDidNotLoad, findRichText: true),
          findsAtLeastNWidgets(1));
      await tester.tap(find.text(l10n.commonRetry, findRichText: true).first);
      await tester.pump();
      expect(account.readAgain, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
    });
  }

  for (final hosted in [false, true]) {
    testWidgets('the own profile loads, asks again or asks who, wide: $hosted',
        (tester) async {
      final account = _Account(_Stage.arriving);
      addTearDown(account.dispose);
      await open(tester, AbsentOwnProfile(hosted: hosted),
          hosted ? wide : phone, account);
      expect(find.byType(KubusPageLoading), findsOneWidget);
      expect(spoken(), isEmpty);

      account.becomes(_Stage.unread);
      await tester.pump();
      expect(find.byType(KubusPageLoading), findsNothing);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(spoken(), isEmpty);
      await tester.tap(find.text(l10n.commonRetry));
      expect(account.readAgain, 1);

      // The session ended under the open page: no loading without an end.
      account.becomes(_Stage.guest);
      await tester.pump();
      expect(find.byType(KubusPageLoading), findsNothing);
      expect(find.text(l10n.commonSignIn), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
    });
  }

  for (final (page, size) in const [
    (SettingsScreen(), phone),
    (SettingsScreen(desktop: true), wide),
  ]) {
    testWidgets('an account that did not load can still sign out at $size',
        (tester) async {
      final account = _Account(_Stage.unread);
      addTearDown(account.dispose);
      await open(tester, page, size, account);
      final way = find.text(l10n.settingsPageExit, findRichText: true);
      expect(way, findsOneWidget);
      await tester.tap(way);
      await tester.pump(const Duration(seconds: 1));
      expect(
          find.text(l10n.settingsLogoutTileTitle,
              findRichText: true, skipOffstage: false),
          findsAtLeastNWidgets(1));

      account.becomes(_Stage.guest);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(way, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('"What to notify" waits for the account and reads it again',
      (tester) async {
    final account = _Account(_Stage.signedIn);
    addTearDown(account.dispose);
    await open(tester, const HomeUpdatesScreen(), phone, account);
    await tester.tap(find.byWidgetPredicate((widget) =>
        widget is HomeSquare && widget.label == l10n.homeBoardNotify));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(UpdatePreferences), findsOneWidget);

    account.becomes(_Stage.arriving);
    await tester.pump();
    expect(find.byType(UpdatePreferences), findsNothing);
    expect(spoken(), isEmpty);

    account.becomes(_Stage.unread);
    await tester.pump();
    expect(spoken(), isEmpty);
    await tester.tap(find.text(l10n.commonRetry, findRichText: true).last);
    expect(account.readAgain, 1);

    account.becomes(_Stage.guest);
    await tester.pump();
    expect(spoken(), isNotEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
  });

  for (final desktop in [false, true]) {
    testWidgets('the menu names the account while it arrives, wide: $desktop',
        (tester) async {
      final account = _Account(_Stage.arriving);
      addTearDown(account.dispose);
      late List<KubusIslandEntry> entries;
      await open(tester, Builder(builder: (context) {
        entries = watchKubusIslandEntries(context,
            selected: const {}, desktop: desktop);
        return const SizedBox.shrink();
      }), wide, account);
      KubusIslandEntry profile() =>
          entries.singleWhere((entry) => entry.place == KubusPlace.profile);
      expect(profile().label, KubusPlace.profile.label(l10n));
      expect(entries.map((entry) => entry.lockedLabel).nonNulls, isEmpty);
      expect(entries.map((entry) => entry.place), contains(KubusPlace.invites));

      account.becomes(_Stage.guest);
      await tester.pump();
      expect(
          profile().label, desktop ? l10n.commonSignIn : l10n.mobileNavAccount);
      expect(entries.map((entry) => entry.lockedLabel).nonNulls, isNotEmpty);
    });
  }

  testWidgets('a venue cannot be followed as a guest while the account arrives',
      (tester) async {
    final account = _Account(_Stage.arriving);
    addTearDown(account.dispose);
    await open(
        tester,
        const InstitutionFollowButton(
            institutionId: 'venue', returnRoute: '/institutions/venue'),
        phone,
        account);
    expect(find.text(l10n.institutionFollowVenue, findRichText: true),
        findsNothing);
    account.becomes(_Stage.unread);
    await tester.pump();
    expect(find.text(l10n.institutionFollowVenue, findRichText: true),
        findsNothing);
    await tester.tap(find.text(l10n.commonRetry));
    expect(account.readAgain, 1);

    account.becomes(_Stage.guest);
    await tester.pump();
    expect(find.text(l10n.institutionFollowVenue, findRichText: true),
        findsOneWidget);
  });
}
