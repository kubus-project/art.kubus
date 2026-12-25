import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/detail/profile_utility_actions.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/detail/profile_identity_block.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_screen_harness.dart';

/// Profile's identity owns the title. Utilities share the unfilled Back row.
void main() {
  Finder utilityButtons() => find.descendant(
        of: find.byType(ProfileUtilityActions),
        matching: find.byType(IconButton),
      );

  for (final width in <double>[900, 1024, 1280, 1440, 1920]) {
    testWidgets('in-shell owner profile has one header row @ ${width.toInt()}',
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
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(find.byType(ProfileUtilityActions), findsOneWidget);
      final back = tester.getRect(find.byKey(const Key('page_back')));
      final actions = tester.getRect(find.byType(ProfileUtilityActions));
      expect(back.center.dy, 30);
      expect(actions.center.dy, back.center.dy);
      expect(actions.left, greaterThan(back.right));
      expect(actions.bottom, lessThanOrEqualTo(60));
      expectNoUnexpectedRenderErrors();
    });
  }

  testWidgets('utility actions: 44 px targets, flat, analytics feature-gated',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwnerInShell,
      size: const Size(1440, 900),
    );
    final expected = AppConfig.isFeatureEnabled('analytics') ? 4 : 3;
    expect(utilityButtons(), findsNWidgets(expected));
    expect(
      find.descendant(
        of: find.byType(ProfileUtilityActions),
        matching: find.byIcon(Icons.analytics_outlined),
      ),
      AppConfig.isFeatureEnabled('analytics') ? findsOneWidget : findsNothing,
    );
    for (final element in utilityButtons().evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
    }
    // No glass: utility chrome is a plain Material icon button.
    expect(
      find.descendant(
        of: find.byType(ProfileUtilityActions),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
  });

  testWidgets('keyboard focus reaches the utilities and draws the teal ring',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwnerInShell,
      size: const Size(1440, 900),
    );
    final roles = KubusColorRoles.of(
      tester.element(find.byType(ProfileUtilityActions)),
    );
    bool focusInActions() {
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) return false;
      return find
          .descendant(
            of: find.byType(ProfileUtilityActions),
            matching: find.byElementPredicate((e) => e == focused),
          )
          .evaluate()
          .isNotEmpty;
    }

    for (var i = 0; i < 12 && !focusInActions(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focusInActions(), isTrue, reason: 'Tab reaches a utility action');

    final focusedButton = utilityButtons().evaluate().firstWhere((element) {
      final focused = FocusManager.instance.primaryFocus?.context;
      return focused != null &&
          (focused as Element).debugGetDiagnosticChain().contains(element);
    });
    final material = find
        .descendant(
          of: find.byWidget(focusedButton.widget),
          matching: find.byType(Material),
        )
        .first;
    final shape = tester.widget<Material>(material).shape! as OutlinedBorder;
    // The focused keyline is the governed teal focus border.
    expect(
      shape.side,
      KubusBorders.activeSide(
        tester.element(find.byWidget(focusedButton.widget)),
        accent: roles.focus,
      ),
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
    expect(find.byType(ProfileIdentityBlock), findsOneWidget);
    expect(find.byType(ProfileUtilityActions), findsOneWidget);
    final avatar = tester.getRect(find.byType(AvatarWidget));
    final identity = tester.getRect(find.byType(ProfileIdentityBlock));
    final actions = tester.getRect(find.byType(ProfileUtilityActions));
    expect(avatar.left, closeTo(155, 2));
    expect(avatar.top, closeTo(304, 3));
    expect(avatar.width, closeTo(209, 2));
    expect(identity.left, closeTo(500, 2));
    expect(identity.top, closeTo(46, 12));
    expect(actions.top, lessThan(identity.top + 16));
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
