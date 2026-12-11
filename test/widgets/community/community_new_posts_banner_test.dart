import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/community/community_new_posts_banner.dart';
import 'package:flutter/material.dart';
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
}
