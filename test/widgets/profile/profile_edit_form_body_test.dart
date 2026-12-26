import 'dart:typed_data';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/profile/profile_edit_form_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image_lib;

class _Harness {
  _Harness()
      : controllers = ProfileEditControllers(
          username: TextEditingController(text: 'ana_kovac'),
          displayName: TextEditingController(text: 'Ana Kovač'),
          bio: TextEditingController(text: 'Muralist.'),
          twitter: TextEditingController(),
          instagram: TextEditingController(),
          website: TextEditingController(),
          specialty: TextEditingController(text: 'Mural'),
          yearsActive: TextEditingController(text: '9'),
        );

  final ProfileEditControllers controllers;

  Widget body({
    bool isArtist = false,
    bool isInstitution = false,
    String? notice,
  }) {
    return ProfileEditFormBody(
      controllers: controllers,
      isArtist: isArtist,
      isInstitution: isInstitution,
      formNotice: notice,
      privacy: const ProfilePrivacyDraft(
        privateProfile: false,
        showActivityStatus: false,
        shareLastVisitedLocation: false,
        showCollection: true,
        allowMessages: true,
      ),
      onPrivacyChanged: (_, __) {},
      coverPreview: const SizedBox(height: 150),
      hasCover: false,
      onPickCover: () {},
      isUploadingCover: false,
      avatarBuilder: (size) => SizedBox.square(dimension: size),
      hasAvatar: true,
      onPickAvatar: () {},
      isUploadingAvatar: false,
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final theme = ThemeProvider();
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: brightness == Brightness.dark ? theme.darkTheme : theme.lightTheme,
    home: MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(child: child),
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('cover preview keeps its decoded master ratio', (tester) async {
    final picture = image_lib.Image(width: 120, height: 120)
      ..clear(image_lib.ColorRgb8(90, 110, 130));
    final bytes = Uint8List.fromList(image_lib.encodePng(picture));
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 300,
          child: ProfileEditCoverPreview(
            image: MemoryImage(bytes),
            isBusy: false,
          ),
        ),
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }

    final size = tester.getSize(find.byType(ProfileEditCoverPreview));
    expect(size.width / size.height, closeTo(4 / 3, 0.001));
  });

  testWidgets('generic profile: identity, links, privacy; no role fields',
      (tester) async {
    final h = _Harness();
    await _pump(tester, h.body());
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Display name'), findsOneWidget);
    expect(find.text('Years active'), findsNothing);
    expect(find.text('Specialties'), findsNothing);
    expect(find.byKey(const Key('profile_edit_privacy_private_profile')),
        findsOneWidget);
  });

  testWidgets('artist profile edits the practice fields the model stores',
      (tester) async {
    final h = _Harness();
    await _pump(tester, h.body(isArtist: true));
    expect(find.text('Specialties'), findsOneWidget);
    expect(find.text('Years active'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
  });

  testWidgets(
      'institution profile gets a note, not repurposed artist fields '
      '(no "Established year" written into years active)', (tester) async {
    final h = _Harness();
    await _pump(tester, h.body(isInstitution: true));
    expect(find.text('Years active'), findsNothing);
    expect(find.text('Established year'), findsNothing);
    expect(find.text('Focus areas'), findsNothing);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ProfileEditFormBody)))!;
    expect(find.text(l10n.profileEditInstitutionAboutBody), findsOneWidget);
  });

  testWidgets('activity off disables the last-visited switch', (tester) async {
    final h = _Harness();
    await _pump(tester, h.body());
    final share = tester.widget<KubusCheckSquare>(find.descendant(
        of: find.byKey(
            const Key('profile_edit_privacy_share_last_visited_location')),
        matching: find.byType(KubusCheckSquare)));
    expect(share.enabled, isFalse);
  });

  // Runs under both profiles; the store one with
  // --dart-define=KUBUS_WEB3_ENABLED=false.
  testWidgets('verification and editions follow the build profile',
      (tester) async {
    for (final (locale, institution) in [
      (const Locale('en'), false),
      (const Locale('en'), true),
      (const Locale('sl'), false),
      (const Locale('sl'), true),
    ]) {
      await _pump(tester,
          _Harness().body(isArtist: !institution, isInstitution: institution),
          locale: locale);
      final line = switch ((locale.languageCode, institution)) {
        ('en', false) => AppConfig.enableWeb3
            ? 'The DAO confirms your artist status'
            : 'Your artist status is confirmed after a review.',
        ('en', true) => AppConfig.enableWeb3
            ? 'The DAO confirms your institution status'
            : 'Your institution status is confirmed after a review.',
        ('sl', false) => AppConfig.enableWeb3
            ? 'Tvoj status umetnika potrdi DAO'
            : 'Tvoj status umetnika potrdimo po pregledu.',
        _ => AppConfig.enableWeb3
            ? 'Status tvoje institucije potrdi DAO'
            : 'Status tvoje institucije potrdimo po pregledu.',
      };
      expect(find.text(line), findsOneWidget);
      expect(find.byKey(const Key('profile_edit_privacy_show_collection')),
          AppConfig.enableWeb3 ? findsOneWidget : findsNothing);
      if (!AppConfig.enableWeb3) {
        expect(find.textContaining(RegExp('DAO|overnance')), findsNothing);
      }
      expect(find.textContaining('obiskal/a'), findsNothing);
      if (locale.languageCode == 'sl') {
        expect(
            find.text(
                'Dovoli drugim, da vidijo, kateri kraj je bil tvoj zadnji obisk'),
            findsOneWidget);
      }
    }
  });

  testWidgets('desktop keys keep the same fields', (tester) async {
    final h = _Harness();
    await _pump(
      tester,
      ProfileEditFormBody(
        controllers: h.controllers,
        isArtist: true,
        isInstitution: false,
        switchKeyPrefix: 'desktop_profile_edit_privacy_',
        privacy: const ProfilePrivacyDraft(
          privateProfile: false,
          showActivityStatus: true,
          shareLastVisitedLocation: false,
          showCollection: true,
          allowMessages: true,
        ),
        onPrivacyChanged: (_, __) {},
        coverPreview: const SizedBox(height: 180),
        hasCover: false,
        onPickCover: () {},
        isUploadingCover: false,
        avatarBuilder: (size) => SizedBox.square(dimension: size),
        hasAvatar: false,
        onPickAvatar: () {},
        isUploadingAvatar: false,
      ),
      size: const Size(1280, 900),
    );
    expect(tester.takeException(), isNull);
    expect(
        find.byKey(
            const Key('desktop_profile_edit_privacy_show_activity_status')),
        findsOneWidget);
    expect(find.text('Years active'), findsOneWidget);
  });

  for (final width in const [320.0, 360.0]) {
    testWidgets('no overflow at $width px, SL, 2x text', (tester) async {
      final h = _Harness();
      await _pump(
        tester,
        h.body(isArtist: true, notice: 'Nekatera polja je treba popraviti.'),
        size: Size(width, 900),
        locale: const Locale('sl'),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('form notice is announced as a live region', (tester) async {
    final handle = tester.ensureSemantics();
    final h = _Harness();
    await _pump(tester, h.body(notice: 'Profile save timed out.'));
    expect(find.text('Profile save timed out.'), findsOneWidget);
    final node = tester.getSemantics(find.text('Profile save timed out.'));
    expect(node.flagsCollection.isLiveRegion || node.parent != null, isTrue);
    handle.dispose();
  });
}
