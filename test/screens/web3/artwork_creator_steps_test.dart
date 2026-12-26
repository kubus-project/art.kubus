import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

/// The artwork creator in steps: nothing typed is lost without a question, a
/// failed publish keeps everything, and one draft makes at most one work.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII=');

final _profile = UserProfile(
  id: 'u1',
  userId: 'u1',
  walletAddress: 'WalletUploader1111111111111111111111111111111',
  username: 'uploader',
  displayName: 'Uploader Person',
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
    BackendApiService()
        .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    BackendApiService().setAuthTokenForTesting('token');
  });
  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().resetCredentialStoreForTesting();
  });

  var creates = 0;
  void server({bool fails = false, (int, String)? refusal}) {
    creates = 0;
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
        creates += 1;
        if (fails) throw http.ClientException('offline');
        if (refusal != null) {
          return http.Response(refusal.$2, refusal.$1, headers: json);
        }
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

  Future<void> settle(WidgetTester tester) async {
    // A loading drawing may stand, so the pumps are counted.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  /// The creator pushed over a page, so that leaving it is a real pop.
  Future<(ArtworkDraftsProvider, String)> open(
    WidgetTester tester, {
    bool signedIn = true,
    Size size = const Size(390, 844),
  }) async {
    final drafts = ArtworkDraftsProvider();
    final id = drafts.createDraft();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      signedInProfile: signedIn ? _profile : null,
      extraProviders: [
        ChangeNotifierProvider<ArtworkDraftsProvider>.value(value: drafts),
        ProxyProvider<ThemeProvider, TileProviders>(
            update: (_, theme, __) => TileProviders(theme)),
      ],
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ArtworkCreatorScreen(draftId: id))),
          child: const Text('before'),
        ),
      ),
    );
    // The harness keeps errors to itself; a failed expectation must show.
    FlutterError.onError = prior;
    await tester.tap(find.text('before'));
    await settle(tester);
    return (drafts, id);
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    // A focused field may still be scrolling itself into view.
    await settle(tester);
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Finder field(int index) => find.byType(TextFormField).at(index);
  String typed(WidgetTester tester, int index) =>
      tester.widget<TextFormField>(field(index)).controller!.text;

  testWidgets('leaving an empty creator asks nothing', (tester) async {
    final (drafts, id) = await open(tester);
    await press(tester, find.byKey(const Key('creator_close')));
    expect(find.text('Leave without saving?'), findsNothing);
    expect(find.text('before'), findsOneWidget);
    expect(drafts.getDraft(id), isNull);
  });

  testWidgets('leaving with input asks; keep editing keeps, leave drops',
      (tester) async {
    final (drafts, id) = await open(tester);
    await tester.enterText(field(0), 'Field of Light');
    await tester.pump();

    await press(tester, find.byKey(const Key('creator_close')));
    expect(find.text('Leave without saving?'), findsOneWidget);
    await press(tester, find.text('Keep editing'));
    expect(typed(tester, 0), 'Field of Light');

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await press(tester, find.text('Leave'));
    expect(find.text('before'), findsOneWidget);
    expect(drafts.getDraft(id), isNull);
  });

  testWidgets('input survives the background and a walk through the steps',
      (tester) async {
    await open(tester);
    await tester.enterText(field(0), 'Field of Light');
    await tester.enterText(field(1), 'Francesco Robba');
    await tester.enterText(field(2), 'Small lights.');
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    // Coming back scrolls to the focused field; let that finish first.
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await press(tester, find.byKey(const Key('creator_next')));
    expect(find.text('Add location now'), findsOneWidget);
    await press(tester, find.text('Back'));
    expect(typed(tester, 0), 'Field of Light');
    expect(typed(tester, 1), 'Francesco Robba');
    expect(typed(tester, 2), 'Small lights.');
  });

  testWidgets('Next says what the first step still needs', (tester) async {
    await open(tester);
    await press(tester, find.byKey(const Key('creator_next')));
    expect(find.text('Add a title.'), findsOneWidget);
    expect(find.text('Add a description.'), findsOneWidget);
  });

  testWidgets(
      'the cover drawing fills the portrait field with Add a photo below',
      (tester) async {
    await open(tester);
    final cover = tester.getRect(find.byKey(const Key('creator_cover')));
    expect(cover.width, greaterThan(300));
    expect(cover.width / cover.height, closeTo(4 / 5, 0.01));
    expect(find.text('Add a photo'), findsOneWidget);
  });

  Future<void> toPublish(
      WidgetTester tester, ArtworkDraftsProvider drafts, String id) async {
    await tester.enterText(field(0), 'Field');
    await tester.enterText(field(2), 'Small lights.');
    await press(tester, find.byKey(const Key('creator_next')));
    await press(tester, find.byKey(const Key('creator_next')));
  }

  testWidgets('publish without a cover goes back to it and says so',
      (tester) async {
    server();
    final (drafts, id) = await open(tester);
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    expect(find.text('Cover image is required.'), findsOneWidget);
    expect(find.byKey(const Key('creator_cover')), findsOneWidget);
    expect(creates, 0);
  });

  testWidgets('a lost connection keeps everything and says it failed',
      (tester) async {
    server(fails: true);
    final (drafts, id) = await open(tester);
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Failed to publish artwork. Please try again.'),
        findsOneWidget);
    final draft = drafts.getDraft(id)!;
    expect(draft.title, 'Field');
    expect(draft.coverBytes, isNotNull);
    expect(draft.createdArtwork, isNull);
  });

  testWidgets('a guest is stopped at publish and keeps the draft',
      (tester) async {
    server();
    final (drafts, id) = await open(tester, signedIn: false);
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    expect(find.text('Sign in to publish. What you entered stays here.'),
        findsOneWidget);
    expect(drafts.getDraft(id)!.title, 'Field');
    expect(creates, 0);
    // The wallet provider of the harness reads its cache after a moment.
    await tester.pump(const Duration(seconds: 1));
  });

  test('a second submit returns the first work and sends nothing', () async {
    server();
    final drafts = ArtworkDraftsProvider();
    final id = drafts.createDraft();
    drafts.updateBasics(draftId: id, title: 'Field', description: 'Lights');
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final first =
        await drafts.submitDraft(draftId: id, walletAddress: '', l10n: l10n);
    final second =
        await drafts.submitDraft(draftId: id, walletAddress: '', l10n: l10n);
    expect(first, isNotNull);
    expect(second?.id, first!.id);
    expect(creates, 1);
  });

  testWidgets(
      'the kinds keep their stored values, three open and the rest '
      'under More', (tester) async {
    final (drafts, id) = await open(tester);
    expect(find.text('Photography'), findsNothing);
    await press(tester, find.text('More'));
    await press(tester, find.text('Photography'));
    expect(drafts.getDraft(id)!.category, 'Photography');
  });

  for (final (name, status, body, words) in [
    (
      'no artist profile',
      403,
      '{"success":false,"error":"Artist capability is required",'
          '"errorCode":"CREATOR_CAPABILITY_REQUIRED"}',
      'This account cannot publish artworks. It needs an artist profile.',
    ),
    (
      'an expired sign-in',
      401,
      '{"success":false,"error":"Invalid token"}',
      'Your sign-in has expired. Sign in again, then publish.',
    ),
  ]) {
    test('publish refused for $name says so', () async {
      server(refusal: (status, body));
      final drafts = ArtworkDraftsProvider();
      final id = drafts.createDraft();
      drafts.updateBasics(draftId: id, title: 'Field', description: 'Lights');
      drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await drafts.submitDraft(draftId: id, walletAddress: '', l10n: l10n);
      expect(drafts.getDraft(id)!.submitError, words);
    });
  }

  testWidgets('coordinates take a comma, and the boxes hold what is stored',
      (tester) async {
    final (drafts, id) = await open(tester);
    CreatorTextBox box(String label) => tester.widget<CreatorTextBox>(
        find.byWidgetPredicate((w) => w is CreatorTextBox && w.label == label));
    Finder within(String label) => find.descendant(
        of: find
            .byWidgetPredicate((w) => w is CreatorTextBox && w.label == label),
        matching: find.byType(EditableText));
    expect(box('Title').maxLength, 255);
    await tester.enterText(field(0), 'Field');
    await tester.enterText(field(2), 'Small lights.');
    await press(tester, find.byKey(const Key('creator_next')));
    await press(tester, find.byKey(const Key('creator_add_location')));
    expect(box('Place name').maxLength, 255);
    await tester.enterText(within('Latitude'), '46,05');
    await tester.enterText(within('Longitude'), '14,50');
    await settle(tester);
    expect(drafts.getDraft(id)!.latitude, 46.05);
    expect(drafts.getDraft(id)!.longitude, 14.5);
    await press(tester, find.byKey(const Key('creator_next')));
    expect(find.byKey(const Key('creator_publish')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a decimal comma in the price and royalty is read',
      (tester) async {
    final (drafts, id) = await open(tester);
    drafts.updateOptionalFeatures(draftId: id, mintNftAfterPublish: true);
    await toPublish(tester, drafts, id);
    for (final (label, typed) in [
      ('Edition price (KUB8)', '12,5'),
      ('Creator royalty (%)', '7,5'),
    ]) {
      final finder = find.descendant(
          of: find.byWidgetPredicate(
              (w) => w is CreatorTextBox && w.label == label),
          matching: find.byType(EditableText));
      await tester.ensureVisible(finder);
      await tester.enterText(finder, typed);
      await settle(tester);
    }
    expect(drafts.getDraft(id)!.nftMintPrice, 12.5);
    expect(drafts.getDraft(id)!.nftRoyaltyPercent, 7.5);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }, skip: !AppConfig.web3Enabled);

  testWidgets('the edition rows follow the web3 build flag', (tester) async {
    final (drafts, id) = await open(tester);
    final expected = AppConfig.web3Enabled ? findsOneWidget : findsNothing;
    expect(find.textContaining('digital edition'), expected);
    await toPublish(tester, drafts, id);
    expect(find.text('Create digital edition'), expected);
    expect(find.text('Enable AR'), findsOneWidget);
  });

  testWidgets('a rewarded badge is not offered in the store build',
      (tester) async {
    final (drafts, id) = await open(tester);
    drafts.updateOptionalFeatures(
        draftId: id, poapMode: ArtworkPoapMode.kubusPoap, poapRewardAmount: 24);
    await toPublish(tester, drafts, id);
    final choice = tester.widget<CreatorChoice<ArtworkPoapMode>>(
        find.byType(CreatorChoice<ArtworkPoapMode>));
    final modes = choice.options.map((option) => option.$1).toList();
    expect(modes, contains(ArtworkPoapMode.existingPoap));
    expect(modes.contains(ArtworkPoapMode.kubusPoap), AppConfig.web3Enabled);
    expect(
        choice.selected,
        AppConfig.web3Enabled
            ? ArtworkPoapMode.kubusPoap
            : ArtworkPoapMode.none);
    expect(
        find.text(lookupAppLocalizations(const Locale('en'))
            .artworkCreatorAttendanceRecognitionAmountLabel),
        AppConfig.web3Enabled ? findsOneWidget : findsNothing);
  });
}
