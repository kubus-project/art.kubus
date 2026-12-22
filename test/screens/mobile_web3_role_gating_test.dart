import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/artist/artist_portfolio_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio_create_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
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

// The pinned Linux, macOS and Windows Flutter engines rasterize the same font
// edges differently. Each comparison remains pixel-exact for its rendering
// host.
String _studioGolden(String name) => Platform.isLinux
    ? 'goldens/linux/$name.png'
    : Platform.isMacOS
        ? 'goldens/macos/$name.png'
        : 'goldens/$name.png';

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

void _configureBackendApi({bool populatedPortfolio = false}) {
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
                  'title': 'River notes',
                  'artistName': 'Ana',
                  'createdAt': '2026-03-17T10:00:00.000Z',
                },
                <String, Object?>{
                  'id': 'studio-breath',
                  'title': 'Breath',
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
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'Artist Studio_onboarding_completed': true,
  });
  _configureBackendApi(populatedPortfolio: populatedPortfolio);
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
          create: (_) => ExhibitionsProvider(),
        ),
        ChangeNotifierProvider<PortfolioProvider>(
          create: (_) => PortfolioProvider(),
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
            ),
            child: child!,
          ),
          home: RepaintBoundary(
            key: _studioEvidenceKey,
            child: ColoredBox(
              color: themeMode == ThemeMode.dark
                  ? KubusProductPalette.groundDark
                  : KubusProductPalette.groundLight,
              child: const ArtistStudio(),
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

Future<void> _pumpInstitutionHub(
  WidgetTester tester, {
  required UserProfile user,
  required AccountVerificationProvider verification,
  bool embedded = false,
  Size size = const Size(900, 2000),
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'Institution Hub_onboarding_completed': true,
  });

  _configureBackendApi();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final themeProvider = ThemeProvider();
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
        ChangeNotifierProvider<Web3Provider>(create: (_) => Web3Provider()),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<ExhibitionsProvider>(
          create: (_) => ExhibitionsProvider(),
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, theme, _) => MaterialApp(
          theme: theme.lightTheme,
          darkTheme: theme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: InstitutionHub(embedded: embedded),
        ),
      ),
    ),
  );

  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

