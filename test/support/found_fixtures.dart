import 'dart:async';

import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'badge_fixtures.dart';
import 'desktop_rail_harness.dart';
import 'product_surface_harness.dart';
import 'product_v5_qa_fixtures.dart';
import 'qa_platform_provider.dart';

const foundMarker = 'aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const foundPage = Key('found-page');

/// What the server answers to a confirmed visit.
Map<String, dynamic> foundAnswer({
  bool discovery = true,
  int? count = 4,
  List<(String, String, int, String)> badges = const [],
  bool rewards = false,
}) =>
    <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'attendanceRecorded': true,
        'viewedAdded': true,
        'discoveryPathUpdated': discovery,
        'achievementsUnlocked': [
          for (final (code, title, _, rarity) in badges)
            {'id': code, 'type': code, 'title': title, 'rarity': rarity},
        ],
        if (count != null)
          'achievementResult': {
            'progress': [
              {
                'achievementCode': 'first_discovery',
                'currentProgress': count,
                'requiredCount': 1,
              },
              for (final (code, _, required, _) in badges)
                {
                  'achievementCode': code,
                  'currentProgress': count,
                  'requiredCount': required,
                },
            ],
          },
        if (rewards) 'kub8': {'awardedAmount': 5, 'status': 'pending'},
        if (rewards)
          'poap': {
            'status': 'claimable',
            'claimUrl': 'https://claim.example.test/drop',
          },
      },
    };

class FoundApi implements BackendApiService {
  FoundApi(this.answer);

  Map<String, dynamic> answer;
  Completer<void>? barrier;
  bool fail = false;
  bool alreadyAttended = false;
  int confirms = 0;

  @override
  Future<Map<String, dynamic>> getAttendanceChallenge({
    required String markerId,
    String? walletAddress,
  }) async =>
      <String, dynamic>{
        'markerId': markerId,
        'challengeToken': 'challenge',
        'alreadyAttended': alreadyAttended,
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 1))
            .toIso8601String(),
      };

  @override
  Future<Map<String, dynamic>> confirmAttendance({
    required String markerId,
    required String challengeToken,
    required Map<String, dynamic> clientLocation,
    String? walletAddress,
  }) async {
    confirms++;
    await barrier?.future;
    if (fail) throw StateError('synthetic');
    return answer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Artworks implements ArtworkBackendApi, ArtworkCurrentMediaApi {
  _Artworks(this.artwork);
  final Artwork artwork;

  @override
  int get authSessionEpoch => 0;

  @override
  Future<ArtworkCurrentMediaDetail> getArtworkCurrentMediaDetail(
    String identifier, {
    required bool includeAuth,
  }) async =>
      ArtworkCurrentMediaDetail(artwork: artwork, publicMediaAllowed: true);

  @override
  Future<Artwork> getArtwork(String artworkId) async => artwork;

  @override
  Future<int?> recordArtworkView(String artworkId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FoundScene {
  FoundScene(this.api, this.attendance, this.profile, this.errors);
  final FoundApi api;
  final AttendanceProvider attendance;
  final ProfileProvider profile;
  final List<String> errors;
}

/// The artwork page of a signed-in visitor standing at its marker. With a
/// [shellIndex] the desktop shell stands around it: on home (0) the page is
/// pushed onto it, on the map (1) the test opens it itself.
Future<FoundScene> pumpVisit(
  WidgetTester tester, {
  Map<String, dynamic>? answer,
  Size size = const Size(390, 844),
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
  double textScale = 1,
  String title = 'The blue door',
  bool openedFromMap = true,
  int? shellIndex,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final artwork = Artwork(
    id: 'work-found',
    title: title,
    artist: 'Ana Sample',
    description: '',
    position: const LatLng(46.05, 14.5),
    rewards: 0,
    createdAt: DateTime(2026, 1, 1),
  );
  final api = FoundApi(answer ?? foundAnswer());
  final profile = ProfileProvider();
  final attendance = AttendanceProvider(api: api);
  addTearDown(attendance.dispose);
  final artworks = ArtworkProvider(backendApi: _Artworks(artwork))
    ..addOrUpdateArtwork(artwork);
  final desktop = size.width >= 1024;
  final page = desktop
      ? DesktopArtworkDetailScreen(
          artworkId: artwork.id,
          attendanceMarkerId: foundMarker,
          openedFromMap: openedFromMap,
        )
      : ArtDetailScreen(
          artworkId: artwork.id,
          attendanceMarkerId: foundMarker,
          openedFromMap: openedFromMap,
        );
  if (shellIndex != null) {
    // Reduced motion, as the rail's tests have it; the map's own unfolding
    // panels cannot lay out with it.
    if (shellIndex == 0) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    }
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
        '{"success":true,"data":[]}', 200,
        headers: {'content-type': 'application/json'})));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    // The map under the shell listens to a compass no test machine has.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('hemanthraj/flutter_compass'), (_) async => null);
  }
  // Pushed pages read the window's text size, not the harness's own.
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    brightness: brightness,
    locale: locale,
    textScale: textScale,
    profileProvider: profile,
    // An email account, without a wallet: a store build holds no wallet
    // session, and a wallet-shaped account id is not an account id.
    signedInProfile: qaOwner().copyWith(
        id: 'fixture-account', userId: 'fixture-account', walletAddress: ''),
    extraProviders: [
      ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
      ChangeNotifierProvider<AttendanceProvider>.value(value: attendance),
      ChangeNotifierProvider(create: (_) => BadgeTasks()),
      if (shellIndex != null) ...[
        ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
        ChangeNotifierProvider(create: (_) => DeepLinkProvider()),
        ChangeNotifierProvider<PlatformProvider>.value(
            value: qaPlatformProvider()),
        qaEmailPreferences(),
        qaWalletProvider(),
      ],
    ],
    child: shellIndex == null ? page : DesktopShell(initialIndex: shellIndex),
  );
  FlutterError.onError = handler;
  attendance
    ..bindAuthContext(identityOwner: profile, walletAddress: null)
    ..updateProximity(
      markerId: foundMarker,
      lat: 0,
      lng: 0,
      distanceMeters: 10,
      activationRadiusMeters: 50,
      requiresProximity: true,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );
  if (shellIndex == 0) {
    railScope(tester).pushSubScreen(title: title, child: page);
    await tester.pump();
  }
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (find.byType(InlineLoading).evaluate().isEmpty) break;
  }
  return FoundScene(api, attendance, profile, errors);
}

/// The shell keeps asking for invites until it is told to stop.
Future<void> closeShell(WidgetTester tester) async {
  tester
      .element(find.byType(DesktopShell))
      .read<CollabProvider>()
      .stopInvitePolling();
  await tester.pump();
  await tester.pumpWidget(const SizedBox.shrink());
}

final visitButton = find.byKey(const ValueKey('work-visit'));

Future<void> pressVisit(WidgetTester tester) async {
  await tester.scrollUntilVisible(visitButton, 300,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(visitButton);
  await tester.pump();
  await tester.tap(visitButton);
}

/// The answer arrives, the page opens and its one movement ends.
Future<void> settleFound(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
