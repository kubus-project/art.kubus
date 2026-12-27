import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:flutter/rendering.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_artist_studio_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/providers/desktop_dashboard_state_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_entity_card.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import '../features/analytics/figures_support.dart';
import '../support/profile_image_http_fixture.dart';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/artist/artist_portfolio_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/verification_fixtures.dart';
import '../support/account_session_fixture.dart';
import '../support/qa_font_loader.dart';

final GlobalKey _studioEvidenceKey = GlobalKey();
const _longArtworkTitle =
    'River notes from an archive of weather, water and places that keep changing';

class _TestSolanaWalletService extends SolanaWalletService {
  @override
  Future<double> getSplTokenBalance({
    required String owner,
    required String mint,
    int? expectedDecimals,
  }) async {
    return 0;
  }
}

UserProfile _buildUser({
  bool isArtist = false,
  bool isInstitution = false,
  String? persona,
}) {
  return UserProfile(
    id: 'user-1',
    userId: 'user-1',
    walletAddress: 'wallet-1',
    username: 'artist',
    displayName: 'Artist',
    bio: 'bio',
    avatar: '',
    isArtist: isArtist,
    isInstitution: isInstitution,
    preferences: ProfilePreferences(persona: persona),
    createdAt: DateTime.utc(2026, 4, 9),
    updatedAt: DateTime.utc(2026, 4, 9),
  );
}

void _configureBackendApi({
  bool populatedPortfolio = false,
  bool longCaption = false,
  bool failingArtworkCover = false,
}) {
  final api = BackendApiService();
  api.setAuthTokenForTesting(
    AccountSessionFixture.jwt(accountId: 'user-1', wallet: 'wallet-1'),
  );
  api.setHttpClient(
    MockClient((request) async {
      final path = request.url.path;
      final headers = const <String, String>{
        'content-type': 'application/json',
      };
      if (path == '/api/art-markers/mine' ||
          path == '/api/collections' ||
          path == '/api/artworks' ||
          path.startsWith('/api/profiles/')) {
        final relationship = request.url.queryParameters['relationship'];
        final records = populatedPortfolio && path == '/api/artworks'
            ? <Object?>[
                <String, Object?>{
                  'id': 'studio-river-notes',
                  'title': longCaption ? _longArtworkTitle : 'River notes',
                  'artist': 'Ana',
                  'description': 'Description',
                  'latitude': 46.05,
                  'longitude': 14.5,
                  'imageUrl': failingArtworkCover
                      ? 'https://fixture.invalid/failure.png'
                      : 'https://fixture.invalid/wide.png',
                  'createdAt': '2026-03-17T10:00:00.000Z',
                  'isPublic': true,
                  'isActive': true,
                  'category': longCaption ? 'Installation' : 'mural',
                },
                <String, Object?>{
                  'id': 'studio-breath',
                  'title': 'Breath',
                  'artist': 'Ana',
                  'description': 'Description',
                  'latitude': 46.05,
                  'longitude': 14.5,
                  'createdAt': '2026-03-17T10:00:00.000Z',
                  'isPublic': false,
                  'isActive': true,
                  'category': 'General',
                },
              ]
            : <Object?>[];
        final authored = populatedPortfolio &&
                path.startsWith('/api/profiles/') &&
                relationship == 'authored'
            ? <Object?>[
                <String, Object?>{
                  'id': 'studio-river-notes',
                  'title': longCaption ? _longArtworkTitle : 'River notes',
                  'imageUrl': 'https://fixture.invalid/wide.png',
                  'artistName': longCaption ? 'Ana Ekaterina Novak' : 'Ana',
                  if (longCaption) 'category': 'Installation',
                  'createdAt': '2026-03-17T10:00:00.000Z',
                },
                <String, Object?>{
                  'id': 'studio-breath',
                  'title': 'Breath',
                  'imageUrl': 'https://fixture.invalid/tall.png',
                  'artistName': 'Ana',
                  'createdAt': '2026-03-17T10:00:00.000Z',
                },
              ]
            : <Object?>[];
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': path == '/api/artworks' ? records : authored,
            if (path.startsWith('/api/profiles/')) 'relationship': relationship,
            'pagination': <String, Object?>{
              'limit': 24,
              'offset': 0,
              'total':
                  path == '/api/artworks' ? records.length : authored.length,
            },
          }),
          200,
          headers: headers,
        );
      }
      if (path == '/api/dao/proposals') {
        return http.Response(
            jsonEncode(<String, Object?>{'data': <Object?>[]}), 200,
            headers: headers);
      }
      if (path == '/api/dao/votes') {
        return http.Response(
            jsonEncode(<String, Object?>{'votes': <Object?>[]}), 200,
            headers: headers);
      }
      if (path == '/api/dao/delegates') {
        return http.Response(
            jsonEncode(<String, Object?>{'delegates': <Object?>[]}), 200,
            headers: headers);
      }
      if (path == '/api/dao/transactions') {
        return http.Response(
            jsonEncode(<String, Object?>{'data': <Object?>[]}), 200,
            headers: headers);
      }
      if (path == '/api/public/home-rails') {
        return http.Response(
            jsonEncode(<String, Object?>{'rails': <Object?>[]}), 200,
            headers: headers);
      }
      if (path == '/api/exhibitions') {
        return http.Response(
            jsonEncode(<String, Object?>{
              'data': <String, Object?>{'exhibitions': <Object?>[]},
            }),
            200,
            headers: headers);
      }

      return http.Response('', 404, headers: headers);
    }),
  );
}

