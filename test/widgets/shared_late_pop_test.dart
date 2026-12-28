import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/art/ar_marker_form.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/verification/institution_verification_panel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The store of shared_preferences itself, held to answer late.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/profile_screen_harness.dart';

/// A call still under way when its sheet or dialog is gone closes nothing else
/// and puts nothing into the next account's page.
UserProfile _user(String id) => UserProfile(
      id: id,
      userId: id,
      walletAddress: 'wallet-$id',
      username: id,
      displayName: id,
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

/// An account id as the server issues it, so a post can be its own.
const _uuid = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';

class _Profile extends ProfileProvider {
  _Profile([String id = 'user-1']) : _account = _user(id);

  UserProfile? _account;

  @override
  UserProfile? get currentUser => _account;

  @override
  bool get isAccountProfileHydrationPending => false;

  void leave([String? next]) {
    _account = next == null ? null : _user(next);
    notifyListeners();
  }
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: const {'content-type': 'application/json'});

Future<void> _frames(WidgetTester tester, [int count = 20]) async {
  for (var i = 0; i < count; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _Verification extends AccountVerificationProvider {
  final Completer<void> read = Completer<void>();
  int reads = 0;

  @override
  Future<void> refresh() {
    reads++;
    return read.future;
  }
}

class _Artworks extends ArtworkProvider {
  @override
  List<Artwork> get artworks => [
        Artwork(
          id: 'art-1',
          title: 'Garden on the wall',
          artist: 'Miron',
          description: 'A forest grows out of the plaster.',
          position: const LatLng(46.05, 14.5),
          rewards: 0,
          createdAt: DateTime(2026),
        ),
      ];
}

class _Picker extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult([
        PlatformFile(
            name: 'garden.glb',
            size: 4,
            bytes: Uint8List.fromList([1, 2, 3, 4]))
      ]);
}

/// Holds every write until the test releases it.
class _HeldStore extends InMemorySharedPreferencesStore {
  _HeldStore() : super.empty();

  Completer<bool>? held;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final gate = held;
    if (gate != null && key.toLowerCase().contains('block')) await gate.future;
    return super.setValue(valueType, key, value);
  }
}

class _SilentChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Reading the real secure storage never answers under the test clock.
    BackendApiService().resetCredentialStoreForTesting();
    AccountSessionFixture.start(accountId: 'user-1', wallet: 'wallet-user-1');
  });

  tearDown(() {
    AccountSessionFixture.end();
    BackendApiService().setHttpClient(http.Client());
  });

  testWidgets('AR marker: the upload ends after the account left',
      (tester) async {
    final upload = Completer<void>();
    var posts = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST') {
        posts++;
        await upload.future;
        if (request.url.path.contains('marker')) {
          return _json({
            'success': true,
            'data': {
              'id': 'marker-1',
              'name': 'Garden on the wall',
              'description': 'd',
              'latitude': 46.05,
              'longitude': 14.5,
            }
          });
        }
        return _json({
          'success': true,
          'data': {'url': 'https://files.example/garden.glb'}
        });
      }
      return http.Response('{}', 404);
    }));
    FilePicker.platform = _Picker();
    // The AR screen keeps the display awake.
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (_) async =>
            const StandardMessageCodec().encodeMessage(<Object?>[null]));
    final profile = _Profile();
    final platform = PlatformProvider();
    final capture = SpatialCaptureProvider();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const Scaffold(body: Text('first')),
      // Room for the upload form with the square letters of the test font.
      size: const Size(1100, 1600),
      profileProvider: profile,
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ArtworkProvider>(create: (_) => _Artworks()),
        ChangeNotifierProvider<PlatformProvider>.value(value: platform),
        ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
      ],
    );
    // The square letters of the test font overflow the upload form.
    FlutterError.onError = (details) {
      if (!details.exceptionAsString().contains('overflowed')) {
        prior?.call(details);
      }
    };
    Navigator.of(tester.element(find.text('first')))
        .push(MaterialPageRoute<void>(builder: (_) => const ARScreen()));
    await _frames(tester);
    // The phone check of a desktop test host answers with a dialog of its own.
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    final page = tester.state(find.byType(ARScreen));
    Navigator.of(page.context, rootNavigator: true)
        .popUntil((route) => route is! PopupRoute);
    await _frames(tester);

    (page as dynamic).createMarkerForTesting(const LatLng(46.05, 14.5));
    await _frames(tester);
    final file = find.text(l10n.arCreateSelectModelButton);
    await tester.ensureVisible(file.first);
    await tester.tap(file.first);
    await _frames(tester);
    final submit = find.text(l10n.arCreateUploadAndCreateButton);
    await tester.ensureVisible(submit.first);
    await tester.tap(submit.first);
    await _frames(tester);
    expect(posts, greaterThan(0), reason: 'the upload is under way');

    profile.leave();
    await _frames(tester);
    expect(
      find.byType(ArArtworkLocationMarkerForm),
      findsNothing,
      reason: 'the account-bound marker form closes when its account leaves',
    );
    upload.complete();
    await _frames(tester, 20);

    expect(find.byType(ARScreen), findsOneWidget);
    expect(find.text(l10n.arMarkerCreatedSwitchToPlaceToast), findsNothing);
    FlutterError.onError = prior;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('post edit: the save ends after the account left',
      (tester) async {
    final saved = Completer<void>();
    var puts = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'PUT' || request.method == 'PATCH') {
        puts++;
        await saved.future;
        return _json({'success': true, 'data': <String, dynamic>{}});
      }
      if (path.endsWith('/comments')) {
        return _json({'success': true, 'data': <dynamic>[]});
      }
      return http.Response('{}', 404);
    }));
    AccountSessionFixture.start(accountId: _uuid, wallet: 'wallet-$_uuid');
    final profile = _Profile(_uuid);
    final collab = CollabProvider();
    final chat = _SilentChat();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const Scaffold(body: Text('first')),
      profileProvider: profile,
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<CollabProvider>.value(value: collab),
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
    );
    FlutterError.onError = prior;
    Navigator.of(tester.element(find.text('first'))).push(
        MaterialPageRoute<void>(
            builder: (_) => PostDetailScreen(
                post: CommunityPost(
                    id: 'post-1',
                    authorId: _uuid,
                    authorName: 'Ana',
                    content: 'A mural on the riverside wall.',
                    timestamp: DateTime.utc(2026, 10, 1)))));
    await _frames(tester, 20);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(PostDetailScreen)))!;
    await tester.tap(find.byTooltip('Show menu').first);
    await _frames(tester);
    await tester.tap(find.text(l10n.commonEdit));
    await _frames(tester);
    await tester.enterText(find.byType(TextField).last, 'Words of user one.');
    await tester.tap(find.text(l10n.commonSave));
    await _frames(tester);
    expect(puts, 1);

    profile.leave('user-2');
    await _frames(tester);
    saved.complete();
    await _frames(tester, 20);

    expect(find.byType(PostDetailScreen), findsOneWidget);
    expect(find.text('Words of user one.'), findsNothing);
    collab.stopInvitePolling();
    SocketService().disconnect();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
    chat.dispose();
  });

  testWidgets('institution claim: the account leaves while the list is re-read',
      (tester) async {
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'GET' && path == '/api/institutions') {
        return _json({
          'success': true,
          'data': [
            {
              'id': 'inst-1',
              'name': 'City Gallery',
              'description': '',
              'type': 'gallery',
              'address': 'Ljubljana',
              'latitude': 46.0,
              'longitude': 14.5,
              'contactEmail': '',
              'website': '',
              'createdAt': '2026-01-01T00:00:00.000Z',
              'claimState': 'unclaimed',
              'listingOrigin': 'imported',
              'stats': <String, dynamic>{
                'totalVisitors': 0,
                'activeEvents': 0,
                'artworkViews': 0,
                'revenue': 0,
                'visitorGrowth': 0,
                'revenueGrowth': 0,
              },
            }
          ]
        });
      }
      if (request.method == 'POST' && path.endsWith('/claims')) {
        return _json({
          'success': true,
          'data': {
            'claim': {
              'id': 'c1',
              'institutionId': 'inst-1',
              'status': 'pending'
            }
          }
        }, 201);
      }
      return http.Response('{}', 404);
    }));
    final profile = _Profile();
    final verification = _Verification();
    late BuildContext page;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
            value: verification),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Text('first')),
      ),
    ));
    Navigator.of(tester.element(find.text('first')))
        .push(MaterialPageRoute<void>(builder: (context) {
      page = context;
      return const Scaffold(body: Text('page'));
    }));
    await _frames(tester);
    final l10n = AppLocalizations.of(page)!;
    unawaited(showInstitutionDirectorySheet(page));
    await _frames(tester);
    await tester.enterText(
        find.byKey(const ValueKey('institution-directory-search')), 'City');
    await _frames(tester);
    await tester.tap(find.text(l10n.verificationInstitutionClaimAction).first);
    await _frames(tester);
    await tester.enterText(
        find.byKey(const ValueKey('institution-claim-title')), 'Curator');
    await tester.enterText(
        find.byKey(const ValueKey('institution-claim-message')),
        'I run the programme of this gallery.');
    final send = find.text(l10n.institutionClaimSubmit);
    await tester.ensureVisible(send);
    await tester.pump();
    await tester.tap(send);
    await _frames(tester);
    expect(verification.reads, 1, reason: 'the list is being read again');

    profile.leave();
    await _frames(tester);
    verification.read.complete();
    await _frames(tester);

    expect(find.text('page'), findsOneWidget);
    expect(find.text(l10n.verificationClaimSent), findsNothing,
        reason: 'the claim belongs to the account that left');
  });

  group('block from a desktop profile', () {
    Future<(_HeldStore, AppLocalizations, _Profile)> open(
        WidgetTester tester) async {
      final store = _HeldStore();
      SharedPreferencesStorePlatform.instance = store;
      SharedPreferences.resetStatic();
      BackendApiService().setHttpClient(legacyProfileClient());
      final profile = _Profile();
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        size: const Size(1440, 900),
        injectedProfileProvider: profile,
      );
      await _frames(tester);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(desktop.UserProfileScreen)))!;
      await tester.tap(find.byTooltip(l10n.userProfileMoreTooltip).first);
      await _frames(tester);
      await tester.tap(find.text(l10n.userProfileMoreOptionsBlockUser));
      await _frames(tester);
      store.held = Completer<bool>();
      await tester.tap(find.text(l10n.userProfileBlockButtonLabel));
      await tester.pump();
      return (store, l10n, profile);
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
    }

    testWidgets('dismissed before the answer: the answer is still said',
        (tester) async {
      final (store, l10n, _) = await open(tester);
      await tester.tapAt(const Offset(5, 5));
      await _frames(tester);
      store.held!.completeError(StateError('no disk'));
      await _frames(tester);
      expect(find.byType(desktop.UserProfileScreen), findsOneWidget);
      expect(find.text(l10n.userProfileBlockFailedToast), findsOneWidget);
      await finish(tester);
    });

    testWidgets('answer while the dialog is still leaving: the page stays',
        (tester) async {
      final (store, l10n, _) = await open(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pump(const Duration(milliseconds: 20));
      store.held!.completeError(StateError('no disk'));
      await _frames(tester);
      expect(find.byType(desktop.UserProfileScreen), findsOneWidget);
      expect(find.text(l10n.userProfileBlockFailedToast), findsOneWidget);
      await finish(tester);
    });
  });

  testWidgets('Back leaves a progress dialog where it is', (tester) async {
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        page = context;
        return const Scaffold(body: Text('page'));
      }),
    ));
    final close = showKubusProgressDialog(
        context: page,
        builder: (_) => const KubusAlertDialog(title: Text('working')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('working'), findsOneWidget);
    close();
    await tester.pumpAndSettle();
    expect(find.text('working'), findsNothing);
  });
}
