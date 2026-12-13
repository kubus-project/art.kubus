import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_entries.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import '../../support/account_session_fixture.dart';

/// Serves one authenticated account at a time. The email session has no wallet.
class _EmailSessionApi implements ProfileBackendApi {
  Map<String, dynamic>? account;

  @override
  String get baseUrl => 'https://api.kubus.site';

  @override
  Future<Map<String, dynamic>> getMyProfile() async {
    final current = account;
    if (current == null) {
      return <String, dynamic>{'success': false, 'status': 401};
    }
    return Map<String, dynamic>.from(current);
  }

  @override
  Future<Map<String, dynamic>> registerWallet({
    required String walletAddress,
    String? username,
  }) async =>
      <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) async =>
      <String, dynamic>{'success': false, 'status': 404};

  @override
  Future<Map<String, dynamic>> saveProfile(
          Map<String, dynamic> profileData) async =>
      Map<String, dynamic>.from(profileData);

  @override
  Future<Map<String, dynamic>> updateProfile(
    String walletAddress,
    Map<String, dynamic> updates,
  ) async =>
      <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> uploadAvatarToProfile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
  }) async =>
      <String, dynamic>{};

  @override
  Future<bool> verifyImageUrl(String url) async => true;

  @override
  Future<void> followUser(String walletAddress) async {}

  @override
  Future<void> unfollowUser(String walletAddress) async {}

  @override
  Future<bool> isFollowing(String walletAddress) async => false;
}

Map<String, dynamic> _aliceAccount() => <String, dynamic>{
      'id': 'user-a',
      'userId': 'user-a',
      'walletAddress': '',
      'username': 'alice',
      'displayName': 'Alice',
      'bio': '',
      'avatar': '',
      'createdAt': '2026-03-31T00:00:00.000Z',
      'updatedAt': '2026-03-31T00:00:00.000Z',
    };

/// Serves a wallet account's public profile by its wallet address, which is how
/// the cold-start load reads a stored wallet with no account session.
class _WalletProfileApi extends _EmailSessionApi {
  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) async =>
      <String, dynamic>{
        'id': 'user-artist',
        'userId': 'user-artist',
        'walletAddress': walletAddress,
        'username': 'qa088_artist',
        'displayName': 'QA Artist',
        'bio': '',
        'avatar': '',
        'createdAt': '2026-03-31T00:00:00.000Z',
        'updatedAt': '2026-03-31T00:00:00.000Z',
      };
}

void main() {
  tearDown(AccountSessionFixture.end);

  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpIsland(WidgetTester tester, ProfileProvider profile) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => CollabProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.centerLeft,
              child: Builder(
                builder: (context) => KubusIslandPanel(
                  entries: watchKubusIslandEntries(
                    context,
                    selected: const {KubusPlace.home},
                    desktop: true,
                  ),
                  upright: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  void expectAlice(WidgetTester tester) {
    final row = find.byKey(const Key('island_open_profile'));
    expect(find.text('@alice'), findsOneWidget);
    expect(find.textContaining('Alice'), findsNothing);
    expect(tester.getSemantics(row).label, 'Profile, Alice @alice');
  }

  testWidgets(
      'an email session without a wallet shows the account, not Sign in',
      (tester) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    AccountSessionFixture.start(accountId: 'user-a');
    final api = _EmailSessionApi()..account = _aliceAccount();
    final profile = ProfileProvider(apiService: api);
    // The load awaits real I/O (SharedPreferences), so it runs outside fake
    // async; inside it the test would hang until the timeout.
    await tester.runAsync(() => profile.loadAuthenticatedProfile());

    await pumpIsland(tester, profile);

    expectAlice(tester);
    expect(find.text('Sign in'), findsNothing);
  });

  testWidgets('a guest sees Sign in', (tester) async {
    final profile = ProfileProvider(apiService: _EmailSessionApi());

    await pumpIsland(tester, profile);

    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('signing out brings Sign in back and drops the account',
      (tester) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    AccountSessionFixture.start(accountId: 'user-a');
    final api = _EmailSessionApi()..account = _aliceAccount();
    final profile = ProfileProvider(apiService: api);
    await tester.runAsync(() => profile.loadAuthenticatedProfile());
    await pumpIsland(tester, profile);
    expectAlice(tester);

    profile.signOut();
    await tester.pump();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.textContaining('Alice'), findsNothing);
    expect(find.textContaining('@alice'), findsNothing);
    expect(
        tester.getSemantics(find.byKey(const Key('island_open_profile'))).label,
        'Sign in');
  });

  testWidgets(
      'a forced sign-out on reload shows Sign in without the previous account handle',
      (tester) async {
    // The stored wallet outlives a forced sign-out, so the cold-start load holds
    // that wallet's account profile while no session is left behind it.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': 'WalletArtist111',
    });
    final profile = ProfileProvider(apiService: _WalletProfileApi());
    await tester.runAsync(() => profile.loadProfile('WalletArtist111'));
    expect(profile.isSignedIn, isFalse);
    // Held, but nobody is signed in: the account accessor reads nothing.
    expect(profile.heldProfile?.username, 'qa088_artist');
    expect(profile.currentUser, isNull);

    await pumpIsland(tester, profile);

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.textContaining('@qa088_artist'), findsNothing);
  });
}
