import 'dart:convert';
import 'dart:ui' show CheckedState;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator_screen.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/creator_fixtures.dart';
import '../../support/product_surface_harness.dart';
import '../../support/verification_fixtures.dart';
import '../../support/qa_font_loader.dart';

/// R62: the creators after the first look, and the findings of review 1.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII=');

final _profile = UserProfile(
  id: 'u1',
  userId: 'u1',
  walletAddress: 'WalletUploader1111111111111111111111111111111',
  username: 'maja',
  displayName: 'Maja Novak',
  bio: '',
  avatar: '',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(
      () => BackendApiService.disableHttpFailureDiagnosticsForTesting = true);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installCreatorServer();
  });

  Finder key(String name) => find.byKey(Key(name));

  void artworkServer({bool fails = false}) {
    BackendApiService().setHttpClient(MockClient((request) async {
      const json = {'content-type': 'application/json'};
      if (request.url.path == '/api/upload') {
        return http.Response(
            jsonEncode({
              'success': true,
              'data': {'relativeUrl': '/uploads/artworks/cover.png'},
            }),
            200,
            headers: json);
      }
      if (request.url.path == '/api/artworks' && request.method == 'POST') {
        if (fails) throw http.ClientException('offline');
        return http.Response(
            jsonEncode({
              'success': true,
              'data': {'id': 'made-1', 'title': 'Field', 'isPublic': true},
            }),
            201,
            headers: json);
      }
      return http.Response('{}', 404, headers: json);
    }));
  }

  Future<(ArtworkDraftsProvider, String)> artwork(
    WidgetTester tester, {
    Size size = const Size(390, 2400),
    Locale locale = const Locale('en'),
    double scale = 1,
  }) async {
    // The person is signed in before the draft is made: a draft does not pass
    // to somebody else who signs in.
    AccountSessionFixture.start(
        accountId: _profile.accountId!, wallet: _profile.walletAddress);
    final drafts = ArtworkDraftsProvider();
    final id = drafts.createDraft();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      locale: locale,
      textScale: scale,
      signedInProfile: _profile,
      extraProviders: [
        ChangeNotifierProvider<ArtworkDraftsProvider>.value(value: drafts),
        ProxyProvider<ThemeProvider, TileProviders>(
            update: (_, theme, __) => TileProviders(theme)),
      ],
      child: ArtworkCreatorScreen(draftId: id),
    );
    FlutterError.onError = prior;
    await settleCreator(tester);
    return (drafts, id);
  }

  Future<void> event(
    WidgetTester tester, {
    bool edit = true,
    Size size = const Size(390, 2400),
    AccountVerificationProvider? verification,
    Locale locale = const Locale('en'),
    double scale = 1,
    bool hosted = false,
  }) async {
    final institutions = InstitutionProvider();
    await institutions.initialize();
    final standing = verification ??
        await readyVerificationProvider(
            verificationState(institutionIds: ['inst-x']));
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      locale: locale,
      textScale: scale,
      signedInProfile: _profile,
      extraProviders: [
        ChangeNotifierProvider<InstitutionProvider>.value(value: institutions),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
            value: standing),
        ProxyProvider<ThemeProvider, TileProviders>(
            update: (_, theme, __) => TileProviders(theme)),
      ],
      child: EventCreator(
          hosted: hosted,
          initialEvent:
              edit ? KubusEvent.fromJson({...creatorStoredEvent}) : null),
    );
    FlutterError.onError = prior;
    await settleCreator(tester);
  }

  Future<void> toPublish(
      WidgetTester tester, ArtworkDraftsProvider drafts, String id) async {
    await tester.enterText(find.byType(TextFormField).at(0), 'Field');
    await tester.enterText(find.byType(TextFormField).at(2), 'Small lights.');
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    drafts.setStep(id, 2);
    await settleCreator(tester);
  }

  Future<void> publish(WidgetTester tester) async {
    await pressInCreator(tester, key('creator_publish'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  // ---- Review 1 -----------------------------------------------------------

  testWidgets('a publish error does not hide a later message', (tester) async {
    artworkServer(fails: true);
    final (drafts, id) = await artwork(tester);
    await toPublish(tester, drafts, id);
    await publish(tester);
    expect(drafts.getDraft(id)!.submitError, isNotNull);
    final failed = drafts.getDraft(id)!.submitError!;

    drafts.setStep(id, 1);
    await settleCreator(tester);
    await pressInCreator(tester, find.text('Back'));
    await pressInCreator(tester, key('creator_next'));
    expect(find.text(failed), findsNothing,
        reason: 'the old error does not stand on another step');
    await pressInCreator(tester, key('creator_add_location'));
    // A comma is a decimal mark now (review 3, finding 4); two of them are not.
    await tester.enterText(find.byType(TextFormField).at(1), '46,0,5');
    await tester.enterText(find.byType(TextFormField).at(2), '14.5');
    await pressInCreator(tester, key('creator_next'));
    final l10n = AppLocalizations.of(tester.element(key('creator_next')))!;
    expect(find.text(l10n.artworkDraftCoordinatesInvalid), findsOneWidget);
  });

  testWidgets('a description over the limit is stopped at save',
      (tester) async {
    await event(tester, size: const Size(1440, 1600));
    await tester.enterText(find.byType(TextFormField).at(1), 'x' * 10001);
    await tester.pump();
    await pressInCreator(tester, key('creator_step_3'));
    await pressInCreator(tester, key('creator_publish'));
    expect(find.text('Event updated'), findsNothing);
    expect(find.textContaining('Description is too long'), findsOneWidget);
  });

  testWidgets('a badge without a title is stopped at save', (tester) async {
    await event(tester, size: const Size(1440, 1600));
    await pressInCreator(tester, key('creator_step_2'));
    await pressInCreator(tester, key('event_badge'));
    await pressInCreator(tester, key('creator_step_3'));
    await pressInCreator(tester, key('creator_publish'));
    expect(find.text('Event updated'), findsNothing);
    expect(find.text('Badge title is required'), findsWidgets);
    expect(key('event_badge'), findsOneWidget);
  });

  // ---- Review 4 -----------------------------------------------------------

  for (final way in ['Done', 'Create another']) {
    testWidgets('a badge that did not save is not dropped by $way unasked',
        (tester) async {
      var poapWrites = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        const json = {'content-type': 'application/json'};
        final path = request.url.path;
        if (path == '/api/institutions') {
          return http.Response(
              jsonEncode({
                'success': true,
                'institutions': [creatorInstitution],
              }),
              200,
              headers: json);
        }
        if (path.endsWith('/poap') && request.method != 'GET') {
          poapWrites += 1;
          return http.Response('{}', 500, headers: json);
        }
        Object data = {'events': <Object>[], 'exhibitions': <Object>[]};
        if (request.method == 'POST' && path == '/api/events') {
          data = {
            'event': {...creatorStoredEvent}
          };
        } else if (request.method == 'PUT' || path == '/api/events/event-9') {
          data = {'event': creatorStoredEvent};
        } else if (path.endsWith('/poap')) {
          data = {'poap': null};
        }
        return http.Response(jsonEncode({'success': true, 'data': data}), 200,
            headers: json);
      }));
      // Done closes a pushed creator; the hub offers "Create another".
      await event(tester, hosted: way != 'Done', size: const Size(1440, 2400));
      await pressInCreator(tester, key('creator_step_2'));
      await pressInCreator(tester, key('event_badge'));
      await tester.enterText(
          find.descendant(
              of: find.byWidgetPredicate(
                  (w) => w is CreatorTextBox && w.label == 'Badge title'),
              matching: find.byType(EditableText)),
          'Walker');
      await pressInCreator(tester, key('creator_step_3'));
      await pressInCreator(tester, key('creator_publish'));
      expect(poapWrites, greaterThan(0));
      await pressInCreator(tester, find.text(way));
      expect(find.text('Leave without saving?'), findsOneWidget);
      await pressInCreator(tester, find.text('Keep editing'));
      expect(find.text(way), findsOneWidget);
    });
  }

  // ---- R62 ----------------------------------------------------------------

  for (final lang in ['en', 'sl']) {
    test('the creator words carry no stop of their own ($lang)', () async {
      final l10n = await AppLocalizations.delegate.load(Locale(lang));
      for (final word in [l10n.artworkCreatorWord, l10n.eventCreatorWord]) {
        expect('.'.allMatches(word).length, 0, reason: word);
      }
    });
  }

  testWidgets('one of several is a radio group with arrow keys',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final (drafts, id) = await artwork(tester);
    final chosen = find.text('Digital art');
    final node = tester.getSemantics(chosen);
    expect(node.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    expect(node.flagsCollection.isChecked, CheckedState.isTrue);
    expect(
        tester
            .getSize(find.ancestor(of: chosen, matching: key('choice_0')))
            .height,
        greaterThanOrEqualTo(44));
    await pressInCreator(tester, find.text('Street art'));
    expect(drafts.getDraft(id)!.category, 'Street Art');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settleCreator(tester);
    expect(drafts.getDraft(id)!.category, 'Sculpture');
    semantics.dispose();
  });

  testWidgets('attendance is one choice with its sentence', (tester) async {
    final (drafts, id) = await artwork(tester);
    await toPublish(tester, drafts, id);
    expect(find.text('No attendance badge'), findsWidgets);
    expect(find.text('Publish without an attendance badge.'), findsOneWidget);
    expect(find.text('Use an existing attendance badge'), findsOneWidget);
    expect(
        find.text(
            'Add an event ID or badge link from an existing attendance setup.'),
        findsNothing);
    await pressInCreator(tester, find.text('Use an existing attendance badge'));
    expect(drafts.getDraft(id)!.poapMode, ArtworkPoapMode.existingPoap);
    expect(find.text('Publish without an attendance badge.'), findsNothing);
  });

  testWidgets('helper, error and the creator row start on the field edge',
      (tester) async {
    await artwork(tester);
    await pressInCreator(tester, key('creator_next'));
    final edge = tester.getTopLeft(find.byType(TextFormField).first).dx;
    for (final text in [
      'Add a title.',
      'Leave blank if the author is unknown.',
      'I am the creator',
    ]) {
      expect(tester.getTopLeft(find.text(text)).dx, moreOrLessEquals(edge),
          reason: text);
    }
  });

  testWidgets('without a photo the cover shows the default drawing',
      (tester) async {
    final (drafts, id) = await artwork(tester);
    Finder drawing() => find.descendant(
        of: key('creator_cover'), matching: find.byType(SvgPicture));
    expect(drawing(), findsOneWidget);
    String asset() =>
        (tester.widget<SvgPicture>(drawing()).bytesLoader as SvgAssetLoader)
            .assetName;
    expect(asset(), contains('artwork-1-gallery'));
    await pressInCreator(tester, find.text('Street art'));
    expect(asset(), contains('artwork-2-gallery'),
        reason: 'the drawing changes with the kind');
    expect(find.text('A drawing stands here until you add a photo.'),
        findsOneWidget);
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    await settleCreator(tester);
    expect(drawing(), findsNothing);
    expect(find.text('A drawing stands here until you add a photo.'),
        findsNothing);
  });

  test('no creator text says POAP', () async {
    for (final lang in ['en', 'sl']) {
      final l10n = await AppLocalizations.delegate.load(Locale(lang));
      for (final text in [
        l10n.creatorPoapSectionTitle,
        l10n.creatorPoapSectionSubtitle,
        l10n.creatorPoapEnableTitle,
        l10n.creatorPoapEnableSubtitle,
        l10n.creatorPoapSyncFailedWarning,
        l10n.artworkCreatorAttendanceRecordsTitle,
        l10n.artworkCreatorAttendanceNoneTitle,
      ]) {
        expect(text, isNot(contains('POAP')), reason: lang);
        expect(text.toLowerCase(), isNot(contains('record')), reason: lang);
        expect(text, isNot(contains('zapis')), reason: lang);
      }
    }
  });

  testWidgets('the made page opens the work, and the id stands last',
      (tester) async {
    artworkServer();
    final (drafts, id) = await artwork(tester);
    await toPublish(tester, drafts, id);
    await publish(tester);
    expect(find.widgetWithText(TextButton, 'Open artwork'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Done'), findsNothing);
    final idTop = tester.getTopLeft(find.textContaining('made-1')).dy;
    for (final text in ['Open artwork', 'Done', 'Collaboration']) {
      expect(tester.getTopLeft(find.text(text)).dy, lessThan(idTop),
          reason: text);
    }
  });

  testWidgets('collaboration on the made page is flat', (tester) async {
    artworkServer();
    final (drafts, id) = await artwork(tester);
    await toPublish(tester, drafts, id);
    await publish(tester);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
  });

  testWidgets('at 900 the step list stands beside fields of 620 at most',
      (tester) async {
    await artwork(tester, size: const Size(900, 1600));
    final list = tester.getRect(key('creator_step_0'));
    final field = tester.getRect(find.byType(TextFormField).first);
    expect(list.right, lessThanOrEqualTo(field.left));
    expect(field.width, lessThanOrEqualTo(620));
  });

  testWidgets('an error at the foot is shown above the island', (tester) async {
    artworkServer(fails: true);
    final (drafts, id) = await artwork(tester, size: const Size(390, 700));
    await toPublish(tester, drafts, id);
    await publish(tester);
    final island = tester.getRect(find.byType(KubusPhoneIsland)).top;
    final error = find.text(drafts.getDraft(id)!.submitError!);
    expect(tester.getRect(error).bottom, lessThan(island));
    expect(tester.getRect(key('creator_publish')).bottom, lessThan(island));
  });

  testWidgets('at 320 with large text the step takes two lines',
      (tester) async {
    await artwork(tester, size: const Size(320, 700), scale: 2);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('Basics'), findsOneWidget);
    expect(find.text('1 of 3 · Basics'), findsNothing);
  });

  // ---- The lead's five touches after the frames ---------------------------

  /// The step's name on the page's edge, with no word broken.
  void expectStepLine(WidgetTester tester, String name) {
    final line = find.byKey(const Key('creator_step_line'));
    final text = find.descendant(of: line, matching: find.text(name));
    expect(text, findsOneWidget, reason: name);
    final gutter = KubusGrid.of(tester.element(line)).gutter;
    expect(tester.getTopLeft(text).dx, moreOrLessEquals(gutter), reason: name);
    final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)));
    var from = 0;
    for (final word in name.split(' ')) {
      final start = name.indexOf(word, from);
      from = start + word.length;
      final lines = paragraph
          .getBoxesForSelection(
              TextSelection(baseOffset: start, extentOffset: from))
          .map((box) => box.top.round())
          .toSet();
      expect(lines, hasLength(1), reason: '$word of $name');
    }
  }

  for (final lang in ['en', 'sl']) {
    testWidgets('at 320 with large text every step name is whole ($lang)',
        (tester) async {
      // Whether a word fits is a matter of the real face.
      await tester.runAsync(QaFontLoader.ensureLoaded);
      final locale = Locale(lang);
      final l10n = await AppLocalizations.delegate.load(locale);
      final (drafts, id) = await artwork(tester,
          size: const Size(320, 700), locale: locale, scale: 2);
      for (final (step, name) in [
        l10n.artworkCreatorStepBasics,
        l10n.artworkCreatorStepPlace,
        l10n.commonPublish,
      ].indexed) {
        drafts.setStep(id, step);
        await settleCreator(tester);
        expectStepLine(tester, name);
      }
      await tester.pumpWidget(const SizedBox.shrink());

      await event(tester, size: const Size(320, 700), locale: locale, scale: 2);
      for (final (step, name) in [
        l10n.eventCreatorBasicsTitle,
        l10n.eventCreatorDateTimeTitle,
        l10n.eventCreatorDetailsTitle,
        l10n.eventCreatorReviewTitle,
      ].indexed) {
        if (step > 0) await pressInCreator(tester, key('creator_next'));
        expectStepLine(tester, name);
      }
    });
  }

  for (final lang in ['en', 'sl']) {
    testWidgets('the title says edit only when editing ($lang)',
        (tester) async {
      final l10n = await AppLocalizations.delegate.load(Locale(lang));
      String title() =>
          tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title;
      await event(tester, locale: Locale(lang));
      expect(title(), l10n.eventCreatorShellEditTitle);
      await tester.pumpWidget(const SizedBox.shrink());
      await event(tester, edit: false, locale: Locale(lang));
      expect(title(), l10n.eventCreatorWord);
    });
  }

  testWidgets('a network fee without a figure is not shown', (tester) async {
    artworkServer();
    final (drafts, id) = await artwork(tester);
    await toPublish(tester, drafts, id);
    drafts.updateOptionalFeatures(
        draftId: id, poapMode: ArtworkPoapMode.existingPoap);
    await settleCreator(tester);
    expect(find.text('Estimated network fees'), findsNothing);
    expect(find.text('Unavailable'), findsNothing);
  });

  testWidgets('the review names the attendance choice briefly', (tester) async {
    final (drafts, id) = await artwork(tester, size: const Size(390, 2400));
    await toPublish(tester, drafts, id);
    for (final (mode, words) in [
      (ArtworkPoapMode.none, 'None'),
      (ArtworkPoapMode.existingPoap, 'Existing badge'),
      (ArtworkPoapMode.kubusPoap, 'New, with art.kubus'),
    ]) {
      drafts.updateOptionalFeatures(draftId: id, poapMode: mode);
      await settleCreator(tester);
      final value = find.text(words, findRichText: true);
      expect(value, findsOneWidget, reason: words);
      // On its row: beside the label, not under it.
      final label = find.descendant(
          of: find.ancestor(of: value, matching: find.byType(Wrap)).first,
          matching: find.text('Attendance badge'));
      expect(tester.getTopLeft(value).dy,
          moreOrLessEquals(tester.getTopLeft(label).dy, epsilon: 4),
          reason: words);
    }
  });

  testWidgets('a failed institution read says what did not load',
      (tester) async {
    await event(tester,
        edit: false, verification: await unavailableVerificationProvider());
    expect(find.text('Your institutions did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('the store build says nothing about editions or a wallet',
      (tester) async {
    final (drafts, id) = await artwork(tester);
    for (var step = 0; step < 3; step++) {
      drafts.setStep(id, step);
      await settleCreator(tester);
      if (step == 2) {
        await pressInCreator(
            tester, find.text('Create with art.kubus', findRichText: true));
      }
      for (final word in ['edition', 'allet', 'KUB8', 'Devnet']) {
        expect(find.textContaining(word, findRichText: true), findsNothing,
            reason: '$word on step $step');
      }
    }
  }, skip: AppConfig.web3Enabled);

  testWidgets('no institution is said only after a read, with a way out',
      (tester) async {
    final loading = AccountVerificationProvider();
    addTearDown(loading.dispose);
    await event(tester, edit: false, verification: loading);
    expect(find.textContaining('no institutions'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());

    await event(tester,
        edit: false,
        verification: await readyVerificationProvider(verificationState()));
    expect(find.textContaining('no institutions'), findsOneWidget);
    expect(find.text('Request a new institutional presence'), findsOneWidget);
  });
}
