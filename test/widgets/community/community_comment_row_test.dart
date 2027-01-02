import 'dart:ui' as ui;
import 'dart:ui' show Tristate;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/community/community_comment_row.dart';
import 'package:art_kubus/widgets/common/kubus_flat_tap.dart';
import 'package:art_kubus/widgets/profile_identity_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Comment _comment({
  bool liked = false,
  int likes = 0,
  String? parent,
  String author = 'Ana Kovač',
  String? original,
  bool edited = false,
}) =>
    Comment(
      id: parent == null ? 'c1' : 'c1r1',
      parentCommentId: parent,
      authorName: author,
      authorId: 'ana',
      content: 'Thank you! It took three weekends.',
      originalContent: original,
      editedAt: edited ? DateTime(2026, 9, 21, 16) : null,
      timestamp: DateTime(2026, 9, 20, 16),
      likeCount: likes,
      isLiked: liked,
    );

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 390,
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(extensions: const [KubusColorRoles.light]),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('Like is a toggle; the likes count and Reply are buttons',
      (tester) async {
    final handle = tester.ensureSemantics();
    var likes = 0;
    var replies = 0;
    var lists = 0;
    await _pump(
      tester,
      CommunityCommentRow(
        comment: _comment(liked: true, likes: 3),
        isReply: false,
        timeLabel: '2h ago',
        onToggleLike: () => likes++,
        onShowLikes: () => lists++,
        onReply: () => replies++,
      ),
    );

    final like = tester.getSemantics(find.bySemanticsLabel('Like'));
    expect(like.flagsCollection.isToggled, ui.Tristate.isTrue);
    expect(like.flagsCollection.isButton, isTrue);

    final count = tester.getSemantics(find.bySemanticsLabel('3 likes'));
    expect(count.flagsCollection.isButton, isTrue);
    expect(count.flagsCollection.isToggled, ui.Tristate.none);

    await tester.tap(find.bySemanticsLabel('Like'));
    await tester.tap(find.bySemanticsLabel('3 likes'));
    await tester.tap(find.bySemanticsLabel('Reply'));
    expect((likes, lists, replies), (1, 1, 1));

    for (final label in <String>['Like', '3 likes', 'Reply']) {
      final size = tester.getSize(find.bySemanticsLabel(label));
      expect(size.height, greaterThanOrEqualTo(44), reason: label);
      expect(size.width, greaterThanOrEqualTo(44), reason: label);
    }
    handle.dispose();
  });

  testWidgets('a long name takes two lines and the time moves under it',
      (tester) async {
    const long = 'Maja Novak, Center za sodobno umetnost';
    for (final (author, scale, under) in [
      ('Ana Kovač', 1.0, false),
      (long, 1.0, true),
      (long, 2.0, true),
    ]) {
      await _pump(
        tester,
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: CommunityCommentRow(
            comment: _comment(author: author),
            isReply: true,
            timeLabel: '2h ago',
          ),
        ),
        width: 320,
      );
      final name = tester.getRect(find.text(author));
      final time = tester.getRect(find.textContaining('2h ago'));
      expect(tester.widget<Text>(find.text(author)).maxLines, 2);
      if (under) {
        expect(time.top, greaterThanOrEqualTo(name.bottom));
        expect(time.left, closeTo(name.left, .01));
      } else {
        expect(time.left, greaterThan(name.right));
      }
      expect(time.right, lessThanOrEqualTo(320));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('interactive comment identities keep a 44 px tap target',
      (tester) async {
    final opened = <String>[];
    await _pump(
      tester,
      Column(
        children: [
          CommunityCommentRow(
            comment: _comment(),
            isReply: false,
            timeLabel: '2h ago',
            onOpenAuthor: () => opened.add('author'),
          ),
          CommunityCommentRow(
            comment: _comment(parent: 'c1'),
            isReply: true,
            timeLabel: '1h ago',
            onOpenAuthor: () => opened.add('reply-author'),
          ),
        ],
      ),
    );

    final identities = find.byType(ProfileIdentitySummary);
    expect(identities, findsNWidgets(2));
    for (final identity in identities.evaluate()) {
      expect(tester.getSize(find.byWidget(identity.widget)).height,
          greaterThanOrEqualTo(44));
    }
    await tester.tap(find.text(_comment().authorName).first);
    expect(opened, contains('author'));
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets(
        'kept edit history is a keyboard link in both comment rows $locale',
        (tester) async {
      final handle = tester.ensureSemantics();
      for (final flat in <bool>[false, true]) {
        var authorOpened = 0;
        var historyOpened = 0;
        final comment = _comment(
          edited: true,
          original: 'Thank you! It took one weekend.',
        );
        await _pump(
          tester,
          CommunityCommentRow(
            comment: comment,
            isReply: false,
            timeLabel: '2h ago',
            flat: flat,
            onOpenAuthor: () {
              authorOpened++;
              showDialog<void>(
                context: tester.element(find.byType(CommunityCommentRow)),
                builder: (context) => const AlertDialog(
                  title: Text('Author destination'),
                ),
              );
            },
            onShowHistory: () {
              historyOpened++;
              showDialog<void>(
                context: tester.element(find.byType(CommunityCommentRow)),
                builder: (context) => AlertDialog(
                  title:
                      Text(AppLocalizations.of(context)!.commentHistoryTitle),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(comment.content),
                      Text(comment.originalContent!)
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(AppLocalizations.of(context)!.commonClose),
                    ),
                  ],
                ),
              );
            },
          ),
          locale: locale,
        );

        final l10n = AppLocalizations.of(
            tester.element(find.byType(CommunityCommentRow)))!;
        final author = flat
            ? find.bySemanticsLabel(comment.authorName)
            : find.byType(KubusFlatTap);
        final history = find.bySemanticsLabel(l10n.commentHistoryTitle);
        expect(author, findsOneWidget, reason: 'N19 flat=$flat');
        expect(history, findsOneWidget, reason: 'flat=$flat');
        expect(tester.getSize(history).height, greaterThanOrEqualTo(44));

        var reachedAuthorByTab = false;
        for (var attempt = 0; attempt < 8 && !reachedAuthorByTab; attempt++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          reachedAuthorByTab = tester
                  .getSemantics(author)
                  .getSemanticsData()
                  .flagsCollection
                  .isFocused ==
              Tristate.isTrue;
        }
        expect(reachedAuthorByTab, isTrue,
            reason: 'N19 Tab reaches the author before history; flat=$flat');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('Author destination'), findsOneWidget,
            reason: 'N19 author opens its own destination; flat=$flat');
        expect(authorOpened, 1, reason: 'N19 flat=$flat');
        expect(historyOpened, 0, reason: 'N19 flat=$flat');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(
          tester
              .getSemantics(author)
              .getSemanticsData()
              .flagsCollection
              .isFocused,
          Tristate.isTrue,
          reason: 'N19 Escape restores author focus; flat=$flat',
        );

        var reachedHistoryByTab = false;
        for (var attempt = 0; attempt < 8 && !reachedHistoryByTab; attempt++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          reachedHistoryByTab = tester
                  .getSemantics(history)
                  .getSemanticsData()
                  .flagsCollection
                  .isFocused ==
              Tristate.isTrue;
        }
        expect(reachedHistoryByTab, isTrue,
            reason: 'N19 history is the next Tab stop; flat=$flat');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        // In the row and in the window.
        expect(find.text(comment.content), findsNWidgets(2));
        expect(find.text(comment.originalContent!), findsOneWidget);
        expect(historyOpened, 1, reason: 'N19 history opens by itself');
        expect(authorOpened, 1, reason: 'N19 history does not open author');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(
            tester
                .getSemantics(history)
                .getSemanticsData()
                .flagsCollection
                .isFocused,
            Tristate.isTrue,
            reason: 'dialog close returns focus; flat=$flat');

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(historyOpened, 2, reason: 'Space opens history; flat=$flat');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        await tester.tap(find.text(comment.content));
        await tester.pumpAndSettle();
        expect(historyOpened, 3,
            reason: 'the comment text still opens history');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }

      final withoutOriginal = _comment(edited: true);
      await _pump(
        tester,
        CommunityCommentRow(
          comment: withoutOriginal,
          isReply: false,
          timeLabel: '2h ago',
        ),
      );
      final l10n = AppLocalizations.of(
          tester.element(find.byType(CommunityCommentRow)))!;
      expect(find.textContaining(l10n.commonEditedTag), findsOneWidget);
      expect(find.bySemanticsLabel(l10n.commentHistoryTitle), findsNothing);
      handle.dispose();
    });
  }

  testWidgets('no likes count is shown when a comment has no likes',
      (tester) async {
    await _pump(
      tester,
      CommunityCommentRow(
        comment: _comment(),
        isReply: false,
        timeLabel: 'now',
        onToggleLike: () {},
      ),
    );
    expect(find.textContaining('like'), findsNothing);
  });

  testWidgets('replies use one fixed offset and fit at 320 px', (tester) async {
    await _pump(
      tester,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CommunityCommentRow(
            key: const ValueKey('root'),
            comment: _comment(),
            isReply: false,
            timeLabel: '2h ago',
            onReply: () {},
          ),
          CommunityCommentRow(
            key: const ValueKey('reply'),
            comment: _comment(parent: 'c1'),
            isReply: true,
            timeLabel: '1h ago',
            onReply: () {},
          ),
        ],
      ),
      width: 320,
    );
    expect(tester.takeException(), isNull);
    final root = tester.getTopLeft(find.byKey(const ValueKey('root')));
    final replyText = tester.getTopLeft(
      find.descendant(
        of: find.byKey(const ValueKey('reply')),
        matching: find.text('Thank you! It took three weekends.'),
      ),
    );
    // Offset is bounded (fixed rule + inset), not cumulative indentation.
    expect(replyText.dx - root.dx, lessThanOrEqualTo(80));
  });
}
