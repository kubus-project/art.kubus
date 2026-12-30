import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/event_bus.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
const _oldAvatar = 'https://images.example.test/old.png';
const _savedAvatar = 'https://images.example.test/saved.png';
const _oldCover = 'https://images.example.test/old-cover.png';
const _savedCover = 'https://images.example.test/saved-cover.png';

User _user({required String? avatar, String? cover = _oldCover}) => User(
      id: _wallet,
      name: 'Ana Artist',
      username: 'ana',
      bio: '',
      profileImageUrl: avatar,
      coverImageUrl: cover,
      followersCount: 4,
      followingCount: 2,
      postsCount: 1,
      isFollowing: false,
      isVerified: false,
      isArtist: true,
      joinedDate: 'Joined recently',
    );

Widget _app() => const MaterialApp(
      home: Scaffold(
        body: Center(
          child: AvatarWidget(
            wallet: _wallet,
            radius: 24,
            enableProfileNavigation: false,
            fetchMissingAvatar: false,
          ),
        ),
      ),
    );

String? _networkUrl(WidgetTester tester) {
  final image = tester.widget<Image>(find.byType(Image));
  final provider = image.image;
  return provider is NetworkImage ? provider.url : null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() async {
    api = BackendApiService();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.clearCache();
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  tearDown(() async {
    api.setHttpClient(http.Client());
    api.setAuthTokenForTesting(null);
    BackendApiService.disableHttpFailureDiagnosticsForTesting = false;
    await UserService.clearCache();
  });

  testWidgets('mounted avatar applies a saved profile avatar immediately', (
    tester,
  ) async {
    UserService.setUsersInCacheAuthoritative([_user(avatar: _oldAvatar)]);
    await tester.pumpWidget(_app());
    await tester.pump();
    expect(_networkUrl(tester), _oldAvatar);

    final updated = _user(avatar: _savedAvatar, cover: _savedCover);
    UserService.setUsersInCacheAuthoritative([updated]);
    EventBus().emitProfileUpdated(updated);
    await tester.idle();
    await tester.pump();

    expect(_networkUrl(tester), _savedAvatar);
    expect(UserService.getCachedUser(_wallet)?.coverImageUrl, _savedCover);
  });

  testWidgets('a missing picture renders a local portrait without a fetch', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    expect(find.byType(Image), findsNothing);
    expect(find.byKey(const ValueKey('default-portrait')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AvatarWidget), matching: find.byType(Text)),
        findsNothing);
  });

  testWidgets(
      'a proxy can carry an upload, a generated response uses local art',
      (tester) async {
    const url = '/api/avatar/example-profile';
    for (final generated in [false, true]) {
      final owner = UserProfile.fromJson({
        'avatar': url,
        if (generated) 'avatarSource': 'generated',
        'userId': 'example-account',
        'id': 'example-profile',
        'isInstitution': true,
      });
      await tester.pumpWidget(MaterialApp(
          home: Center(
              child: AvatarWidget(
        wallet: '',
        subjectId: owner.accountId,
        isInstitution: owner.isInstitution,
        avatarUrl: owner.avatar,
        enableProfileNavigation: false,
        fetchMissingAvatar: false,
      ))));
      if (generated) {
        expect(find.byType(Image), findsNothing);
        final tile =
            tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
        expect(tile.subjectId, 'example-account');
        expect(tile.isInstitution, isTrue);
      } else {
        expect(_networkUrl(tester), endsWith(url));
      }
    }
  });

  test('only first-party system identicons are legacy defaults', () {
    const generated = '/uploads/avatars/system/identicon_0123456789abcdef.png';
    expect(UserService.isPlaceholderAvatarUrl(generated), isTrue);
    expect(
        UserService.isPlaceholderAvatarUrl(
            '/uploads/avatars/generated/00000000-0000-0000-0000-000000000001_google-login_0123456789abcdef.svg'),
        isTrue);
    expect(UserService.isPlaceholderAvatarUrl('https://example.test$generated'),
        isFalse);
    expect(UserService.isPlaceholderAvatarUrl('/api/avatar/example-account'),
        isFalse);
    expect(
        UserService.isPlaceholderAvatarUrl(
            '/uploads/profiles/avatars/identicon_0123456789abcdef.png'),
        isFalse);
  });

  testWidgets('a row reused for a different identity drops the previous upload',
      (tester) async {
    UserService.setUsersInCacheAuthoritative([_user(avatar: _savedAvatar)]);
    await tester.pumpWidget(_app());
    expect(_networkUrl(tester), _savedAvatar);
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: Center(
      child: AvatarWidget(
        wallet: 'second-account',
        displayName: 'An artist named Museum',
        fetchMissingAvatar: false,
        enableProfileNavigation: false,
      ),
    ))));
    expect(find.byType(Image), findsNothing);
    final tile = tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
    expect(tile.subjectId, 'second-account');
    expect(tile.isInstitution, isFalse);
  });

  testWidgets('an older profile fetch cannot overwrite a saved avatar', (
    tester,
  ) async {
    final response = Completer<http.Response>();
    api.setHttpClient(
      MockClient((request) {
        if (request.url.path == '/api/profiles/$_wallet') {
          return response.future;
        }
        return Future<http.Response>.value(http.Response('Not found', 404));
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: AvatarWidget(
              wallet: _wallet,
              radius: 24,
              enableProfileNavigation: false,
              fetchMissingAvatar: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final updated = _user(avatar: _savedAvatar, cover: _savedCover);
    UserService.setUsersInCacheAuthoritative([updated]);
    EventBus().emitProfileUpdated(updated);
    await tester.pump();
    expect(_networkUrl(tester), _savedAvatar);

    await tester.runAsync(() async {
      response.complete(
        http.Response(
          jsonEncode(<String, Object?>{
            'id': _wallet,
            'walletAddress': _wallet,
            'username': 'ana',
            'displayName': 'Ana Artist',
            'avatar': _oldAvatar,
            'coverImage': _oldCover,
            'isFollowing': true,
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    expect(UserService.getCachedUser(_wallet)?.profileImageUrl, _savedAvatar);
    expect(UserService.getCachedUser(_wallet)?.coverImageUrl, _savedCover);
    expect(_networkUrl(tester), _savedAvatar);
  });

  testWidgets('a stale payload avatar loses to the saved cached avatar', (
    tester,
  ) async {
    UserService.setUsersInCacheAuthoritative([_user(avatar: _savedAvatar)]);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: AvatarWidget(
              wallet: _wallet,
              avatarUrl: _oldAvatar,
              radius: 24,
              enableProfileNavigation: false,
              fetchMissingAvatar: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(_networkUrl(tester), _savedAvatar);
  });

  testWidgets('saving an unchanged avatar URL re-renders with a cache bust', (
    tester,
  ) async {
    UserService.setUsersInCacheAuthoritative([_user(avatar: _oldAvatar)]);
    await tester.pumpWidget(_app());
    await tester.pump();
    expect(_networkUrl(tester), _oldAvatar);

    final saved = _user(avatar: _oldAvatar);
    UserService.setUsersInCacheAuthoritative([saved]);
    UserService.markProfileMediaChanged([_wallet]);
    EventBus().emitProfileUpdated(saved);
    await tester.idle();
    await tester.pump();

    final url = _networkUrl(tester);
    expect(url, isNotNull);
    expect(url, startsWith(_oldAvatar));
    expect(url, contains('v='));
  });

  testWidgets(
      'an expired cached avatar renders now and starts a background refresh', (
    tester,
  ) async {
    UserService.setUsersInCacheAuthoritative([_user(avatar: _oldAvatar)]);
    UserService.ageCacheEntryForTesting(_wallet, const Duration(hours: 7));
    final answer = Completer<void>();
    api.setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/profiles/$_wallet') {
          await answer.future;
          return http.Response(
            jsonEncode(<String, Object?>{
              'id': _wallet,
              'walletAddress': _wallet,
              'username': 'ana',
              'displayName': 'Ana Artist',
              'avatar': _savedAvatar,
              'coverImage': _savedCover,
              'isFollowing': false,
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json',
            },
          );
        }
        return Future<http.Response>.value(http.Response('Not found', 404));
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: AvatarWidget(
              wallet: _wallet,
              radius: 24,
              enableProfileNavigation: false,
              fetchMissingAvatar: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(_networkUrl(tester), _oldAvatar);

    // The expired entry is dropped synchronously when the background refresh
    // starts, so the cache no longer serves the stale avatar. Rendering was not
    // blocked by the refresh, and the widget keeps the avatar it already showed.
    expect(UserService.getCachedUser(_wallet), isNull);
    expect(_networkUrl(tester), _oldAvatar);

    // Let the background request settle so no retry timer outlives the test.
    answer.complete();
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