/// The person has allowed usage numbers.
class _NumbersOn extends ConfigProvider {
  @override
  bool get enableAnalytics => true;
}

/// Usage numbers that can be switched while Studio is open.
class _SwitchedStats extends StatsProvider {
  bool on = false;
  int reads = 0;

  void flip(bool value) {
    on = value;
    notifyListeners();
  }

  @override
  bool get analyticsEnabled => on;

  @override
  Future<StatsSnapshot?> ensureSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    reads += 1;
    return null;
  }

  @override
  StatsSnapshot? getSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
  }) =>
      StatsSnapshot.fromJson(<String, Object?>{
        'entityType': entityType,
        'entityId': entityId,
        'scope': scope,
        'metrics': metrics,
        'counters': <String, Object?>{'viewsReceived': 4321},
      });
}

Future<void> _pumpArtistStudio(
  WidgetTester tester, {
  required UserProfile user,
  required AccountVerificationProvider verification,
  Size size = const Size(900, 2000),
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.system,
  bool populatedPortfolio = false,
  bool longCaption = false,
  bool failingArtworkCover = false,
  double textScale = 1,
  bool desktopEntry = false,
  bool outerShell = false,
  bool? analyticsOn,
  StatsProvider? stats,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'Artist Studio_onboarding_completed': true,
  });
  _configureBackendApi(
    populatedPortfolio: populatedPortfolio,
    longCaption: longCaption,
    failingArtworkCover: failingArtworkCover,
  );
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final themeProvider = ThemeProvider();
  await themeProvider.setThemeMode(themeMode);
  final profileProvider = ProfileProvider()..setCurrentUser(user);
  final daoProvider =
      DAOProvider(solanaWalletService: _TestSolanaWalletService());

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
        ChangeNotifierProvider<DAOProvider>.value(value: daoProvider),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
          value: verification,
        ),
        if (analyticsOn != null)
          ChangeNotifierProvider<ConfigProvider>(
              create: (_) => analyticsOn ? _NumbersOn() : ConfigProvider()),
        ChangeNotifierProvider<PortfolioProvider>(
          create: (_) => PortfolioProvider(),
        ),
        ChangeNotifierProvider<Web3Provider>(create: (_) => Web3Provider()),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<ExhibitionsProvider>(
            create: (_) => ExhibitionsProvider()),
        ChangeNotifierProvider<DesktopDashboardStateProvider>(
            create: (_) => DesktopDashboardStateProvider()),
        ChangeNotifierProvider<StatsProvider>(
            create: (_) => stats ?? StatsProvider()),
        ChangeNotifierProvider<AnalyticsFiltersProvider>(
            create: (_) => AnalyticsFiltersProvider()),
        ChangeNotifierProvider<AppRefreshProvider>(
          create: (_) => AppRefreshProvider(),
        ),
        ChangeNotifierProvider<ChatProvider>(create: (_) => ChatProvider()),
        ChangeNotifierProvider<DeferredOnboardingProvider>(
          create: (_) => DeferredOnboardingProvider(),
        ),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<PresenceProvider>(
          create: (_) => PresenceProvider(),
        ),
        ChangeNotifierProvider<PublicEntityTakeoverProvider>(
          create: (_) => PublicEntityTakeoverProvider(),
        ),
        ChangeNotifierProvider<RecentActivityProvider>(
          create: (_) => RecentActivityProvider(),
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, theme, _) => MaterialApp(
          locale: locale,
          themeMode: themeMode,
          theme: theme.lightTheme,
          darkTheme: theme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              disableAnimations: true,
              textScaler: TextScaler.linear(longCaption ? 1.6 : textScale),
            ),
            child: child!,
          ),
          home: RepaintBoundary(
            key: _studioEvidenceKey,
            child: ColoredBox(
              color: themeMode == ThemeMode.dark
                  ? KubusProductPalette.groundDark
                  : KubusProductPalette.groundLight,
              child: outerShell
                  ? const DesktopShell(initialIndex: 3)
                  : desktopEntry
                      ? const DesktopArtistStudioScreen()
                      : const ArtistStudio(),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<ProfileImageHttpFixture> _installStudioImageFixture(
  WidgetTester tester,
) async {
  await tester.runAsync(QaFontLoader.ensureLoaded);
  final fixture = ProfileImageHttpFixture();
  await tester.runAsync(fixture.prepare);
  final previous = debugNetworkImageHttpClientProvider;
  debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
  addTearDown(() => debugNetworkImageHttpClientProvider = previous);
  PaintingBinding.instance.imageCache.clear();
  PaintingBinding.instance.imageCache.clearLiveImages();
  return fixture;
}

Future<void> capture(WidgetTester tester, String name) async {
  final directory = Platform.environment['STUDIO_EVIDENCE_DIR'];
  if (directory == null) return;
  Directory(directory).createSync(recursive: true);
  final frame = tester
      .renderObject<RenderRepaintBoundary>(find.byKey(_studioEvidenceKey));
  final bytes = await tester.runAsync(() async {
    final image = await frame.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  File('$directory/$name.png').writeAsBytesSync(bytes!);
}

Finder _pageTitle(String title) => find.byWidgetPredicate(
      (widget) => widget is KubusSquareTitle && widget.title == title,
    );

void main() {
  setUp(() {
    installEmptySecureStorage();
  });

  for (final (label, size, desktopEntry, outerShell) in [
    ('phone', const Size(390, 844), false, false),
    ('tablet', const Size(800, 980), true, false),
    ('desktop', const Size(1440, 1000), true, false),
    ('desktop-shell', const Size(1440, 1000), true, true),
  ]) {
    for (final locale in [const Locale('en'), const Locale('sl')]) {
      testWidgets('$label ${locale.languageCode} Studio wall', (tester) async {
        await tester.runAsync(QaFontLoader.ensureLoaded);
        final fixture = ProfileImageHttpFixture();
        await tester.runAsync(fixture.prepare);
        final previousHttpClientProvider = debugNetworkImageHttpClientProvider;
        debugNetworkImageHttpClientProvider =
            () => fixture.createHttpClient(null);
        addTearDown(() =>
            debugNetworkImageHttpClientProvider = previousHttpClientProvider);
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();

        await _pumpArtistStudio(
          tester,
          size: size,
          desktopEntry: desktopEntry,
          outerShell: outerShell,
          locale: locale,
          themeMode:
              locale.languageCode == 'sl' ? ThemeMode.dark : ThemeMode.light,
          user: _buildUser(isArtist: true, persona: 'creator'),
          verification:
              await readyVerificationProvider(verificationState(artist: true)),
          populatedPortfolio: true,
        );

        final studio = find.byType(ArtistStudio);
        final l10n = AppLocalizations.of(tester.element(studio))!;
        expect(_pageTitle(l10n.artistStudioPageTitle), findsOneWidget);
        expect(find.byType(ArtistPortfolioScreen), findsOneWidget);
        expect(find.byType(ArtworkWall), findsWidgets);
        for (final title in ['River notes', 'Breath']) {
          final ownerMenu = find.byTooltip(
            l10n.artistPortfolioCardActionsLabel(title),
          );
          expect(ownerMenu, findsOneWidget);
          expect(tester.getSize(ownerMenu).width, greaterThanOrEqualTo(44));
        }
        final artworkTheme = locale.languageCode == 'sl' ? 'dark' : 'light';
        expect(
          find.byKey(ValueKey<String>(
            'artwork-wall-drawing:studio-breath:$artworkTheme',
          )),
          findsOneWidget,
        );
        expect(find.text(l10n.commonCollection),
            AppConfig.web3Enabled ? findsOneWidget : findsNothing);

        if (label == 'phone') {
          expect(ArtworkWall.columnsFor(348), 2);
          expect(find.text(l10n.artistStudioNewWorkLabel), findsNWidgets(2));
        }
        if (label == 'desktop') {
          expect(ArtworkWall.columnsFor(900), 4);
          final gallery = tester.getRect(
            find.byKey(const ValueKey<String>('studio-tab-0')),
          );
          final exhibitionsEnabled = AppConfig.isFeatureEnabled('exhibitions');
          final lastSectionIndex = exhibitionsEnabled ? 2 : 1;
          final analytics = tester.getRect(
            find.byKey(ValueKey<String>('studio-tab-$lastSectionIndex')),
          );
          if (exhibitionsEnabled) {
            final exhibitions = tester.getRect(
              find.byKey(const ValueKey<String>('studio-tab-1')),
            );
            expect(
              exhibitions.left - gallery.right,
              closeTo(KubusSpace.s13, 0.1),
            );
            expect(
              analytics.left - exhibitions.right,
              closeTo(KubusSpace.s13, 0.1),
            );
          } else {
            expect(
              analytics.left - gallery.right,
              closeTo(KubusSpace.s13, 0.1),
            );
          }
          final activeFilter = tester.getRect(
            find.byKey(const ValueKey<String>('studio-filter-active')),
          );
          expect(activeFilter.top, gallery.top);
          expect(activeFilter.left, greaterThan(analytics.right));
        }
        if (outerShell) {
          expect(find.byType(KubusIsland), findsWidgets);
          final shell = DesktopShellScope.of(
            tester.element(find.byType(ArtistStudio)),
          )!;
          shell.pushSubScreen(
            title: l10n.artistStudioPageTitle,
            child: const DesktopArtistStudioScreen(),
          );
          await tester.pumpAndSettle();
          // The hosted Studio leaves the only Back on the upright rail.
          expect(find.byKey(const Key('page_back')), findsOneWidget);
        }
        await capture(tester, '$label-${locale.languageCode}');
        expect(tester.takeException(), isNull);
        debugNetworkImageHttpClientProvider = previousHttpClientProvider;
      });
    }
  }

  testWidgets('320 px at 200% text keeps one readable wall column',
      (tester) async {
    await _installStudioImageFixture(tester);
    await _pumpArtistStudio(
      tester,
      size: const Size(320, 800),
      textScale: 2,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification:
          await readyVerificationProvider(verificationState(artist: true)),
      populatedPortfolio: true,
    );
    expect(ArtworkWall.columnsFor(278, textScale: 2), 1);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey<String>('artwork-wall-column-0')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final column = tester.getRect(
      find.byKey(const ValueKey<String>('artwork-wall-column-0')),
    );
    final firstItem = tester.getRect(
      find.byKey(const ValueKey<String>('wall:studio-new-work')),
    );
    expect(column.top, closeTo(firstItem.top, 0.1));
    expect(
      find.byKey(const ValueKey<String>('artwork-wall-column-1')),
      findsNothing,
    );
    debugNetworkImageHttpClientProvider = null;
    expect(tester.takeException(), isNull);
  });

  testWidgets('390 px Studio status filters share one compact row',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      size: const Size(390, 844),
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification:
          await readyVerificationProvider(verificationState(artist: true)),
    );

    final all = tester.getRect(
      find.byKey(const ValueKey<String>('studio-filter-all')),
    );
    final draft = tester.getRect(
      find.byKey(const ValueKey<String>('studio-filter-draft')),
    );
    final active = tester.getRect(
      find.byKey(const ValueKey<String>('studio-filter-active')),
    );
    expect(draft.top, closeTo(all.top, 0.1));
    expect(active.top, closeTo(all.top, 0.1));
    expect(draft.left - all.right, closeTo(KubusSpace.s13, 0.1));
    expect(active.left - draft.right, closeTo(KubusSpace.s13, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Studio wall columns rise 34 px to the right', (tester) async {
    await _installStudioImageFixture(tester);
    await _pumpArtistStudio(
      tester,
      size: const Size(390, 844),
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification:
          await readyVerificationProvider(verificationState(artist: true)),
      populatedPortfolio: true,
    );

    final firstWork = tester.getRect(
      find.byKey(const ValueKey<String>('wall:studio-new-work')),
    );
    final secondWork = tester.getRect(
      find.byKey(const ValueKey<String>('wall:artwork:studio-river-notes')),
    );
    expect(firstWork.top - secondWork.top, closeTo(KubusSpace.s34, 0.1));
    expect(ArtworkWall.offsetFor(0, columns: 2), ArtworkWall.phoneStep);
    // Under a falling word the right column is the lower one.
    expect(ArtworkWall.offsetFor(0, columns: 2, phoneFalls: true), 0);
    expect(ArtworkWall.offsetFor(1, columns: 2, phoneFalls: true),
        ArtworkWall.phoneStep);
    debugNetworkImageHttpClientProvider = null;
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed Studio cover shows the record family drawing',
      (tester) async {
    final fixture = await _installStudioImageFixture(tester);
    await _pumpArtistStudio(
      tester,
      size: const Size(390, 844),
      themeMode: ThemeMode.light,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification:
          await readyVerificationProvider(verificationState(artist: true)),
      populatedPortfolio: true,
      failingArtworkCover: true,
    );

    final riverCard = find.ancestor(
      of: find.text('River notes'),
      matching: find.byType(KubusEntityCard),
    );
    expect(fixture.requests, greaterThan(0));
    expect(
      find.descendant(
        of: riverCard,
        matching: find.byKey(const ValueKey<String>(
          'artwork-wall-drawing:studio-river-notes:light',
        )),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: riverCard,
        matching: find.byKey(const ValueKey<String>('kubus_entity_card_field')),
      ),
      findsNothing,
    );
    debugNetworkImageHttpClientProvider = null;
    expect(tester.takeException(), isNull);
  });

  testWidgets('with the numbers on the period stands once', (tester) async {
    await _pumpArtistStudio(
      tester,
      size: const Size(1440, 900),
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification:
          await readyVerificationProvider(verificationState(artist: true)),
      analyticsOn: true,
      stats: FiguresStats(FiguresApi()),
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtistStudio)))!;
    await tester.tap(find.text(l10n.artistStudioTabAnalytics).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(l10n.analyticsPeriodShort7d), findsOneWidget);
    expect(find.text(l10n.analyticsTimeframeLabel7d), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with the numbers off Studio shows one message, no periods',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      size: const Size(1440, 900),
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification:
          await readyVerificationProvider(verificationState(artist: true)),
      analyticsOn: false,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtistStudio)))!;
    await tester.tap(find.text(l10n.artistStudioTabAnalytics).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(l10n.analyticsTimeframeLabel7d), findsNothing);
    final message = find.byType(KubusEmptyState);
    expect(message, findsOneWidget);
    // Whatever the reason, the one sentence starts on the reading column's
    // edge and nothing of it is cut off.
    final words = find.text(tester.widget<KubusEmptyState>(message).message,
        findRichText: true);
    expect(words, findsOneWidget);
    expect(
        tester.getTopLeft(words).dx, closeTo(tester.getTopLeft(message).dx, 1),
        reason: 'the message starts on the edge of the reading column');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the Studio wall asks for and shows no numbers while they are off',
      (tester) async {
    final stats = _SwitchedStats();
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification:
          await readyVerificationProvider(verificationState(artist: true)),
      stats: stats,
    );
    expect(stats.reads, 0);
    expect(find.text('4321'), findsNothing);

    stats.flip(true);
    await tester.pumpAndSettle();
    expect(stats.reads, 1);
    expect(find.text('4321'), findsOneWidget);

    stats.flip(false);
    await tester.pumpAndSettle();
    expect(stats.reads, 1);
    expect(find.text('4321'), findsNothing);
  });

  testWidgets('Studio keeps pull to refresh on the Gallery section',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification:
          await readyVerificationProvider(verificationState(artist: true)),
    );

    expect(
      tester.widget<KubusPage>(find.byType(KubusPage)).onRefresh,
      isNotNull,
    );
  });

  testWidgets(
    'store Studio omits collection and keeps marker management',
    (tester) async {
      await _pumpArtistStudio(
        tester,
        size: const Size(390, 844),
        user: _buildUser(isArtist: true, persona: 'creator'),
        verification:
            await readyVerificationProvider(verificationState(artist: true)),
        populatedPortfolio: true,
      );
      final l10n =
          AppLocalizations.of(tester.element(find.byType(ArtistStudio)))!;
      expect(find.text(l10n.commonCollection), findsNothing);
      expect(find.text(l10n.artistStudioPromoteAction), findsNothing);
      expect(find.text(l10n.manageMarkersTitle), findsOneWidget);
      expect(find.text(l10n.userProfileCollectionsTitle), findsNothing);
    },
    skip: AppConfig.web3Enabled,
  );
}