void main() {
  test('Studio tab indexes match pages with and without exhibitions', () {
    expect(
        artistStudioTabPageIndexes(
            phoneComposition: false, exhibitionsEnabled: true),
        <int>[0, 2, 3]);
    expect(
        artistStudioTabPageIndexes(
            phoneComposition: false, exhibitionsEnabled: false),
        <int>[0, 2]);
    expect(
        artistStudioTabPageIndexes(
            phoneComposition: true, exhibitionsEnabled: false),
        <int>[0, 2]);
  });
  testWidgets('dark Slovene populated Studio candidate fixture',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      size: const Size(390, 844),
      locale: const Locale('sl'),
      themeMode: ThemeMode.dark,
      populatedPortfolio: true,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true),
      ),
    );
    expect(find.byType(ArtistStudio), findsOneWidget);
    expect(find.text('River notes'), findsOneWidget);
    expect(find.text('Breath'), findsOneWidget);
    final galleryLabel =
        AppLocalizations.of(tester.element(find.byType(ArtistStudio)))!
            .artistStudioTabGallery;
    final tabs = tester.getRect(find
        .ancestor(
          of: find.text(galleryLabel),
          matching: find.byType(InkWell),
        )
        .first);
    final identity = tester.getRect(find.byType(AvatarWidget).first);
    expect(identity.bottom, lessThanOrEqualTo(tabs.top));
    await expectLater(
      find.byKey(_studioEvidenceKey),
      matchesGoldenFile(_studioGolden('artist-studio-phone-dark-sl')),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('dark Slovene desktop Studio candidate fixture', (tester) async {
    await _pumpArtistStudio(
      tester,
      size: const Size(1440, 1856),
      locale: const Locale('sl'),
      themeMode: ThemeMode.dark,
      populatedPortfolio: true,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true),
      ),
    );
    expect(find.byType(ArtistStudio), findsOneWidget);
    expect(find.text('River notes'), findsOneWidget);
    expect(find.text('Breath'), findsOneWidget);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ArtistStudio)),
    )!;
    expect(find.text(l10n.artistStudioTabCreate), findsNothing);
    expect(find.text(l10n.artistStudioNewWorkLabel), findsOneWidget);
    await expectLater(
      find.byKey(_studioEvidenceKey),
      matchesGoldenFile(_studioGolden('artist-studio-desktop-dark-sl')),
    );
    await tester.tap(find.text(l10n.artistStudioNewWorkLabel));
    await tester.pumpAndSettle();
    expect(find.byType(ArtistStudioCreateScreen), findsOneWidget);
    expect(
        find.text(l10n.artistStudioCreateOptionArtworkTitle), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('studio-create-return')));
    await tester.pumpAndSettle();
    expect(find.byType(ArtistPortfolioScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  const walletRequiredReason =
      'Connect an approved artist wallet to request profile promotion.';
  const approvalRequiredReason =
      'Profile promotion is available only for approved artist wallets.';

  test('artist promotion helper covers non-approved artist states', () {
    expect(
      resolveArtistPromotionUnavailableReason(
        isVerifiedArtist: true,
        walletAddress: '',
        walletRequiredReason: walletRequiredReason,
        approvalRequiredReason: approvalRequiredReason,
      ),
      walletRequiredReason,
    );

    expect(
      resolveArtistPromotionUnavailableReason(
        isVerifiedArtist: false,
        walletAddress: '',
        walletRequiredReason: walletRequiredReason,
        approvalRequiredReason: approvalRequiredReason,
      ),
      approvalRequiredReason,
    );

    expect(
      resolveArtistPromotionUnavailableReason(
        isVerifiedArtist: false,
        walletAddress: 'wallet-1',
        walletRequiredReason: walletRequiredReason,
        approvalRequiredReason: approvalRequiredReason,
      ),
      approvalRequiredReason,
    );

    expect(
      resolveArtistPromotionUnavailableReason(
        isVerifiedArtist: true,
        walletAddress: 'wallet-1',
        walletRequiredReason: walletRequiredReason,
        approvalRequiredReason: approvalRequiredReason,
      ),
      isNull,
    );
  });

  testWidgets('approved artists keep the Studio promotion action',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true),
      ),
    );

    final context = tester.element(find.byType(ArtistStudio));
    final l10n = AppLocalizations.of(context)!;

    expect(
      find.byTooltip(l10n.artistStudioPromoteTooltip),
      findsOneWidget,
    );
  });

  testWidgets(
      'phone Studio keeps New work in the gallery and removes Create tab',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      size: const Size(390, 844),
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true),
      ),
    );

    final context = tester.element(find.byType(ArtistStudio));
    final l10n = AppLocalizations.of(context)!;
    expect(find.bySemanticsLabel('Studio'), findsOneWidget);
    expect(find.text(l10n.artistStudioTabGallery), findsOneWidget);
    expect(find.text(l10n.artistStudioTabCreate), findsNothing);
    expect(find.text(l10n.artistStudioNewWorkLabel), findsOneWidget);

    if (Platform.environment['KUBUS_TEST_EVIDENCE_DIR'] != null) {
      await expectLater(
        find.byKey(_studioEvidenceKey),
        matchesGoldenFile('goldens/artist-studio-phone-light-en.png'),
      );
    }
  });

  testWidgets(
      'an institution member without an artist standing sees the Studio locked, not blocked',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isInstitution: true, persona: 'institution'),
      verification: await readyVerificationProvider(
        verificationState(institutionIds: ['inst-1']),
      ),
    );

    final context = tester.element(find.byType(ArtistStudio));
    final l10n = AppLocalizations.of(context)!;

    expect(find.text(l10n.artistStudioLockedTitle), findsOneWidget);
    expect(find.byTooltip(l10n.artistStudioPromoteTooltip), findsNothing);
    expect(find.text(l10n.artistStudioPromoteProfile), findsNothing);
  });

  testWidgets(
      'an artist who is also an institution member keeps the Studio unlocked',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isArtist: true, isInstitution: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true, institutionIds: ['inst-1']),
      ),
    );

    final context = tester.element(find.byType(ArtistStudio));
    final l10n = AppLocalizations.of(context)!;

    expect(find.text(l10n.artistStudioLockedTitle), findsNothing);
    expect(find.byTooltip(l10n.artistStudioPromoteTooltip), findsOneWidget);
  });

  testWidgets(
      'institution hub header removes shortcut buttons but keeps tab navigation',
      (tester) async {
    await _pumpInstitutionHub(
      tester,
      user: _buildUser(isInstitution: true, persona: 'institution'),
      verification: await readyVerificationProvider(
        verificationState(institutionIds: ['inst-1']),
      ),
    );

    final context = tester.element(find.byType(InstitutionHub));
    final l10n = AppLocalizations.of(context)!;

    expect(find.text(l10n.desktopInstitutionCreateEventTitle), findsNothing);
    expect(find.text(l10n.desktopInstitutionManageEventsTitle), findsOneWidget);
    if (AppConfig.isFeatureEnabled('exhibitions')) {
      expect(find.text(l10n.institutionHubTabExhibitions), findsOneWidget);
    } else {
      expect(find.text(l10n.institutionHubTabExhibitions), findsNothing);
    }
    expect(find.text(l10n.institutionHubTabCreate), findsOneWidget);
    expect(find.text(l10n.institutionHubTabAnalytics), findsOneWidget);
  });

  for (final embedded in [false, true]) {
    testWidgets(
        'institution Exhibitions scroll the dashboard header '
        'and switch Exhibitions tabs (embedded: $embedded)', (tester) async {
      await _pumpInstitutionHub(
        tester,
        user: _buildUser(isInstitution: true, persona: 'institution'),
        verification: await readyVerificationProvider(
          verificationState(institutionIds: ['inst-1']),
        ),
        embedded: embedded,
        size: const Size(390, 844),
      );

      final hub = find.byType(InstitutionHub);
      final l10n = AppLocalizations.of(tester.element(hub))!;
      final header = find.text(l10n.navigationScreenInstitutionHub);
      final appBar = find.byType(AppBar);
      final shows = find.byType(ExhibitionListScreen);
      final list = find.descendant(
        of: shows,
        matching: find.byType(CustomScrollView),
      );
      final headerTop = tester.getTopLeft(header).dy;
      final appBarTop = embedded ? null : tester.getTopLeft(appBar).dy;
      expect(appBar, embedded ? findsNothing : findsOneWidget);

      await tester.dragFrom(
        tester.getRect(list).bottomCenter - const Offset(0, 40),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(header).dy, lessThan(headerTop));
      if (!embedded) expect(tester.getTopLeft(appBar).dy, appBarTop);

      await tester.tap(find.text(l10n.exhibitionListCollaboratingTab));
      await tester.pumpAndSettle();
      expect(find.text(l10n.exhibitionListEmptyCollaboratingTitle),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    }, skip: !AppConfig.isFeatureEnabled('exhibitions'));
  }

  testWidgets('Artist Studio opens Exhibitions and returns to the gallery',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true),
      ),
    );

    final studio = find.byType(ArtistStudio);
    final l10n = AppLocalizations.of(tester.element(studio))!;
    await tester.tap(find.text(l10n.artistStudioTabExhibitions));
    await tester.pumpAndSettle();
    expect(find.text(l10n.exhibitionListEmptyMineTitle), findsOneWidget);

    await tester.tap(find.text(l10n.artistStudioTabGallery));
    await tester.pumpAndSettle();
    expect(find.byType(ExhibitionListScreen), findsNothing);
    expect(tester.takeException(), isNull);
  }, skip: !AppConfig.isFeatureEnabled('exhibitions'));

  testWidgets(
      'standalone Exhibitions switches between hosted and collaborating lists',
      (tester) async {
    _configureBackendApi();
    await tester.pumpWidget(
      ChangeNotifierProvider<ExhibitionsProvider>(
        create: (_) => ExhibitionsProvider(),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ExhibitionListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final shows = find.byType(ExhibitionListScreen);
    final l10n = AppLocalizations.of(tester.element(shows))!;
    expect(find.text(l10n.exhibitionListEmptyMineTitle), findsOneWidget);

    await tester.tap(find.text(l10n.exhibitionListCollaboratingTab));
    await tester.pumpAndSettle();
    expect(
        find.text(l10n.exhibitionListEmptyCollaboratingTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, skip: !AppConfig.isFeatureEnabled('exhibitions'));
}
