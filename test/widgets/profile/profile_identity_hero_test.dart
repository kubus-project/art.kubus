import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_fixtures.dart';
import '../../support/profile_screen_harness.dart';
import '../../support/qa_font_loader.dart';

void main() {
  // Measured in the product's own faces.
  setUpAll(QaFontLoader.ensureLoaded);
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('R76 visitor desktop uses its name as the page heading',
      (tester) async {
    final user = ProfileFixtures.user(isArtist: true, isVerified: true);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      user: user,
      size: const Size(1440, 3200),
    );
    await pumpProfileFrames(tester);

    final geometry = ProfileOpeningGeometry.desktop(width: 1440);
    final portrait = tester.getRect(find.byType(AvatarWidget).first);
    final name = tester.getRect(
      find.byKey(const ValueKey<String>('profile_display_name')),
    );
    final heading = tester.widget<Semantics>(
      find.byKey(const ValueKey<String>('profile-opening-name')),
    );
    expect(portrait.left, closeTo(geometry.contentLeft, 0.5));
    // R76: a drawn portrait starts 78 down and stands 34 above the cover line.
    expect(portrait.top, closeTo(78, 0.5));
    expect(portrait.width, closeTo(393.6875, 1));
    expect(name.left, closeTo(geometry.personLeft, 0.5));
    expect(name.right, closeTo(1400, 0.5));
    expect(heading.properties.header, isTrue);
    expect(heading.properties.headingLevel, 1);
    // R76: "Works." and "Posts." head their parts; the name heads the page.
    expect(_ownTitle, findsNothing);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('R76 owner phone keeps You separate and actions on one line',
      (tester) async {
    final user = ProfileFixtures.user(
      name: 'Ana Kovač',
      username: 'ana_kovac',
      isArtist: true,
    );
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobileOwner,
      user: user,
      size: const Size(390, 844),
    );
    await pumpProfileFrames(tester);

    final l10n = AppLocalizations.of(
      tester
          .element(find.byKey(const ValueKey<String>('profile-opening-name'))),
    )!;
    final portrait = tester.getRect(
      find.byKey(const ValueKey<String>('profile-opening-large-portrait')),
    );
    final paper = tester.widget<DefaultPortrait>(
      find.descendant(
        of: find
            .byKey(const ValueKey<String>('profile-opening-large-portrait')),
        matching: find.byType(DefaultPortrait),
      ),
    );
    final edit = tester.getRect(
      find.byKey(const ValueKey<String>('profile-edit-button')),
    );
    final preview = tester.getRect(
      find.byKey(const ValueKey<String>('profile-public-view-button')),
    );

    expect(portrait.left, 21);
    expect(portrait.top, closeTo(103, 1));
    // Three of the four columns: both actions stand above the island.
    expect(portrait.width, 258);
    expect(paper.margin, 0);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey<String>('profile_display_name')),
          )
          .textSpan
          ?.toPlainText(),
      user.name,
    );
    expect(
      tester.widget<ProfileSlantedWord>(_ownTitle).word,
      l10n.commonYou,
    );
    expect(edit.left, 21);
    expect(edit.width, closeTo(167.5, 0.1));
    expect(preview.left - edit.right, closeTo(13, 0.1));
    expect(edit.top, closeTo(preview.top, 0.1));
    expect(edit.height, closeTo(55, 0.1));
    expect(preview.height, closeTo(55, 0.1));
    expectNoUnexpectedRenderErrors();
  });
}

/// R76: "Works." and "Posts." are slanted words too; the page's own title
/// is the one that is its first heading.
final Finder _ownTitle = find.byWidgetPredicate(
  (widget) => widget is ProfileSlantedWord && widget.headingLevel == 1,
);
