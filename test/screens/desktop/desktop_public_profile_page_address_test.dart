import 'dart:convert';

import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/profile_people_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/profile_fixtures.dart';
import '../../support/profile_screen_harness.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PublicEntryNavigation.instance.resetForTest();
    AccountIdentity.resetForTesting();
  });

  tearDown(() {
    PublicEntryNavigation.instance.resetForTest();
    AccountIdentity.resetForTesting();
  });

  testWidgets('stacked desktop profiles expose their own page address', (
    tester,
  ) async {
    final first = _shareableUser('00000000-0000-4000-8000-000000000001');
    final second = _shareableUser('00000000-0000-4000-8000-000000000002');
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1440, 900),
      user: first,
      shellRoot: const _AddressPage('/en/posts/post-underneath'),
    );

    final navigation = PublicEntryNavigation.instance;
    expect(
      navigation.visiblePageAddress,
      '/en/profiles/00000000-0000-4000-8000-000000000001',
    );

    final shell = DesktopShellScope.of(
      tester.element(find.byType(desktop.UserProfileScreen)),
    )!;
    shell.pushScreen(
      desktop.UserProfileScreen(
        userId: second.id,
        initialCriticalPackage: ProfileFixtures.critical(user: second),
        initialExtendedPackageFuture: Future.value(ProfileFixtures.extended()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    expect(
      navigation.visiblePageAddress,
      '/en/profiles/00000000-0000-4000-8000-000000000002',
    );

    DesktopShellScope.of(
      tester.element(find.byType(desktop.UserProfileScreen)),
    )!
        .popScreen();
    await tester.pump();
    expect(
      navigation.visiblePageAddress,
      '/en/profiles/00000000-0000-4000-8000-000000000001',
    );

    DesktopShellScope.of(
      tester.element(find.byType(desktop.UserProfileScreen)),
    )!
        .popScreen();
    await tester.pump();
    expect(navigation.visiblePageAddress, '/en/posts/post-underneath');

    await tester.pumpWidget(const SizedBox.shrink());
    expect(navigation.visiblePageAddress, isNull);
  });

  testWidgets('profile page addresses follow localized direct links', (
    tester,
  ) async {
    for (final (locale, id, path) in const <(Locale, String, String)>[
      (
        Locale('en'),
        '00000000-0000-4000-8000-000000000003',
        '/en/profiles/00000000-0000-4000-8000-000000000003',
      ),
      (
        Locale('sl'),
        '00000000-0000-4000-8000-000000000004',
        '/sl/profili/00000000-0000-4000-8000-000000000004',
      ),
    ]) {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        size: const Size(1440, 900),
        locale: locale,
        publicEntityView: true,
        user: _shareableUser(id),
      );
      expect(PublicEntryNavigation.instance.visiblePageAddress, path);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(PublicEntryNavigation.instance.visiblePageAddress, isNull);
    }
  });

  testWidgets('a profile without a share target leaves the post address', (
    tester,
  ) async {
    final privateTarget = ProfileFixtures.user(
      id: 'internal-person',
    ).copyWith(walletAddress: '', profileId: '');
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1440, 900),
      user: privateTarget,
      shellRoot: const _AddressPage('/en/posts/post-underneath'),
    );

    expect(
      PublicEntryNavigation.instance.visiblePageAddress,
      '/en/posts/post-underneath',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(PublicEntryNavigation.instance.visiblePageAddress, isNull);
  });

  testWidgets('a local placeholder profile id falls back to its wallet', (
    tester,
  ) async {
    const wallet = 'WalletFallback111111111111111111111111111111';
    final user = ProfileFixtures.user(id: 'internal-person').copyWith(
      walletAddress: wallet,
      profileId: 'profile_AbC12345',
    );
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      size: const Size(1440, 900),
      publicEntityView: true,
      user: user,
    );

    expect(PublicEntryNavigation.instance.visiblePageAddress,
        '/en/profiles/$wallet');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'owner and public profile share actions copy the profile UUID on phone and desktop',
    (tester) async {
      const accountId = '00000000-0000-4000-8000-000000000021';
      const profileId = '00000000-0000-4000-8000-000000000022';
      const wallet = 'So11111111111111111111111111111111111111112';
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add(
            (call.arguments as Map<dynamic, dynamic>)['text'] as String,
          );
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      final profileUser = ProfileFixtures.user(id: profileId).copyWith(
        userId: accountId,
        profileId: profileId,
        walletAddress: wallet,
      );

      for (final (surface, size, owner) in const <(ProfileSurface, Size, bool)>[
        (ProfileSurface.mobileOwner, Size(390, 844), true),
        (ProfileSurface.desktopOwner, Size(1440, 900), true),
        (ProfileSurface.mobilePublic, Size(390, 844), false),
        (ProfileSurface.desktopPublic, Size(1440, 900), false),
      ]) {
        copied.clear();
        final ownerProvider = ProfileProvider();
        await pumpProfileSurface(
          tester,
          surface: surface,
          size: size,
          user: profileUser,
          ownerWalletless: owner,
          injectedProfileProvider: ownerProvider,
        );

        if (owner) {
          ownerProvider.setCurrentUser(
            UserProfile(
              id: profileId,
              userId: accountId,
              walletAddress: wallet,
              username: profileUser.username,
              displayName: profileUser.name,
              bio: profileUser.bio,
              avatar: '',
              createdAt: ProfileFixtures.fetchedAt,
              updatedAt: ProfileFixtures.fetchedAt,
            ),
          );
          await tester.pump();
        }

        final shareAction = find.byTooltip('Share');
        await tester.ensureVisible(shareAction.first);
        await tester.tap(shareAction.first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy link'));
        await tester.pumpAndSettle();

        expect(copied, hasLength(1), reason: '$surface at $size');
        expect(
          Uri.parse(copied.single).path,
          '/en/profiles/$profileId',
          reason: '$surface at $size must prefer the profile UUID over the '
              'account UUID and wallet',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        ownerProvider.dispose();
      }
    },
  );

  testWidgets('a placeholder profile id shares through its wallet fallback', (
    tester,
  ) async {
    const wallet = 'So11111111111111111111111111111111111111112';
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map<dynamic, dynamic>)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final user = ProfileFixtures.user(id: 'internal-person').copyWith(
      profileId: 'profile_AbC12345',
      walletAddress: wallet,
    );

    for (final (surface, size) in const <(ProfileSurface, Size)>[
      (ProfileSurface.mobilePublic, Size(390, 844)),
      (ProfileSurface.desktopPublic, Size(1440, 900)),
    ]) {
      copied.clear();
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: size,
        publicEntityView: true,
        user: user,
      );
      await tester.ensureVisible(find.byTooltip('Share').first);
      await tester.tap(find.byTooltip('Share').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy link'));
      await tester.pumpAndSettle();

      expect(copied, hasLength(1), reason: '$surface at $size');
      expect(Uri.parse(copied.single).path, '/en/profiles/$wallet');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('merged share identity reaches the profile Share action', (
    tester,
  ) async {
    const accountId = '00000000-0000-4000-8000-000000000031';
    const profileId = '00000000-0000-4000-8000-000000000032';
    const wallet = 'So11111111111111111111111111111111111111112';
    SharedPreferences.setMockInitialValues(<String, Object>{});
    UserService.clearMemoryCacheForTesting();
    addTearDown(UserService.clearMemoryCacheForTesting);
    await UserService.initialize();
    final api = BackendApiService()
      ..resetCredentialStoreForTesting(
        store: AuthCredentialStore(web: true),
      )
      ..setAuthTokenForTesting(null);
    addTearDown(() => api.resetCredentialStoreForTesting());
    ProfilePackageService.clearMemoryCacheForTesting();
    var responseProfile = <String, dynamic>{
      'walletAddress': wallet,
      'username': 'citymuseum',
      'displayName': 'City Museum',
    };
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/profiles/$wallet') {
        return http.Response(
          jsonEncode({'success': true, 'data': responseProfile}),
          200,
        );
      }
      if (request.url.path.startsWith('/api/stats/user/')) {
        return http.Response(
          '{"success":true,"data":{"counters":{}}}',
          200,
        );
      }
      if (request.url.path.contains('achievement')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'definitions': [],
            'progress': [],
            'unlocked': [],
          }),
          200,
        );
      }
      return http.Response('{"success":true,"data":[]}', 200);
    }));
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    final epoch = api.authSessionEpoch;
    UserService.setUsersInCacheAuthoritative([
      User(
        id: wallet,
        userId: accountId,
        profileId: profileId,
        allowsMessages: false,
        allowsMessagesSpecified: true,
        walletAddress: wallet,
        name: 'City Museum',
        username: 'citymuseum',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      ),
    ], sessionEpoch: epoch);

    Future<User> loadCriticalUser() async {
      final outcome =
          await ProfilePackageService.loadPublicProfileCriticalOutcome(
        wallet,
        forceRefresh: true,
        includeFollowState: false,
      );
      return outcome.valueOrNull!.user;
    }

    final copied = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(
          (call.arguments as Map<dynamic, dynamic>)['text'] as String,
        );
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    for (final allowsMessages in <bool?>[null, false, true]) {
      responseProfile = {
        'walletAddress': wallet,
        'username': 'citymuseum',
        'displayName': 'City Museum',
        if (allowsMessages != null)
          'preferences': {'allowMessages': allowsMessages},
      };
      final returned = await UserService.getUserById(
        wallet,
        forceRefresh: true,
        includeAchievements: false,
        includeFollowState: false,
      );
      final packageUser = await loadCriticalUser();
      final cached = UserService.getCachedUser(wallet)!;
      for (final user in [returned!, packageUser, cached]) {
        expect(user.profileId, profileId);
        expect(user.userId, accountId);
        expect(user.walletAddress, wallet);
        expect(user.allowsMessages, allowsMessages ?? false);
      }

      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        size: const Size(1440, 900),
        user: packageUser,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Message'),
          allowsMessages == true ? findsOneWidget : findsNothing);
      if (allowsMessages == true) {
        await tester.ensureVisible(find.byTooltip('Share').first);
        await tester.tap(find.byTooltip('Share').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy link'));
        await tester.pumpAndSettle();
        expect(copied, hasLength(1));
        expect(Uri.parse(copied.single).path, '/en/profiles/$profileId');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'Message stays off until a batch explicitly enables it',
    (tester) async {
      const accountId = '00000000-0000-4000-8000-000000000041';
      const profileId = '00000000-0000-4000-8000-000000000042';
      const wallet = 'So22222222222222222222222222222222222222223';
      SharedPreferences.setMockInitialValues(<String, Object>{});
      UserService.clearMemoryCacheForTesting();
      await UserService.initialize();
      final api = BackendApiService()
        ..resetCredentialStoreForTesting(
          store: AuthCredentialStore(web: true),
        )
        ..setAuthTokenForTesting(null);
      var responseProfile = <String, dynamic>{
        'profileId': profileId,
        'userId': accountId,
        'walletAddress': wallet,
        'username': 'citymuseum',
      };
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/profiles/batch') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [responseProfile]
            }),
            200,
          );
        }
        if (request.url.path.contains('following')) {
          return http.Response('{"success":true,"data":[]}', 200);
        }
        return http.Response('{"success":true,"data":{}}', 200);
      }));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      addTearDown(() => api.resetCredentialStoreForTesting());
      addTearDown(UserService.clearMemoryCacheForTesting);
      UserService.setUsersInCacheAuthoritative([
        User(
          id: wallet,
          userId: accountId,
          profileId: profileId,
          walletAddress: wallet,
          allowsMessages: false,
          allowsMessagesSpecified: true,
          name: 'City Museum',
          username: 'citymuseum',
          bio: '',
          followersCount: 0,
          followingCount: 0,
          postsCount: 0,
          isFollowing: false,
          isVerified: false,
          joinedDate: 'Joined recently',
        ),
      ], sessionEpoch: api.authSessionEpoch);

      Future<void> refreshAndCheck(bool showMessage) async {
        final refreshed = (await UserService.getUsersByWallets(
          [wallet],
          forceRefresh: true,
        ))
            .single;
        final usernameHit = await UserService.getUserByUsername(
          'citymuseum',
          includeAchievements: false,
        );
        expect(usernameHit?.allowsMessages, showMessage);
        expect(usernameHit?.supportsMessaging, showMessage);
        expect(refreshed.allowsMessages, showMessage);
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.desktopPublic,
          size: const Size(1440, 900),
          user: usernameHit,
        );
        expect(
          find.text('Message'),
          showMessage ? findsOneWidget : findsNothing,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      }

      await refreshAndCheck(false);
      responseProfile = {
        ...responseProfile,
        'preferences': {'allowMessages': false},
      };
      await refreshAndCheck(false);
      responseProfile = {
        ...responseProfile,
        'preferences': {'allowMessages': true},
      };
      await refreshAndCheck(true);
    },
  );

  testWidgets('profiles without a share target hide Share on phone and desktop',
      (
    tester,
  ) async {
    final user = ProfileFixtures.user(id: 'internal-person').copyWith(
      profileId: '',
      walletAddress: '',
    );
    for (final (surface, size) in const <(ProfileSurface, Size)>[
      (ProfileSurface.mobilePublic, Size(390, 844)),
      (ProfileSurface.desktopPublic, Size(1440, 900)),
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: size,
        publicEntityView: true,
        user: user,
      );
      expect(find.byTooltip('Share'), findsNothing,
          reason: '$surface at $size');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('followers and following stand above the pushed profile', (
    tester,
  ) async {
    const profileId = '00000000-0000-4000-8000-000000000005';
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1440, 900),
      user: _shareableUser(profileId),
    );
    final navigation = PublicEntryNavigation.instance;
    expect(navigation.visiblePageAddress, '/en/profiles/$profileId');

    for (final label in const <String>['Followers', 'Following']) {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ProfilePeopleScreen), findsOneWidget);
      expect(
        find.byType(desktop.UserProfileScreen, skipOffstage: false),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('page_back')));
      await tester.pump();
      expect(find.byType(ProfilePeopleScreen), findsNothing);
      expect(find.byType(ProfilePageBody), findsOneWidget);
      expect(navigation.visiblePageAddress, '/en/profiles/$profileId');
    }

    await tester.pumpWidget(const SizedBox.shrink());
    expect(navigation.visiblePageAddress, isNull);
  });

  testWidgets(
    'a viewer account switch keeps only the visible profile address',
    (tester) async {
      const profileId = '00000000-0000-4000-8000-000000000006';
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublicInShellStack,
        size: const Size(1440, 900),
        user: _shareableUser(profileId),
      );
      final navigation = PublicEntryNavigation.instance;
      AccountIdentity.setAccountKey('viewer-after-switch');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(navigation.visiblePageAddress, '/en/profiles/$profileId');

      await tester.pumpWidget(const SizedBox.shrink());
      expect(navigation.visiblePageAddress, isNull);
      // The reads that the switch started run out their own time limits.
      await tester.pump(const Duration(seconds: 30));
    },
  );
}

User _shareableUser(String id) => ProfileFixtures.user(id: id)
    .copyWith(walletAddress: 'visible-wallet-for-$id', profileId: id);

class _AddressPage extends StatefulWidget {
  const _AddressPage(this.pageAddress);

  final String pageAddress;

  @override
  State<_AddressPage> createState() => _AddressPageState();
}

class _AddressPageState extends State<_AddressPage> {
  Object? _claim;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _claim ??= PublicEntryNavigation.instance.claimPageAddress(
      context,
      address: () => widget.pageAddress,
      restore: (_) => false,
    );
  }

  @override
  void dispose() {
    PublicEntryNavigation.instance.releasePageAddress(_claim);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Text('Post beneath profile');
}
