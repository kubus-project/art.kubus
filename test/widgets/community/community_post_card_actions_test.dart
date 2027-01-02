import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

CommunityPost _post({
  bool liked = false,
  bool saved = false,
  bool artist = false,
  bool institution = false,
}) =>
    CommunityPost(
      id: 'post-1',
      authorName: 'Ana Umetnica',
      authorUsername: 'ana',
      content: 'A mural on the riverside wall.',
      timestamp: DateTime(2026, 9, 27, 12),
      likeCount: 12,
      commentCount: 3,
      shareCount: 1,
      isLiked: liked,
      isBookmarked: saved,
      authorIsArtist: artist,
      authorIsInstitution: institution,
    );

Finder _glyph(KubusGlyph glyph) => find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == glyph,
      description: 'KubusGlyph.$glyph',
    );

Future<void> _pump(
  WidgetTester tester,
  CommunityPost post, {
  VoidCallback? onLike,
  VoidCallback? onSave,
  VoidCallback? onShare,
  VoidCallback? onShowLikes,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<CommunitySubjectProvider>(
      create: (_) => CommunitySubjectProvider(),
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData(extensions: const [KubusColorRoles.light]),
        home: Scaffold(
          body: SingleChildScrollView(
            child: CommunityPostCard(
              profileRow: true,
              post: post,
              accentColor: KubusColorRoles.light.active,
              onOpenPostDetail: (_) {},
              onToggleLike: onLike ?? () {},
              onOpenComments: () {},
              onRepost: () {},
              onShare: onShare ?? () {},
              onToggleBookmark: onSave ?? () {},
              onShowLikes: onShowLikes,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

SemanticsNode _node(WidgetTester tester, String label) =>
    tester.getSemantics(find.bySemanticsLabel(RegExp('^$label')));

class _ConfirmingLikeExecutor implements PendingActionExecutor {
  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) async {
    return const PendingActionExecutionResult(
      PendingActionOutcome.completed,
      postLike: (isLiked: true, likeCount: 13),
    );
  }
}

void main() {
  testWidgets('author roles are one badge on the avatar, never beside the name',
      (tester) async {
    await _pump(tester, _post(artist: true, institution: true));
    expect(find.byKey(const ValueKey<String>('profile-avatar-role-badge')),
        findsOneWidget);
    final badge = tester.getRect(
        find.byKey(const ValueKey<String>('profile-avatar-role-badge')));
    final name = tester.getRect(find.text('Ana Umetnica'));
    // Anchored to the avatar's corner, which is left of the author name.
    expect(badge.right, lessThanOrEqualTo(name.left + 0.5));
    expect(find.byIcon(Icons.brush_rounded), findsOneWidget);
    expect(find.byIcon(Icons.account_balance_rounded), findsOneWidget);

    await _pump(tester, _post());
    expect(find.byKey(const ValueKey<String>('profile-avatar-role-badge')),
        findsNothing);
    expect(find.byIcon(Icons.brush_rounded), findsNothing);
  });

  testWidgets('like and save are toggles; comment, repost and share are not',
      (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _post(liked: true));

    final like = _node(tester, 'Like');
    expect(like.label, 'Like, 12 likes, liked');
    expect(like.flagsCollection.isButton, isTrue);
    expect(like.flagsCollection.isToggled, ui.Tristate.isTrue);

    final save = _node(tester, 'Save');
    expect(save.flagsCollection.isToggled, ui.Tristate.isFalse);

    for (final oneShot in ['Comment', 'Repost', 'Share']) {
      final node = _node(tester, oneShot);
      expect(node.flagsCollection.isButton, isTrue, reason: oneShot);
      expect(node.flagsCollection.isToggled, ui.Tristate.none, reason: oneShot);
    }
    handle.dispose();
  });

  testWidgets('save tooltip is short while its spoken label keeps the state',
      (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _post());

    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byTooltip('Save, not saved'), findsNothing);
    expect(_node(tester, 'Save').label, 'Save, not saved');

    await _pump(tester, _post(saved: true));

    expect(find.byTooltip('Saved'), findsOneWidget);
    expect(find.byTooltip('Save, saved'), findsNothing);
    expect(_node(tester, 'Save').label, 'Save, saved');
    handle.dispose();
  });

  testWidgets(
      'post actions meet the 48 px mobile target and fire their callbacks',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var liked = 0;
    var saved = 0;
    var shared = 0;
    await _pump(
      tester,
      _post(),
      onLike: () => liked++,
      onSave: () => saved++,
      onShare: () => shared++,
    );
    expect(tester.takeException(), isNull);

    for (final glyph in <KubusGlyph>[
      KubusGlyph.like,
      KubusGlyph.share,
      KubusGlyph.save,
    ]) {
      final target = find.ancestor(
        of: _glyph(glyph),
        matching: find.byType(InkWell),
      );
      final size = tester.getSize(target.first);
      expect(size.height, greaterThanOrEqualTo(48), reason: '$glyph');
      expect(size.width, greaterThanOrEqualTo(48), reason: '$glyph');
    }

    await tester.tap(_glyph(KubusGlyph.like));
    await tester.tap(_glyph(KubusGlyph.save));
    await tester.tap(_glyph(KubusGlyph.share));
    expect([liked, saved, shared], [1, 1, 1]);
  });

  testWidgets('the post surface is flat (no glass panel)', (tester) async {
    await _pump(tester, _post());
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('each action is a focusable button named with its count or state',
      (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _post());

    for (final label in [
      'Like, 12 likes, not liked',
      'Comment, 3 comments',
      'Save, not saved',
    ]) {
      final data =
          tester.getSemantics(find.bySemanticsLabel(label)).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue, reason: label);
      expect(data.hasAction(SemanticsAction.focus), isTrue, reason: label);
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
    }
    handle.dispose();
  });

  testWidgets('a liked post names its like as liked', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _post(liked: true, saved: true));

    expect(find.bySemanticsLabel('Like, 12 likes, liked'), findsOneWidget);
    expect(find.bySemanticsLabel('Save, saved'), findsOneWidget);
    handle.dispose();
  });

  testWidgets(
      'a like control rebuilt by a sign-in journey takes focus once, when it was remembered',
      (tester) async {
    final handle = tester.ensureSemantics();
    final pending = PendingActionProvider()..rememberFocusReturn('like:post-1');
    await tester.pumpWidget(
      ChangeNotifierProvider<PendingActionProvider>.value(
        value: pending,
        child: ChangeNotifierProvider<CommunitySubjectProvider>(
          create: (_) => CommunitySubjectProvider(),
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: ThemeData(extensions: const [KubusColorRoles.light]),
            home: Scaffold(
              body: SingleChildScrollView(
                child: CommunityPostCard(
                  flatFeed: true,
                  post: _post(),
                  accentColor: KubusColorRoles.light.active,
                  onOpenPostDetail: (_) {},
                  onToggleLike: () {},
                  onOpenComments: () {},
                  onRepost: () {},
                  onShare: () {},
                  onToggleBookmark: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final like = tester.getSemantics(
      find.bySemanticsLabel('Like, 12 likes, not liked'),
    );
    expect(like.flagsCollection.isFocused, ui.Tristate.isTrue);
    expect(pending.takeFocusReturn('like:post-1'), isFalse);
    handle.dispose();
  });

  testWidgets(
      'a confirmed like returns focus to its like control once the sheet has closed',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final handle = tester.ensureSemantics();
    final pending = PendingActionProvider(executor: _ConfirmingLikeExecutor());
    await tester.pumpWidget(
      ChangeNotifierProvider<PendingActionProvider>.value(
        value: pending,
        child: ChangeNotifierProvider<CommunitySubjectProvider>(
          create: (_) => CommunitySubjectProvider(),
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: ThemeData(extensions: const [KubusColorRoles.light]),
            home: Scaffold(
              body: SingleChildScrollView(
                child: CommunityPostCard(
                  flatFeed: true,
                  post: _post(),
                  accentColor: KubusColorRoles.light.active,
                  onOpenPostDetail: (_) {},
                  onToggleLike: () {},
                  onOpenComments: () {},
                  onRepost: () {},
                  onShare: () {},
                  onToggleBookmark: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final intent = PendingActionIntent.create(
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.post,
      targetId: 'post-1',
      returnRoute: '/p/post-1',
      sourceScreen: 'post_detail',
    )!;
    await tester.runAsync(() async {
      await pending.capture(intent);
      await pending.confirm(
        artworkProvider: ArtworkProvider(),
        savedItemsProvider: SavedItemsProvider(),
      );
    });
    await tester.pump();
    await tester.pump();

    final like = tester.getSemantics(
      find.bySemanticsLabel('Like, 12 likes, not liked'),
    );
    expect(like.flagsCollection.isFocused, ui.Tristate.isTrue);
    handle.dispose();
  });

  testWidgets('a focused action activates on Enter and on Space',
      (tester) async {
    final handle = tester.ensureSemantics();
    var liked = 0;
    await _pump(tester, _post(), onLike: () => liked++);

    final like = tester.getSemantics(
      find.bySemanticsLabel('Like, 12 likes, not liked'),
    );
    // The finders read this owner; the rootPipelineOwner is a different tree here.
    // ignore: deprecated_member_use
    tester.binding.pipelineOwner.semanticsOwner!
        .performAction(like.id, SemanticsAction.focus);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(liked, 2);
    handle.dispose();
  });

  testWidgets('a count that opens its own list is a separate labeled button',
      (tester) async {
    final handle = tester.ensureSemantics();
    var liked = 0;
    var listed = 0;
    await _pump(
      tester,
      _post(liked: true),
      onLike: () => liked++,
      onShowLikes: () => listed++,
    );

    final toggle =
        tester.getSemantics(find.bySemanticsLabel('Like, 12 likes, liked'));
    expect(toggle.flagsCollection.isToggled, ui.Tristate.isTrue);
    final count = tester.getSemantics(find.bySemanticsLabel('12 likes'));
    expect(count.flagsCollection.isButton, isTrue);
    expect(count.flagsCollection.isToggled, ui.Tristate.none);
    // A count with no list of its own stays plain text, not a button.
    expect(find.bySemanticsLabel('3 comments'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('3 comments'))
          .flagsCollection
          .isButton,
      isFalse,
    );

    tester.semantics.tap(find.semantics.byLabel('12 likes'));
    tester.semantics.tap(find.semantics.byLabel('Like, 12 likes, liked'));
    expect([liked, listed], [1, 1]);
    handle.dispose();
  });

  for (final width in <double>[320, 360, 390]) {
    testWidgets('actions and counts fit a $width px card without overflow',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _pump(
        tester,
        _post(liked: true, saved: true),
        onShowLikes: () {},
      );
      expect(tester.takeException(), isNull);
    });
  }
}
