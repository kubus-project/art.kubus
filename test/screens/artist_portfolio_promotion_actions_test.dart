import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_artist_studio_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/verification_fixtures.dart';

Artwork _buildArtwork({
  required String id,
  required String title,
  required bool isPublic,
  required bool isActive,
  String? category,
}) {
  return Artwork(
    id: id,
    title: title,
    artist: 'Artist',
    description: 'Description',
    position: const LatLng(46.05, 14.5),
    rewards: 5,
    createdAt: DateTime.utc(2026, 3, 17),
    isPublic: isPublic,
    isActive: isActive,
    category: category ?? 'General',
  );
}

Map<String, Object?> _artworkRecord(Artwork artwork) => <String, Object?>{
      'id': artwork.id,
      'title': artwork.title,
      'artist': artwork.artist,
      'artistName': artwork.artist,
      'description': artwork.description,
      'latitude': artwork.position.latitude,
      'longitude': artwork.position.longitude,
      'rewards': artwork.rewards,
      'createdAt': artwork.createdAt.toIso8601String(),
      'isPublic': artwork.isPublic,
      'isActive': artwork.isActive,
      'category': artwork.category,
    };

http.Response _json(Object? body) => http.Response(
      jsonEncode(body),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

class _NavigationSpy extends NavigatorObserver {
  final List<Route<dynamic>> pushed = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}

class _StudioHarness {
  const _StudioHarness(this.navigation);

  final _NavigationSpy navigation;
}

class _EmptyStatsApi extends StatsApiService {
  @override
  Future<StatsSnapshot> fetchSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    return StatsSnapshot(
      entityType: entityType,
      entityId: entityId,
      scope: scope,
      metrics: metrics,
      counters: const <String, int>{},
      generatedAt: DateTime.utc(2026, 12, 24),
    );
  }
}

class _OpenPromotionProvider extends PromotionProvider {
  @override
  bool get isOpen => true;
}

Future<_StudioHarness> _pumpStudio(
  WidgetTester tester, {
  required List<Artwork> artworks,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  final api = BackendApiService();
  api.setAuthTokenForTesting('test-token');
  api.setHttpClient(
    MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/artworks') {
        return _json(<String, Object?>{
          'success': true,
          'data': artworks.map(_artworkRecord).toList(growable: false),
        });
      }
      final profile =
          RegExp(r'^/api/profiles/([^/]+)/artworks$').firstMatch(path);
      if (profile != null) {
        final relationship = request.url.queryParameters['relationship'];
        final rows = relationship == 'authored'
            ? artworks
                .where((artwork) => artwork.isActive)
                .map(_artworkRecord)
                .toList(growable: false)
            : const <Map<String, Object?>>[];
        return _json(<String, Object?>{
          'success': true,
          'relationship': relationship,
          'data': rows,
          'pagination': <String, Object?>{
            'limit': 24,
            'offset': 0,
            'total': rows.length,
          },
        });
      }
      if (path == '/api/art-markers/mine' || path == '/api/collections') {
        return _json(<String, Object?>{
          'success': true,
          'data': const <Object?>[],
        });
      }
      if (path == '/api/exhibitions') {
        return _json(<String, Object?>{
          'success': true,
          'data': <String, Object?>{'exhibitions': const <Object?>[]},
        });
      }
      if (path.startsWith('/api/artworks/')) {
        final id = path.substring('/api/artworks/'.length);
        final matches = artworks.where((artwork) => artwork.id == id);
        return _json(<String, Object?>{
          'success': matches.isNotEmpty,
          if (matches.isNotEmpty) 'data': _artworkRecord(matches.first),
        });
      }
      throw StateError(
        'Unexpected request: ${request.method} ${request.url}',
      );
    }),
  );

  final portfolio = PortfolioProvider(api: api);
  final promotions = _OpenPromotionProvider();
  final verification = await readyVerificationProvider(
    verificationState(accountId: 'account-1', artist: true),
  );
  final navigation = _NavigationSpy();
  addTearDown(portfolio.dispose);
  addTearDown(promotions.dispose);
  addTearDown(verification.dispose);
  final user = UserProfile(
    id: 'account-1',
    userId: 'account-1',
    walletAddress: 'wallet-1',
    username: 'artist',
    displayName: 'Artist',
    bio: '',
    avatar: '',
    isArtist: true,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  final previousOnError = FlutterError.onError;
  final renderErrors = await pumpProductSurface(
    tester,
    size: size,
    textScale: textScale,
    signedInProfile: user,
    extraProviders: [
      ChangeNotifierProvider<AccountVerificationProvider>.value(
        value: verification,
      ),
      ChangeNotifierProvider<PortfolioProvider>.value(value: portfolio),
      ChangeNotifierProvider<PromotionProvider>.value(value: promotions),
      ChangeNotifierProvider<StatsProvider>(
        create: (_) => StatsProvider(api: _EmptyStatsApi()),
      ),
    ],
    navigatorObservers: <NavigatorObserver>[navigation],
    child: size.width >= 800
        ? const DesktopArtistStudioScreen()
        : const ArtistStudio(),
  );
  FlutterError.onError = previousOnError;
  expect(renderErrors, isEmpty);
  return _StudioHarness(navigation);
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(ArtistStudio)))!;

Finder _actionsFor(AppLocalizations l10n, String title) =>
    find.byTooltip(l10n.artistPortfolioCardActionsLabel(title));

