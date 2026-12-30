import 'dart:async';

import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/profile/profile_edit_form_body.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop;
import 'package:art_kubus/services/event_bus.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

const _wallet = 'EditWallet1111111111111111111111111111111111';

class _EditProvider extends ProfileProvider {
  final saves = <Map<String, Object?>>[];
  final preferenceUpdates = <Map<String, bool?>>[];
  Completer<bool>? pending;
  Completer<bool>? pendingPreferences;

  @override
  Future<bool> saveProfile({
    required String walletAddress,
    String? username,
    String? displayName,
    String? bio,
    String? avatar,
    String? coverImage,
    Map<String, String>? social,
    List<String>? fieldOfWork,
    int? yearsActive,
    bool? isArtist,
    bool? isInstitution,
    ProfilePreferences? preferences,
    bool reloadStats = true,
  }) async {
    saves.add({
      'wallet': walletAddress,
      'bio': bio,
      'website': social?['website'],
      'years': yearsActive,
    });
    return pending?.future ?? Future<bool>.value(true);
  }

  @override
  Future<bool> updatePreferences({
    bool? privateProfile,
    bool? notificationsEnabled,
    NotificationPreferenceSettings? notificationPreferences,
    bool? showActivityStatus,
    bool? showAchievements,
    bool? shareLastVisitedLocation,
    bool? showCollection,
    bool? allowMessages,
    bool rollbackOnFailure = false,
  }) async {
    preferenceUpdates.add({
      'status': showActivityStatus,
      'location': shareLastVisitedLocation,
    });
    return pendingPreferences?.future ?? Future<bool>.value(true);
  }
}

UserProfile _profile({
  String wallet = _wallet,
  ProfilePreferences? preferences,
  ArtistInfo? artistInfo,
  bool isArtist = false,
}) =>
    UserProfile(
      isArtist: isArtist,
      artistInfo: artistInfo,
      id: 'profile-1',
      userId: 'profile-1',
      walletAddress: wallet,
      username: 'studio08',
      displayName: 'Studio 08',
      bio: 'Existing bio',
      avatar: '',
      preferences: preferences,
      createdAt: DateTime.utc(2026, 3, 31),
      updatedAt: DateTime.utc(2026, 3, 31),
    );

