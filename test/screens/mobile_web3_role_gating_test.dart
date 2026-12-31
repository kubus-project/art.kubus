import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/island_harness.dart';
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
        final records = populatedPortfolio && path == '/api/artworks'
            ? <Object?>[
                <String, Object?>{
                  'id': 'studio-river-notes',
                  'title': 'River notes',
                  'artist': 'Ana',
                  'description': 'Description',
                  'latitude': 46.05,
                  'longitude': 14.5,
                  'createdAt': '2026-03-17T10:00:00.000Z',
                  'isPublic': true,
                  'isActive': true,
                  'category': 'mural',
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

Future<void> _pumpArtistStudio(
  WidgetTester tester, {
  required UserProfile user,
  required AccountVerificationProvider verification,
  bool promotionOpen = true,
  bool ownPromotionRequest = false,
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
        ChangeNotifierProvider<WalletProvider>(
          create: (_) => WalletProvider(deferInit: true),
        ),
        ChangeNotifierProvider<PromotionProvider>(
          create: (_) => _FakePromotions(
            open: promotionOpen,
            ownRequest: ownPromotionRequest,
          ),
        ),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
          value: verification,
        ),
        ChangeNotifierProvider<PortfolioProvider>(
          create: (_) => PortfolioProvider(),
        ),
        ChangeNotifierProvider<ArtworkDraftsProvider>(
          create: (_) => ArtworkDraftsProvider(),
        ),
        ChangeNotifierProvider<Web3Provider>(create: (_) => Web3Provider()),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<ExhibitionsProvider>(
          create: (_) => ExhibitionsProvider(),
        ),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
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

Finder _pageTitle(String title) => find.byWidgetPredicate(
      (widget) => widget is KubusSquareTitle && widget.title == title,
    );

class _FakePromotions extends PromotionProvider {
  _FakePromotions({required this.open, required this.ownRequest});

  final bool open;
  final bool ownRequest;

  @override
  bool get isOpen => open;

  @override
  bool get requestsLoaded => true;

  @override
  List<PromotionRequest> get myRequests => [
        if (ownRequest)
          PromotionRequest.fromJson(const <String, dynamic>{
            'id': 'request-1',
            'targetEntityId': 'profile-1',
            'entityType': 'profile',
            'reviewStatus': 'pending_review',
            'paymentStatus': 'pending',
          }),
      ];

  @override
  Future<void> loadConfig({bool force = false}) async {}

  @override
  Future<void> loadMyRequests({bool force = false}) async {}
}

void _expectStudioPromotionAction(WidgetTester tester, String label) {
  expect(find.text(label), findsOneWidget);
  expect(find.bySemanticsLabel(label), findsOneWidget);
}

void main() {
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
    final tabs = tester.getRect(
      find.byKey(const ValueKey<String>('studio-tab-0')),
    );
    final identity = tester.getRect(find.byType(AvatarWidget).first);
    expect(identity.bottom, lessThanOrEqualTo(tabs.top));
    expect(
      find.byKey(const ValueKey<String>(
        'artwork-wall-drawing:studio-river-notes:dark',
      )),
      findsOneWidget,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtistStudio)))!;
    expect(find.text(l10n.markerWorkMural), findsOneWidget);
    // The filter speaks of all drafts, the card of its own one.
    expect(find.text(l10n.artistGalleryFilterDraft), findsOneWidget);
    expect(find.text(l10n.commonDraft), findsOneWidget);
    final ownerMenu = find.byTooltip(
      l10n.artistPortfolioCardActionsLabel('River notes'),
    );
    expect(ownerMenu, findsOneWidget);
    expect(tester.getSize(ownerMenu).width, greaterThanOrEqualTo(44));
    final draftMenu = find.byTooltip(
      l10n.artistPortfolioCardActionsLabel('Breath'),
    );
    expect(draftMenu, findsOneWidget);
    expect(tester.getSize(draftMenu).width, greaterThanOrEqualTo(44));
    expect(
      find.byKey(const ValueKey<String>(
        'artwork-wall-drawing:studio-breath:dark',
      )),
      findsOneWidget,
    );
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
    expect(find.text(l10n.artistStudioNewWorkLabel), findsNWidgets(2));
    await expectLater(
      find.byKey(_studioEvidenceKey),
      matchesGoldenFile(_studioGolden('artist-studio-desktop-dark-sl')),
    );
    final newWork = find.byKey(const ValueKey('studio-new-work-tile'));
    await tester.ensureVisible(newWork);
    await tester.tap(newWork);
    await tester.pumpAndSettle();
    expect(find.byType(ArtworkCreatorScreen), findsOneWidget);
    expect(find.text(l10n.artistStudioCreatePrompt), findsNothing);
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
      find.text(l10n.artistStudioPromoteAction),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(l10n.artistStudioPromoteAction),
      findsOneWidget,
    );
  });

  testWidgets('New work opens the maker and Back returns to the Studio',
      (tester) async {
    await _pumpArtistStudio(
      tester,
      size: const Size(390, 844),
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true),
      ),
    );
    final cube = find.byKey(const ValueKey('cube:studio-new-work'));
    await tester.ensureVisible(cube);
    await tester.pump();
    await tester.tap(cube);
    await tester.pumpAndSettle();
    expect(find.byType(ArtworkCreator), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ArtworkCreator), findsNothing);
    expect(find.byType(ArtistStudio), findsOneWidget);
  });

  testWidgets('closed promotion is not offered, own requests stay readable',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final requests = find.byKey(const ValueKey('studio-promotion-requests'));
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true),
      ),
      promotionOpen: false,
    );
    expect(find.text(l10n.artistStudioPromoteAction), findsNothing);
    expect(requests, findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: await readyVerificationProvider(
        verificationState(artist: true),
      ),
      promotionOpen: false,
      ownPromotionRequest: true,
    );
    expect(find.text(l10n.artistStudioPromoteAction), findsNothing);
    await tester.ensureVisible(requests);
    await tester.pump();
    await tester.tap(requests);
    await tester.pumpAndSettle();
    expect(find.text(l10n.promotionStatusPendingReview), findsOneWidget);
    expect(find.byKey(const Key('promotionBuilderSubmitButton')), findsNothing);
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
    expect(_pageTitle(l10n.artistStudioPageTitle), findsOneWidget);
    expect(find.text(l10n.artistStudioTabGallery), findsOneWidget);
    expect(find.text(l10n.artistStudioNewWorkLabel), findsNWidgets(2));
    final allFilter = find.byKey(const ValueKey('studio-filter-all'));
    expect(tester.getSize(allFilter).height, 44);
    expect(tester.widget<KubusPressable>(allFilter).selected, isTrue);
    final draftFilter = find.byKey(const ValueKey('studio-filter-draft'));
    await tester.tap(draftFilter);
    await tester.pumpAndSettle();
    expect(tester.widget<KubusPressable>(draftFilter).selected, isTrue);

    if (Platform.environment['KUBUS_TEST_EVIDENCE_DIR'] != null) {
      await expectLater(
        find.byKey(_studioEvidenceKey),
        matchesGoldenFile('goldens/artist-studio-phone-light-en.png'),
      );
    }
  });

  testWidgets(
      'an artist whose standing is not known is not told to apply as one',
      (tester) async {
    var again = 0;
    final standing = AccountVerificationProvider(
      fetch: () async => verificationState(artist: true),
    );
    addTearDown(standing.dispose);
    standing.bindAccount(
        accountId: null, isSignedIn: false, readAccountAgain: () => again++);
    await _pumpArtistStudio(
      tester,
      user: _buildUser(isArtist: true, persona: 'creator'),
      verification: standing,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtistStudio)))!;
    void saysNoNo() {
      expect(find.text(l10n.artistStudioLockedTitle), findsNothing);
      expect(find.text(l10n.verificationArtistCtaApply), findsNothing);
      expect(find.text(l10n.artistStudioTabGallery), findsNothing);
    }

    saysNoNo();
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    await tester.tap(find.text(l10n.commonRetry));
    expect(again, 1);

    standing.bindAccount(accountId: null, isSignedIn: false, isArriving: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    saysNoNo();
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(find.bySemanticsLabel(l10n.commonLoading), findsOneWidget);

    // The control: a guest is offered the application.
    standing.bindAccount(accountId: null, isSignedIn: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(l10n.artistStudioLockedTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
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
    expect(find.text(l10n.artistStudioNewWorkLabel), findsNothing);
    expect(find.text(l10n.commonCollection), findsNothing);
    expect(find.text(l10n.manageMarkersTitle), findsNothing);
    expect(find.text(l10n.artistStudioPromoteAction), findsNothing);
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
    _expectStudioPromotionAction(tester, l10n.artistStudioPromoteAction);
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

    // draft5-sheet-4: the tabs are a stair of cubes under the word.
    expect(find.text(l10n.desktopInstitutionCreateEventTitle), findsNothing);
    expect(find.text(l10n.hubCubeEvents), findsOneWidget);
    if (AppConfig.isFeatureEnabled('exhibitions')) {
      expect(find.text(l10n.institutionHubTabExhibitions), findsOneWidget);
    } else {
      expect(find.text(l10n.institutionHubTabExhibitions), findsNothing);
    }
    expect(find.text(l10n.hubCubeNew), findsOneWidget);
    expect(find.text(l10n.hubCubeReach), findsOneWidget);
  });

  for (final embedded in [false, true]) {
    // draft5-sheet-4: Exhibitions is its own page, opened from its cube.
    testWidgets(
        'institution Exhibitions open from the hub and switch their tabs '
        '(embedded: $embedded)', (tester) async {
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
      expect(find.byType(ExhibitionListScreen), findsNothing);

      await tester.tap(find.text(l10n.institutionHubTabExhibitions));
      await tester.pumpAndSettle();
      expect(find.byType(ExhibitionListScreen), findsOneWidget);

      await tester.tap(find.text(l10n.exhibitionListCollaboratingTab));
      await tester.pumpAndSettle();
      expect(find.text(l10n.exhibitionListEmptyCollaboratingTitle),
          findsOneWidget);

      await tester.tap(find.byTooltip(l10n.commonBack));
      await tester.pumpAndSettle();
      expect(find.byType(ExhibitionListScreen), findsNothing);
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
    await tester.tap(find.byKey(const ValueKey('studio-tab-1')));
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
    await pumpWithIsland(
      tester,
      ChangeNotifierProvider<ExhibitionsProvider>(
        create: (_) => ExhibitionsProvider(),
        child: const ExhibitionListScreen(),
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
