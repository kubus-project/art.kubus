import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guest entry points into Community must meet the contextual account gate at
/// the point of entry, and every gated like or comment must carry its intent
/// so it can be continued after sign-in. The screens are too provider-heavy
/// for a cheap widget test, so the wiring is guarded at source level here;
/// the gate, continuation and executor behaviour are covered by widget and
/// unit tests next to this one.
void main() {
  String read(String path) =>
      File(path).readAsStringSync().replaceAll('\r\n', '\n');

  /// Body of the first member declared with [signature], up to the first line
  /// that closes it at [indent] (two spaces for members of a class or part
  /// extension, four for a closure declared inside a method).
  String memberBody(String source, String signature, {int indent = 2}) {
    final start = source.indexOf(signature);
    expect(start, isNonNegative, reason: signature);
    final closing = '\n${' ' * indent}}\n';
    final end = source.indexOf(closing, start);
    expect(end, isNonNegative, reason: 'no closing brace for $signature');
    return source.substring(start, end);
  }

  const mobileFeed =
      'lib/screens/community/community_screen_parts/community_screen_p2.dart';
  const mobileFeedLike =
      'lib/screens/community/community_screen_parts/community_screen_p4.dart';
  const postDetail = 'lib/screens/community/post_detail_screen.dart';
  const sharedLike = 'lib/utils/community_post_navigation.dart';
  const groupFeed = 'lib/screens/community/group_feed_screen.dart';
  const desktopFeedParts =
      'lib/screens/desktop/community/desktop_community_screen_parts/';
  const desktopFeedP2 = '${desktopFeedParts}desktop_community_screen_p2.dart';
  const desktopFeedP3 = '${desktopFeedParts}desktop_community_screen_p3.dart';
  const desktopFeedP4 = '${desktopFeedParts}desktop_community_screen_p4.dart';
  const desktopBoard = '${desktopFeedParts}desktop_feed.dart';
  const inlineComments = 'lib/widgets/community/community_inline_comments.dart';
  const messages = 'lib/screens/community/messages_screen.dart';

  group('post likes carry their intent', () {
    for (final entry in <(String, String, String)>[
      (sharedLike, 'static Future<void> like(', 'shared'),
      (postDetail, 'Future<void> _toggleLike()', 'post detail'),
    ]) {
      test('${entry.$3} like is gated as a post like', () {
        final body = memberBody(read(entry.$1), entry.$2);
        expect(body, contains('ContextualAuthGate()'), reason: entry.$3);
        expect(body, contains('PendingActionType.like'), reason: entry.$3);
        expect(body, contains('PendingActionTargetType.post'),
            reason: entry.$3);
        expect(body, contains('targetId:'), reason: entry.$3);
      });
    }

    test('every feed likes through the shared like', () {
      for (final feed in [mobileFeedLike, desktopFeedP3, groupFeed]) {
        expect(read(feed), contains('CommunityPostNavigation.like('),
            reason: feed);
        expect(read(feed), isNot(contains('.togglePostLike(')), reason: feed);
      }
    });
  });

  group('a feed like returns the visitor to the feed', () {
    for (final entry in <(String, String, String)>[
      (mobileFeedLike, 'void _toggleLike(CommunityPost post)', 'mobile feed'),
      (desktopFeedP3, 'Future<void> _togglePostLike(', 'desktop feed'),
    ]) {
      test('${entry.$3} like gate returns to /community, not the post', () {
        final body = memberBody(read(entry.$1), entry.$2);
        expect(body, contains("returnRoute: '/community'"), reason: entry.$3);
        expect(body, isNot(contains("returnRoute: '/p/")), reason: entry.$3);
      });
    }
  });

  group('inline comments meet the gate before they are sent', () {
    test('both feeds send through the one shared thread', () {
      for (final feed in <String>[mobileFeed, desktopFeedP3]) {
        expect(read(feed), contains('CommunityInlineComments.forPost('),
            reason: feed);
        expect(read(feed), isNot(contains('.addComment(')), reason: feed);
      }
    });

    test('the shared inline comment submit is gated', () {
      final body = memberBody(
        read(inlineComments),
        'Future<void> submitInlineComment() async {',
        indent: 4,
      );
      expect(body, contains('ContextualAuthGate()'));
      expect(body, contains('PendingActionType.comment'));
      expect(body.indexOf('ensureAuthenticated('),
          lessThan(body.indexOf('addComment(')));
    });
  });

  group('desktop composer opens only through the compose gate', () {
    final parts = Directory(desktopFeedParts)
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .map((file) => read(file.path))
        .join('\n');

    test('the composer dialog is opened from one gated helper only', () {
      final p2 = read(desktopFeedP2);
      // One declaration of the flag setter, inside the helper that opens it.
      expect(RegExp(r'_showComposeDialog\s*=\s*true').allMatches(parts),
          hasLength(1));
      final opener = memberBody(p2, 'void _openComposeDialog()');
      expect(opener, contains('_showComposeDialog = true'));
      final gate = memberBody(p2, 'Future<void> _requestComposer(');
      expect(gate, contains('ensureCommunityComposeAccess('));
      expect(gate,
          contains('if (!allowed || !mounted || !fence.isCurrent) return;'));
      expect(gate.indexOf('ensureCommunityComposeAccess('),
          lessThan(gate.indexOf('open();')));
      expect(gate.indexOf('if (!allowed'), lessThan(gate.indexOf('open();')));
    });

    test('every desktop compose option goes through the gate', () {
      final controls = memberBody(read(desktopBoard), 'Widget _controls(')
          .replaceAll(RegExp(r'\s+'), '');
      for (final intent in ['post', 'groupPost', 'artDrop', 'review']) {
        final opener =
            intent == 'artDrop' ? '_openArtDropComposer' : '_openComposeDialog';
        expect(
            controls,
            contains(
                '_requestComposer(intent:CommunityComposeIntent.$intent,open:$opener'));
      }
      expect(controls, isNot(contains('_showComposeDialog=true')));
      expect(controls, isNot(contains('_openComposeDialog()')));
      expect(controls, isNot(contains('_openArtDropComposer()')));
    });

    test('New group in the rail goes through the gate', () {
      final rail = memberBody(read(desktopBoard), 'Widget _rail(')
          .replaceAll(RegExp(r'\s+'), '');
      expect(rail,
          contains('l.desktopCommunityNewGroup,()=>_requestCreateGroup()'));

      // The form is opened from the gated helper only, after its refusal.
      expect(RegExp(r'CommunityGroupCreation\.open\(').allMatches(parts),
          hasLength(1));
      expect(parts, isNot(contains('CommunityGroupForm(')));
      final gate =
          memberBody(read(desktopFeedP2), 'Future<void> _requestCreateGroup()');
      expect(gate, contains('ensureAuthenticated('));
      expect(gate,
          contains('if (!allowed || !mounted || !fence.isCurrent) return;'));
      expect(gate.indexOf('if (!allowed'),
          lessThan(gate.indexOf('CommunityGroupCreation.open(')));
    });

    test('the inline composer expands only through the gate', () {
      final p4 = read(desktopFeedP4);
      final prompt = memberBody(read(desktopBoard), 'Widget _composer(');
      expect(prompt, contains('onComposer: _toggleComposerExpansion'));
      expect(
        prompt,
        isNot(contains('_isComposerExpanded = !_isComposerExpanded')),
      );
      expect(
        memberBody(p4, 'Future<void> _toggleComposerExpansion()'),
        contains('_requestComposerExpansion('),
      );
      final gate = memberBody(p4, 'Future<void> _requestComposerExpansion(');
      expect(gate, contains('ensureCommunityComposeAccess('));
      expect(gate,
          contains('if (!allowed || !mounted || !fence.isCurrent) return;'));
      expect(gate.indexOf('if (!allowed'),
          lessThan(gate.indexOf('beforeOpen?.call()')));
      expect(gate.indexOf('beforeOpen?.call()'),
          lessThan(gate.indexOf('_isComposerExpanded = true')));
      expect(RegExp(r'_isComposerExpanded\s*=\s*true').allMatches(parts),
          hasLength(1));
    });

    test('the sidebar and share-launched composer open through the gate', () {
      final share = memberBody(
          read(desktopFeedP3), 'void _maybeHandleComposerOpenRequest(');
      final tag = memberBody(read(desktopBoard), 'Widget _tagRow(');
      for (final entry in [share, tag]) {
        expect(entry, contains('_requestComposerExpansion(beforeOpen:'));
        expect(entry, isNot(contains('_isComposerExpanded = true')));
      }
      expect(tag.indexOf('_requestComposerExpansion('),
          lessThan(tag.indexOf('hub.addTag(tag)')));
    });

    test('resuming a composer request reopens the same surface', () {
      final p2 = read(desktopFeedP2);
      final resume = memberBody(p2, 'void _resumeComposeIntent(');
      expect(resume, contains('_openComposeDialog'));
      expect(resume, contains('_requestComposerExpansion'));
    });
  });

  group('chat and conversation creation are gated at entry', () {
    test('mobile new conversation asks for an account before the dialog', () {
      final body = memberBody(
        read(messages),
        'Future<void> _startConversation() async {',
      );
      expect(body, contains('ensureCommunityComposeAccess('));
      expect(body, contains('CommunityComposeIntent.startChat'));
      expect(body.indexOf('ensureCommunityComposeAccess('),
          lessThan(body.indexOf('showKubusDialog')));
    });

    test('desktop has no second way to create a conversation', () {
      // The desktop panel is gone: desktop opens the same page, whose gate is
      // checked above.
      expect(read(desktopFeedP4), isNot(contains('createConversation')));
      expect(read(desktopFeedP4), contains('MessagesScreen('));
    });
  });

  group('review follow-ups', () {
    test('a comment typed before sign-in is kept for the journey', () {
      for (final entry in <(String, String, int)>[
        (postDetail, 'Future<void> _submitComment() async {', 2),
        (inlineComments, 'Future<void> submitInlineComment() async {', 4),
      ]) {
        final body = memberBody(read(entry.$1), entry.$2, indent: entry.$3);
        expect(body, contains('rememberCommentDraftForAuth('),
            reason: entry.$1);
        expect(body, contains('draftText: text'), reason: entry.$1);
        expect(body, contains('replyToCommentId: parentId'), reason: entry.$1);
        expect(body, contains('replyToAuthorName:'), reason: entry.$1);
        expect(body, contains('parent?.authorName'), reason: entry.$1);
      }
      // A sent comment clears the draft, so it cannot come back on a later
      // visit. The thread both feeds share clears it in its submit path too.
      expect(
        memberBody(read(postDetail), 'Future<void> _submitComment() async {'),
        contains('takeCommentDraftForAuth('),
      );
      expect(
        read(inlineComments),
        contains('takeCommentDraftForAuth('),
      );
    });

    test('a restored settled intent is taken only once the post is shown', () {
      final body = memberBody(
        read(postDetail),
        'void _onPendingActionsChanged() {',
      );
      expect(
        body.indexOf('if (post == null) return;'),
        lessThan(body.indexOf('takeSettled()')),
        reason: 'taking first drops the follow-up while the post is loading',
      );
    });

    test('chat creation requires the same scope as the profile message button',
        () {
      // The chat gate runs through the shared compose helper, which requires
      // the participant scope; the helper itself is the one place that names it.
      expect(
        read('lib/widgets/community/community_compose_intent_resumer.dart'),
        contains('ProtectedActionRequirements.participant'),
      );
    });

    test('an art drop resumes with its attachment guidance', () {
      final p2 = read(desktopFeedP2);
      expect(
        memberBody(p2, 'void _resumeComposeIntent('),
        contains('_openArtDropComposer'),
      );
      expect(
        memberBody(p2, 'void _openArtDropComposer()'),
        contains('_showARAttachmentInfo()'),
      );
    });
  });
}
