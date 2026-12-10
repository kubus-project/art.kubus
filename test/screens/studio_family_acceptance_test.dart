import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_artist_studio_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/desktop/components/desktop_navigation.dart';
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
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_entity_card.dart';
import '../support/profile_image_http_fixture.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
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
import 'package:art_kubus/screens/web3/artist/artist_studio_create_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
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
            'data': authored,
            if (path.startsWith('/api/profiles/')) 'relationship': relationship,
            'pagination': <String, Object?>{
              'limit': 24,
              'offset': 0,
              'total': authored.length,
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

Future<void> _pumpArtistStudio(
  WidgetTester tester, {
  required UserProfile user,
  required AccountVerificationProvider verification,
  Size size = const Size(900, 2000),
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.system,
  bool populatedPortfolio = false,
  bool longCaption = false,
  bool desktopEntry = false,
  bool outerShell = false,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'Artist Studio_onboarding_completed': true,
  });
  _configureBackendApi(
    populatedPortfolio: populatedPortfolio,
    longCaption: longCaption,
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
        ChangeNotifierProvider<PortfolioProvider>(
          create: (_) => PortfolioProvider(),
        ),
        ChangeNotifierProvider<Web3Provider>(create: (_) => Web3Provider()),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<ExhibitionsProvider>(
            create: (_) => ExhibitionsProvider()),
        ChangeNotifierProvider<DesktopDashboardStateProvider>(
            create: (_) => DesktopDashboardStateProvider()),
        ChangeNotifierProvider<StatsProvider>(create: (_) => StatsProvider()),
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
              textScaler: longCaption ? const TextScaler.linear(1.6) : null,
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

Future<void> capture(WidgetTester tester, String name) async {
  final directory = Platform.environment['STUDIO_EVIDENCE_DIR'];
  if (directory == null) return;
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

void main() {
  setUp(() {
    installEmptySecureStorage();
  });

  for (final (label, size, desktopEntry, outerShell) in [
    ('phone', const Size(390, 844), false, false),
    ('desktop', const Size(1440, 1000), true, false),
    ('medium-desktop', const Size(800, 980), true, false),
    ('tablet-long-caption', const Size(800, 1140), true, false),
    ('desktop-shell', const Size(1440, 1000), true, true),
    ('medium-desktop-shell', const Size(900, 980), true, true),
  ]) {
    for (final locale in [const Locale('en'), const Locale('sl')]) {
      testWidgets('$label ${locale.languageCode} Studio route', (tester) async {
        final longCaption = label == 'tablet-long-caption';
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
          longCaption: longCaption,
        );

        final studio = find.byType(ArtistStudio);
        final l10n = AppLocalizations.of(tester.element(studio))!;
        if (outerShell && size.width < 1200) {
          await tester.tap(find.byTooltip(l10n.desktopNavigationExpandTooltip));
          await tester.pumpAndSettle();
        }
        expect(find.byType(ArtistPortfolioScreen), findsOneWidget);
        final gallery = tester.widget<SliverGrid>(find.byType(SliverGrid));
        final columns =
            (gallery.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
                .crossAxisCount;
        final newWork = find.ancestor(
            of: find.text(l10n.artistStudioNewWorkLabel),
            matching: find.byWidgetPredicate((widget) =>
                widget is CustomPaint &&
                widget.painter.runtimeType.toString() ==
                    '_DashedGalleryOutline'));
        final tile = tester.getRect(newWork.first);
        final studioBounds = tester.getRect(studio);
        if (outerShell) {
          final navigation = tester.getRect(find.byType(DesktopNavigation));
          expect(
            navigation.width,
            closeTo(
                size.width >= 1200
                    ? DesktopNavigation.expandedWidthLarge
                    : DesktopNavigation.expandedWidthMedium,
                1),
          );
          expect(
              studioBounds.left - navigation.right, greaterThanOrEqualTo(240));
        }
        final images = find.descendant(
            of: find.byType(KubusCachedImage), matching: find.byType(Image));
        expect(images, findsNWidgets(2));
        for (final image in images.evaluate()) {
          await tester.runAsync(
              () => precacheImage((image.widget as Image).image, image));
        }
        await tester.pumpAndSettle();
        final rendered = find.descendant(
            of: find.byType(KubusCachedImage), matching: find.byType(RawImage));
        expect(
            rendered
                .evaluate()
                .where((element) =>
                    (element.renderObject as RenderImage).image != null)
                .length,
            2);
        expect(fixture.requests, greaterThanOrEqualTo(2));
        final cards = find.byType(KubusEntityCard);
        for (final (card, title, boardHeight) in [
          (cards.first, longCaption ? _longArtworkTitle : 'River notes', 232),
          (cards.last, 'Breath', columns == 4 ? 184 : 200),
        ]) {
          final cover = find.descendant(
            of: card,
            matching: find.byType(KubusCachedImage),
          );
          final media = tester.getRect(cover);
          final caption = tester.getRect(find.text(title));
          expect(caption.top - media.bottom, closeTo(8, 1));
          expect(caption.left, closeTo(media.left, 1));
          expect(media.height, closeTo(media.width * boardHeight / 209, 1));
          expect(media.top, closeTo(tester.getTopLeft(card).dy, 1));
          expect(find.descendant(of: card, matching: find.byType(ClipRRect)),
              findsNothing);
        }
        if (longCaption) {
          expect(find.text('Installation'), findsOneWidget);
          expect(
            tester.getBottomLeft(find.text('Installation')).dy,
            lessThan(tester.getTopLeft(cards.last).dy),
          );
        }
        debugPrint(
            'STUDIO_MEASURE $label ${locale.languageCode} columns=$columns studio=$studioBounds tile=$tile artworks=${cards.evaluate().map((entry) => tester.getRect(find.byWidget(entry.widget))).toList()} paintedCovers=2 imageRequests=${fixture.requests}');
        await capture(tester, '$label-${locale.languageCode}');
        if (Platform.environment['STUDIO_REQUIRE_BOARD_GEOMETRY'] == '1' &&
            size.width == 1440) {
          expect(columns, 4,
              reason:
                  'Board 148 has four authored columns at 1440 px on the actual desktop Studio route');
          expect(tile.left, closeTo(500, 24),
              reason:
                  'Board 148 starts its authored grid around the one-third guide');
          expect(tile.top, closeTo(220, 2));
          expect(tile.height, closeTo(200, 1));
          final firstArtwork =
              tester.getRect(find.byType(KubusEntityCard).first);
          final secondArtwork =
              tester.getRect(find.byType(KubusEntityCard).last);
          expect(firstArtwork.left, closeTo(730, 2));
          expect(firstArtwork.top, closeTo(186, 2));
          expect(secondArtwork.left, closeTo(961, 2));
          expect(secondArtwork.top, closeTo(152, 2));
        }
        if (label == 'phone') {
          expect(tile.top, closeTo(407, 2));
          final firstArtwork =
              tester.getRect(find.byType(KubusEntityCard).first);
          expect(firstArtwork.top, closeTo(352, 2));
        }
        await tester.tap(find.text(l10n.artistStudioNewWorkLabel));
        await tester.pumpAndSettle();
        expect(find.byType(ArtistStudioCreateScreen), findsOneWidget);
        final create = find.byType(ArtistStudioCreateScreen);
        for (final action in [
          l10n.artistStudioCreateOptionArtworkTitle,
          l10n.artistStudioCreateOptionCollectionTitle,
          l10n.exhibitionCreatorAppBarTitle,
          l10n.manageMarkersTitle,
        ]) {
          expect(find.descendant(of: create, matching: find.text(action)),
              findsOneWidget);
        }
        await tester.tap(find.byKey(const ValueKey('studio-create-return')));
        await tester.pumpAndSettle();
        expect(find.byType(ArtistPortfolioScreen), findsOneWidget);
        debugNetworkImageHttpClientProvider = previousHttpClientProvider;
        final newWorkText = find.text(l10n.artistStudioNewWorkLabel);
        final backToGallery =
            find.byKey(const ValueKey('studio-create-return'));
        debugPrint(
            'STUDIO_ACTIONS $label ${locale.languageCode} createOptions=4 galleryReturn=true');
        if (label == 'phone') {
          await tester.ensureVisible(newWorkText);
          await tester.tap(newWorkText);
          await tester.pumpAndSettle();
          expect(find.byType(ArtistStudioCreateScreen), findsOneWidget);
          debugPrint(
              'STUDIO_SCROLLED_CREATE ${locale.languageCode} returnInitiallyVisible=${backToGallery.hitTestable().evaluate().isNotEmpty}');
          await tester.drag(
              find.byType(ArtistStudioCreateScreen), const Offset(0, 430));
          await tester.pumpAndSettle();
          expect(backToGallery.hitTestable(), findsOneWidget);
          await tester.tap(backToGallery);
          await tester.pumpAndSettle();
          expect(find.byType(ArtistPortfolioScreen), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
