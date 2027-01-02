import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/creator/creator_poap_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/artwork_page_fixture.dart';
import '../support/badge_fixtures.dart';
import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../support/settings_fixture.dart';
import 'store_profile_test_helpers.dart';

/// Words a store build does not say, as whole words, in either language.
final _banned = RegExp(
    r'\b(poaps?|nfts?|kub8|wallets?|denarnic[a-z]*|mint(ed|ing|s)?|tokens?)\b',
    caseSensitive: false);

/// Every line the pumped tree draws or names, off stage included.
Iterable<String> _lines(WidgetTester tester) sync* {
  for (final text in tester
      .widgetList<RichText>(find.byType(RichText, skipOffstage: false))) {
    yield text.text.toPlainText();
  }
  for (final field in tester.widgetList<EditableText>(
      find.byType(EditableText, skipOffstage: false))) {
    yield field.controller.text;
  }
  for (final tip in tester
      .widgetList<Tooltip>(find.byType(Tooltip, skipOffstage: false))) {
    yield tip.message ?? '';
  }
}

void _says(WidgetTester tester, {String? proof}) {
  final lines = _lines(tester).toList();
  // The surface really rendered: an empty tree says nothing banned either.
  if (proof != null) {
    expect(lines.any((l) => l.contains(proof)), isTrue,
        reason: 'missing "$proof" in ${lines.take(60).toList()}');
  }
  expect(lines.where(_banned.hasMatch).toList(), isEmpty);
}

http.Response _json(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200,
        headers: {'content-type': 'application/json'});

Map<String, Object?> _record(String key, String id) => {
      key: id,
      'poap': {
        'id': 'record-1',
        'title': 'Opening night',
        'rarity': 'common',
        'rewardKub8': 5,
      },
      'claimed': false,
      'eligibility': {'canClaim': true, 'state': 'claim_ready'},
    };

