import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop;
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/profile/family_page_measure.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import 'package:art_kubus/widgets/profile/profile_edit_view.dart';

/// The points of the independent review of 23 December on the artwork wall,
/// the profile edit and the states.
class _Provider extends ProfileProvider {
  int saves = 0;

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
    saves++;
    return true;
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
  }) async =>
      true;
}

UserProfile _profile() => UserProfile(
      isArtist: true,
      id: 'profile-1',
      userId: 'profile-1',
      walletAddress: 'ReviewWallet111111111111111111111111111111',
      username: 'studio08',
      displayName: 'Studio 08',
      bio: 'Existing bio',
      avatar: '',
      createdAt: DateTime.utc(2026, 3, 31),
      updatedAt: DateTime.utc(2026, 3, 31),
    );

/// The harness leaves `FlutterError.onError` replaced, and then a failing
/// expectation hangs; the framework's handler goes back after the pump.
Future<List<String>> _surface(
  WidgetTester tester, {
  required Widget child,
  required ProfileProvider provider,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  DeepLinkProvider? links,
}) async {
  await tester.runAsync(QaFontLoader.ensureLoaded);
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child,
    size: size,
    locale: locale,
    textScale: textScale,
    profileProvider: provider,
    signedInProfile: _profile(),
    extraProviders: [
      if (links != null) ChangeNotifierProvider.value(value: links),
    ],
  );
  FlutterError.onError = handler;
  return errors;
}

/// The edit screen opened from a page, so there is somewhere to go back to.
class _Opener extends StatelessWidget {
  const _Opener(this.page);

  final Widget page;

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => page)),
          child: const Text('open edit'),
        ),
      );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open edit'));
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder);
  await _settle(tester);
}

const _bio = Key('profile_edit_field_bio');
const _topSave = Key('profile_edit_save_top');
const _bottomSave = Key('profile_edit_save');
const _question = 'Leave without saving?';

