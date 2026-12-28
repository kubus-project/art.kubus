import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

const _institutionId = 'inst-follow-queue';
const _accountUserId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _actorWallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
const _followPath = '/api/community/follow/account/$_accountUserId';
const _statusPath = '$_followPath/status';
const _queueKey = 'public_action_outbox_v1_$_actorWallet';

class _InstitutionFollowQueueSigner extends SolanaWalletService {
  _InstitutionFollowQueueSigner(this.signingStarted, this.releaseSigning);

  final Completer<void> signingStarted;
  final Completer<void> releaseSigning;
  bool _waitedForRelease = false;

  @override
  String get activePublicKey => _actorWallet;

  @override
  bool get hasActiveKeyPair => true;

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    if (!_waitedForRelease) {
      _waitedForRelease = true;
      signingStarted.complete();
      await releaseSigning.future;
    }
    return base64Encode(utf8.encode('synthetic:$messageBase64'));
  }
}

http.Response _json(Object body, {int statusCode = 200}) => http.Response(
      jsonEncode(body),
      statusCode,
      headers: const <String, String>{'content-type': 'application/json'},
    );

Map<String, Object?> _institution() => <String, Object?>{
      'id': _institutionId,
      'name': 'Queue Test Museum',
      'description': 'A synthetic venue for follow queue checks.',
      'type': 'museum',
      'kind': 'museum',
      'address': 'Main Street 1, 1000 Ljubljana',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': '',
      'website': '',
      'stats': <String, Object?>{
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': true,
      'createdAt': '2026-07-01T10:00:00.000Z',
      'verifiedAccountProfile': <String, Object?>{
        'profileId': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
        'userId': _accountUserId,
        'username': 'queuetestmuseum',
        'displayName': 'Queue Test Museum',
        'walletAddress': _actorWallet,
        'allowMessages': true,
      },
    };

String _queuedFollowRecord({
  String actionId = 'fake-institution-follow-queue-seed',
}) =>
    jsonEncode(<String, Object?>{
      'clientActionId': actionId,
      'walletAddress': _actorWallet,
      'actionType': 'follow',
      'entityType': 'profile',
      'entityId': _accountUserId,
      'createdAt': '2026-12-20T10:00:00.000Z',
      'payload': <String, Object?>{},
      'signature': 'fake-signature',
      'publicKey': _actorWallet,
    });

Future<void> _waitForAsync(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 40)),
  );
  await tester.pump();
}

