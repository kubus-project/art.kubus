import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/models/community_subject.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/profile_screen_methods.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/utils/artwork_author_key.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/community/community_post_video_slide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _imageUrl = 'https://example.test/uploads/cursor-image.jpg';

Widget _app(Widget child) => ChangeNotifierProvider<CommunitySubjectProvider>(
      create: (_) => CommunitySubjectProvider(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: ThemeData(extensions: [KubusColorRoles.light]),
        home: Scaffold(body: Center(child: child)),
      ),
    );

bool _hasClickCursor(WidgetTester tester, Finder target) {
  final regions = <MouseRegion>[
    ...tester.widgetList<MouseRegion>(
      find.ancestor(of: target, matching: find.byType(MouseRegion)),
    ),
    ...tester.widgetList<MouseRegion>(
      find.descendant(of: target, matching: find.byType(MouseRegion)),
    ),
  ];
  return regions.any((region) => region.cursor == SystemMouseCursors.click);
}

CommunityPost _post({
  required String id,
  required String authorName,
  String content = 'A post.',
  CommunityLocation? location,
  CommunityGroupReference? group,
  List<CommunitySubjectRef> subjects = const <CommunitySubjectRef>[],
  String? postType,
  CommunityPost? originalPost,
  List<String> mediaUrls = const <String>[],
}) =>
    CommunityPost(
      id: id,
      authorName: authorName,
      content: content,
      timestamp: DateTime(2026, 12, 1, 12),
      location: location,
      group: group,
      subjects: subjects,
      postType: postType,
      originalPost: originalPost,
      mediaUrls: mediaUrls,
    );

class _CursorArtworkProvider extends ArtworkProvider {
  _CursorArtworkProvider(this.artworks);

  @override
  final List<Artwork> artworks;

  @override
  Future<void> loadArtworksForAuthor(
    ArtworkAuthorKey key, {
    bool force = false,
    bool includePrivateForWallet = true,
  }) async {}

  @override
  List<Artwork> publicArtworksForAuthor(ArtworkAuthorKey key) => artworks;

  @override
  String? authorListErrorFor(ArtworkAuthorKey key) => null;

  @override
  bool isLoading(String operation) => false;
}

class _AttachmentChatProvider extends ChatProvider {
  _AttachmentChatProvider({
    required this.url,
    required this.contentType,
    required this.fileName,
  });

  final String url;
  final String contentType;
  final String fileName;

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    final message = ChatMessage(
      id: 'cursor-attachment',
      conversationId: conversationId,
      senderWallet: '',
      senderDisplayName: 'Conversation participant',
      message: '',
      data: <String, dynamic>{
        'attachment': <String, dynamic>{
          'url': url,
          'filename': fileName,
          'contentType': contentType,
        },
      },
      createdAt: DateTime(2026, 12, 1, 12),
    );
    messages[conversationId] = <ChatMessage>[message];
    return <ChatMessage>[message];
  }

  @override
  Future<void> openConversation(String conversationId) async {}

  @override
  Future<void> markRead(String conversationId,
      {int? sessionGeneration}) async {}

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(
          String conversationId) async =>
      <Map<String, dynamic>>[];
}

