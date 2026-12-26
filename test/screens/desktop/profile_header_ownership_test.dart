import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/detail/profile_identity_block.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_screen_harness.dart';
import '../../support/qa_font_loader.dart';

/// R76: owner and visitor pages share the measured opening; owner utilities
/// stay in its head and the shell keeps its own Back square.
void main() {
  // The slanted words are measured in their own face.
  setUpAll(QaFontLoader.ensureLoaded);
  Finder squares() => find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(HomeSquare),
      );
  const utilities = 4;

  for (final width in <double>[900, 1024, 1280, 1440, 1920]) {
    testWidgets('in-shell owner profile has one head @ ${width.toInt()}',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwnerInShell,
        size: Size(width, 900),
      );

      expect(find.byType(DesktopSubScreen), findsOneWidget);
      expect(find.byType(KubusScreenHeaderBar), findsNothing);
      expect(find.text('Profile'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('profile-opening-name')),
        findsOneWidget,
      );
      expect(find.byType(KubusBackSquare), findsOneWidget);
      expect(_ownTitle, findsOneWidget);
      expect(squares(), findsNWidgets(utilities));
      final back = tester.getRect(find.byType(KubusBackSquare));
      for (final square in squares().evaluate()) {
        final rect = tester.getRect(find.byWidget(square.widget));
        expect(rect.overlaps(back), isFalse);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(width));
      }
      expectNoUnexpectedRenderErrors();
    });
  }

  testWidgets('utility actions: 48 px targets, analytics feature-gated',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwnerInShell,
      size: const Size(1440, 900),
    );
    expect(squares(), findsNWidgets(utilities));
    expect(
      find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byWidgetPredicate(
          (w) => w is HomeSquare && w.icon == KubusGlyph.chart,
        ),
      ),
      findsOneWidget,
    );
    for (final element in squares().evaluate()) {
      expect(tester.getSize(find.byWidget(element.widget)), const Size(48, 48));
    }
    // No glass behind the squares.
    expect(
      find.ancestor(
        of: squares().first,
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
  });

  testWidgets('keyboard focus reaches the utilities and draws the frame',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwnerInShell,
      size: const Size(1440, 900),
    );
    Element? focusedSquare() {
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) return null;
      for (final element in squares().evaluate()) {
        if ((focused as Element).debugGetDiagnosticChain().contains(element)) {
          return element;
        }
      }
      return null;
    }

    for (var i = 0; i < 20 && focusedSquare() == null; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    final square = focusedSquare();
    expect(square, isNotNull, reason: 'Tab reaches a utility action');
    expect(
      find.descendant(
        of: find.byWidget(square!.widget),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.foregroundPainter != null,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('standalone owner follows desktop board geometry',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwner,
      size: const Size(1440, 900),
    );
    expect(find.byType(DesktopSubScreen), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    final avatar = tester.getRect(find.byType(AvatarWidget));
    final identity = tester.getRect(
      find.byKey(const ValueKey<String>('profile-opening-name')),
    );
    final word = tester.getRect(_ownTitle);
    final edit = tester.getRect(
      find.byKey(const ValueKey<String>('profile-edit-button')),
    );
    final preview = tester.getRect(
      find.byKey(const ValueKey<String>('profile-public-view-button')),
    );
    expect(avatar.left, closeTo(419, 1));
    // R76: a drawn portrait starts 78 down and stands 34 above the cover line.
    expect(avatar.top, closeTo(78, 1));
    expect(avatar.width, closeTo(393.6875, 2));
    expect(word.left, closeTo(920, 1));
    expect(identity.left, closeTo(word.right + 34, 1));
    expect(identity.right, closeTo(1400, 1));
    expect(edit.left, closeTo(identity.left, 1));
    expect(preview.right, closeTo(1400, 1));
    // R76: the page's tools stand at the head of the person column.
    for (final square in squares().evaluate()) {
      final rect = tester.getRect(find.byWidget(square.widget));
      expect(rect.bottom, lessThanOrEqualTo(identity.top));
      expect(rect.left, greaterThanOrEqualTo(920));
    }
  });

  testWidgets('standalone public desktop profile stands on the page grid',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      size: const Size(1440, 1000),
    );
    final avatar = tester.getRect(find.byType(AvatarWidget));
    // A visitor reads the family's own profile page, on its page grid.
    expect(find.byType(ProfileIdentityBlock), findsNothing);
    final identity = tester.getRect(
      find.byKey(const ValueKey<String>('profile-opening-name')),
    );
    expect(
      find.byKey(const ValueKey<String>('profile-opening-name')),
      findsOneWidget,
    );
    expect(identity.left, closeTo(920, 1));
    expect(identity.right, closeTo(1400, 1));
    expect(avatar.left, closeTo(419, 1));
    // R76: a drawn portrait starts 78 down.
    expect(avatar.top, closeTo(78, 1));
  });
}

/// R76: "Works." and "Posts." are slanted words too; the page's own title
/// is the one that is its first heading.
final Finder _ownTitle = find.byWidgetPredicate(
  (widget) => widget is ProfileSlantedWord && widget.headingLevel == 1,
);
