import 'dart:async';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/community_subject.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/utils/community_post_navigation.dart';
import 'package:art_kubus/widgets/community/community_inline_comments.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/post_like_settlement.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

CommunityPost _post({
  String id = 'post-1',
  List<CommunitySubjectRef> subjects = const <CommunitySubjectRef>[],
  String? subjectType,
  String? subjectId,
}) =>
    CommunityPost(
      id: id,
      content: 'Post $id',
      timestamp: DateTime.utc(2026, 12, 1),
      subjects: subjects,
      subjectType: subjectType,
      subjectId: subjectId,
    );

class _InviteApi implements CollabApi {
  final List<String> responses = <String>[];
  bool failDecline = false;

  @override
  String? getAuthToken() => null;

  @override
  Future<CollabInvite?> inviteCollaborator(
    String entityType,
    String entityId,
    String invitedIdentifier,
    String role,
  ) async =>
      null;

  @override
  Future<List<CollabMember>> listCollaborators(
    String entityType,
    String entityId,
  ) async =>
      <CollabMember>[];

  @override
  Future<List<CollabInvite>> listMyCollabInvites() async => <CollabInvite>[];

  @override
  Future<void> acceptInvite(String inviteId) async {
    responses.add('accept:$inviteId');
  }

  @override
  Future<void> declineInvite(String inviteId) async {
    responses.add('decline:$inviteId');
    if (failDecline) throw StateError('decline failed');
  }

  @override
  Future<void> updateCollaboratorRole(
    String entityType,
    String entityId,
    String memberUserId,
    String role,
  ) async {}

  @override
  Future<void> removeCollaborator(
    String entityType,
    String entityId,
    String memberUserId,
  ) async {}
}

class _InlineCommentsApi implements BackendApiService {
  final Completer<void> createStarted = Completer<void>();
  final Completer<Comment> createResponse = Completer<Comment>();
  String? createdPostId;
  String? createdContent;
  String? createdParentId;
  Comment? createdComment;
  int createCalls = 0;

  @override
  Future<List<Comment>> getComments({
    required String postId,
    int page = 1,
    int limit = 50,
    bool allowSnapshot = true,
    void Function()? onSnapshot,
  }) async =>
      <Comment>[
        Comment(
          id: 'comment-1',
          authorId: 'author-1',
          authorName: 'Ari',
          content: 'A reply target',
          timestamp: DateTime.utc(2026, 12, 1),
          replies: <Comment>[if (createdComment != null) createdComment!],
        ),
        Comment(
          id: 'comment-2',
          authorId: 'author-2',
          authorName: 'Bo',
          content: 'Another reply target',
          timestamp: DateTime.utc(2026, 12, 2),
        ),
      ];

