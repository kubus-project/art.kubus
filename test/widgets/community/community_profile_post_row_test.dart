import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_video_autoplay.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

CommunityPost _captionlessFilm() => CommunityPost(
      id: 'profile-film',
      authorName: 'Ana Kos',
      authorUsername: 'ana',
      authorId: 'ana-id',
      authorAvatar: 'https://example.test/ana.jpg',
      content: '',
      mediaUrls: const ['https://example.test/clip.mp4'],
      timestamp: DateTime(2026, 12, 27, 12),
    );

Finder _glyph(KubusGlyph glyph) => find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == glyph,
      description: 'KubusGlyph.$glyph',
    );

void main() {
  testWidgets(
      'profile film row keeps the feed identity and opens by time with working actions',
      (tester) async {
    CommunityVideoAutoplay.enabledOverride = false;
    addTearDown(() => CommunityVideoAutoplay.enabledOverride = null);
    final calls = <String>[];
    tester.view.physicalSize = const Size(360, 669);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => CommunitySubjectProvider(),
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: ThemeData(extensions: const [KubusColorRoles.light]),
          home: Scaffold(
            body: SingleChildScrollView(
              child: CommunityPostCard(
                post: _captionlessFilm(),
                accentColor: KubusColorRoles.light.active,
                profileRow: true,
                onOpenPostDetail: (post) => calls.add('open:${post.id}'),
                onOpenProfileIdentity: (identity) => calls.add('profile'),
                onToggleLike: () => calls.add('like'),
                onOpenComments: () => calls.add('comment'),
                onRepost: () => calls.add('repost'),
                onShare: () => calls.add('share'),
                onToggleBookmark: () => calls.add('save'),
              ),
            ),
          ),
        )));
    await tester.pump();

    expect(find.byType(KubusIdentityAvatar), findsOneWidget);
    expect(find.text('Ana Kos'), findsOneWidget);
    expect(find.textContaining('1 / 1'), findsNothing);
    expect(find.byKey(const ValueKey<String>('flat_post_context')),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('flat_post_context')));
    expect(calls, contains('open:profile-film'));

    for (final (glyph, name) in <(KubusGlyph, String)>[
      (KubusGlyph.like, 'like'),
      (KubusGlyph.comment, 'comment'),
      (KubusGlyph.repost, 'repost'),
      (KubusGlyph.share, 'share'),
      (KubusGlyph.save, 'save'),
    ]) {
      await tester.tap(_glyph(glyph));
      expect(calls, contains(name));
    }
    // The tooltip says what the button does, not the state it is in.
    expect(find.byTooltip('Save'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
