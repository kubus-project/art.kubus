import 'package:art_kubus/widgets/detail/profile_relationship_actions.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _harness(ProfileRelationshipActions actions) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(width: 400, child: actions),
      ),
    ),
  );
}

ProfileRelationshipActions _actions({
  bool isFollowPending = false,
  bool isFollowLoading = false,
  VoidCallback? onFollow,
  VoidCallback? onMessage,
}) {
  return ProfileRelationshipActions(
    isFollowing: false,
    isFollowPending: isFollowPending,
    isFollowLoading: isFollowLoading,
    onFollow: onFollow ?? () {},
    onMessage: onMessage ?? () {},
    followLabel: 'Follow',
    followingLabel: 'Following',
    messageLabel: 'Message',
  );
}

void main() {
  testWidgets('pending follow blocks another Follow but leaves Message usable',
      (tester) async {
    var follows = 0;
    var messages = 0;
    await tester.pumpWidget(
      _harness(_actions(
        isFollowPending: true,
        onFollow: () => follows++,
        onMessage: () => messages++,
      )),
    );

    await tester.tap(find.widgetWithText(KubusButton, 'Follow'));
    await tester.tap(find.widgetWithText(KubusButton, 'Message'));

    expect(follows, 0);
    expect(messages, 1);
    expect(find.byType(InlineLoading), findsNothing,
        reason: 'a queued request is pending, not an active mutation');
  });

  testWidgets('in-flight follow mutation blocks both actions and shows loading',
      (tester) async {
    var follows = 0;
    var messages = 0;
    await tester.pumpWidget(
      _harness(_actions(
        isFollowLoading: true,
        onFollow: () => follows++,
        onMessage: () => messages++,
      )),
    );

    expect(find.byType(InlineLoading), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is KubusButton && widget.label == 'Follow',
      ),
      warnIfMissed: false,
    );
    await tester.tap(find.widgetWithText(KubusButton, 'Message'),
        warnIfMissed: false);

    expect(follows, 0);
    expect(messages, 0);
  });
}