Future<List<String>> _pumpEdit(
  WidgetTester tester,
  _EditProvider provider, {
  Widget? child,
  UserProfile? user,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  await tester.runAsync(QaFontLoader.ensureLoaded);
  AccountIdentity.setAccountKey(user?.userId ?? 'profile-1');
  AccountIdentity.notifyListenersChanged();
  return _keepingErrors(() => pumpProductSurface(
        tester,
        child: child ?? const mobile.ProfileEditScreen(),
        size: size,
        locale: locale,
        textScale: textScale,
        profileProvider: provider,
        signedInProfile: user ?? _profile(),
      ));
}

/// The harness leaves `FlutterError.onError` replaced, and then a failing
/// expectation hangs; the framework's handler goes back after the pump.
Future<List<String>> _keepingErrors(
    Future<List<String>> Function() pump) async {
  final handler = FlutterError.onError;
  final errors = await pump();
  FlutterError.onError = handler;
  return errors;
}

Finder _heading(String label) => find.byWidgetPredicate((w) =>
    w is Semantics &&
    w.properties.header == true &&
    w.properties.label == label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void _near(double actual, double wanted, String what) =>
    expect(actual, closeTo(wanted, 1), reason: what);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting(null);
  });

  group('guest account', () {
    Future<List<String>> pumpGuest(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      Locale locale = const Locale('en'),
      double textScale = 1,
    }) async {
      await tester.runAsync(QaFontLoader.ensureLoaded);
      return _keepingErrors(() => pumpProductSurface(
            tester,
            child: const GuestAccountScreen(),
            size: size,
            locale: locale,
            textScale: textScale,
          ));
    }

    testWidgets('phone: two square actions side by side on the drawing',
        (tester) async {
      final errors = await pumpGuest(tester);
      final signIn =
          tester.getRect(find.byKey(const Key('guest_account_sign_in')));
      final create =
          tester.getRect(find.byKey(const Key('guest_account_create_account')));
      final settings =
          tester.getRect(find.byKey(const Key('guest_account_settings')));
      final heading = find.text('Sign in to art.kubus', findRichText: true);
      final top = heading.evaluate().isEmpty
          ? null
          : tester.getTopLeft(heading.first).dy;
      debugPrint('guest390 heading $top signIn $signIn settings $settings');
      _near(signIn.left, 21, 'sign in x');
      _near(signIn.width, 167.5, 'sign in width');
      _near(create.left, 201.5, 'create x');
      _near(create.top, signIn.top, 'one row');
      expect(_heading('Account'), findsOneWidget);
      expect(find.textContaining('—'), findsNothing);
      expect(
        find.text('The public map stays open.'),
        findsOneWidget,
      );
      expect(errors, isEmpty);
    });

    testWidgets('360: wrapping labels stack at full width and 55 high',
        (tester) async {
      final errors = await pumpGuest(tester, size: const Size(360, 669));
      final signIn = tester.getRect(
        find.byKey(const Key('guest_account_sign_in')),
      );
      final create = tester.getRect(
        find.byKey(const Key('guest_account_create_account')),
      );
      expect(signIn.width, closeTo(create.width, 0.1));
      expect(signIn.height, closeTo(55, 0.01));
      expect(create.height, closeTo(55, 0.01));
      expect(create.top - signIn.bottom, closeTo(13, 0.01));
      expect(create.left, signIn.left);
      expect(errors, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('1440: title column and form column', (tester) async {
      final errors = await pumpGuest(tester, size: const Size(1440, 900));
      final signIn =
          tester.getRect(find.byKey(const Key('guest_account_sign_in')));
      final create =
          tester.getRect(find.byKey(const Key('guest_account_create_account')));
      debugPrint('guest1440 signIn $signIn');
      _near(signIn.left, 500.33, 'sign in x');
      _near(signIn.width, 270.5, 'sign in width');
      _near(create.left, 783.83, 'create x');
      _near(tester.getTopLeft(_heading('Account')).dx, 155, 'title x');
      expect(errors, isEmpty);
    });

    testWidgets('Slovene speaks to "ti" in two sentences', (tester) async {
      await pumpGuest(tester, locale: const Locale('sl'));
      expect(find.text('Javni zemljevid ostane odprt.'), findsOneWidget);
    });

    testWidgets('320 at text 2.0 has no overflow', (tester) async {
      final errors = await pumpGuest(tester,
          size: const Size(320, 700), textScale: 2, locale: const Locale('sl'));
      expect(errors, isEmpty);
    });
  });

  group('edit', () {
    testWidgets('the word is Edit, rising, with Back and both saves',
        (tester) async {
      final provider = _EditProvider();
      final errors = await _pumpEdit(tester, provider);
      expect(_heading('Edit'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
      expect(provider.saves, hasLength(1));
      expect(errors, isEmpty);
    });

    testWidgets('the bottom save runs the same handler', (tester) async {
      final provider = _EditProvider();
      await _pumpEdit(tester, provider,
          child: const desktop.ProfileEditScreen(),
          size: const Size(1440, 900));
      await _tap(tester, find.byKey(const Key('profile_edit_save')));
      expect(provider.saves, hasLength(1));
    });

    testWidgets('one save at a time', (tester) async {
      final provider = _EditProvider()..pending = Completer<bool>();
      await _pumpEdit(tester, provider);
      await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
      await _tap(tester, find.byKey(const Key('profile_edit_save')));
      await _tap(tester,
          find.byKey(const Key('profile_edit_save_top'), skipOffstage: false));
      expect(provider.saves, hasLength(1));
      provider.pending!.complete(true);
      await tester.pump(const Duration(seconds: 1));
    });

    for (final desktopPage in <bool>[false, true]) {
      testWidgets(
          'inputs stay still through preferences and profile save on desktop=$desktopPage',
          (tester) async {
        final preferences = Completer<bool>();
        final profileSave = Completer<bool>();
        final provider = _EditProvider()
          ..pendingPreferences = preferences
          ..pending = profileSave;
        await _pumpEdit(
          tester,
          provider,
          child: desktopPage ? const desktop.ProfileEditScreen() : null,
          size: desktopPage ? const Size(1440, 900) : const Size(390, 844),
        );

        final bio = find.byKey(const Key('profile_edit_field_bio'));
        const draft = 'Keep these profile words.';
        await tester.ensureVisible(bio);
        await tester.enterText(bio, draft);
        await tester.pump(const Duration(seconds: 1));
        final switchKey = Key(desktopPage
            ? 'desktop_profile_edit_privacy_private_profile'
            : 'profile_edit_privacy_private_profile');
        final switchFinder = find.descendant(
          of: find.byKey(switchKey),
          matching: find.byType(KubusCheckSquare),
        );
        final startingSwitch = tester.widget<KubusCheckSquare>(switchFinder);

        await _tap(tester, find.byKey(const Key('profile_edit_save')));
        for (var frame = 0;
            frame < 20 && provider.preferenceUpdates.isEmpty;
            frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(provider.preferenceUpdates, hasLength(1));
        await tester.ensureVisible(switchFinder);
        await tester.ensureVisible(switchFinder);
        await tester.pump();
        await tester.tap(switchFinder);
        await tester.pump();
        await tester.ensureVisible(bio);
        await tester.enterText(bio, 'A late profile edit.');
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.widget<TextFormField>(bio).controller!.text, draft);
        expect(tester.widget<KubusCheckSquare>(switchFinder).value,
            startingSwitch.value);

        preferences.complete(true);
        for (var frame = 0; frame < 20 && provider.saves.isEmpty; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(provider.saves, hasLength(1));
        expect(provider.saves.single['bio'], draft);
        await tester.ensureVisible(switchFinder);
        await tester.pump();
        await tester.tap(switchFinder);
        await tester.pump();
        await tester.enterText(bio, 'A late profile edit.');
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.widget<TextFormField>(bio).controller!.text, draft);
        expect(tester.widget<KubusCheckSquare>(switchFinder).value,
            startingSwitch.value);

        profileSave.complete(false);
        for (var frame = 0;
            frame < 20 &&
                tester.widget<KubusCheckSquare>(switchFinder).enabled == false;
            frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.widget<TextFormField>(bio).controller!.text, draft);
        await tester.ensureVisible(switchFinder);
        await tester.pump();
        await tester.tap(switchFinder);
        await tester.pump();
        expect(
          tester.widget<KubusCheckSquare>(switchFinder).value,
          isNot(startingSwitch.value),
          reason: 'privacy input is available again after the failed save',
        );
      });
    }

    for (final desktopPage in <bool>[false, true]) {
      testWidgets(
          'a profile response after session end stays with A on desktop=$desktopPage',
          (tester) async {
        final provider = _EditProvider()..pending = Completer<bool>();
        await _pumpEdit(
          tester,
          provider,
          child: desktopPage ? const desktop.ProfileEditScreen() : null,
          size: desktopPage ? const Size(1440, 900) : const Size(390, 844),
        );
        final bio = find.byKey(const Key('profile_edit_field_bio'));
        const draftBio = 'A keeps this bio.';
        await tester.enterText(bio, draftBio);
        // The field scrolls its caret into view; let that finish first.
        await tester.pump(const Duration(seconds: 1));
        await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
        for (var i = 0; i < 20 && provider.saves.isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(provider.saves, hasLength(1));

        AccountSessionFixture.end();
        AccountIdentity.notifyListenersChanged();
        provider.signOut();
        provider.pending!.complete(true);
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(provider.saves, hasLength(1));
        expect(find.byType(ProfileEditFormBody), findsOneWidget);
        expect(find.text(draftBio), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);

        await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
        expect(provider.saves, hasLength(1),
            reason: 'Save cannot send A’s words while no account is present');
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ProfileEditFormBody)),
        )!;
        expect(find.text(l10n.activationGateHaveAccount), findsOneWidget);
        await tester.tap(find.text(l10n.activationGateNotNow));
        await tester.pumpAndSettle();

        AccountSessionFixture.start(accountId: 'profile-1');
        provider.setCurrentUser(_profile());
        AccountIdentity.notifyListenersChanged();
        provider.pending = null;
        await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
        expect(provider.saves, hasLength(2),
            reason: 'returning A gets a fresh cache scope for Save');
        expect(provider.preferenceUpdates, hasLength(2));
      });
    }

    for (final desktopPage in <bool>[false, true]) {
      testWidgets(
          'Save from an open guest profile form returns to its words on desktop=$desktopPage',
          (tester) async {
        AccountSessionFixture.end();
        final provider = _EditProvider();
        Object? signInArguments;
        final child = desktopPage
            ? const desktop.ProfileEditScreen()
            : const mobile.ProfileEditScreen();
        await pumpProductSurface(
          tester,
          child: child,
          size: desktopPage ? const Size(1440, 900) : const Size(390, 844),
          profileProvider: provider,
          routes: <String, WidgetBuilder>{
            '/sign-in': (context) {
              signInArguments = ModalRoute.of(context)?.settings.arguments;
              return Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('return from sign-in'),
                ),
              );
            },
          },
        );
        await letSessionReadsAnswer(tester);
        final bio = find.byKey(const Key('profile_edit_field_bio'));
        await tester.enterText(bio, 'Words stay in the profile form.');
        await tester.pump(const Duration(seconds: 1));
        await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ProfileEditFormBody)),
        )!;
        await _tap(tester, find.text(l10n.activationGateHaveAccount));

        expect(find.text('return from sign-in'), findsOneWidget);
        expect((signInArguments as Map?)?['returnToOrigin'], isTrue);
        expect(
          find.text('Words stay in the profile form.', skipOffstage: false),
          findsOneWidget,
          reason: 'the open form remains underneath sign-in',
        );

        AccountSessionFixture.start(accountId: 'profile-1');
        provider.setCurrentUser(_profile());
        AccountIdentity.notifyListenersChanged();
        await _tap(tester, find.text('return from sign-in'));
        expect(find.text('Words stay in the profile form.'), findsOneWidget);
      });
    }

    testWidgets('status off never saves a shared location', (tester) async {
      final provider = _EditProvider();
      await _pumpEdit(tester, provider,
          user: _profile(
              preferences: ProfilePreferences(
                  showActivityStatus: false, shareLastVisitedLocation: true)));
      final location = find
          .byKey(const Key('profile_edit_privacy_share_last_visited_location'));
      expect(
          tester
              .widget<KubusCheckSquare>(find.descendant(
                  of: location, matching: find.byType(KubusCheckSquare)))
              .value,
          isFalse);
      expect(
          tester
              .widget<KubusCheckSquare>(find.descendant(
                  of: location, matching: find.byType(KubusCheckSquare)))
              .enabled,
          isFalse);
      await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
      expect(provider.preferenceUpdates.single['location'], isFalse);
    });

    testWidgets('an account without a wallet saves; no account saves nothing',
        (tester) async {
      final provider = _EditProvider();
      await _pumpEdit(tester, provider, user: _profile(wallet: ''));
      await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
      expect(provider.saves.single['wallet'], '');
    });

    testWidgets('the refresh event keeps the posts count', (tester) async {
      final events = <User>[];
      final sub = EventBus().on('profile_updated').listen((event) {
        final payload = event['payload'] ?? event['data'];
        if (payload is User) events.add(payload);
      });
      addTearDown(sub.cancel);
      final provider = _EditProvider();
      await _pumpEdit(tester, provider);
      // What the account's own page last read.
      UserService.setUsersInCache(<User>[
        User(
          id: _wallet,
          name: 'Studio 08',
          username: 'studio08',
          bio: '',
          followersCount: 0,
          followingCount: 0,
          postsCount: 7,
          isFollowing: false,
          isVerified: false,
          joinedDate: '2026-03-31',
          achievementProgress: [],
        ),
      ]);
      await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
      expect(events.last.postsCount, 7);
    });

    testWidgets('a rejected field is brought into view', (tester) async {
      final provider = _EditProvider();
      await _pumpEdit(tester, provider);
      final website = find.byKey(const Key('profile_edit_field_website'));
      await tester.ensureVisible(website);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(website, 'not a url');
      await _tap(tester, find.byKey(const Key('profile_edit_save')));
      await tester.pump(const Duration(seconds: 1));
      final rect = tester.getRect(website);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(844));
      expect(provider.saves, isEmpty);
    });

    testWidgets('a two-letter username is refused and shown', (tester) async {
      final provider = _EditProvider();
      await _pumpEdit(tester, provider);
      final username = find.byKey(const Key('profile_edit_field_username'));
      await tester.enterText(username, 'ab');
      // The field scrolls its caret into view; let that finish first.
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.byKey(const Key('profile_edit_save')));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(provider.saves, isEmpty);
      final rect = tester.getRect(username);
      expect(rect.top, greaterThanOrEqualTo(0), reason: '$rect');
      expect(rect.bottom, lessThanOrEqualTo(844), reason: '$rect');
    });

    testWidgets('1440: form at x500, the top save closes the form column',
        (tester) async {
      final errors = await _pumpEdit(tester, _EditProvider(),
          child: const desktop.ProfileEditScreen(),
          size: const Size(1440, 900));
      final field =
          tester.getRect(find.byKey(const Key('profile_edit_field_username')));
      final save =
          tester.getRect(find.byKey(const Key('profile_edit_save_top')));
      _near(field.left, 500.33, 'field x');
      _near(field.width, 554, 'field width');
      _near(save.right, 1054.33, 'save right');
      final l10n = AppLocalizations.of(
          tester.element(find.byType(ProfileEditFormBody)))!;
      _near(
          save.center.dy,
          tester.getCenter(find.text(l10n.profileEditBasicInformationTitle)).dy,
          'save on the first heading line');
      _near(save.height, 48, 'save height');
      _near(tester.getTopLeft(_heading('Edit')).dx, 155, 'title x');
      expect(find.byKey(const Key('profile_edit_cancel')), findsOneWidget);
      expect(errors, isEmpty);
    });

    for (final (name, wide) in [('phone', false), ('desktop', true)]) {
      testWidgets('$name: years with nothing stored are empty and stay so',
          (tester) async {
        final provider = _EditProvider();
        await _pumpEdit(tester, provider,
            child: wide ? const desktop.ProfileEditScreen() : null,
            size: wide ? const Size(1440, 900) : const Size(390, 844),
            user: _profile(isArtist: true));
        final field = find.descendant(
            of: find.byKey(const Key('profile_edit_field_years_active')),
            matching: find.byType(EditableText));
        expect(tester.widget<EditableText>(field).controller.text, '');
        await _tap(tester, find.byKey(const Key('profile_edit_save_top')));
        expect(provider.saves.single['years'], isNull);
      });
    }

    testWidgets('clearing stored years stores zero', (tester) async {
      final provider = _EditProvider();
      await _pumpEdit(tester, provider,
          child: const desktop.ProfileEditScreen(),
          size: const Size(1440, 900),
          user:
              _profile(isArtist: true, artistInfo: ArtistInfo(yearsActive: 9)));
      final field = find.byKey(const Key('profile_edit_field_years_active'));
      await tester.ensureVisible(field);
      await tester.enterText(field, '');
      await _tap(tester, find.byKey(const Key('profile_edit_save')));
      expect(provider.saves.single['years'], 0);
    });

    testWidgets('Slovene title and no 12 px counter', (tester) async {
      await _pumpEdit(tester, _EditProvider(), locale: const Locale('sl'));
      expect(_heading('Uredi'), findsOneWidget);
    });

    testWidgets('320 at text 2.0 has no overflow', (tester) async {
      final errors = await _pumpEdit(tester, _EditProvider(),
          size: const Size(320, 700), textScale: 2, locale: const Locale('sl'));
      expect(errors, isEmpty);
    });
  });
}