Finder _editable(Key key) =>
    find.descendant(of: find.byKey(key), matching: find.byType(EditableText));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('leaving with typed text', () {
    testWidgets('an untouched form closes at once', (tester) async {
      await _surface(tester,
          child: const _Opener(mobile.ProfileEditScreen()),
          provider: _Provider());
      await _open(tester);
      await _tap(tester, find.byTooltip('Back'));
      expect(find.text(_question), findsNothing);
      expect(find.byType(mobile.ProfileEditScreen), findsNothing);
    });

    testWidgets('phone: Back and the system Back ask; Keep stays, Leave goes',
        (tester) async {
      final provider = _Provider();
      await _surface(tester,
          child: const _Opener(mobile.ProfileEditScreen()), provider: provider);
      await _open(tester);
      await tester.enterText(find.byKey(_bio), 'Typed and not saved');
      await tester.pump(const Duration(seconds: 1));

      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text(_question), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await _settle(tester);
      expect(find.byType(mobile.ProfileEditScreen), findsOneWidget);
      expect(find.text('Typed and not saved'), findsOneWidget);

      await tester.drag(
          find.byType(CustomScrollView).first, const Offset(0, 4000));
      await _settle(tester);
      await _tap(tester, find.byTooltip('Back'));
      expect(find.text(_question), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await _settle(tester);
      expect(find.byType(mobile.ProfileEditScreen), findsNothing);
      expect(provider.saves, 0);
    });

    testWidgets('a changed switch counts, and Cancel asks on the wide page',
        (tester) async {
      await _surface(tester,
          child: const _Opener(desktop.ProfileEditScreen()),
          provider: _Provider(),
          size: const Size(1440, 900));
      await _open(tester);
      await _tap(tester,
          find.byKey(const Key('desktop_profile_edit_privacy_allow_messages')));
      await _tap(tester, find.byKey(const Key('profile_edit_cancel')));
      expect(find.text(_question), findsOneWidget);
    });

    testWidgets('a saved form closes without the question', (tester) async {
      await _surface(tester,
          child: const _Opener(mobile.ProfileEditScreen()),
          provider: _Provider());
      await _open(tester);
      await tester.enterText(find.byKey(_bio), 'Typed and saved');
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.byKey(_bottomSave));
      expect(find.text(_question), findsNothing);
      expect(find.byType(mobile.ProfileEditScreen), findsNothing);
    });

    testWidgets('in the desktop shell: the shell asks, and a save closes',
        (tester) async {
      final links = DeepLinkProvider();
      addTearDown(links.dispose);
      var saved = 0;
      await _surface(tester,
          child: const DesktopShell(),
          provider: _Provider(),
          size: const Size(1440, 900),
          links: links);
      DesktopShellScope scope() =>
          tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
      Future<void> openEdit() async {
        scope().pushScreen(desktop.ProfileEditScreen(onSaved: () async {
          saved++;
        }));
        await _settle(tester);
        await tester.enterText(find.byKey(_bio), 'Typed in the shell');
        await tester.pump(const Duration(seconds: 1));
      }

      await openEdit();
      scope().popScreen();
      await _settle(tester);
      expect(find.text(_question), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await _settle(tester);
      expect(find.byType(desktop.ProfileEditScreen), findsNothing);

      await openEdit();
      await _tap(tester, find.byKey(_bottomSave));
      expect(saved, 1);
      expect(find.text(_question), findsNothing);
      expect(find.byType(desktop.ProfileEditScreen), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
    });
  });

  for (final (name, wide) in [('phone', false), ('desktop', true)]) {
    final page = wide
        ? const desktop.ProfileEditScreen() as Widget
        : const mobile.ProfileEditScreen();
    final size = wide ? const Size(1440, 900) : const Size(390, 844);

    testWidgets('$name: both Saves wait while a picture is uploaded',
        (tester) async {
      for (final cover in [false, true]) {
        final provider = _Provider();
        await _surface(tester, child: page, provider: provider, size: size);
        final dynamic state = tester.state(find.byType(ProfileEditView));
        state.debugControllerForTesting.debugSetMediaSyncState(
          isUploadingCover: cover,
          isUploadingAvatar: !cover,
        );
        await tester.pump();
        for (final key in [_topSave, _bottomSave]) {
          final button = tester
              .widget<KubusSquareButton>(find.byKey(key, skipOffstage: false));
          expect(button.onPressed, isNull, reason: '$key cover=$cover');
          expect(button.label, 'Uploading…');
        }
        state.debugControllerForTesting.saveProfile();
        await _settle(tester);
        expect(provider.saves, 0);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('$name: after an account switch Save closes and writes nothing',
        (tester) async {
      final provider = _Provider();
      AccountIdentity.setAccountKey('account-a');
      addTearDown(AccountIdentity.resetForTesting);
      await _surface(tester,
          child: _Opener(page), provider: provider, size: size);
      await _open(tester);
      await tester.enterText(find.byKey(_bio), 'A writes this');
      await tester.pump(const Duration(seconds: 1));
      AccountIdentity.setAccountKey('account-b');
      await _tap(tester, find.byKey(_bottomSave));
      expect(provider.saves, 0);
      expect(find.text(_question), findsNothing);
      expect(find.byType(page.runtimeType), findsNothing);
    });
  }

  testWidgets('phone: a drag on the page closes the keyboard', (tester) async {
    await _surface(tester,
        child: const mobile.ProfileEditScreen(), provider: _Provider());
    await _tap(tester, find.byKey(_bio));
    expect(tester.widget<EditableText>(_editable(_bio)).focusNode.hasFocus,
        isTrue);
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -120));
    await _settle(tester);
    expect(
        tester
            .widget<EditableText>(find.descendant(
                of: find.byKey(_bio, skipOffstage: false),
                matching: find.byType(EditableText, skipOffstage: false)))
            .focusNode
            .hasFocus,
        isFalse);
  });

  for (final locale in ['en', 'sl']) {
    testWidgets('320 $locale: no example in a field is cut', (tester) async {
      await _surface(tester,
          child: const mobile.ProfileEditScreen(),
          provider: _Provider(),
          size: const Size(320, 700),
          locale: Locale(locale));
      final l10n = lookupAppLocalizations(Locale(locale));
      for (final hint in [
        l10n.profileEditArtistSpecialtiesHint,
        l10n.profileEditArtistYearsActiveHint,
        l10n.profileEditSocialWebsiteHint,
        l10n.profileEditSocialHandleHint,
      ]) {
        final found = find.text(hint, skipOffstage: false);
        expect(found, findsWidgets, reason: hint);
        for (final element in found.evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          expect(paragraph.didExceedMaxLines, isFalse, reason: hint);
          expect(paragraph.getMaxIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(paragraph.size.width + 0.5),
              reason: hint);
        }
      }
    });
  }

  testWidgets('lines under a field stand on the field edges', (tester) async {
    await _surface(tester,
        child: const mobile.ProfileEditScreen(), provider: _Provider());
    final bio = find.byKey(_bio, skipOffstage: false);
    await tester.ensureVisible(bio);
    await _settle(tester);
    final counter = find.text('12/500');
    expect(tester.getTopRight(counter).dx,
        closeTo(tester.getTopRight(bio).dx, 0.5));

    final specialty = find.byKey(const Key('profile_edit_field_specialty'),
        skipOffstage: false);
    await tester.ensureVisible(specialty);
    await _settle(tester);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
        tester
            .getTopLeft(find.text(l10n.profileEditArtistSpecialtiesHelper))
            .dx,
        closeTo(tester.getTopLeft(specialty).dx, 0.5));

    final website = find.byKey(const Key('profile_edit_field_website'),
        skipOffstage: false);
    await tester.ensureVisible(website);
    await tester.enterText(website, 'not a url');
    final dynamic editor = tester.state(find.byType(ProfileEditView));
    editor.debugControllerForTesting.saveProfile();
    await _settle(tester);
    final message = find.descendant(
        of: website,
        matching: find.text(l10n.profileEditSocialUrlInvalidError),
        skipOffstage: false);
    expect(tester.getTopLeft(message).dx,
        closeTo(tester.getTopLeft(website).dx, 0.5));
  });

  testWidgets('a resize across 1440 keeps the page it holds', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1600, 900);
    addTearDown(tester.view.reset);
    final controller = ScrollController(keepScrollOffset: false);
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: FamilyPageMeasure(
        child: ListView(controller: controller, children: [
          for (var i = 0; i < 60; i++) SizedBox(height: 60, child: Text('$i')),
        ]),
      ),
    ));
    expect(tester.getSize(find.byType(ListView)).width, 1440);
    controller.jumpTo(600);
    tester.view.physicalSize = const Size(1200, 900);
    await tester.pump();
    expect(controller.offset, 600);
    expect(tester.getSize(find.byType(ListView)).width, 1200);
  });

  testWidgets('a lazy list keeps the wall as far as it was opened',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 700);
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ListView(controller: controller, children: [
          ArtworkWall(items: [
            for (var i = 0; i < 20; i++)
              ArtworkWallItem(id: '$i', title: 'Work $i'),
          ]),
          const SizedBox(height: 8000),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Show more artworks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show more artworks'));
    await tester.pumpAndSettle();
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('Work 19', skipOffstage: false), findsOneWidget);
  });

  testWidgets('the wall decodes a picture no larger than it shows',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ArtworkWall(items: [
          ArtworkWallItem(id: 'a', imageUrl: 'https://example.com/a.jpg'),
        ]),
      ),
    ));
    expect(
        tester
            .widget<KubusCachedImage>(find.byType(KubusCachedImage))
            .decodeToDisplaySize,
        isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('disabled squares do not look enabled', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          const KubusCheckSquare(value: false),
          const KubusCheckSquare(value: false, enabled: false),
          KubusSquareButton(label: 'on', onPressed: () {}),
          const KubusSquareButton(label: 'off', onPressed: null),
        ]),
      ),
    ));
    Color frame(int index) => tester
        .widget<ColoredBox>(find
            .descendant(
                of: find.byType(KubusCheckSquare).at(index),
                matching: find.byType(ColoredBox))
            .first)
        .color;
    expect(frame(1), isNot(frame(0)));
    Color? ground(String label) => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, label))
        .style!
        .backgroundColor!
        .resolve(<WidgetState>{});
    final ink =
        KubusFamilyColors.of(tester.element(find.byType(Column).first)).ink;
    expect(ground('on'), ink);
    expect(ground('off'), isNot(ink));
  });

  test('the Slovene and English words of the review', () {
    final sl = lookupAppLocalizations(const Locale('sl'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(sl.profileEditVerifiedArtistTitle, 'Preverjen status umetnika');
    expect(
        sl.profileEditVerifiedInstitutionTitle, 'Preverjen status institucije');
    // Ruling on review 2, point 5: the field draws the "@" itself.
    expect(sl.profileEditSocialHandleHint, 'ime');
    expect(sl.settingsShowCollectionTitle, 'Pokaži digitalne izdaje');
    expect(sl.settingsShowCollectionSubtitle,
        'Vidijo jih obiskovalci tvojega profila');
    expect(sl.profileEditPrivacyVisibilitySubtitle,
        'Določi, kdo vidi tvojo vsebino');
    expect(en.profileEditPrivacyVisibilitySubtitle,
        'Choose who sees what you share');
  });
}
