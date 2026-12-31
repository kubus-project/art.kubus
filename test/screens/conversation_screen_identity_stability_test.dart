import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/models/resolved_conversation_participant.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/account_session_fixture.dart';

void main() {
  // A signed-in surface has a live session behind its held profile.
  setUp(() => AccountSessionFixture.start(accountId: 'test-account'));
  tearDown(AccountSessionFixture.end);

  ChatMessage message({
    String id = 'm1',
    String wallet = '0x1234567890abcdef1234567890abcdef12345678',
    String? displayName,
    String? avatar,
    String text = 'hello',
  }) {
    return ChatMessage(
      id: id,
      conversationId: 'c1',
      senderWallet: wallet,
      senderDisplayName: displayName,
      senderAvatar: avatar,
      message: text,
      createdAt: DateTime(2026, 1, 1, 12),
    );
  }

  final conversation = Conversation(
    id: 'c1',
    memberProfiles: [
      ConversationMemberProfile(
        wallet: '0x1234567890abcdef1234567890abcdef12345678',
        displayName: 'Snapshot Sender',
        avatarUrl: 'https://example.test/a.png',
      ),
    ],
  );

  test(
      'Conversation participant snapshot seeds sender display name before profile hydration',
      () {
    final provider = ChatProvider();
    addTearDown(provider.dispose);

    provider.seedConversationParticipants(conversation);
    final resolved = provider.resolveParticipantForMessage(
      message: message(),
      conversation: conversation,
    );

    expect(resolved.stableDisplayLabel, 'Snapshot Sender');
    expect(resolved.avatarUrl, 'https://example.test/a.png');
  });

  test('A conversation shows the handle the server gave, and none it did not',
      () {
    const wallet = '0x1234567890abcdef1234567890abcdef12345678';
    String? handleOf(Map<String, dynamic> member) {
      final provider = ChatProvider();
      addTearDown(provider.dispose);
      final read = Conversation.fromJson({
        'id': 'c1',
        'memberProfiles': [member],
      });
      provider.seedConversationParticipants(read);
      final seeded = provider.resolveParticipantForMessage(
        message: message(),
        conversation: read,
      );
      return seeded.username;
    }

    // "Ana Umetnica" is not "@anaumetnica": that may be somebody else.
    expect(handleOf({'wallet_address': wallet, 'display_name': 'Ana Umetnica'}),
        isNull);
    expect(
        handleOf({
          'wallet_address': wallet,
          'display_name': 'Ana Umetnica',
          'username': 'ana.kos',
        }),
        'ana.kos');
  });

  test('Message row key remains stable when participant displayName hydrates',
      () {
    final before = message(displayName: 'Fallback');
    final after = message(displayName: 'Hydrated Sender');

    expect(conversationMessageRowKey(before), conversationMessageRowKey(after));
  });

  test('Message row key remains stable when avatar hydrates', () {
    final before = message(avatar: null);
    final after = message(avatar: 'https://example.test/avatar.png');

    expect(conversationMessageRowKey(before), conversationMessageRowKey(after));
  });

  test(
      'Hydrating participant metadata does not remove/recreate message row identity',
      () {
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    final chatMessage = message(displayName: 'Snapshot Sender');

    provider.seedMessageParticipants([chatMessage]);
    final keyBefore = conversationMessageRowKey(chatMessage);
    provider.upsertParticipantIdentity(
      const ResolvedConversationParticipant(
        identityKey: '0x1234567890abcdef1234567890abcdef12345678',
        walletAddress: '0x1234567890abcdef1234567890abcdef12345678',
        displayName: 'Hydrated Sender',
        source: ParticipantIdentitySource.profileHydration,
      ),
    );
    final keyAfter = conversationMessageRowKey(chatMessage);

    expect(keyAfter, keyBefore);
  });

  test('Message presentation uses ChatProvider label over message snapshot',
      () {
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    final chatMessage = message(displayName: 'Legacy Snapshot');

    provider.upsertParticipantIdentity(
      const ResolvedConversationParticipant(
        identityKey: '0x1234567890abcdef1234567890abcdef12345678',
        walletAddress: '0x1234567890abcdef1234567890abcdef12345678',
        displayName: 'Provider Sender',
        avatarUrl: 'https://example.test/provider.png',
        source: ParticipantIdentitySource.profileHydration,
      ),
    );

    final presentation = resolveMessagePresentationForTesting(
      message: chatMessage,
      conversation: conversation,
      chatProvider: provider,
    );

    expect(presentation.senderLabel, 'Provider Sender');
    expect(presentation.senderAvatarUrl, 'https://example.test/provider.png');
    expect(presentation.rowKey, conversationMessageRowKey(chatMessage));
  });

  test(
      'Participant hydration updates presentation label without changing row key',
      () {
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    final chatMessage = message(displayName: null, avatar: null);

    final before = resolveMessagePresentationForTesting(
      message: chatMessage,
      conversation: Conversation(id: 'c1'),
      chatProvider: provider,
    );

    provider.upsertParticipantIdentity(
      const ResolvedConversationParticipant(
        identityKey: '0x1234567890abcdef1234567890abcdef12345678',
        walletAddress: '0x1234567890abcdef1234567890abcdef12345678',
        displayName: 'Hydrated Sender',
        avatarUrl: 'https://example.test/hydrated.png',
        source: ParticipantIdentitySource.profileHydration,
      ),
    );

    final after = resolveMessagePresentationForTesting(
      message: chatMessage,
      conversation: Conversation(id: 'c1'),
      chatProvider: provider,
    );

    expect(before.senderLabel, '0x1234...5678');
    expect(after.senderLabel, 'Hydrated Sender');
    expect(after.senderAvatarUrl, 'https://example.test/hydrated.png');
    expect(after.rowKey, before.rowKey);
  });

  test('Fallback wallet label remains stable before profile hydration', () {
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    final resolved = provider.resolveParticipantForMessage(
      message: message(),
      conversation: Conversation(id: 'c1'),
    );

    expect(resolved.stableDisplayLabel, '0x1234...5678');
  });

  test('Opening conversation seeds sender once, not once per bubble', () {
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    final messages = [
      message(id: 'm1'),
      message(id: 'm2', text: 'second'),
      message(id: 'm3', text: 'third'),
    ];

    provider.seedMessageParticipants(messages);

    expect(provider.participantIdentitySnapshot.length, 1);
  });

  test('Non-renderable messages still do not render', () {
    final empty = message(text: '');

    expect(empty.isRenderable, isFalse);
  });

  test(
      'Walletless message is own only when its sender is the signed-in account',
      () {
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    const me = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    const other = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
    ChatMessage walletless(String senderUserId) => ChatMessage(
          id: 'm-$senderUserId',
          conversationId: 'c1',
          senderWallet: '',
          senderUserId: senderUserId,
          message: 'hello',
          createdAt: DateTime(2026, 1, 1, 12),
        );

    bool isMineFor(ChatMessage candidate) =>
        resolveMessagePresentationForTesting(
          message: candidate,
          conversation: Conversation(id: 'c1'),
          chatProvider: provider,
          currentUserId: me,
        ).isMine;

    expect(isMineFor(walletless(me)), isTrue);
    expect(isMineFor(walletless(other)), isFalse);
  });

  group('own-message presentation through the profile-backed screen wiring',
      () {
    const profileRowId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
    const accountId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    const otherAccountId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    tearDown(AccountIdentity.resetForTesting);

    UserProfile profile({
      required String id,
      String? userId,
      String walletAddress = '',
    }) {
      return UserProfile(
        id: id,
        userId: userId,
        walletAddress: walletAddress,
        username: 'me',
        displayName: 'Me',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
    }

    ChatMessage walletless(String senderUserId) => ChatMessage(
          id: 'm-$senderUserId',
          conversationId: 'c1',
          senderWallet: '',
          senderUserId: senderUserId,
          message: 'hello',
          createdAt: DateTime(2026, 1, 1, 12),
        );

    test(
        'walletless own message is mine when the profile row id differs from the account id',
        () {
      AccountSessionFixture.start(accountId: accountId);
      final chatProvider = ChatProvider();
      addTearDown(chatProvider.dispose);
      final profileProvider = ProfileProvider()
        ..setCurrentUser(profile(id: profileRowId, userId: accountId));
      addTearDown(profileProvider.dispose);

      bool isMineFor(ChatMessage candidate) =>
          resolveMessagePresentationForProfile(
            message: candidate,
            conversation: Conversation(id: 'c1'),
            chatProvider: chatProvider,
            profileProvider: profileProvider,
          ).isMine;

      expect(isMineFor(walletless(accountId)), isTrue);
      expect(isMineFor(walletless(otherAccountId)), isFalse);
    });

    test('an own message is mine before the profile has arrived', () {
      AccountSessionFixture.start(accountId: accountId);
      final chatProvider = ChatProvider();
      addTearDown(chatProvider.dispose);
      final profileProvider = _ArrivingProfileProvider();
      addTearDown(profileProvider.dispose);

      bool isMineFor(ChatMessage candidate) =>
          resolveMessagePresentationForProfile(
            message: candidate,
            conversation: Conversation(id: 'c1'),
            chatProvider: chatProvider,
            profileProvider: profileProvider,
          ).isMine;

      ChatMessage withWallet(String senderUserId) => ChatMessage(
            id: 'sent-with-a-wallet',
            conversationId: 'c1',
            senderWallet: '0x1234567890abcdef1234567890abcdef12345678',
            senderUserId: senderUserId,
            message: 'hello',
            createdAt: DateTime(2026, 1, 1, 12),
          );

      expect(profileProvider.currentUser, isNull);
      expect(isMineFor(walletless(accountId)), isTrue);
      expect(isMineFor(walletless(otherAccountId)), isFalse);
      expect(isMineFor(withWallet(accountId)), isTrue);
      expect(isMineFor(withWallet(otherAccountId)), isFalse);

      // A guest owns nothing, whatever the session still says.
      profileProvider.arriving = false;
      expect(isMineFor(walletless(accountId)), isFalse);
    });

    test('wallet account without user ids still owns its wallet messages', () {
      const wallet = '0x1234567890abcdef1234567890abcdef12345678';
      AccountSessionFixture.start(accountId: 'test-account', wallet: wallet);
      final chatProvider = ChatProvider();
      addTearDown(chatProvider.dispose);
      final profileProvider = ProfileProvider()
        ..setCurrentUser(profile(id: wallet, walletAddress: wallet));
      addTearDown(profileProvider.dispose);

      final mine = resolveMessagePresentationForProfile(
        message: message(),
        conversation: Conversation(id: 'c1'),
        chatProvider: chatProvider,
        profileProvider: profileProvider,
      );

      expect(mine.isMine, isTrue);
    });
  });
}

class _ArrivingProfileProvider extends ProfileProvider {
  bool arriving = true;

  @override
  bool get isAccountArriving => arriving;

  @override
  bool get isAccountUnread => false;
}