Finder _promotionActionInSheet(AppLocalizations l10n) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(l10n.eventDetailPromoteLabel),
    );

int _workColumns(WidgetTester tester, Iterable<String> ids) => ids
    .map(
      (id) =>
          tester.getRect(find.byKey(ValueKey<String>('wall:artwork:$id'))).left,
    )
    .toSet()
    .length;

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('a public active work offers Promote when web3 is enabled',
      (tester) async {
    await _pumpStudio(
      tester,
      artworks: <Artwork>[
        _buildArtwork(
          id: 'art-active',
          title: 'Public Artwork',
          isPublic: true,
          isActive: true,
        ),
      ],
    );

    final l10n = _l10n(tester);
    final actions = _actionsFor(l10n, 'Public Artwork');
    expect(actions, findsOneWidget);
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();

    expect(
      _promotionActionInSheet(l10n),
      AppConfig.web3Enabled ? findsOneWidget : findsNothing,
    );
  });

  testWidgets('draft and inactive works do not offer Promote', (tester) async {
    await _pumpStudio(
      tester,
      artworks: <Artwork>[
        _buildArtwork(
          id: 'art-draft',
          title: 'Draft Artwork',
          isPublic: false,
          isActive: true,
        ),
        _buildArtwork(
          id: 'art-inactive',
          title: 'Inactive Artwork',
          isPublic: true,
          isActive: false,
        ),
      ],
    );

    final l10n = _l10n(tester);
    expect(find.text('Inactive Artwork'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('wall:artwork:art-inactive')),
      findsNothing,
    );

    final draftActions = _actionsFor(l10n, 'Draft Artwork');
    expect(draftActions, findsOneWidget);
    await tester.ensureVisible(draftActions);
    await tester.tap(draftActions);
    await tester.pumpAndSettle();
    expect(_promotionActionInSheet(l10n), findsNothing);
  });

  testWidgets('tapping a work opens its detail and not its actions',
      (tester) async {
    final harness = await _pumpStudio(
      tester,
      artworks: <Artwork>[
        _buildArtwork(
          id: 'art-open',
          title: 'Open this work',
          isPublic: true,
          isActive: true,
        ),
      ],
    );

    final l10n = _l10n(tester);
    final before = harness.navigation.pushed.length;
    final title = find.text('Open this work');
    await tester.ensureVisible(title);
    await tester.pump();
    await tester.tap(title);
    await tester.pump();

    expect(harness.navigation.pushed, hasLength(before + 1));
    final route = harness.navigation.pushed.last;
    expect(route, isA<MaterialPageRoute<void>>());
    final pageContext = tester.element(
      find.byType(ArtistStudio, skipOffstage: false),
    );
    expect(
      (route as MaterialPageRoute<void>).builder(pageContext),
      isA<ArtDetailScreen>(),
    );
    expect(find.text(l10n.commonEdit), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
  });

  final responsiveWorks = <Artwork>[
    for (var index = 0; index < 8; index++)
      _buildArtwork(
        id: 'responsive-$index',
        title: 'Responsive work $index',
        isPublic: true,
        isActive: true,
        category: 'mural',
      ),
  ];
  final responsiveIds =
      List<String>.generate(8, (index) => 'responsive-$index');

  testWidgets('a phone arranges works in one column', (tester) async {
    await _pumpStudio(
      tester,
      artworks: responsiveWorks,
      // Tall enough that the lazy page builds every work.
      size: const Size(320, 6000),
      textScale: 2,
    );

    expect(_workColumns(tester, responsiveIds), 1);
  });

  testWidgets('a wide window arranges works in several columns',
      (tester) async {
    await _pumpStudio(
      tester,
      artworks: responsiveWorks,
      size: const Size(1440, 1000),
    );

    expect(_workColumns(tester, responsiveIds), 4);
  });

  testWidgets('work captions use words from the new Studio design',
      (tester) async {
    await _pumpStudio(
      tester,
      artworks: <Artwork>[
        _buildArtwork(
          id: 'art-published',
          title: 'Published mural',
          isPublic: true,
          isActive: true,
          category: 'mural',
        ),
        _buildArtwork(
          id: 'art-draft',
          title: 'Draft one',
          isPublic: false,
          isActive: true,
        ),
      ],
    );

    final l10n = _l10n(tester);
    final draft = find.byKey(
      const ValueKey<String>('wall:artwork:art-draft'),
    );
    final published = find.byKey(
      const ValueKey<String>('wall:artwork:art-published'),
    );
    expect(
      find.descendant(of: draft, matching: find.text(l10n.commonDraft)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: published, matching: find.text(l10n.markerWorkMural)),
      findsOneWidget,
    );
  });

  testWidgets('every work has exactly one actions control', (tester) async {
    const titles = <String>['Public one', 'Public two', 'Draft one'];
    await _pumpStudio(
      tester,
      artworks: <Artwork>[
        _buildArtwork(
          id: 'art-one',
          title: titles[0],
          isPublic: true,
          isActive: true,
        ),
        _buildArtwork(
          id: 'art-two',
          title: titles[1],
          isPublic: true,
          isActive: true,
        ),
        _buildArtwork(
          id: 'art-draft',
          title: titles[2],
          isPublic: false,
          isActive: true,
        ),
      ],
    );

    final l10n = _l10n(tester);
    for (final title in titles) {
      expect(_actionsFor(l10n, title), findsOneWidget, reason: title);
    }
  });
}
