import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/verification_fixtures.dart';

final _out =
    Platform.environment['KUBUS_FRAMES'] ?? 'output/qa/creators/frames';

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

Future<Uint8List> _picture(int seed) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xFF39506B), BlendMode.src);
  for (var i = 0; i < 40; i++) {
    canvas.drawCircle(
      Offset((i * 97 + seed * 31) % 640, (i * 53 + seed * 71) % 800),
      8 + (i % 5) * 7,
      Paint()..color = Color(i.isEven ? 0xFFF2C14E : 0xFFE9E4D8),
    );
  }
  final image = await recorder.endRecording().toImage(640, 800);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

typedef _Act = Future<void> Function(
    WidgetTester tester, ArtworkDraftsProvider drafts, String id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1') {
    test('creator frames', () {}, skip: 'Set KUBUS_RUN_VISUAL_QA=1 to render.');
    return;
  }
  setUpAll(() async {
    Directory(_out).createSync(recursive: true);
    await QaFontLoader.ensureLoaded();
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> press(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await settle(tester);
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
    // A save may retry before it answers.
    if (key == 'creator_publish') {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(seconds: 1));
      }
    }
  }

  Future<void> fill(
      WidgetTester tester, ArtworkDraftsProvider drafts, String id) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Field of Light');
    await tester.enterText(
        fields.at(2), 'A field of small lights that follow your steps.');
    final cover = await tester.runAsync(() => _picture(1));
    final more = await tester.runAsync(() => _picture(5));
    drafts.setCover(draftId: id, bytes: cover!, fileName: 'cover.png');
    drafts.addGalleryItems(id, [
      ArtworkDraftGalleryItem(bytes: more!, fileName: 'from-the-bridge.jpg'),
      ArtworkDraftGalleryItem(bytes: cover, fileName: 'at-night.jpg'),
    ]);
    await settle(tester);
  }

  void frame(
    String name,
    Size size, {
    _Act? act,
    String lang = 'en',
    bool dark = false,
    double scale = 1,
    bool signedIn = true,
    bool full = true,
    _Act? after,
  }) {
    testWidgets(name, (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      BackendApiService().resetCredentialStoreForTesting(
          store: AuthCredentialStore(web: true));
      addTearDown(BackendApiService().resetCredentialStoreForTesting);
      BackendApiService().setAuthTokenForTesting('token');
      final drafts = ArtworkDraftsProvider();
      final id = drafts.createDraft();
      final errors = await pumpProductSurface(
        tester,
        size: size,
        locale: Locale(lang),
        brightness: dark ? Brightness.dark : Brightness.light,
        textScale: scale,
        signedInProfile: signedIn ? _profile : null,
        extraProviders: [
          ChangeNotifierProvider<ArtworkDraftsProvider>.value(value: drafts),
          ProxyProvider<ThemeProvider, TileProviders>(
              update: (_, theme, __) => TileProviders(theme)),
        ],
        child: ArtworkCreatorScreen(draftId: id),
      );
      await settle(tester);
      await act?.call(tester, drafts, id);
      if (full) {
        // The whole page in one picture.
        final scroll = find.byType(CustomScrollView);
        if (scroll.evaluate().isNotEmpty) {
          final position = tester
              .state<ScrollableState>(find
                  .descendant(of: scroll, matching: find.byType(Scrollable))
                  .first)
              .position;
          position.jumpTo(0);
          await tester.pump();
          tester.view.physicalSize = Size(size.width,
              (size.height + position.maxScrollExtent).ceilToDouble());
          await settle(tester);
        }
      }
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      await tester.runAsync(() async {
        final image =
            await layer.toImage(Offset.zero & tester.view.physicalSize);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
      if (errors.isNotEmpty) {
        File('$_out/_errors.txt').writeAsStringSync(
            '$name\n${errors.toSet().join('\n')}\n',
            mode: FileMode.append);
      }
      await after?.call(tester, drafts, id);
    });
  }

  Future<void> filledStep(WidgetTester tester, ArtworkDraftsProvider drafts,
      String id, int step) async {
    await fill(tester, drafts, id);
    drafts.setStep(id, step);
    await settle(tester);
  }

  _Act step(int n) => (t, d, i) => filledStep(t, d, i, n);
  const phone = Size(390, 844);
  const tablet = Size(900, 1000);
  const desk = Size(1440, 900);

  for (final dark in [false, true]) {
    final tone = dark ? 'dark' : 'light';
    frame('390-basics-empty-$tone', phone, dark: dark, full: false);
    frame('390-basics-$tone', phone, dark: dark, act: step(0));
    frame('1440-basics-$tone', desk, dark: dark, act: step(0));
    frame('390-publish-$tone', phone, dark: dark, act: step(2));
  }
  frame('900-basics-light', tablet, act: step(0));
  frame('900-publish-light', tablet, act: step(2));
  frame('1440-publish-light', desk, act: step(2));
  frame('390-place-light', phone, act: (t, d, i) async {
    await filledStep(t, d, i, 1);
    await press(t, 'creator_add_location');
  });
  frame('1440-place-off-light', desk, act: step(1));
  frame('390-basics-sl', phone, lang: 'sl', act: step(0));
  frame('1440-basics-sl', desk, lang: 'sl', act: step(0));
  frame('390-publish-sl', phone, lang: 'sl', act: step(2));
  frame('320-basics-2x-sl', const Size(320, 700),
      lang: 'sl', scale: 2, act: step(0));
  frame('320-publish-2x-en', const Size(320, 700), scale: 2, act: step(2));
  frame('390-next-needs-light', phone,
      act: (t, d, i) => press(t, 'creator_next'));
  frame('390-invite-light', phone, act: (t, d, i) async {
    await fill(t, d, i);
    d.addDraftCollaborationInvite(
        draftId: i,
        invite: const DraftCollaborationInvite(
            invitedIdentifier: 'luka',
            displayName: 'Luka Kos',
            username: 'luka',
            role: 'editor'));
    await settle(t);
  });
  frame('390-leave-light', phone, full: false, act: (t, d, i) async {
    await fill(t, d, i);
    await press(t, 'creator_close');
  });
  frame('390-offline-failed-light', phone, full: false, act: (t, d, i) async {
    BackendApiService().setHttpClient(
        MockClient((_) async => throw http.ClientException('offline')));
    await filledStep(t, d, i, 2);
    await press(t, 'creator_publish');
  });
  frame('390-guest-light', phone, signedIn: false, full: false,
      act: (t, d, i) async {
    await filledStep(t, d, i, 2);
    await press(t, 'creator_publish');
  });
  final held = Completer<http.Response>();
  frame('390-publishing-light', phone, full: false, act: (t, d, i) async {
    BackendApiService().setHttpClient(MockClient((_) => held.future));
    await filledStep(t, d, i, 2);
    await t.ensureVisible(find.byKey(const Key('creator_publish')));
    await settle(t);
    await t.tap(find.byKey(const Key('creator_publish')));
    await settle(t);
  }, after: (t, d, i) async {
    held.complete(http.Response('{}', 500));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(seconds: 1));
    }
  });
  const narrowDesk = Size(1000, 900);
  const small = Size(320, 700);
  frame('1000-basics-light', narrowDesk, act: step(0));
  frame('1000-publish-dark', narrowDesk, act: step(2), dark: true);
  frame('320-publish-2x-sl', small, lang: 'sl', scale: 2, act: step(2));
  // The cover without a photo, for a second kind.
  for (final dark in [false, true]) {
    frame('390-cover-street-${dark ? 'dark' : 'light'}', phone,
        dark: dark, act: (t, d, i) => press(t, 'choice_1'));
  }
  for (final (name, size, dark, lang, scale) in [
    ('390-attendance-light', phone, false, 'en', 1.0),
    ('390-attendance-dark', phone, true, 'en', 1.0),
    ('1440-attendance-light', desk, false, 'en', 1.0),
    ('320-attendance-2x-sl', small, false, 'sl', 2.0),
  ]) {
    frame(name, size, dark: dark, lang: lang, scale: scale,
        act: (t, d, i) async {
      await filledStep(t, d, i, 2);
      d.updateOptionalFeatures(
          draftId: i, poapMode: ArtworkPoapMode.existingPoap);
      await settle(t);
    });
  }
  for (final (name, size, dark, lang, scale) in [
    ('390-made-light', phone, false, 'en', 1.0),
    ('390-made-dark', phone, true, 'en', 1.0),
    ('320-made-2x-sl', small, false, 'sl', 2.0),
    ('1000-made-light', narrowDesk, false, 'en', 1.0),
    ('1440-made-light', desk, false, 'en', 1.0),
  ]) {
    frame(name, size, dark: dark, lang: lang, scale: scale,
        act: (t, d, i) async {
      BackendApiService().setHttpClient(MockClient((request) async {
        final body = request.url.path == '/api/upload'
            ? {
                'success': true,
                'data': {'relativeUrl': '/uploads/c.png'}
              }
            : request.method == 'POST' && request.url.path == '/api/artworks'
                ? {
                    'success': true,
                    'data': {'id': 'a1b2c3', 'title': 'Field', 'isPublic': true}
                  }
                : {'success': true, 'data': <Object>[]};
        return http.Response(jsonEncode(body), 200,
            headers: const {'content-type': 'application/json'});
      }));
      await filledStep(t, d, i, 2);
      d.updateOptionalFeatures(draftId: i, arEnabled: true);
      await press(t, 'creator_publish');
    });
  }

  // ---- The event creator -------------------------------------------------

  const stored = <String, Object?>{
    'id': 'event-9',
    'title': 'Sound walk in Tivoli',
    'description': 'An evening walk with headphones along the old avenue.',
    'locationName': 'Tivoli, Ljubljana',
    'lat': 46.06,
    'lng': 14.49,
    'status': 'published',
    'myRole': 'owner',
    'startsAt': '2027-05-01T18:00:00',
    'endsAt': '2027-05-01T20:00:00',
    'eventType': 'gallery_opening',
    'category': 'mixed_media',
    'capacity': 30,
    'priceAmount': 12.5,
    'priceCurrency': 'EUR',
    'isFree': false,
    'registrationUrl': 'https://example.org/sign-up',
  };

  void eventFrame(
    String name,
    Size size, {
    int step = 0,
    bool empty = false,
    bool saved = false,
    bool failed = false,
    bool member = true,
    bool leave = false,
    bool noRead = false,
    String lang = 'en',
    bool dark = false,
    double scale = 1,
    Map<String, Object?> change = const {},
    String? invite,
    int? refuse,
    Future<void> Function(WidgetTester tester)? then,
  }) {
    testWidgets(name, (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      BackendApiService().resetCredentialStoreForTesting(
          store: AuthCredentialStore(web: true));
      addTearDown(BackendApiService().resetCredentialStoreForTesting);
      BackendApiService().setAuthTokenForTesting('token');
      BackendApiService().setHttpClient(MockClient((request) async {
        if (failed && request.method == 'PUT') {
          throw http.ClientException('offline');
        }
        final path = request.url.path;
        if (refuse != null && request.method == 'PUT') {
          return http.Response('{"success":false,"error":"Refused"}', refuse,
              headers: const {'content-type': 'application/json'});
        }
        if (path.endsWith('/members')) {
          return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'members': [
                    {
                      'userId': 'member-1',
                      'role': 'publisher',
                      'user': {
                        'id': 'member-1',
                        'displayName': 'Alexandra Kovacic Horvat',
                        'username': 'alexandra'
                      }
                    }
                  ]
                }
              }),
              200,
              headers: const {'content-type': 'application/json'});
        }
        final body = path == '/api/institutions'
            ? {
                'success': true,
                'institutions': [
                  {
                    'id': 'inst-x',
                    'name': 'Kubus Gallery',
                    'type': 'gallery',
                    'description': 'A gallery.',
                    'address': 'Main Street',
                    'contactEmail': 'hello@example.org',
                    'website': 'https://example.org',
                    'imageUrls': <String>[],
                    'stats': {
                      'totalVisitors': 0,
                      'activeEvents': 0,
                      'artworkViews': 0,
                      'revenue': 0,
                      'visitorGrowth': 0,
                      'revenueGrowth': 0,
                    },
                    'latitude': 46.05,
                    'longitude': 14.5,
                    'isVerified': true,
                    'createdAt': '2026-07-01T10:00:00.000Z',
                  }
                ],
              }
            : {
                'success': true,
                'data': request.method == 'PUT'
                    ? {
                        'event': {...stored, ...change}
                      }
                    : {'exhibitions': <Object>[], 'events': <Object>[]},
              };
        return http.Response(jsonEncode(body), 200,
            headers: const {'content-type': 'application/json'});
      }));
      final institutions = InstitutionProvider();
      await tester.runAsync(institutions.initialize);
      final verification = (await tester.runAsync(() => noRead
          ? unavailableVerificationProvider()
          : readyVerificationProvider(
              verificationState(institutionIds: [if (member) 'inst-x']))))!;
      final errors = await pumpProductSurface(
        tester,
        size: size,
        locale: Locale(lang),
        brightness: dark ? Brightness.dark : Brightness.light,
        textScale: scale,
        signedInProfile: _profile,
        extraProviders: [
          ChangeNotifierProvider<InstitutionProvider>.value(
              value: institutions),
          ChangeNotifierProvider<AccountVerificationProvider>.value(
              value: verification),
          ChangeNotifierProvider<EventsProvider>.value(value: EventsProvider()),
          ProxyProvider<ThemeProvider, TileProviders>(
              update: (_, theme, __) => TileProviders(theme)),
        ],
        child: EventCreator(
            initialEvent:
                empty ? null : KubusEvent.fromJson({...stored, ...change})),
      );
      await settle(tester);
      for (var i = 0; i < step; i++) {
        await press(tester, 'creator_next');
      }
      if (saved || failed || refuse != null) {
        await press(tester, 'creator_publish');
      }
      await then?.call(tester);
      if (invite != null) {
        await tester.enterText(find.byType(EditableText).last, invite);
        await settle(tester);
      }
      if (leave) {
        await tester.enterText(find.byType(TextFormField).first, 'Night walk');
        await tester.pump();
        await press(tester, 'creator_close');
      }
      if (!failed && !leave && refuse == null) {
        final scroll = find.byType(CustomScrollView);
        if (scroll.evaluate().isNotEmpty) {
          final position = tester
              .state<ScrollableState>(find
                  .descendant(of: scroll, matching: find.byType(Scrollable))
                  .first)
              .position;
          position.jumpTo(0);
          await tester.pump();
          tester.view.physicalSize = Size(size.width,
              (size.height + position.maxScrollExtent).ceilToDouble());
          await settle(tester);
        }
      }
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      await tester.runAsync(() async {
        final image =
            await layer.toImage(Offset.zero & tester.view.physicalSize);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
      if (errors.isNotEmpty) {
        File('$_out/_errors.txt').writeAsStringSync(
            '$name\n${errors.toSet().join('\n')}\n',
            mode: FileMode.append);
      }
    });
  }

  for (final dark in [false, true]) {
    final tone = dark ? 'dark' : 'light';
    for (var s = 0; s < 4; s++) {
      eventFrame('event-390-step$s-$tone', phone, step: s, dark: dark);
    }
    eventFrame('event-1440-step1-$tone', desk, step: 1, dark: dark);
  }
  eventFrame('event-900-step2-light', tablet, step: 2);
  eventFrame('event-1440-step2-light', desk, step: 2);
  eventFrame('event-390-empty-light', phone, empty: true);
  eventFrame('event-390-step2-sl', phone, step: 2, lang: 'sl');
  eventFrame('event-390-step3-sl', phone, step: 3, lang: 'sl');
  eventFrame('event-320-step2-2x-sl', const Size(320, 700),
      step: 2, lang: 'sl', scale: 2);
  eventFrame('event-390-saved-light', phone, step: 3, saved: true);
  eventFrame('event-390-saved-dark', phone, step: 3, saved: true, dark: true);
  eventFrame('event-320-saved-2x-sl', const Size(320, 700),
      step: 3, saved: true, lang: 'sl', scale: 2);
  eventFrame('event-1440-saved-light', desk, step: 3, saved: true);
  eventFrame('event-1000-step2-light', const Size(1000, 900), step: 2);
  eventFrame('event-1000-step0-dark', const Size(1000, 900), dark: true);
  eventFrame('event-320-step0-2x-sl', const Size(320, 700),
      lang: 'sl', scale: 2);
  eventFrame('event-390-failed-dark', phone, step: 3, failed: true, dark: true);
  eventFrame('event-390-failed-light', phone, step: 3, failed: true);
  eventFrame('event-390-nomember-light', phone, empty: true, member: false);
  eventFrame('event-390-leave-light', phone, leave: true);
  eventFrame('event-390-noread-light', phone, empty: true, noRead: true);
  eventFrame('event-390-noread-sl', phone,
      empty: true, noRead: true, lang: 'sl');

  // ---- Review 2 ------------------------------------------------------------
  final thisYear = <String, Object?>{
    'startsAt': '${DateTime.now().year}-12-28T18:00:00',
    'endsAt': '${DateTime.now().year}-12-28T20:00:00',
  };
  for (final (suffix, size, lang, scale) in [
    ('390-en', phone, 'en', 1.0),
    ('390-sl', phone, 'sl', 1.0),
    ('320-2x-sl', small, 'sl', 2.0),
  ]) {
    for (var s = 0; s < 4; s++) {
      eventFrame('r2-event-step$s-$suffix', size,
          step: s, lang: lang, scale: scale);
    }
    eventFrame('r2-event-thisyear-review-$suffix', size,
        step: 3, lang: lang, scale: scale, change: thisYear);
    eventFrame('r2-event-team-$suffix', size,
        step: 3, saved: true, lang: lang, scale: scale, invite: 'maj');
  }
  eventFrame('r2-event-team-1440-en', desk,
      step: 3, saved: true, invite: 'maj');
  eventFrame('r2-event-team-320-en', small, step: 3, saved: true);
  for (final (suffix, lang) in [('en', 'en'), ('sl', 'sl')]) {
    frame('r2-hints-attendance-320-2x-$suffix', small, lang: lang, scale: 2,
        act: (t, d, i) async {
      await filledStep(t, d, i, 2);
      d.updateOptionalFeatures(
          draftId: i, poapMode: ArtworkPoapMode.existingPoap);
      await settle(t);
    });
    frame('r2-hints-basics-320-2x-$suffix', small, lang: lang, scale: 2);
    frame('r2-hints-step1-320-2x-$suffix', small,
        lang: lang, scale: 2, act: step(1));
  }
  // ---- Review 3 ------------------------------------------------------------
  Future<void> toSchedule(WidgetTester t) async {
    await t.enterText(find.byType(TextFormField).at(0), 'Night walk');
    await t.enterText(find.byType(TextFormField).at(1), 'Outside.');
    await press(t, 'creator_next');
    await t.enterText(find.byType(TextFormField).first, 'Tivoli');
    await press(t, 'creator_next');
  }

  for (final (suffix, size, lang, dark) in [
    ('390-light-en', phone, 'en', false),
    ('390-dark-sl', phone, 'sl', true),
    ('1440-light-en', desk, 'en', false),
  ]) {
    eventFrame('r3-event-missing-$suffix', size,
        empty: true, lang: lang, dark: dark, then: toSchedule);
    eventFrame('r3-event-schedule-$suffix', size,
        step: 1, lang: lang, dark: dark);
    for (final status in [401, 403]) {
      eventFrame('r3-event-refused$status-$suffix', size,
          step: 3, refuse: status, lang: lang, dark: dark);
    }
    frame('r3-artwork-comma-$suffix', size, lang: lang, dark: dark,
        act: (t, d, i) async {
      await filledStep(t, d, i, 1);
      await press(t, 'creator_add_location');
      await t.enterText(find.byType(TextFormField).at(1), '46,05');
      await t.enterText(find.byType(TextFormField).at(2), '14,50');
      await settle(t);
    });
    frame('r3-artwork-refused-$suffix', size, lang: lang, dark: dark,
        full: false, act: (t, d, i) async {
      BackendApiService().setHttpClient(MockClient((request) async {
        final upload = request.url.path == '/api/upload';
        return http.Response(
            jsonEncode(upload
                ? {
                    'success': true,
                    'data': {'relativeUrl': '/uploads/c.png'}
                  }
                : {
                    'success': false,
                    'errorCode': 'CREATOR_CAPABILITY_REQUIRED'
                  }),
            upload ? 200 : 403,
            headers: const {'content-type': 'application/json'});
      }));
      await filledStep(t, d, i, 2);
      await press(t, 'creator_publish');
    });
  }
}