  @override
  Future<Comment> createComment({
    required String postId,
    required String content,
    String? parentCommentId,
  }) async {
    createCalls += 1;
    createdPostId = postId;
    createdContent = content;
    createdParentId = parentCommentId;
    if (createCalls == 1) throw StateError('write refused');
    if (!createStarted.isCompleted) createStarted.complete();
    final created = await createResponse.future;
    createdComment = created;
    return created;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LikeApi implements BackendApiService {
  bool refuse = false;

  @override
  Future<int?> likePost(String postId) async =>
      refuse ? throw StateError('refused') : 1;

  @override
  Future<int?> unlikePost(String postId) async => 0;

  @override
  Future<void> trackAnalyticsEvent({
    required String eventType,
    String? postId,
    String? targetType,
    String? targetId,
    String? eventCategory,
    Map<String, dynamic>? metadata,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('subject provider primes multi and legacy references from real posts',
      () {
    final provider = CommunitySubjectProvider();
    addTearDown(provider.dispose);
    final post = _post(subjects: const <CommunitySubjectRef>[
      CommunitySubjectRef(type: 'ArTwOrK', id: 'a1', title: 'First artwork'),
      CommunitySubjectRef(type: 'unknown-kind', id: 'u1', title: 'Unknown'),
      CommunitySubjectRef(type: '', id: 'bad'),
    ]);
    final legacy = _post(
      id: 'post-2',
      subjectType: 'COLLECTION',
      subjectId: 'c1',
    );

    provider.primeFromPosts(<CommunityPost>[post, legacy]);

    expect(
        subjectRefsFromPost(post).map((ref) => ref.id), <String>['a1', 'u1']);
    expect(
      provider
          .previewFor(const CommunitySubjectRef(type: 'artwork', id: 'a1'))
          ?.title,
      'First artwork',
    );
    expect(subjectRefsFromPost(legacy).single.normalizedType, 'collection');
    expect(subjectRefsFromPost(legacy).single.id, 'c1');
  });

  test('feed like settlement keeps identity copies and publishes each once',
      () {
    final first = _post();
    final repeated = _post(id: 'post-1');
    final interactions = CommunityInteractionsProvider();
    addTearDown(interactions.dispose);
    final copies = feedCopiesOf(
      'post-1',
      <List<CommunityPost>>[
        <CommunityPost>[first, first],
        <CommunityPost>[repeated],
      ],
    ).toList(growable: false);

    expect(copies, <CommunityPost>[first, repeated]);
    applyFeedLike(copies, null, interactions.applyServerPostState);
    expect(first.isLiked, isTrue);
    expect(repeated.isLiked, isTrue);
    expect(first.likeCount, 1);
    expect(repeated.likeCount, 1);

    applyFeedLike(
      copies,
      (isLiked: true, likeCount: 7),
      interactions.applyServerPostState,
    );
    expect(interactions.cachedPostState('post-1')?.likeCount, 7);
    expect(first.likeCount, 7);
    expect(repeated.likeCount, 7);
  });

  test('invite response dispatch preserves accept and decline failures',
      () async {
    final api = _InviteApi();
    final provider = CollabProvider(api: api);
    addTearDown(provider.dispose);

    await provider.acceptInvite('invite-a');
    expect(api.responses, <String>['accept:invite-a']);

    api.failDecline = true;
    await expectLater(
      provider.declineInvite('invite-b'),
      throwsA(isA<StateError>()),
    );
    expect(api.responses, <String>['accept:invite-a', 'decline:invite-b']);
    expect(provider.error, contains('decline failed'));
  });

  test('profile binding detaches the old listener and ignores same binding',
      () {
    final first = ProfileProvider();
    final second = ProfileProvider();
    final binding = ProfileBinding();
    addTearDown(() {
      binding.dispose();
      first.dispose();
      second.dispose();
    });
    var firstChanges = 0;
    var secondChanges = 0;

    binding.replace(first, () => firstChanges++);
    binding.replace(first, () => firstChanges++);
    binding.replace(second, () => secondChanges++);
    first.notifyListeners();
    second.notifyListeners();

    expect(firstChanges, 1);
    expect(secondChanges, 2);
    expect(binding.provider, same(second));
  });

  testWidgets('inline reply keeps the live comment target and mention draft',
      (tester) async {
    final post = _post();
    final backend = BackendApiService()..setAuthTokenForTesting('test-session');
    addTearDown(() => backend.setAuthTokenForTesting(null));
    final api = _InlineCommentsApi();
    final comments = CommunityCommentsProvider(api: api);
    final hub = CommunityHubProvider();
    final controller = TextEditingController();
    addTearDown(comments.dispose);
    addTearDown(hub.dispose);
    addTearDown(controller.dispose);
    await comments.loadComments(post.id);
    late CommunityInlineComments inline;
    String? replyId;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CommunityCommentsProvider>.value(
            value: comments,
          ),
          ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              inline = CommunityInlineComments.forPost(
                context,
                post,
                sourceScreen: 'community_feed',
                controller: controller,
                replyId: () => replyId,
                setReplyId: (value) => replyId = value,
                onToggle: () {},
                isCurrent: () => true,
              );
              return Scaffold(body: inline);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final firstTarget = comments.commentById(post.id, 'comment-1')!;
    final nextTarget = comments.commentById(post.id, 'comment-2')!;
    inline.onReply(firstTarget);
    controller.text = '  first draft  ';
    inline.onSubmit();
    await tester.pumpAndSettle();

    expect(api.createCalls, 1);
    expect(api.createdPostId, post.id);
    expect(api.createdContent, 'first draft');
    expect(api.createdParentId, 'comment-1');
    expect(replyId, 'comment-1');
    expect(controller.text, '  first draft  ');

    controller.text = 'second draft';
    inline.onSubmit();
    await tester.pump();
    expect(api.createStarted.isCompleted, isTrue);
    inline.onReply(nextTarget);
    expect(replyId, 'comment-2');
    // Typed words stay as they are; only an empty field takes the name.
    expect(controller.text, 'second draft');
    expect(controller.selection.baseOffset, controller.text.length);
    controller.text = 'newer draft while sending';
    api.createResponse.complete(Comment(
      id: 'comment-sent',
      authorId: 'author-me',
      authorName: 'Me',
      content: 'second draft',
      parentCommentId: 'comment-1',
      timestamp: DateTime.utc(2026, 12, 3),
    ));
    await tester.pumpAndSettle();

    expect(api.createCalls, 2);
    expect(api.createdParentId, 'comment-1');
    expect(replyId, 'comment-2');
    expect(controller.text, 'newer draft while sending');
    expect(post.commentCount, 3);
  });

  testWidgets('a failed inline comment says nothing once its post has left',
      (tester) async {
    final post = _post();
    final backend = BackendApiService()..setAuthTokenForTesting('test-session');
    addTearDown(() => backend.setAuthTokenForTesting(null));
    final api = _InlineCommentsApi();
    final comments = CommunityCommentsProvider(api: api);
    final hub = CommunityHubProvider();
    final controller = TextEditingController(text: 'words');
    addTearDown(comments.dispose);
    addTearDown(hub.dispose);
    addTearDown(controller.dispose);
    await comments.loadComments(post.id);
    late CommunityInlineComments inline;
    var shown = true;

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<CommunityCommentsProvider>.value(
            value: comments),
        ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (context) {
          inline = CommunityInlineComments.forPost(
            context,
            post,
            sourceScreen: 'community_feed',
            controller: controller,
            replyId: () => null,
            setReplyId: (_) {},
            onToggle: () {},
            isCurrent: () => shown,
          );
          return Scaffold(body: inline);
        }),
      ),
    ));
    await tester.pumpAndSettle();
    // The first write is refused and said; the second is held and then fails.
    inline.onSubmit();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(TextField)))
        .removeCurrentSnackBar();
    controller.text = 'second';
    inline.onSubmit();
    await tester.pump();
    shown = false;
    api.createResponse.completeError(StateError('refused'));
    await tester.pumpAndSettle();

