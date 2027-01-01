import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/record_page_memory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/auth/pending_action_continuation.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/community/community_comment_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/account_session_fixture.dart';

/// A signed-in visitor's post: the post, its comments and the comment write.
class _Backend {
  int commentRequests = 0;
  final List<String> commentBodies = <String>[];
  Completer<http.Response>? nextCommentResponse;

  http.Response _json(Object body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        headers: const {'content-type': 'application/json'},
      );

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (request.method == 'GET' && path == '/api/community/posts/post-1') {
      return _json(<String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'id': 'post-1',
          'authorId': 'user-1',
          'authorName': 'Ana Umetnica',
          'content': 'A mural on the riverside wall.',
          'createdAt': '2026-10-01T12:00:00.000Z',
          'likeCount': 3,
          'commentCount': 0,
          'isLiked': false,
        },
      });
    }
    if (request.method == 'GET' &&
        path == '/api/community/posts/post-1/comments') {
      return _json(<String, dynamic>{
        'success': true,
        'data': <dynamic>[
          <String, dynamic>{
            'id': 'parent-comment-a',
            'postId': 'post-1',
            'content': 'First reply target',
            'authorId': 'user-a',
            'authorName': 'Maja',
            'createdAt': '2026-10-01T12:01:00.000Z',
          },
          <String, dynamic>{
            'id': 'parent-comment-b',
            'postId': 'post-1',
            'content': 'Second reply target',
            'authorId': 'user-b',
            'authorName': 'Neža',
            'createdAt': '2026-10-01T12:02:00.000Z',
          },
        ],
      });
    }
    if (request.method == 'GET' &&
        path == '/api/community/interactions/state') {
      return _json(<String, dynamic>{
        'success': true,
        'data': <String, dynamic>{'posts': <String, dynamic>{}},
      });
    }
    if (request.method == 'POST' &&
        path == '/api/community/posts/post-1/comments') {
      commentRequests += 1;
      commentBodies.add(request.body);
      final response = nextCommentResponse;
      nextCommentResponse = null;
      if (response != null) return response.future;
      return _json(<String, dynamic>{
        'success': true,
        'comment': <String, dynamic>{
          'id': 'comment-$commentRequests',
          'postId': 'post-1',
          'content': 'Lovely wall',
          'authorId': 'user-1',
          'authorName': 'Ana Umetnica',
          'createdAt': '2026-10-01T12:05:00.000Z',
        },
      }, 201);
    }
    if (request.method == 'POST' && path == '/api/analytics/app') {
      return _json(<String, dynamic>{'success': true});
    }
    return http.Response('{}', 404);
  }
}

class _SilentChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}
}

class _CommentEntryRestoredExecutor implements PendingActionExecutor {
  int calls = 0;

  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) async {
    calls++;
    return const PendingActionExecutionResult(
        PendingActionOutcome.entryRestored);
  }
}

class _CountingPendingActionService extends PendingActionService {
  int clearedCommentActions = 0;

  @override
  Future<bool> clearIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) {
    clearedCommentActions++;
    return super.clearIfMatches(intent, prefs: prefs);
  }
}

class _CountingContinuationProvider extends PendingActionProvider {
  int completed = 0;

  @override
  Future<void> completeRestoredCommentDraft(PendingActionIntent intent) async {
    completed++;
  }

