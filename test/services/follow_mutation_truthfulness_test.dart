import 'dart:convert';

import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import 'package:art_kubus/services/user_action_service.dart';

const _actor = 'WalletTest111111111111111111111111111111';
const _target = 'WalletTarget11111111111111111111111111111';

/// The verified synthetic owner of [_actor]: an offline action is only signed
/// for a session that names its account and wallet.
final _verifiedSession =
    AccountSessionFixture.jwt(accountId: 'follow-actor', wallet: _actor);

class _FakeWalletService extends SolanaWalletService {
  @override
  bool get hasActiveKeyPair => true;

  @override
  String? get activePublicKey => _actor;

  @override
  Future<String> signMessageBase64(String messageBase64) async =>
      base64Encode(utf8.encode('sig:$messageBase64'));
}

User _targetProfile({bool isFollowing = false}) => User(
      id: _target,
      name: 'Target',
      username: 'target',
      bio: '',
      followersCount: 17,
      followingCount: 5,
      postsCount: 1,
      isFollowing: isFollowing,
      isVerified: false,
      joinedDate: 'Joined recently',
    );

String _followingPreferenceKey() => 'following_users_$_actor';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;
  late PublicActionOutboxService outbox;

  setUp(() async {
    api = BackendApiService();
    outbox = PublicActionOutboxService();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': _actor,
    });
    await PublicFallbackService().resetForTesting();
    await outbox.resetForTesting();
    outbox.bindSigner(
      walletService: _FakeWalletService(),
      walletAddressResolver: () => _actor,
    );
    await outbox.initialize();
    api.setPreferredWalletAddress(null);
    api.refreshAuthSessionForTesting(_verifiedSession);
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
    UserService.setUsersInCacheAuthoritative([_targetProfile()]);
  });

  tearDown(() async {
    api.setHttpClient(http.Client());
    api.setPreferredWalletAddress(null);
    api.setAuthTokenForTesting(null);
    BackendApiService.disableHttpFailureDiagnosticsForTesting = false;
    await outbox.resetForTesting();
    await PublicFallbackService().resetForTesting();
    await UserService.clearCache();
  });

  test(
    'queued transient follow does not mutate confirmed state or counters',
    () async {
      api.setHttpClient(
        MockClient(
          (_) async => http.Response(
            jsonEncode(<String, Object?>{
              'success': false,
              'isFollowing': true,
              'followersCount': 99,
            }),
            503,
          ),
        ),
      );

      final result = await UserService.setFollowState(
        _target,
        shouldFollow: true,
      );

      expect(result.pending, isTrue);
      expect(result.requestedIsFollowing, isTrue);
      expect(result.isFollowing, isFalse);
      expect(UserService.getCachedUser(_target)?.isFollowing, isFalse);
      expect(UserService.getCachedUser(_target)?.followersCount, 17);
      expect(outbox.queuedActionCount, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_followingPreferenceKey()), isNull);
    },
  );

  test(
    'profile caller keeps a queued follow pending when status is still old',
    () async {
      var statusReads = 0;
      api.refreshAuthSessionForTesting(_verifiedSession);
      api.setHttpClient(
        MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/community/follow/$_target') {
            return http.Response(
              jsonEncode(<String, Object?>{'success': false}),
              503,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/community/follow/$_target/status') {
            statusReads += 1;
            return http.Response(
              jsonEncode(<String, Object?>{
                'success': true,
                'isFollowing': false,
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );
      final target = _targetProfile();
      final controller = ProfilePackageController(
        walletAddress: _target,
        initialPackage: ProfilePackage(user: target, isComplete: true),
      );
      addTearDown(controller.dispose);

      final result = await controller.toggleFollow();

      expect(result?.pending, isTrue);
      expect(result?.requestedIsFollowing, isTrue);
      expect(result?.isFollowing, isFalse);
      expect(controller.user?.isFollowing, isFalse);
      expect(outbox.queuedActionCount, 1);
      expect(statusReads, 0,
          reason: 'the queued write has no terminal status yet');
    },
  );

  test(
    'institution account caller keeps a queued follow pending when status is old',
    () async {
      const accountId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      var statusReads = 0;
      api.refreshAuthSessionForTesting(_verifiedSession);
      api.setHttpClient(
        MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/community/follow/account/$accountId') {
            return http.Response(
              jsonEncode(<String, Object?>{'success': false}),
              503,
            );
          }
          if (request.method == 'GET' &&
              request.url.path ==
                  '/api/community/follow/account/$accountId/status') {
            statusReads += 1;
            return http.Response(
              jsonEncode(<String, Object?>{
                'success': true,
                'isFollowing': false,
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final result = await ProfilePackageController.setAccountFollowState(
        accountUserId: accountId,
        shouldFollow: true,
      );

      expect(result.pending, isTrue);
      expect(result.requestedIsFollowing, isTrue);
      expect(result.isFollowing, isFalse);
      expect(outbox.queuedActionCount, 1);
      expect(statusReads, 0,
          reason: 'a queued account follow remains unresolved');
    },
  );

  test(
    'a 2xx success=false response is rejected without cache mutation',
    () async {
      api.setHttpClient(
        MockClient(
          (_) async => http.Response(
            jsonEncode(<String, Object?>{
              'success': false,
              'isFollowing': true,
              'followersCount': 99,
            }),
            200,
          ),
        ),
      );

      await expectLater(
        UserService.setFollowState(_target, shouldFollow: true),
        throwsA(isA<BackendApiRequestException>()),
      );

      expect(UserService.getCachedUser(_target)?.isFollowing, isFalse);
      expect(UserService.getCachedUser(_target)?.followersCount, 17);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_followingPreferenceKey()), isNull);
    },
  );

  test(
    'an unchanged confirmed follow does not increment cached followers',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'wallet_address': _actor,
        _followingPreferenceKey(): jsonEncode(<String>[_target]),
      });
      api.setHttpClient(
        MockClient(
          (_) async => http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'isFollowing': true,
              'changed': false,
            }),
            200,
          ),
        ),
      );

      final result = await UserService.setFollowState(
        _target,
        shouldFollow: true,
      );

      expect(result.pending, isFalse);
      expect(result.isFollowing, isTrue);
      expect(UserService.getCachedUser(_target)?.followersCount, 17);
    },
  );

  test(
    'a pending follow is not completed from the local pre-request state',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _followingPreferenceKey(),
        jsonEncode(<String>[_target]),
      );
      UserService.setUsersInCacheAuthoritative([
        _targetProfile(isFollowing: true),
      ]);
      api.setHttpClient(
        MockClient(
          (_) async => http.Response(
            jsonEncode(<String, Object?>{
              'success': false,
              'isFollowing': true,
            }),
            503,
          ),
        ),
      );

      final result = await const PendingActionExecutor().execute(
        intent: PendingActionIntent.create(
          actionType: PendingActionType.follow,
          targetType: PendingActionTargetType.user,
          targetId: _target,
          returnRoute: '/profile/target',
          sourceScreen: 'profile',
        )!,
        artworkProvider: ArtworkProvider(backendApi: api),
        savedItemsProvider: SavedItemsProvider(),
        isStillCurrent: () => true,
      );

      expect(result.outcome, PendingActionOutcome.failed);
      expect(result.didSucceed, isFalse);
      expect(outbox.queuedActionCount, 1);
    },
  );

  test('following an account by its id appears in the recent activity',
      () async {
    const accountId = '0f8fad5b-d9cb-469f-a165-70867728950e';
    api.setHttpClient(
      MockClient(
        (_) async => http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{'isFollowing': true, 'changed': true},
          }),
          200,
        ),
      ),
    );

    await UserService.setFollowStateByUserId(
      accountId,
      shouldFollow: true,
      displayName: 'City Museum',
    );

    final actions =
        await UserActionService().getRecentActions(accountId: 'follow-actor');
    expect(actions.single['title'], 'You followed City Museum');
  });
}
