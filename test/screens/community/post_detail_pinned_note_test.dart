import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/product_surface_harness.dart';

CommunityPost _pinnedPost() => CommunityPost(
      id: 'post-pinned-1',
      authorName: 'Maja Novak',
      authorUsername: 'majanovak',
      content: 'Notes from the atelier: the paper was pressed twice.',
      timestamp: DateTime.utc(2026, 10, 1, 12),
      feedPin:
          const CommunityFeedPinMetadata(isPinned: true, surface: 'discover'),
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
  Locale locale = const Locale('en'),
}) async {
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    child: child,
  );
  FlutterError.onError = prior;
  await letSessionReadsAnswer(tester);
  return errors;
}

/// A post pinned to the discover feed names the section the reader can see:
/// on desktop the tab is "Discover", on the phone it is "For you".
void main() {
  for (final entry in <({Locale locale, String desktop, String phone})>[
    (
      locale: const Locale('en'),
      desktop: 'Pinned: Discover',
      phone: 'Pinned: For you',
    ),
    (
      locale: const Locale('sl'),
      desktop: 'Pripeto: Odkrij',
      phone: 'Pripeto: Zate',
    ),
  ]) {
    final code = entry.locale.languageCode;

    testWidgets('a pinned post opened on desktop names the desktop tab ($code)',
        (tester) async {
      final errors = await _pump(
        tester,
        size: const Size(1440, 900),
        locale: entry.locale,
        child: _shell(
          DesktopSubScreen(
            title: 'Post',
            child: PostDetailScreen(post: _pinnedPost()),
          ),
        ),
      );
      expect(errors, isEmpty);
      expect(find.text(entry.desktop), findsOneWidget);
      expect(find.text(entry.phone), findsNothing);
    });

    testWidgets('the same post on the phone keeps the phone\'s words ($code)',
        (tester) async {
      final errors = await _pump(
        tester,
        size: const Size(390, 844),
        locale: entry.locale,
        child: PostDetailScreen(post: _pinnedPost()),
      );
      expect(errors, isEmpty);
      expect(find.text(entry.phone), findsOneWidget);
      expect(find.text(entry.desktop), findsNothing);
    });
  }
}