  @override
  Future<void> leaveRestoredCommentDraft(
    PendingActionIntent intent,
    String text, {
    required String? replyToCommentId,
    required String? replyToAuthorName,
  }) async {}
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() ready, {
  String reason = 'the expected state should be reached while pumping',
}) async {
  for (var i = 0; i < 80; i++) {
    if (ready()) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(ready(), isTrue, reason: reason);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().setAuthTokenForTesting('test-token');
    PublicEntryNavigation.instance.resetForTest();
    RecordPageMemory.resetForTest();
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(http.Client());
    PublicEntryNavigation.instance.resetForTest();
    RecordPageMemory.resetForTest();
  });

  testWidgets('a send already on its way at Continue ends the kept comment',
      (tester) async {
    final backend = _Backend();
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final hub = CommunityHubProvider()
      ..rememberCommentDraftForAuth(
        'post-1',
        'Lovely wall',
        replyToCommentId: 'parent-comment-7',
        replyToAuthorName: 'Maja',
      );
    final pendingService = _CountingPendingActionService();
    final pending = PendingActionProvider(
      service: pendingService,
      executor: _CommentEntryRestoredExecutor(),
    );
    final collab = CollabProvider();
    final chat = _SilentChat();
    final prior = FlutterError.onError;
    try {
      await pumpProductSurface(
        tester,
        child: const PendingActionContinuationHost(
          child: PostDetailScreen(postId: 'post-1'),
        ),
        size: const Size(390, 844),
        useLiveMediaQuery: true,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
          ChangeNotifierProvider<PendingActionProvider>.value(value: pending),
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: const Duration(milliseconds: 500),
      );
    } finally {
      FlutterError.onError = prior;
    }
    await _pumpUntil(
      tester,
      () => find.text('Lovely wall').evaluate().isNotEmpty,
    );
    final answer = Completer<http.Response>();
    backend.nextCommentResponse = answer;
    await tester.tap(find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.send,
    ));
    await tester.pump();
    expect(backend.commentRequests, 1);

    await tester.runAsync(() async {
      await pending.capture(PendingActionIntent.create(
        actionType: PendingActionType.comment,
        targetType: PendingActionTargetType.post,
        targetId: 'post-1',
        returnRoute: '/p/post-1',
        sourceScreen: 'post_detail',
        draftText: 'Lovely wall',
        replyToCommentId: 'parent-comment-7',
        replyToAuthorName: 'Maja',
      )!);
      await pending.restore();
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await _pumpUntil(
      tester,
      () => find.text('Write your comment?').evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await _pumpUntil(
      tester,
      () =>
          RecordPageMemory.of(ShareEntityType.post, 'post-1')
              .draft
              ?.keptAction !=
          null,
    );
    expect(await const PendingActionService().read(), isNotNull);

    answer.complete(http.Response(
      jsonEncode(<String, dynamic>{
        'success': true,
        'comment': <String, dynamic>{
          'id': 'comment-1',
          'postId': 'post-1',
          'content': 'Lovely wall',
          'authorId': 'user-1',
          'authorName': 'Ana Umetnica',
          'createdAt': '2026-10-01T12:05:00.000Z',
        },
      }),
      201,
      headers: const {'content-type': 'application/json'},
    ));
    await _pumpUntil(
      tester,
      () =>
          RecordPageMemory.of(ShareEntityType.post, 'post-1').draft == null &&
          pendingService.clearedCommentActions > 0,
    );
    expect(pendingService.clearedCommentActions, 1);
    expect(await const PendingActionService().read(), isNull,
        reason: 'the sent words are not offered again on a later visit');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    hub.dispose();
    pending.dispose();
    collab.dispose();
    chat.dispose();
  });

  testWidgets(
      'a continued comment survives resize and an older send keeps the new reply',
      (tester) async {
    final backend = _Backend();
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final hub = CommunityHubProvider();
    hub.rememberCommentDraftForAuth(
      'post-1',
      'Edited while sign-in was away',
      replyToCommentId: 'parent-comment-a',
      replyToAuthorName: 'Maja',
    );
    final executor = _CommentEntryRestoredExecutor();
    final pendingService = _CountingPendingActionService();
    final pending = PendingActionProvider(
      service: pendingService,
      executor: executor,
    );
    await pending.restore();
    final collab = CollabProvider();
    final chat = _SilentChat();
    final prior = FlutterError.onError;
    try {
      await pumpProductSurface(
        tester,
        child: PendingActionContinuationHost(
          child: Builder(builder: (context) {
            final desktop = MediaQuery.sizeOf(context).width >= 1024;
            return PostDetailScreen(
              key: ValueKey<bool>(desktop),
              postId: 'post-1',
            );
          }),
        ),
        size: const Size(390, 844),
        useLiveMediaQuery: true,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
          ChangeNotifierProvider<PendingActionProvider>.value(value: pending),
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: const Duration(milliseconds: 500),
      );
      FlutterError.onError = prior;
      await _pumpUntil(
        tester,
        () =>
            find.byType(CommunityCommentRow).evaluate().length == 2 &&
            find.text('Edited while sign-in was away').evaluate().isNotEmpty,
      );

      // The comment the guest wrote before sign-in is back in the composer.
      expect(find.text('Edited while sign-in was away'), findsOneWidget);
      expect(find.text('Replying to Maja'), findsOneWidget);
      expect(backend.commentRequests, 0,
          reason: 'restoring the form never sends the kept comment');

      // Sign-in restores the comment action; the visitor continues from the
      // confirmation sheet.
      await tester.runAsync(() async {
        await pending.capture(PendingActionIntent.create(
          actionType: PendingActionType.comment,
          targetType: PendingActionTargetType.post,
          targetId: 'post-1',
          returnRoute: '/p/post-1',
          sourceScreen: 'post_detail',
          draftText: 'Original kept words',
          replyToCommentId: 'parent-comment-b',
          replyToAuthorName: 'Neza',
        )!);
        await pending.restore();
      });
      // The host builds on the next frame and waits out its settle delay on the
      // test clock; advance past it, then let the sheet settle.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Write your comment?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();
      expect(pending.lastSettledResult?.outcome,
          PendingActionOutcome.entryRestored);
      expect(executor.calls, 1);
      final continued =
          RecordPageMemory.of(ShareEntityType.post, 'post-1').draft!;
      expect(continued.text, 'Edited while sign-in was away');
      expect(continued.replyToCommentId, 'parent-comment-a');
      expect(continued.replyToAuthorName, 'Maja');
      expect(continued.keptAction, isA<PendingActionIntent>());
      expect(
        (continued.keptAction as PendingActionIntent).identityKey,
        pending.lastSettled?.identityKey,
      );
      expect(await const PendingActionService().read(), isNotNull);

      // The composer is the feedback here: no toast sits over Send.
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(TextField), findsOneWidget,
          reason: 'the restored comment opens one composer');
      expect(find.text('Edited while sign-in was away'), findsOneWidget,
          reason: 'the words already on the page win over the kept copy');

      tester.view.physicalSize = const Size(1200, 900);
      await tester.pump(const Duration(milliseconds: 600));
      await _pumpUntil(
        tester,
        () => find.byType(CommunityCommentRow).evaluate().length == 2,
      );
      expect(find.text('Edited while sign-in was away'), findsOneWidget);
      expect(find.text('Replying to Maja'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey<String>('post-comment-composer-field')),
        'Edited after sign-in',
      );
      final responseGate = Completer<http.Response>();
      backend.nextCommentResponse = responseGate;
      final send = find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.send,
      );
      expect(send, findsOneWidget);
      await tester.tap(send);
      await tester.pump();
      expect(backend.commentRequests, 1);

      // Replacing the page after Continue transfers the draft, its reply, and
      // the restored action to the receiving composer while Send is in flight.
      tester.view.physicalSize = const Size(390, 844);
      await tester.pump(const Duration(milliseconds: 600));
      await _pumpUntil(
        tester,
        () => find.text('Replying to Maja').evaluate().isNotEmpty,
      );
      expect(find.text('Edited after sign-in'), findsOneWidget);
      expect(find.text('Replying to Maja'), findsOneWidget);
      final sharedDraft =
          RecordPageMemory.of(ShareEntityType.post, 'post-1').draft!;
      expect(sharedDraft.keptAction, isA<PendingActionIntent>());
      expect(
        (sharedDraft.keptAction as PendingActionIntent).identityKey,
        pending.lastSettled?.identityKey,
        reason: 'the resized page keeps the same once-only action binding',
      );
      expect(await const PendingActionService().read(), isNotNull);
      responseGate.complete(http.Response('{}', 500,
          headers: const {'content-type': 'application/json'}));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(PostDetailScreen)),
      )!;
      await _pumpUntil(
        tester,
        () =>
            tester
                    .widget<TextField>(find.byKey(
                        const ValueKey<String>('post-comment-composer-field')))
                    .enabled ==
                true &&
            find
                .text(l10n.postDetailAddCommentFailedToast)
                .evaluate()
                .isNotEmpty,
      );
      expect(find.text('Edited after sign-in'), findsOneWidget,
          reason: 'a failed request keeps the submitted words');
      expect(find.text('Replying to Maja'), findsOneWidget,
          reason: 'a failed request keeps the reply target');
      expect(backend.commentRequests, 1);

      final successGate = Completer<http.Response>();
      backend.nextCommentResponse = successGate;
      await tester.tap(send);
      await tester.pump();
      expect(backend.commentRequests, 2);
      tester.view.physicalSize = const Size(1200, 900);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      successGate.complete(http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'comment': <String, dynamic>{
            'id': 'comment-1',
            'postId': 'post-1',
            'content': 'Edited after sign-in',
            'authorId': 'user-1',
            'authorName': 'Ana Umetnica',
            'createdAt': '2026-10-01T12:05:00.000Z',
          },
        }),
        201,
        headers: const {'content-type': 'application/json'},
      ));
      await _pumpUntil(
        tester,
        () => tester
            .widget<TextField>(find
                .byKey(const ValueKey<String>('post-comment-composer-field')))
            .controller!
            .text
            .isEmpty,
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('post-comment-composer-field')),
            )
            .controller!
            .text,
        isEmpty,
      );
      expect(backend.commentRequests, 2,
          reason: 'one failed attempt and one successful retry are sent');
      expect(backend.commentBodies, everyElement(contains('parent-comment-a')));
      expect(backend.commentBodies,
          everyElement(contains('Edited after sign-in')));
      expect((await const PendingActionService().read()), isNull,
          reason: 'the receiving composer completes the original action');
      expect(pendingService.clearedCommentActions, 1,
          reason: 'the shared kept action is completed exactly once');

      Finder replyAction(String commentId) {
        final row = find.byWidgetPredicate(
          (widget) =>
              widget is CommunityCommentRow && widget.comment.id == commentId,
        );
        return find.descendant(
          of: row,
          matching: find.text(l10n.commonReply),
        );
      }

      final rowAReply = replyAction('parent-comment-a');
      await tester.ensureVisible(rowAReply);
      await tester.tap(rowAReply);
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey<String>('post-comment-composer-field')),
        'Reply A while its request is held',
      );
      final heldSuccess = Completer<http.Response>();
      backend.nextCommentResponse = heldSuccess;
      await tester.tap(send);
      await tester.pump();
      expect(backend.commentRequests, 3);

      await tester.tap(find.byTooltip('Cancel').first);
      await tester.pump();
      final rowBReply = replyAction('parent-comment-b');
      await tester.ensureVisible(rowBReply);
      await tester.tap(rowBReply);
      await tester.pump();
      // One send at a time: the composer waits, so the newer words reach the
      // record the way another page of this post would write them.
      expect(
        tester
            .widget<TextField>(find
                .byKey(const ValueKey<String>('post-comment-composer-field')))
            .enabled,
        isFalse,
      );
      RecordPageMemory.of(ShareEntityType.post, 'post-1').write(
        text: 'Unsent reply B',
        replyToCommentId: 'parent-comment-b',
        replyToAuthorName: 'Neža',
      );
      await tester.pump();
      heldSuccess.complete(backend._json(<String, dynamic>{
        'success': true,
        'comment': <String, dynamic>{
          'id': 'reply-a-confirmed',
          'postId': 'post-1',
          'content': 'Reply A while its request is held',
          'authorId': 'user-1',
          'authorName': 'Ana Umetnica',
          'createdAt': '2026-10-01T12:07:00.000Z',
        },
      }, 201));
      await _pumpUntil(
        tester,
        () =>
            find.text('Replying to Neža').evaluate().isNotEmpty &&
            tester
                    .widget<TextField>(find.byKey(
                        const ValueKey<String>('post-comment-composer-field')))
                    .controller!
                    .text ==
                'Unsent reply B',
      );
      expect(backend.commentRequests, 3,
          reason: 'the late success only confirms the already sent reply A');
      expect(backend.commentBodies.last, contains('parent-comment-a'));
      expect(backend.commentBodies.last,
          contains('Reply A while its request is held'));
      expect(find.text('Unsent reply B'), findsOneWidget);
      expect(find.text('Replying to Neža'), findsOneWidget);
      await tester.tap(find.byTooltip('Cancel').first);
      await tester.pump();
      expect(find.text('Unsent reply B'), findsNothing);

      hub.rememberCommentDraftForAuth(
        'post-1',
        'Cancel after resize',
        replyToCommentId: 'parent-comment-8',
        replyToAuthorName: 'Neža',
      );
      await tester.runAsync(() async {
        await pending.capture(PendingActionIntent.create(
          actionType: PendingActionType.comment,
          targetType: PendingActionTargetType.post,
          targetId: 'post-1',
          returnRoute: '/p/post-1',
          sourceScreen: 'post_detail',
          draftText: 'Cancel after resize',
          replyToCommentId: 'parent-comment-8',
          replyToAuthorName: 'Neža',
        )!);
        await pending.restore();
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 844);
      await tester.pump(const Duration(milliseconds: 600));
      await _pumpUntil(
        tester,
        () => find.text('Cancel after resize').evaluate().isNotEmpty,
      );
      expect(find.text('Cancel after resize'), findsOneWidget);
      expect(find.text('Replying to Neža'), findsOneWidget);
      final cancelReply = find.byTooltip('Cancel');
      expect(cancelReply, findsOneWidget);
      await tester.tap(cancelReply);
      await tester.pump();
      expect((await const PendingActionService().read()), isNull);
      expect(pendingService.clearedCommentActions, 2,
          reason: 'Cancel completes its kept action exactly once');
      expect(backend.commentRequests, 3,
          reason: 'cancelling the receiving composer never sends');

      hub.rememberCommentDraftForAuth(
        'post-1',
        'Erase after Continue',
        replyToCommentId: 'parent-comment-8',
        replyToAuthorName: 'Neža',
      );
      await tester.runAsync(() async {
        await pending.capture(PendingActionIntent.create(
          actionType: PendingActionType.comment,
          targetType: PendingActionTargetType.post,
          targetId: 'post-1',
          returnRoute: '/p/post-1',
          sourceScreen: 'post_detail',
          draftText: 'Erase after Continue',
          replyToCommentId: 'parent-comment-8',
          replyToAuthorName: 'Neža',
        )!);
        await pending.restore();
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();
      final field = find.byKey(
        const ValueKey<String>('post-comment-composer-field'),
      );
      expect(tester.widget<TextField>(field).controller!.text,
          'Erase after Continue');
      await tester.enterText(field, '');
      await tester.pump();
      expect(field, findsOneWidget,
          reason: 'erasing a continued reply leaves the composer available');
      expect(tester.widget<TextField>(field).enabled, isTrue);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text('Replying to Neža'), findsNothing);
      await _pumpUntil(
        tester,
        () => pendingService.clearedCommentActions == 3,
      );
      expect(await const PendingActionService().read(), isNull);

      tester.view.physicalSize = const Size(1200, 900);
      await tester.pump(const Duration(milliseconds: 600));
      tester.view.physicalSize = const Size(390, 844);
      await tester.pump(const Duration(milliseconds: 600));
      // The rebuilt page reads its post again before the composer stands.
      await _pumpUntil(
        tester,
        () =>
            field.evaluate().isNotEmpty &&
            tester.widget<TextField>(field).controller!.text.isEmpty,
      );
      expect(find.text('Erase after Continue'), findsNothing);
      expect(find.text('Replying to Neža'), findsNothing);
      await tester.enterText(field, 'Fresh after erase');
      await tester.tap(send);
      await _pumpUntil(tester, () => backend.commentRequests == 4);
      expect(backend.commentBodies.last, contains('Fresh after erase'));
      expect(backend.commentBodies.last, isNot(contains('parent-comment-8')));
      await _pumpUntil(
        tester,
        () => RecordPageMemory.of(ShareEntityType.post, 'post-1').draft == null,
      );
    } finally {
      FlutterError.onError = prior;
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    }
  });

  testWidgets(
      'a disposed post cannot restore a guest draft after an account round trip',
      (tester) async {
    final originalAccount = AccountIdentity.accountKey;
    addTearDown(() => AccountIdentity.setAccountKey(originalAccount));
    AccountIdentity.setAccountKey('');
    final backend = _Backend();
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final hub = CommunityHubProvider();
    final collab = CollabProvider();
    final chat = _SilentChat();
    final pageGeneration = ValueNotifier<int>(0);
    addTearDown(pageGeneration.dispose);
    addTearDown(() {
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    });

    final errors = await pumpProductSurface(
      tester,
      child: ValueListenableBuilder<int>(
        valueListenable: pageGeneration,
        builder: (context, generation, child) => PostDetailScreen(
          key: ValueKey<int>(generation),
          postId: 'post-1',
        ),
      ),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
        ChangeNotifierProvider<CollabProvider>.value(value: collab),
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
    );
    expect(errors, isEmpty);
    await _pumpUntil(
      tester,
      () =>
          find.byType(CommunityCommentRow).evaluate().length == 2 &&
          find
              .byKey(
                const ValueKey<String>('post-comment-composer-field'),
              )
              .evaluate()
              .isNotEmpty,
    );
    final oldMemory = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    oldMemory.countsNow('view_count');
    await tester.enterText(
      find.byKey(const ValueKey<String>('post-comment-composer-field')),
      'Guest words',
    );
    expect(oldMemory.draft?.text, 'Guest words');

    pageGeneration.value++;
    await tester.pumpAndSettle();
    AccountSessionFixture.start(accountId: 'account-a');
    RecordPageMemory.of(ShareEntityType.post, 'post-1');
    AccountSessionFixture.end();

    pageGeneration.value++;
    await _pumpUntil(
      tester,
      () =>
          find.byType(CommunityCommentRow).evaluate().length == 2 &&
          find
              .byKey(
                const ValueKey<String>('post-comment-composer-field'),
              )
              .evaluate()
              .isNotEmpty,
    );
    final field = find.byKey(
      const ValueKey<String>('post-comment-composer-field'),
    );
    final freshMemory = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(freshMemory, isNot(same(oldMemory)));
    expect(freshMemory.draft, isNull);
    expect(freshMemory.takeUnsaidFailure(), isNull);
    expect(freshMemory.countsNow('view_count'), isTrue);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(oldMemory.draft?.text, 'Guest words');
  });
  testWidgets('two post pages share sends, cancel and late answers',
      (tester) async {
    final backend = _Backend();
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final pending = _CountingContinuationProvider();
    final hub = CommunityHubProvider();
    final collab = CollabProvider();
    final chat = _SilentChat();
    addTearDown(() {
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    });
    final firstIntent = PendingActionIntent.create(
      actionType: PendingActionType.comment,
      targetType: PendingActionTargetType.post,
      targetId: 'post-1',
      returnRoute: '/p/post-1',
      sourceScreen: 'post_detail',
      draftText: 'Shared words',
      replyToCommentId: 'parent-comment-a',
      replyToAuthorName: 'Maja',
    )!;
    RecordPageMemory.of(ShareEntityType.post, 'post-1').write(
      text: 'Shared words',
      replyToCommentId: 'parent-comment-a',
      replyToAuthorName: 'Maja',
      keptAction: firstIntent,
    );

    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(390, 844),
      useLiveMediaQuery: true,
      child: Navigator(
        onGenerateInitialRoutes: (navigator, initialRoute) => [
          MaterialPageRoute<void>(
            builder: (_) => const PostDetailScreen(postId: 'post-1'),
          ),
        ],
      ),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
        ChangeNotifierProvider<PendingActionProvider>.value(value: pending),
        ChangeNotifierProvider<CollabProvider>.value(value: collab),
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
    );
    FlutterError.onError = prior;
    expect(errors, isEmpty);
    await _pumpUntil(
      tester,
      () =>
          find.byType(CommunityCommentRow).evaluate().length == 2 &&
          find.text('Shared words').evaluate().isNotEmpty,
    );
    final firstContext = tester.element(find.byType(PostDetailScreen));
    Navigator.of(firstContext).push(MaterialPageRoute<void>(
      builder: (_) => const PostDetailScreen(postId: 'post-1'),
    ));
    await _pumpUntil(
      tester,
      () =>
          find
              .byKey(
                const ValueKey<String>('post-comment-composer-field'),
                skipOffstage: false,
              )
              .evaluate()
              .length ==
          2,
    );
    // The page underneath leaves the stage when the push has finished.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    final send = find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.send,
    );
    await tester.tap(send);
    await _pumpUntil(tester, () => backend.commentRequests == 1);
    final emptyFields = find.byKey(
      const ValueKey<String>('post-comment-composer-field'),
      skipOffstage: false,
    );
    await _pumpUntil(
      tester,
      () => emptyFields.evaluate().every(
          (element) => (element.widget as TextField).controller!.text.isEmpty),
    );
    expect(emptyFields, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      expect(
        tester.widget<TextField>(emptyFields.at(i)).controller!.text,
        isEmpty,
      );
    }
    expect(pending.completed, 1,
        reason: 'either page completes the shared kept action once');

    final cancelIntent = PendingActionIntent.create(
      actionType: PendingActionType.comment,
      targetType: PendingActionTargetType.post,
      targetId: 'post-1',
      returnRoute: '/p/post-1',
      sourceScreen: 'post_detail',
      draftText: 'Cancel words',
      replyToCommentId: 'parent-comment-a',
      replyToAuthorName: 'Maja',
    )!;
    RecordPageMemory.of(ShareEntityType.post, 'post-1').write(
      text: 'Cancel words',
      replyToCommentId: 'parent-comment-a',
      replyToAuthorName: 'Maja',
      keptAction: cancelIntent,
    );
    final cancel = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Cancel',
    );
    await tester.pump();
    await tester.tap(cancel);
    await tester.pump();
    expect(pending.completed, 2,
        reason: 'Cancel from one page completes the shared action once');
    for (var i = 0; i < 2; i++) {
      expect(
        tester.widget<TextField>(emptyFields.at(i)).controller!.text,
        isEmpty,
      );
    }

    final sameReply = find.byWidgetPredicate(
      (widget) =>
          widget is CommunityCommentRow &&
          widget.comment.id == 'parent-comment-a',
    );
    final sameReplyButton = find.descendant(
      of: sameReply,
      matching: find
          .text(AppLocalizations.of(tester.element(sameReply))!.commonReply),
    );
    await tester.ensureVisible(sameReplyButton);
    await tester.tap(sameReplyButton);
    await tester.pump();
    final currentField = find.byKey(
      const ValueKey<String>('post-comment-composer-field'),
    );
    expect(tester.widget<TextField>(currentField).controller!.text, '@Maja ');

    final heldSuccess = Completer<http.Response>();
    backend.nextCommentResponse = heldSuccess;
    await tester.tap(send);
    await _pumpUntil(tester, () => backend.commentRequests == 2);
    await tester.tap(cancel);
    await tester.pump();
    await tester.tap(sameReplyButton);
    await tester.pump();
    expect(tester.widget<TextField>(currentField).controller!.text, '@Maja ');
    expect(tester.widget<TextField>(currentField).enabled, isFalse);

    heldSuccess.complete(_Backend()._json(<String, dynamic>{
      'success': true,
      'comment': <String, dynamic>{
        'id': 'late-reply-a',
        'postId': 'post-1',
        'content': '@Maja',
        'authorId': 'user-1',
        'authorName': 'Ana Umetnica',
        'createdAt': '2026-10-01T12:07:00.000Z',
      },
    }, 201));
    final l10n = AppLocalizations.of(tester.element(currentField))!;
    await _pumpUntil(
      tester,
      () =>
          tester.widget<TextField>(currentField).enabled == true &&
          find.text(l10n.postDetailCommentAddedToast).evaluate().isNotEmpty,
    );
    expect(tester.widget<TextField>(currentField).controller!.text, '@Maja ');
    expect(find.text('Replying to Maja'), findsOneWidget);
    expect(backend.commentBodies[1], contains('parent-comment-a'));
    expect(backend.commentBodies[1], contains('@Maja'));

    await tester.tap(send);
    await _pumpUntil(tester, () => backend.commentRequests == 3);
    expect(backend.commentBodies.last, contains('parent-comment-a'));
    expect(backend.commentBodies.last, contains('@Maja'));
    await _pumpUntil(
      tester,
      () => RecordPageMemory.of(ShareEntityType.post, 'post-1').draft == null,
    );

    final failureGate = Completer<http.Response>();
    backend.nextCommentResponse = failureGate;
    RecordPageMemory.of(ShareEntityType.post, 'post-1').write(
      text: 'Failure kept on the other page',
      replyToCommentId: null,
      replyToAuthorName: null,
    );
    await tester.tap(send);
    await _pumpUntil(tester, () => backend.commentRequests == 4);
    Navigator.of(tester.element(find.byType(PostDetailScreen))).pop();
    await tester.pumpAndSettle();
    failureGate.complete(http.Response('{}', 500,
        headers: const {'content-type': 'application/json'}));
    await _pumpUntil(
      tester,
      () =>
          find.text(l10n.postDetailAddCommentFailedToast).evaluate().length ==
          1,
    );
    expect(find.text('Failure kept on the other page'), findsOneWidget);
    expect(find.text(l10n.postDetailAddCommentFailedToast), findsOneWidget,
        reason: 'the page left behind says the failure once');

    final nextPage = tester.element(find.byType(PostDetailScreen));
    Navigator.of(nextPage).push(MaterialPageRoute<void>(
      builder: (_) => const PostDetailScreen(postId: 'post-1'),
    ));
    await _pumpUntil(
      tester,
      () => find.byType(PostDetailScreen).evaluate().length == 2,
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    final unconfirmedGate = Completer<http.Response>();
    backend.nextCommentResponse = unconfirmedGate;
    RecordPageMemory.of(ShareEntityType.post, 'post-1').write(
      text: 'Possibly delivered',
      replyToCommentId: null,
      replyToAuthorName: null,
    );
    await tester.tap(send);
    await _pumpUntil(tester, () => backend.commentRequests == 5);
    Navigator.of(tester.element(find.byType(PostDetailScreen))).pop();
    await tester.pumpAndSettle();
    unconfirmedGate.complete(http.Response('{}', 504,
        headers: const {'content-type': 'application/json'}));
    final receiverL10n =
        AppLocalizations.of(tester.element(find.byType(PostDetailScreen)))!;
    await _pumpUntil(
      tester,
      () =>
          find
              .text(receiverL10n.postDetailCommentSendUnconfirmed)
              .evaluate()
              .length ==
          1,
    );
    expect(
        find.text(receiverL10n.postDetailAddCommentFailedToast), findsNothing);
    expect(backend.commentRequests, 5,
        reason: 'an uncertain acknowledgement never starts a second write');
    expect(
      RecordPageMemory.of(ShareEntityType.post, 'post-1').takeUnsaidFailure(),
      isNull,
      reason: 'the receiving page consumes the unconfirmed notice once',
    );
  });
}
