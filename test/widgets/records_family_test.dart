import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/map/marker_info_detail_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_claim_sheet.dart';
import 'package:art_kubus/widgets/authored_by_self_toggle.dart';
import 'package:art_kubus/widgets/creator/creator_poap_section.dart';
import 'package:art_kubus/widgets/map/dialogs/kubus_map_attribution_dialog.dart';
import 'package:art_kubus/widgets/map/kubus_activation_prompt_card.dart';
import 'package:art_kubus/widgets/verification/artist_verification_panel.dart';
import 'package:art_kubus/widgets/verification/institution_verification_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';
import '../support/verification_fixtures.dart';
import '../support/island_harness.dart' show islandReads;

/// Set to a folder to write each page as a picture while the test runs.
final _out = Platform.environment['KUBUS_FRAMES'];

Future<void> _shot(WidgetTester tester, String name) async {
  if (_out == null) return;
  final root = tester.binding.rootElement!.renderObject!;
  final layer = root.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(root.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

/// The claim, application and badge pages at phone and desktop width, light
/// in English and dark in Slovene with large text.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => QaFontLoader.ensureLoaded());

  Future<void> run(
    WidgetTester tester,
    String name,
    Widget child, {
    AccountVerificationProvider? verification,
    ActivationPromptProvider? activation,
    Future<void> Function()? open,
    bool bare = false,
  }) async {
    for (final (suffix, size, locale, scale, dark) in [
      ('390', const Size(390, 844), 'en', 1.0, false),
      ('1440', const Size(1440, 900), 'en', 1.0, false),
      ('390-sl13-dark', const Size(390, 844), 'sl', 1.3, true),
    ]) {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      final theme = ThemeProvider();
      await tester.pumpWidget(MultiProvider(
        key: ValueKey('$name$suffix'),
        providers: [
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          ...islandReads(person: true),
          if (verification != null)
            ChangeNotifierProvider<AccountVerificationProvider>.value(
                value: verification),
          if (activation != null)
            ChangeNotifierProvider<ActivationPromptProvider>.value(
                value: activation),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme.lightTheme,
          darkTheme: theme.darkTheme,
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: c!,
          ),
          home: bare
              ? child
              : Scaffold(
                  body: SingleChildScrollView(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Padding(
                          padding: const EdgeInsets.all(21),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      if (open != null) await open();
      await tester.pump(const Duration(milliseconds: 600));
      await _shot(tester, '$name-$suffix');
      expect(tester.takeException(), isNull, reason: '$name $suffix');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }
    tester.view.reset();
  }

  Widget opener(void Function(BuildContext) press) => Builder(
        builder: (context) => TextButton(
          onPressed: () => press(context),
          child: const Text('open'),
        ),
      );

  testWidgets('verification', (tester) async {
    final fresh = await readyVerificationProvider(verificationState());
    final rejected = await readyVerificationProvider(
        verificationState(applicationStatus: 'rejected'));
    final requests = await readyVerificationProvider(verificationState(
      presenceRequests: [
        {'id': 'r1', 'name': 'Galerija Kresija', 'status': 'submitted'},
      ],
    ));
    await run(tester, 'artist-new', const ArtistVerificationPanel(),
        verification: fresh);
    await run(tester, 'artist-rejected', const ArtistVerificationPanel(),
        verification: rejected);
    await run(tester, 'institution', const InstitutionVerificationPanel(),
        verification: requests);
    for (final (name, press) in [
      ('artist-form', showArtistApplicationSheet),
      ('request-form', showInstitutionPresenceRequestSheet),
      ('directory', showInstitutionDirectorySheet),
    ]) {
      await run(tester, name, opener(press), verification: fresh,
          open: () async {
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      });
    }
  });

  testWidgets('claim, attribution, prompt, marker, badge', (tester) async {
    Future<void> tapOpen() async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await run(
        tester,
        'claim-sheet',
        opener((c) => showInstitutionClaimSheet(c,
            institution: Institution.fromJson({
              'id': 'i1',
              'name': 'Mestna galerija Ljubljana',
              'description': '',
              'type': 'gallery',
              'address': 'Mestni trg 5',
              'latitude': 46.05,
              'longitude': 14.5,
              'contactEmail': '',
              'website': '',
              'stats': <String, dynamic>{
                'totalVisitors': 0,
                'activeEvents': 0,
                'artworkViews': 0,
                'revenue': 0,
                'visitorGrowth': 0,
                'revenueGrowth': 0
              },
              'isVerified': false,
              'createdAt': '2026-01-01T00:00:00Z',
              'updatedAt': '2026-01-01T00:00:00Z'
            }))),
        open: tapOpen);
    await run(
        tester, 'attribution', opener((c) => showKubusMapAttributionDialog(c)),
        open: tapOpen);
    final activation = ActivationPromptProvider();
    await tester.runAsync(() async {
      for (var i = 0; i < ActivationPromptProvider.viewsBeforePrompt; i++) {
        await activation.recordEntityView();
      }
    });
    await run(tester, 'prompt', const KubusActivationPromptCard(),
        activation: activation);
    final marker = ArtMarker.fromMap(<String, dynamic>{
      'id': 'm1',
      'name': 'Ponjava VI',
      'description': 'A canvas installation stretched between two facades.',
      'latitude': 46.05,
      'longitude': 14.5,
      'markerType': 'event',
      'createdAt': '2026-07-01T10:00:00.000Z',
      'createdBy': 'tester',
      'metadata': <String, dynamic>{
        'subjectType': 'exhibition',
        'subjectId': 'x1',
        'locationName': 'Kino Šiška',
        'startsAt': '2026-08-01T18:00:00.000Z',
      },
    });
    await run(tester, 'marker', MarkerInfoDetailScreen(marker: marker),
        bare: true);
    final config = CreatorPoapConfig(enabled: true, title: 'Opening night');
    await run(
        tester,
        'badge',
        CreatorPoapSection(
            config: config,
            inlineTitle: 'Attendance badge',
            inlineSubtitle: 'For people who were there',
            onChanged: () {},
            onPickIcon: () {}));
    await run(
        tester,
        'authored',
        AuthoredBySelfToggle(
            value: true, profileName: 'Ana Novak', onChanged: (_) {}));
  });
}
