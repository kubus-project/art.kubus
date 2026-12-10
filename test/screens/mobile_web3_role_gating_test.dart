import 'dart:convert';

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
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/verification_fixtures.dart';
import '../support/account_session_fixture.dart';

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

void _configureBackendApi() {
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
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'Artist Studio_onboarding_completed': true,
  });
  _configureBackendApi();
  await tester.binding.setSurfaceSize(const Size(900, 2000));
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
        ChangeNotifierProvider<ExhibitionsProvider>(
          create: (_) => ExhibitionsProvider(),
        ),
        ChangeNotifierProvider<PortfolioProvider>(
          create: (_) => PortfolioProvider(),
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, theme, _) => MaterialApp(
          theme: theme.lightTheme,
          darkTheme: theme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ArtistStudio(),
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
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();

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

  testWidgets('approved artists see both mobile promotion entry points',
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
    expect(
      find.text(l10n.artistStudioPromoteProfile),
      findsOneWidget,
    );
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
    expect(find.text(l10n.artistStudioPromoteProfile), findsOneWidget);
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
        'institution Shows scroll the dashboard header '
        'and switch Shows tabs (embedded: $embedded)', (tester) async {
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

  testWidgets('Artist Studio opens Shows and returns to the gallery',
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
      'standalone Shows switches between hosted and collaborating lists',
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
