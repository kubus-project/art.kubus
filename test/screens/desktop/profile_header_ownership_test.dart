import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/profile/profile_owner_identity.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/detail/profile_identity_block.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_screen_harness.dart';

/// Packet 3.5: your own page says "You." itself and keeps its utility squares
/// under "Edit profile" (beside the word on a narrow board). Back is the only
/// thing the host adds (R65); the old shell header with utilities is gone.
void main() {
  Finder squares() => find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(HomeSquare),
      );
  final utilities = AppConfig.isFeatureEnabled('analytics') ? 4 : 3;

  Finder word(WidgetTester tester) {
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
    return find.byWidgetPredicate(
      (w) => w is KubusSquareTitle && w.title == l10n.commonYou,
    );
  }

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
      expect(find.text('Ana Kovač'), findsOneWidget);
      expect(find.byType(KubusBackSquare), findsOneWidget);
      expect(word(tester), findsOneWidget);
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
      AppConfig.isFeatureEnabled('analytics') ? findsOneWidget : findsNothing,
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
    final identity = tester.getRect(find.byType(ProfileOwnerIdentityText));
    final edit = tester.getRect(find.byType(ProfileOwnerActions));
    expect(avatar.left, closeTo(155, 2));
    expect(avatar.width, closeTo(209, 2));
    expect(
      avatar.top,
      greaterThanOrEqualTo(tester.getRect(word(tester)).bottom),
    );
    expect(identity.left, closeTo(500, 2));
    expect(identity.top, closeTo(34, 12));
    expect(edit.right, closeTo(1400, 1));
    for (final square in squares().evaluate()) {
      expect(
        tester.getRect(find.byWidget(square.widget)).top,
        greaterThanOrEqualTo(edit.bottom),
      );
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
    final identity = tester.getRect(find.byType(ProfileFactsIdentity));
    final grid = KubusGrid.forWidth(1440);
    expect(identity.left, closeTo(grid.titleX, 1));
    expect(identity.top, closeTo(KubusSpace.s34, 1));
    expect(identity.right, closeTo(1440 - grid.gutter, 1));
    expect(avatar.left, closeTo(grid.titleX, 1));
  });
}
