import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/profile_fixtures.dart';

const _follow = ValueKey<String>('profile-follow-button');
const _message = ValueKey<String>('profile-message-button');

Future<void> _pump(
  WidgetTester tester, {
  bool isFollowing = false,
  bool isFollowPending = false,
  bool isFollowLoading = false,
  double width = 420,
  VoidCallback? onFollow,
  VoidCallback? onMessage,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider<ThemeProvider>(
      create: (_) => ThemeProvider(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ProfilePageBody(
            facts: ProfileFacts(
              user: ProfileFixtures.user(),
              postsCount: null,
              followersCount: null,
              followingCount: null,
              worksCount: null,
            ),
            sectionOrder: const [],
            sectionWidgets: const {},
            scrollController: scroll,
            onRefresh: () async {},
            refreshColor: Colors.black,
            desktopSurface: false,
            railOwnsBack: false,
            viewerIsSubject: false,
            isFollowing: isFollowing,
            isFollowLoading: isFollowLoading,
            isFollowPending: isFollowPending,
            showFollow: true,
            showMessage: true,
            onFollow: onFollow ?? () {},
            onMessage: onMessage ?? () {},
            toolbarActions: const [],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pump();
  await tester.tap(find.byKey(key), warnIfMissed: false);
}

void main() {
  testWidgets('Follow and Message call their own actions', (tester) async {
    var follows = 0;
    var messages = 0;
    await _pump(
      tester,
      onFollow: () => follows++,
      onMessage: () => messages++,
    );

    await _tap(tester, _follow);
    await _tap(tester, _message);

    expect(follows, 1);
    expect(messages, 1);
    final l10n = AppLocalizations.of(tester.element(find.byKey(_follow)))!;
    expect(find.text(l10n.userProfileFollowButton), findsOneWidget);
    expect(find.text(l10n.userProfileMessageButtonLabel), findsOneWidget);
  });

  testWidgets('following swaps the label', (tester) async {
    await _pump(tester, isFollowing: true);
    final l10n = AppLocalizations.of(tester.element(find.byKey(_follow)))!;
    expect(find.text(l10n.userProfileFollowingButton), findsOneWidget);
    expect(find.text(l10n.userProfileFollowButton), findsNothing);
  });

  testWidgets('pending follow blocks another Follow but leaves Message usable',
      (tester) async {
    var follows = 0;
    var messages = 0;
    await _pump(
      tester,
      isFollowPending: true,
      onFollow: () => follows++,
      onMessage: () => messages++,
    );

    await _tap(tester, _follow);
    await _tap(tester, _message);

    expect(follows, 0);
    expect(messages, 1);
    expect(find.byType(InlineLoading), findsNothing,
        reason: 'a queued request is pending, not an active mutation');
  });

  testWidgets('in-flight follow mutation blocks both actions and shows loading',
      (tester) async {
    var follows = 0;
    var messages = 0;
    await _pump(
      tester,
      isFollowLoading: true,
      onFollow: () => follows++,
      onMessage: () => messages++,
    );

    expect(find.byType(InlineLoading), findsOneWidget);
    await _tap(tester, _follow);
    await _tap(tester, _message);

    expect(follows, 0);
    expect(messages, 0);
    expect(
        tester.getSize(find.byKey(_follow)).height, greaterThanOrEqualTo(44));
  });

  testWidgets('the two actions stack on a very narrow page', (tester) async {
    await _pump(tester, width: 240);

    expect(
      tester.getTopLeft(find.byKey(_message)).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(_follow)).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