Future<void> waitForSignal(
    WidgetTester tester, Completer<void> signal, String name) async {
  for (var i = 0; i < 50 && !signal.isCompleted; i++) {
    await _waitForAsync(tester);
  }
  expect(signal.isCompleted, isTrue, reason: name);
  await tester.pump();
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    preferences = await SharedPreferences.getInstance();
    AccountIdentity.resetForTesting();
    await PublicFallbackService().resetForTesting();
    await PublicActionOutboxService().resetForTesting();
  });

  tearDown(() {
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  group('restored institution account follow queue', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        _queueKey: <String>[_queuedFollowRecord()],
      });
      preferences = await SharedPreferences.getInstance();
    });

    testWidgets(
      'queued account follow stays locked and refreshes after the matching drain',
      (tester) async {
        final outbox = PublicActionOutboxService();
        final initialStatusArrived = Completer<void>();
        final drainStatusArrived = Completer<void>();
        final drainStatusResponse = Completer<http.Response>();
        var statusReads = 0;

        BackendApiService().setHttpClient(MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/institutions') {
            return _json(<String, Object?>{
              'success': true,
              'institutions': <Object>[_institution()],
            });
          }
          if (path == _statusPath) {
            statusReads++;
            if (statusReads == 1) {
              initialStatusArrived.complete();
              return _json(<String, Object?>{
                'success': true,
                'isFollowing': false,
              });
            }
            if (statusReads == 2) {
              drainStatusArrived.complete();
              return drainStatusResponse.future;
            }
            return _json(<String, Object?>{
              'success': true,
              'isFollowing': true,
            });
          }
          return _json(<String, Object?>{
            'success': true,
            'data': <String, Object?>{'events': <Object>[]},
          });
        }));

        final errors = await pumpProductSurface(
          tester,
          // What follows the record opening (R77) starts under the fold.
          size: const Size(390, 2400),
          signedInProfile: qaOwner(),
          child: const InstitutionDetailScreen(institutionId: _institutionId),
        );
        expect(errors, isEmpty);
        await waitForSignal(
            tester, initialStatusArrived, 'initialStatusArrived');
        await tester.runAsync(() async {
          expect(
            await outbox.hasQueuedFollowForTarget(
              _accountUserId,
              authenticatedWallet: _actorWallet,
            ),
            isTrue,
          );
        });
        await _waitForAsync(tester);

        final followButton = find.byWidgetPredicate(
            (w) => w is KubusSquareButton && w.label == 'Follow account');
        final messageButton = find.widgetWithText(KubusSquareButton, 'Message');
        for (var attempt = 0;
            attempt < 20 &&
                (followButton.evaluate().isEmpty ||
                    tester.widget<KubusSquareButton>(followButton).onPressed !=
                        null);
            attempt += 1) {
          await _waitForAsync(tester);
        }
        expect(followButton, findsOneWidget);
        expect(messageButton, findsOneWidget);
        expect(
          tester.widget<KubusSquareButton>(followButton).onPressed,
          isNull,
          reason: 'a restored queued follow starts locked without a tap',
        );
        expect(tester.widget<KubusSquareButton>(messageButton).onPressed,
            isNotNull);

        await tester.runAsync(() async {
          await preferences.remove(_queueKey);
          outbox.notifyListeners();
        });
        await waitForSignal(tester, drainStatusArrived, 'drainStatusArrived');
        await tester.pump();
        expect(statusReads, 2);
        expect(
          tester.widget<KubusSquareButton>(followButton).onPressed,
          isNull,
          reason: 'Follow stays locked until the authoritative read answers',
        );
        expect(tester.widget<KubusSquareButton>(messageButton).onPressed,
            isNotNull);

        drainStatusResponse.complete(_json(<String, Object?>{
          'success': true,
          'isFollowing': true,
        }));
        await _waitForAsync(tester);
        expect(find.text('Unfollow account'), findsOneWidget);
        expect(find.widgetWithText(KubusSquareButton, 'Follow account'),
            findsNothing);
        expect(statusReads, 2);
      },
    );

    testWidgets(
      'a sent follow stays locked until its state could really be read',
      (tester) async {
        final outbox = PublicActionOutboxService();
        final firstRead = Completer<void>();
        final failedRead = Completer<void>();
        var statusReads = 0;
        var serverAnswers = false;

        BackendApiService().setHttpClient(MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/institutions') {
            return _json(<String, Object?>{
              'success': true,
              'institutions': <Object>[_institution()],
            });
          }
          if (path == _statusPath) {
            statusReads++;
            if (statusReads == 1) {
              firstRead.complete();
              return _json(<String, Object?>{
                'success': true,
                'isFollowing': false,
              });
            }
            if (!serverAnswers) {
              if (!failedRead.isCompleted) failedRead.complete();
              return _json(<String, Object?>{'success': false},
                  statusCode: 400);
            }
            return _json(<String, Object?>{
              'success': true,
              'isFollowing': true,
            });
          }
          return _json(<String, Object?>{
            'success': true,
            'data': <String, Object?>{'events': <Object>[]},
          });
        }));

        final errors = await pumpProductSurface(
          tester,
          // What follows the record opening (R77) starts under the fold.
          size: const Size(390, 2400),
          signedInProfile: qaOwner(),
          child: const InstitutionDetailScreen(institutionId: _institutionId),
        );
        expect(errors, isEmpty);
        await waitForSignal(tester, firstRead, 'firstRead');
        final followButton = find.byWidgetPredicate(
            (w) => w is KubusSquareButton && w.label == 'Follow account');
        for (var i = 0;
            i < 20 &&
                (followButton.evaluate().isEmpty ||
                    tester.widget<KubusSquareButton>(followButton).onPressed !=
                        null);
            i++) {
          await _waitForAsync(tester);
        }

        await tester.runAsync(() async {
          await preferences.remove(_queueKey);
          outbox.notifyListeners();
        });
        await waitForSignal(tester, failedRead, 'failedRead');
        await _waitForAsync(tester);
        await _waitForAsync(tester);
        expect(
          tester.widget<KubusSquareButton>(followButton).onPressed,
          isNull,
          reason: 'the follow was sent, so Follow must not be offered again '
              'while nobody knows the real state',
        );

        serverAnswers = true;
        // The outbox reports from real time, so the retry waits in real time.
        for (var i = 0;
            i < 150 && find.text('Unfollow account').evaluate().isEmpty;
            i++) {
          await _waitForAsync(tester);
        }
        expect(find.text('Unfollow account'), findsOneWidget);
        expect(followButton, findsNothing);
      },
    );
  });

  testWidgets(
    'fresh account follow observes a matching drain while signing is pending',
    (tester) async {
      final outbox = PublicActionOutboxService();
      final signingStarted = Completer<void>();
      final releaseSigning = Completer<void>();
      addTearDown(() {
        if (!releaseSigning.isCompleted) releaseSigning.complete();
      });
      outbox.bindSigner(
        walletService: _InstitutionFollowQueueSigner(
          signingStarted,
          releaseSigning,
        ),
        walletAddressResolver: () => _actorWallet,
      );
      final initialStatusArrived = Completer<void>();
      final drainStatusArrived = Completer<void>();
      final drainStatusResponse = Completer<http.Response>();
      var statusReads = 0;

      BackendApiService().setHttpClient(MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/institutions') {
          return _json(<String, Object?>{
            'success': true,
            'institutions': <Object>[_institution()],
          });
        }
        if (path == _statusPath) {
          statusReads++;
          if (statusReads == 1) {
            initialStatusArrived.complete();
            return _json(<String, Object?>{
              'success': true,
              'isFollowing': false,
            });
          }
          if (statusReads == 2) {
            drainStatusArrived.complete();
            return drainStatusResponse.future;
          }
          return _json(<String, Object?>{
            'success': true,
            'isFollowing': true,
          });
        }
        return _json(<String, Object?>{
          'success': true,
          'data': <String, Object?>{'events': <Object>[]},
        });
      }));

      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        // What follows the record opening (R77) starts under the fold.
        size: const Size(390, 2400),
        signedInProfile: qaOwner(),
        child: const InstitutionDetailScreen(institutionId: _institutionId),
      );
      FlutterError.onError = prior;
      expect(errors, isEmpty);
      await waitForSignal(tester, initialStatusArrived, 'initialStatusArrived');
      await _waitForAsync(tester);
      expect(preferences.getStringList(_queueKey), isNull);
      await tester.runAsync(() async {
        expect(
          await outbox.hasQueuedFollowForTarget(
            _accountUserId,
            authenticatedWallet: _actorWallet,
          ),
          isFalse,
        );
      });

      final followButton = find.byWidgetPredicate(
          (w) => w is KubusSquareButton && w.label == 'Follow account');
      final messageButton = find.widgetWithText(KubusSquareButton, 'Message');
      expect(followButton, findsOneWidget);
      expect(messageButton, findsOneWidget);
      expect(
          tester.widget<KubusSquareButton>(followButton).onPressed, isNotNull);
      expect(
          tester.widget<KubusSquareButton>(messageButton).onPressed, isNotNull);

      for (var index = 0;
          index < AppConfig.backendOutageFailureThreshold;
          index += 1) {
        PublicFallbackService().recordBackendFailure();
      }

      await tester.ensureVisible(find.text('Follow account'));
      await tester.pump();
      await tester.tap(find.text('Follow account'));
      await tester.pump();
      await waitForSignal(tester, signingStarted, 'signingStarted');

      expect(
        tester.widget<KubusSquareButton>(followButton).onPressed,
        isNull,
        reason: 'the follow is locked while its signature is being prepared',
      );
      expect(
        tester.widget<KubusSquareButton>(messageButton).onPressed,
        isNull,
        reason: 'Message waits while the follow is being signed',
      );

      await tester.runAsync(() async {
        await preferences.setStringList(
          _queueKey,
          <String>[
            _queuedFollowRecord(actionId: 'fake-follow-during-signing'),
          ],
        );
        outbox.notifyListeners();
        expect(
          await outbox.hasQueuedFollowForTarget(
            _accountUserId,
            authenticatedWallet: _actorWallet,
          ),
          isTrue,
        );
      });
      await _waitForAsync(tester);
      await tester.runAsync(() async {
        await preferences.remove(_queueKey);
        outbox.notifyListeners();
      });
      await _waitForAsync(tester);
      expect(statusReads, 1);
      expect(
        tester.widget<KubusSquareButton>(followButton).onPressed,
        isNull,
        reason: 'the signing request keeps Follow locked during the drain',
      );
      expect(
        tester.widget<KubusSquareButton>(messageButton).onPressed,
        isNull,
        reason: 'Message still waits for the open signing request',
      );

      releaseSigning.complete();
      await _waitForAsync(tester);
      for (var i = 0;
          i < 50 && preferences.getStringList(_queueKey) == null;
          i++) {
        await _waitForAsync(tester);
      }
      await tester.runAsync(() async {
        for (var attempt = 0; attempt < 50; attempt += 1) {
          if (await outbox.hasQueuedFollowForTarget(
            _accountUserId,
            authenticatedWallet: _actorWallet,
          )) {
            return;
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        throw TimeoutException('The signed follow was not persisted.');
      });
      await _waitForAsync(tester);
      expect(followButton, findsOneWidget);
      expect(messageButton, findsOneWidget);
      expect(
        tester.widget<KubusSquareButton>(followButton).onPressed,
        isNull,
        reason: 'the queued follow keeps the action locked after the request',
      );
      expect(
        tester.widget<KubusSquareButton>(messageButton).onPressed,
        isNotNull,
        reason: 'a pending follow must leave Message available',
      );

      await tester.runAsync(() async {
        await preferences.remove(_queueKey);
        outbox.notifyListeners();
      });
      await waitForSignal(tester, drainStatusArrived, 'drainStatusArrived');
      await tester.pump();
      expect(statusReads, 2);
      expect(
        tester.widget<KubusSquareButton>(followButton).onPressed,
        isNull,
        reason: 'Follow stays locked until the authoritative read answers',
      );
      expect(
          tester.widget<KubusSquareButton>(messageButton).onPressed, isNotNull);

      drainStatusResponse.complete(_json(<String, Object?>{
        'success': true,
        'isFollowing': true,
      }));
      await _waitForAsync(tester);
      expect(find.text('Unfollow account'), findsOneWidget);
      expect(find.widgetWithText(KubusSquareButton, 'Follow account'),
          findsNothing);
      expect(statusReads, 2);
      await outbox.resetForTesting();
      await PublicFallbackService().resetForTesting();
      await tester.pump();
    },
  );
}