Future<void> _pumpAttachmentScreen(
  WidgetTester tester, {
  required String url,
  required String contentType,
  required String fileName,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final chat = _AttachmentChatProvider(
    url: url,
    contentType: contentType,
    fileName: fileName,
  );
  final cache = CacheProvider();
  final profile = ProfileProvider();
  final theme = ThemeProvider();
  addTearDown(chat.dispose);
  addTearDown(cache.dispose);
  addTearDown(profile.dispose);
  addTearDown(theme.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ChangeNotifierProvider<CacheProvider>.value(value: cache),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<ThemeProvider>.value(value: theme),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: ConversationScreen(
          conversation: Conversation(id: 'cursor-conversation', title: 'Chat'),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  for (final create in [false, true]) {
    testWidgets('wallet link cursor on ${create ? "import" : "help"}',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await tester.binding.setSurfaceSize(const Size(1280, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(
              create: (_) => WalletProvider(deferInit: true)),
        ],
        child: _app(const DesktopConnectWalletScreen()),
      ));
      await tester.pumpAndSettle();
      if (create) {
        await tester.tap(find.text('Create a new wallet').first);
        await tester.pumpAndSettle();
      }
      final link = find.text(create ? 'Import it' : "What's WalletConnect?");
      expect(link, findsOneWidget);
      expect(_hasClickCursor(tester, link), isTrue);
    });
  }

  testWidgets('avatar cursor follows profile navigation, not prefetch',
      (tester) async {
    await tester.pumpWidget(_app(const AvatarWidget(
      wallet: 'cursor-avatar',
      showStatusIndicator: false,
      fetchMissingAvatar: false,
      enableProfileNavigation: true,
    )));
    expect(_hasClickCursor(tester, find.byType(AvatarWidget)), isTrue);

    await tester.pumpWidget(_app(const AvatarWidget(
      wallet: 'cursor-avatar',
      showStatusIndicator: false,
      fetchMissingAvatar: false,
      enableProfileNavigation: false,
    )));
    expect(_hasClickCursor(tester, find.byType(AvatarWidget)), isFalse);
  });

  testWidgets('post metadata cursor requires an available action and position',
      (tester) async {
    CommunityPost cardPost({required CommunityLocation location}) {
      return _post(
        id: 'metadata-cursor',
        authorName: 'Post author',
        location: location,
        group: const CommunityGroupReference(
          id: 'group-1',
          name: 'Art Circle',
        ),
        subjects: const <CommunitySubjectRef>[
          CommunitySubjectRef(
            type: 'artwork',
            id: 'art-9',
            title: 'Field of Light',
            subtitle: 'Maja Novak',
          ),
        ],
      );
    }

    CommunityPostCard card(
      CommunityPost post, {
      ValueChanged<CommunityLocation>? onOpenLocation,
      ValueChanged<CommunityGroupReference>? onOpenGroup,
      ValueChanged<CommunitySubjectPreview>? onOpenSubject,
    }) =>
        CommunityPostCard(
          post: post,
          accentColor: KubusColorRoles.light.active,
          onOpenPostDetail: (_) {},
          onOpenLocation: onOpenLocation,
          onOpenGroup: onOpenGroup,
          onOpenSubject: onOpenSubject,
        );

    await tester.pumpWidget(_app(card(
      cardPost(
        location: const CommunityLocation(
          name: 'Cukrarna',
          lat: 46.05,
          lng: 14.51,
        ),
      ),
      onOpenLocation: (_) {},
      onOpenGroup: (_) {},
      onOpenSubject: (_) {},
    )));

    expect(_hasClickCursor(tester, find.text('Cukrarna')), isTrue);
    expect(_hasClickCursor(tester, find.text('Art Circle')), isTrue);
    expect(_hasClickCursor(tester, find.text('Field of Light')), isTrue);

    await tester.pumpWidget(_app(card(
      cardPost(
        location: const CommunityLocation(
          name: 'Cukrarna',
          lat: 46.05,
          lng: 14.51,
        ),
      ),
    )));
    expect(_hasClickCursor(tester, find.text('Cukrarna')), isFalse);
    expect(_hasClickCursor(tester, find.text('Art Circle')), isFalse);
    expect(_hasClickCursor(tester, find.text('Field of Light')), isFalse);

    await tester.pumpWidget(_app(card(
      cardPost(
        location: const CommunityLocation(name: 'Cukrarna'),
      ),
      onOpenLocation: (_) {},
    )));
    expect(_hasClickCursor(tester, find.text('Cukrarna')), isFalse);
  });

  testWidgets('quoted post body opens while its nested author action remains',
      (tester) async {
    var postOpens = 0;
    var profileOpens = 0;
    final quoted = _post(
      id: 'quoted-post',
      authorName: 'Quoted Artist',
      content: 'A quoted body.',
    );
    final repost = _post(
      id: 'repost',
      authorName: 'Reposting Artist',
      content: 'Sharing this work.',
      postType: 'repost',
      originalPost: quoted,
    );

    await tester.pumpWidget(_app(CommunityPostCard(
      post: repost,
      accentColor: KubusColorRoles.light.active,
      onOpenPostDetail: (_) => postOpens++,
      onOpenProfileIdentity: (_) => profileOpens++,
    )));

    expect(_hasClickCursor(tester, find.text('A quoted body.')), isTrue);
    await tester.tap(find.text('A quoted body.'));
    await tester.pump();
    expect(postOpens, 1);

    await tester.tap(find.text('Quoted Artist'));
    await tester.pump();
    expect(profileOpens, 1);
  });

  testWidgets('media cursor appears for linked still images only',
      (tester) async {
    await tester.pumpWidget(_app(CommunityPostMediaCarousel(
      mediaUrls: const <String>[_imageUrl],
      onOpenMedia: () {},
    )));
    expect(
      _hasClickCursor(tester, find.byType(CommunityPostMediaCarousel)),
      isTrue,
    );

    await tester.pumpWidget(_app(const CommunityPostMediaCarousel(
      mediaUrls: <String>[_imageUrl],
    )));
    expect(
      _hasClickCursor(tester, find.byType(CommunityPostMediaCarousel)),
      isFalse,
    );

    await tester.pumpWidget(_app(CommunityPostMediaCarousel(
      mediaUrls: const <String>[_imageUrl, 'https://example.test/clip.mp4'],
      compact: true,
      onOpenMedia: () {},
    )));
    expect(
      _hasClickCursor(tester, find.byType(CommunityPostMediaCarousel)),
      isTrue,
    );

    await tester.pumpWidget(_app(CommunityPostMediaCarousel(
      mediaUrls: const <String>['https://example.test/clip.mp4'],
      compact: true,
      onOpenMedia: () {},
    )));
    final video = find.byType(CommunityPostVideoSlide);
    final videoAncestors = tester.widgetList<MouseRegion>(
      find.ancestor(of: video, matching: find.byType(MouseRegion)),
    );
    expect(
      videoAncestors.any(
        (region) => region.cursor == SystemMouseCursors.click,
      ),
      isFalse,
    );
  });

  testWidgets('profile artwork sheet uses a click cursor for openable work',
      (tester) async {
    final artworkProvider = _CursorArtworkProvider(<Artwork>[
      Artwork(
        id: 'cursor-artwork',
        title: 'Cursor artwork',
        artist: 'Test artist',
        description: '',
        position: const LatLng(0, 0),
        rewards: 0,
        createdAt: DateTime(2026, 12, 1),
      ),
    ]);
    final profileProvider = ProfileProvider();
    addTearDown(artworkProvider.dispose);
    addTearDown(profileProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ArtworkProvider>.value(value: artworkProvider),
          ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
          ChangeNotifierProvider<PlatformProvider>.value(
            value: PlatformProvider(),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => ProfileScreenMethods.showArtworks(
                  context,
                  authorKey: ArtworkAuthorKey.resolve(
                    walletAddress: 'cursor-author',
                  )!,
                ),
                child: const Text('Open artwork sheet'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open artwork sheet'));
    await tester.pumpAndSettle();

    expect(_hasClickCursor(tester, find.text('Cursor artwork')), isTrue);
  });

  testWidgets('conversation image attachments have a cursor; video rows do not',
      (tester) async {
    await _pumpAttachmentScreen(
      tester,
      url: 'https://example.test/attachment.jpg',
      contentType: 'image/jpeg',
      fileName: 'cursor.jpg',
    );
    expect(_hasClickCursor(tester, find.text('cursor.jpg')), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));

    await _pumpAttachmentScreen(
      tester,
      url: 'https://example.test/attachment.mp4',
      contentType: 'video/mp4',
      fileName: 'cursor.mp4',
    );
    expect(_hasClickCursor(tester, find.text('cursor.mp4')), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
