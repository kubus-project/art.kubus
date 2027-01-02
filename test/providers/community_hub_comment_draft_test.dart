import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('comment draft kept for the sign-in journey', () {
    test('is returned once for the post it was written on', () {
      final hub = CommunityHubProvider();
      hub.rememberCommentDraftForAuth(
        'post-1',
        'Lovely wall',
        replyToCommentId: 'comment-7',
        replyToAuthorName: 'Ana',
      );

      final restored = hub.takeCommentDraftContextForAuth('post-1');
      expect(restored?.text, 'Lovely wall');
      expect(restored?.replyToCommentId, 'comment-7');
      expect(restored?.replyToAuthorName, 'Ana');
      expect(hub.takeCommentDraftForAuth('post-1'), isNull);
    });

    test('keeps every word and emoji of a long comment', () {
      final hub = CommunityHubProvider();
      final text = '${'x' * 1999}\u{1F600}${'y' * 100}';
      hub.rememberCommentDraftForAuth('post-1', text);

      expect(hub.takeCommentDraftForAuth('post-1'), text);
    });

    test('is not handed to a different post', () {
      final hub = CommunityHubProvider();
      hub.rememberCommentDraftForAuth('post-1', 'Lovely wall');

      expect(hub.takeCommentDraftForAuth('post-2'), isNull);
      expect(hub.takeCommentDraftForAuth('post-1'), 'Lovely wall');
    });

    test('an abandoned draft expires instead of reappearing much later', () {
      final hub = CommunityHubProvider();
      hub.rememberCommentDraftForAuth('post-1', 'Lovely wall');

      expect(
        hub.takeCommentDraftForAuth('post-1', maxAge: Duration.zero),
        isNull,
      );
    });
  });
}
