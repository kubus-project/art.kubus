import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/product_surface_harness.dart';

CommunityPost _post() => CommunityPost(
      id: 'post-title-1',
      authorName: 'Maja Novak',
      authorUsername: 'majanovak',
      content: 'Notes from the atelier: the paper was pressed twice.',
      timestamp: DateTime.utc(2026, 10, 1, 12),
    );

DesktopShellScope _shell(Widget child) => DesktopShellScope(
      pushScreen: (_) {},
      popScreen: () {},
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {Widget? content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: true,
      child: child,
    );

/// Renders the surface and restores FlutterError.onError before any expect(),
/// so a failing expectation reports instead of hanging the binding.
Future<List<String>> _pump(
  WidgetTester tester, {
  required Size size,
  required Widget child,
}) async {
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(tester, size: size, child: child);
  FlutterError.onError = prior;
  await letSessionReadsAnswer(tester);
  return errors;
}

void main() {
  testWidgets(
    'post inside a desktop sub-screen shows one Post title and one Back',
    (tester) async {
      final renderErrors = await _pump(
        tester,
        size: const Size(1440, 900),
        child: _shell(
          DesktopSubScreen(
            title: 'Post',
            child: PostDetailScreen(post: _post()),
          ),
        ),
      );
      expect(renderErrors, isEmpty);

      // The square screen title owns the heading; the shell keeps its Back
      // control without repeating Post in plain toolbar text.
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Post'), findsNothing);
      expect(find.bySemanticsLabel('Post'), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
    },
  );

  testWidgets('a standalone phone post shows Back beside the author',
      (tester) async {
    final renderErrors = await _pump(
      tester,
      size: const Size(390, 844),
      child: PostDetailScreen(post: _post()),
    );
    expect(renderErrors, isEmpty);

    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(KubusSquareTitle), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
  });
}
