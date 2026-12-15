import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api implements BackendApiService {
  int commentReads = 0;

  @override
  Future<List<Comment>> getComments({
    required String postId,
    int page = 1,
    int limit = 50,
    bool allowSnapshot = true,
    void Function()? onSnapshot,
  }) async {
    commentReads++;
    return [
      Comment(id: 'comment', content: 'Reply', timestamp: DateTime.utc(2026)),
    ];
  }

  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const [],
    Iterable<String> commentIds = const [],
    Iterable<String> artworkIds = const [],
  }) async =>
      const CommunityInteractionStateBatch();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.resetForTesting();
  });
  tearDown(AccountIdentity.resetForTesting);

  test('guest thread clears on sign-in and performs one first read', () async {
    final api = _Api();
    final comments = CommunityCommentsProvider(api: api);
    addTearDown(comments.dispose);

    await comments.loadComments('post');
    expect(api.commentReads, 1);
    expect(comments.commentsForPost('post'), hasLength(1));

    AccountIdentity.setAccountKey('account-b');
    expect(comments.commentsForPost('post'), isEmpty);

    await comments.loadComments('post');
    expect(api.commentReads, 2);
    expect(comments.commentsForPost('post'), hasLength(1));
  });
}
