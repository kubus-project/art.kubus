import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/community/community_new_posts_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [KubusColorRoles.light]),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: Center(
                  child: CommunityNewPostsBanner(
                    label: '3 new posts',
                    onTap: () {},
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('a button with a 48 px target, square, flat, that speaks',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [KubusColorRoles.light]),
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: Center(
                  child: CommunityNewPostsBanner(
                    label: '3 new posts',
                    onTap: () => taps++,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final banner = find.byType(CommunityNewPostsBanner);
    expect(tester.getSize(banner).height, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(find.bySemanticsLabel('3 new posts')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    // Square: the fill is a Material without a shape radius, no shadow.
    final material = tester.widget<Material>(
      find.descendant(of: banner, matching: find.byType(Material)),
    );
    expect(material.color, KubusColorRoles.light.foreground);
    expect(material.elevation, 0);
    expect(material.borderRadius, isNull);
    expect(material.shape, isNull);
    await tester.tap(find.text('3 new posts'));
    expect(taps, 1);
    semantics.dispose();
  });

  testWidgets('keeps its height at large text', (tester) async {
    await pump(tester, textScale: 1.8);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(CommunityNewPostsBanner)).height,
        greaterThanOrEqualTo(48));
  });

  testWidgets(
      'it floats, so it stands on the solid offset block: 6 px right and '
      'down, the offset colour, the button\'s size; its label is Sofia Sans',
      (tester) async {
    await pump(tester);
    final block = find.byKey(const ValueKey<String>('new_posts_offset_block'));
    expect(block, findsOneWidget);
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(of: block, matching: find.byType(CustomPaint)),
        )
        .painter! as KubusOffsetBlockPainter;
    expect(painter.block, KubusProductPalette.offsetBlockLight);
    expect(painter.depth, KubusOffsetBlock.phoneDepth);
    final ink = find.descendant(
      of: find.byType(CommunityNewPostsBanner),
      matching: find.byType(Material),
    );
    final button = tester.getRect(ink);
    expect(tester.getSize(block), button.size);
    final label = tester.widget<Text>(find.text('3 new posts'));
    expect(label.style?.fontFamily, KubusTypography.contentFamily);
    // As drawn, not as asked for: a style without a size takes the Material's
    // 14 px (contract 4.2: no text below 15 px).
    expect(
        tester
            .renderObject<RenderParagraph>(find.text('3 new posts'))
            .text
            .style!
            .fontSize,
        15);
    // Focus shows on the ink fill: a tint of the ground.
    final focus = tester.widget<InkWell>(find.byType(InkWell)).focusColor!;
    expect(focus.withValues(alpha: 1), KubusColorRoles.light.ground);
    expect(focus.a, greaterThan(0.1));
  });

  testWidgets(
      'centred as the Feed centres it, the button itself sits on the '
      'screen\'s centre line; the block does not push it left', (tester) async {
    await pump(tester);
    final ink = find.descendant(
      of: find.byType(CommunityNewPostsBanner),
      matching: find.byType(Material),
    );
    final screenWidth =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(tester.getCenter(ink).dx, screenWidth / 2);
    // The banner's own box is the button alone.
    expect(tester.getSize(find.byType(CommunityNewPostsBanner)),
        tester.getSize(ink));
  });

  test('the Slovene banner counts with the dual and the plural', () {
    final sl = lookupAppLocalizations(const Locale('sl'));
    expect(sl.communityNewPostsBanner(1), 'Pokaži 1 novo objavo');
    expect(sl.communityNewPostsBanner(2), 'Pokaži 2 novi objavi');
    expect(sl.communityNewPostsBanner(3), 'Pokaži 3 nove objave');
    expect(sl.communityNewPostsBanner(4), 'Pokaži 4 nove objave');
    expect(sl.communityNewPostsBanner(5), 'Pokaži 5 novih objav');
    expect(sl.communityNewPostsBanner(101), 'Pokaži 101 novo objavo');
    expect(sl.communityNewPostsBanner(102), 'Pokaži 102 novi objavi');
    final en = lookupAppLocalizations(const Locale('en'));
    expect(en.communityNewPostsBanner(1), 'Show 1 new post');
    expect(en.communityNewPostsBanner(2), 'Show 2 new posts');
  });
}