    expect(api.createCalls, 2);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the account question keeps only the sent words of a live post',
      (tester) async {
    final post = _post();
    final comments = CommunityCommentsProvider(api: _InlineCommentsApi());
    final hub = CommunityHubProvider();
    final controller = TextEditingController();
    addTearDown(comments.dispose);
    addTearDown(hub.dispose);
    addTearDown(controller.dispose);
    late CommunityInlineComments inline;
    var shown = true;

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<CommunityCommentsProvider>.value(
            value: comments),
        ChangeNotifierProvider<CommunityHubProvider>.value(value: hub),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        onGenerateRoute: (_) =>
            MaterialPageRoute<void>(builder: (_) => const SizedBox()),
        home: Builder(builder: (context) {
          inline = CommunityInlineComments.forPost(
            context,
            post,
            sourceScreen: 'community_feed',
            controller: controller,
            replyId: () => null,
            setReplyId: (_) {},
            onToggle: () {},
            isCurrent: () => shown,
          );
          return Scaffold(body: inline);
        }),
      ),
    ));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(TextField)))!;

    Future<String?> joinWhile(void Function() change) async {
      controller.text = 'sent words';
      inline.onSubmit();
      await tester.pumpAndSettle();
      change();
      await tester.tap(find.text(l10n.activationGateHaveAccount));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(SizedBox).last)).pop();
      await tester.pumpAndSettle();
      return hub.takeCommentDraftForAuth(post.id);
    }

    expect(
        await joinWhile(() => controller.text = 'typed later'), 'sent words');
    expect(await joinWhile(() => shown = false), isNull);
  });

  testWidgets('the shared post column inset is painted and pending is optional',
      (tester) async {
    PendingActionProvider? pending;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) {
          pending = readPendingActionsOrNull(context);
          return CustomScrollView(
            slivers: <Widget>[
              CommunityPostCard.onColumn(const Text('column row')),
            ],
          );
        },
      ),
    ));

    expect(pending, isNull);
    expect(find.text('column row'), findsOneWidget);
    final sliver = tester.widget<SliverToBoxAdapter>(
      find.byType(SliverToBoxAdapter),
    );
    final padding = sliver.child! as Padding;
    expect(
      padding.padding,
      const EdgeInsetsDirectional.only(
        start: CommunityPostCard.flatActionReach,
      ),
    );
  });

  testWidgets('shared post navigation opens likes and the exact map target',
      (tester) async {
    final mapRequests = MapDeepLinkProvider();
    addTearDown(mapRequests.dispose);
    var mapActivations = 0;
    var likeLoads = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChangeNotifierProvider<MapDeepLinkProvider>.value(
          value: mapRequests,
          child: DesktopShellScope(
            pushScreen: (_) {},
            popScreen: () {},
            navigateToRoute: (_) {},
            activateMap: () {
              mapActivations += 1;
              return true;
            },
            openNotifications: () {},
            openFunctionsPanel: (_, {content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: false,
            child: Builder(
              builder: (context) => Scaffold(
                body: Column(
                  children: [
                    TextButton(
                      onPressed: () => CommunityPostNavigation.showLikes(
                        context,
                        'post-1',
                        loader: () async {
                          likeLoads += 1;
                          return <CommunityLikeUser>[];
                        },
                      ),
                      child: const Text('likes'),
                    ),
                    TextButton(
                      onPressed: () => CommunityPostNavigation.openLocation(
                        context,
                        const CommunityLocation(lat: 46.0569, lng: 14.5058),
                      ),
                      child: const Text('location'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    await tester.tap(find.text('likes'));
    await tester.pumpAndSettle();
    expect(likeLoads, 1);
    expect(find.text(l10n.postDetailNoLikesTitle), findsOneWidget);
    Navigator.of(tester.element(find.byType(Scaffold))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('location'));
    expect(mapActivations, 1);
    final request = mapRequests.takeShellRequest();
    expect(request?.target.preferredPosition?.latitude, 46.0569);
    expect(request?.target.preferredPosition?.longitude, 14.5058);
    expect(request?.target.minZoom, 15);
  });

  testWidgets('a like, its removal and a refused one are each one sentence',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('signed-in');
    addTearDown(() => BackendApiService().setAuthTokenForTesting(null));
    final api = _LikeApi();
    final post = _post();
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => CommunityInteractionsProvider(api: api),
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => CommunityPostNavigation.like(context, post),
              child: const Text('like'),
            ),
          ),
        ),
      ),
    ));
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    for (final (refuse, sentence, liked) in [
      (false, l10n.postDetailPostLikedToast, true),
      (false, l10n.postDetailLikeRemovedToast, false),
      (true, l10n.communityToggleLikeFailedToast, false),
    ]) {
      api.refuse = refuse;
      await tester.tap(find.text('like'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(sentence), findsOneWidget);
      expect(post.isLiked, liked);
      ScaffoldMessenger.of(tester.element(find.byType(TextButton)))
          .clearSnackBars();
      await tester.pumpAndSettle();
    }
  });
}