void _serve({required bool withRecord}) {
  BackendApiService().setHttpClient(MockClient((request) async {
    final path = request.url.path;
    return switch (path) {
      '/api/events/event-1' => _json({
          'event': {
            'id': 'event-1',
            'title': 'Museum evening',
            'status': 'published',
            'startsAt': '2026-12-17T18:00:00.000Z',
            'myRole': 'owner',
          }
        }),
      '/api/events/event-1/poap' when withRecord =>
        _json(_record('eventId', 'event-1')),
      '/api/exhibitions/show-1' => _json({
          'exhibition': {
            'id': 'show-1',
            'title': 'Winter show',
            'status': 'published',
            'myRole': 'owner',
          }
        }),
      '/api/exhibitions/show-1/poap' when withRecord =>
        _json(_record('exhibitionId', 'show-1')),
      _ => _json(<String, Object?>{}),
    };
  }));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService()
        .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
  });

  for (final language in ['en', 'sl']) {
    final locale = Locale(language);
    final l10n = lookupAppLocalizations(locale);
    const tall = Size(390, 6000);

    Future<void> surface(WidgetTester tester, Widget child,
        {String? proof}) async {
      final previous = FlutterError.onError;
      await pumpProductSurface(tester,
          child: child,
          size: tall,
          locale: locale,
          signedInProfile: qaOwner().copyWith(walletAddress: ''));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      FlutterError.onError = previous;
      _says(tester, proof: proof);
    }

    for (final withRecord in [true, false]) {
      storeProfileWidgetTest(
          'event page says no store word ($language, record $withRecord)',
          (tester) async {
        _serve(withRecord: withRecord);
        await surface(tester, const EventDetailScreen(eventId: 'event-1'),
            proof: 'Museum evening');
      });

      storeProfileWidgetTest(
          'exhibition page says no store word ($language, record $withRecord)',
          (tester) async {
        _serve(withRecord: withRecord);
        await surface(
            tester, const ExhibitionDetailScreen(exhibitionId: 'show-1'),
            proof: 'Winter show');
      });
    }

    storeProfileWidgetTest('artwork page says no store word ($language)',
        (tester) async {
      final previous = FlutterError.onError;
      final sample = await showWork(tester, const Size(390, 6000),
          sl: language == 'sl', network: 'devnet');
      final work = sample.getArtworkById(artworkKey)!;
      sample.addOrUpdateArtwork(work.copyWith(metadata: {
        ...?work.metadata,
        'poap': {
          'enabled': true,
          'eventId': 'event-1',
          'rewardAmount': 5,
          'claimUrl': 'https://example.test/claim',
        },
      }));
      await tester.pump(const Duration(milliseconds: 400));
      FlutterError.onError = previous;
      _says(tester, proof: l10n.exhibitionDetailPoapTitle);
    });

    storeProfileWidgetTest('badge form says no store word ($language)',
        (tester) async {
      final config = CreatorPoapConfig()
        ..enabled = true
        ..rewardKub8 = 5;
      addTearDown(config.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = tall;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
              body: SingleChildScrollView(
                  child: CreatorPoapSection(
                      config: config, onChanged: () {}, onPickIcon: () {})))));
      await tester.pump();
      _says(tester, proof: l10n.creatorPoapSectionTitle);
    });

    storeProfileWidgetTest('artwork creator says no store word ($language)',
        (tester) async {
      final drafts = ArtworkDraftsProvider();
      final id = drafts.createDraft();
      drafts.updateOptionalFeatures(
          draftId: id, poapMode: ArtworkPoapMode.kubusPoap);
      final previous = FlutterError.onError;
      await pumpProductSurface(tester,
          child: ArtworkCreatorScreen(draftId: id),
          size: const Size(390, 9000),
          locale: locale,
          signedInProfile: qaOwner().copyWith(walletAddress: ''),
          extraProviders: [
            ChangeNotifierProvider<ArtworkDraftsProvider>.value(value: drafts),
          ]);
      FlutterError.onError = previous;
      // Each step is read: the badge choice stands on the last one.
      _says(tester, proof: l10n.artworkCreatorAboutLabel);
      await tester.enterText(find.byType(TextFormField).at(0), 'Field');
      await tester.enterText(find.byType(TextFormField).at(2), 'Lights.');
      for (var step = 0; step < 2; step++) {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const Key('creator_next')));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        _says(tester);
      }
      _says(tester, proof: l10n.artworkCreatorAttendanceRecordsTitle);
    });

    storeProfileWidgetTest('badges page says no store word ($language)',
        (tester) async {
      final previous = FlutterError.onError;
      await pumpProductSurface(tester,
          child: const AchievementsPage(),
          size: tall,
          locale: locale,
          signedInProfile: qaOwner().copyWith(walletAddress: ''),
          extraProviders: [
            ChangeNotifierProvider<TaskProvider>(
                create: (_) => BadgeTasks(definitions: [
                      badgeDefinition(
                          'first_discovery', 'discovery', 'common', 1,
                          kub8: 10),
                      badgeDefinition(
                          'art_explorer', 'discovery', 'uncommon', 10,
                          kub8: 20),
                    ], progress: drawnProgress())),
          ]);
      FlutterError.onError = previous;
      _says(tester);
    });

    for (final width in [390.0, 1440.0]) {
      storeProfileWidgetTest(
          'settings says no store word ($language, ${width.toInt()})',
          (tester) async {
        await settingsFixture(tester, Size(width, 3000), language: language);
        _says(tester);
      });
    }

    test('shared record words are the plain ones ($language)', () {
      for (final line in [
        l10n.gallerySectionPoap,
        l10n.eventDetailPoapTitle,
        l10n.eventDetailPoapEligibilityNotPublishedHint,
        l10n.eventDetailPoapClaimFailedToast,
        l10n.eventDetailPoapClaimSuccessToast,
        l10n.creatorPoapSectionTitle,
        l10n.creatorPoapEnableTitle,
        l10n.creatorPoapSyncFailedWarning,
        l10n.exhibitionDetailPoapNoneConfiguredOwnerHint,
        l10n.pushAchievementUnlockedUnknownWithoutRewardBody,
        l10n.pushAchievementUnlockedKnownWithoutRewardBody('x'),
      ]) {
        expect(_banned.hasMatch(line), isFalse, reason: line);
      }
      expect(l10n.gallerySectionPoap, l10n.exhibitionDetailPoapTitle);
    });
  }
}
