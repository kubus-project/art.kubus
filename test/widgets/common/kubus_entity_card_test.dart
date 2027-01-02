import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_hover_response.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_entity_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _roles = KubusColorRoles.light;
const _fallback = SizedBox.expand(key: ValueKey<String>('fallback'));

Future<void> _pump(
  WidgetTester tester, {
  String title = 'Sun Garden',
  String? subtitle,
  String? imageUrl,
  VoidCallback? onTap,
  bool disableAnimations = false,
  double devicePixelRatio = 1,
}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(extensions: const [_roles]),
        home: MediaQuery(
          data: MediaQueryData(
            disableAnimations: disableAnimations,
            devicePixelRatio: devicePixelRatio,
          ),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 200,
                child: KubusEntityCard(
                  title: title,
                  subtitle: subtitle,
                  imageUrl: imageUrl,
                  mediaAspectRatio: 0.8,
                  mediaFallback: _fallback,
                  onTap: onTap ?? () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

/// The card's own line, drawn over it; null at rest.
Border? _line(WidgetTester tester) => (tester
        .widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(KubusEntityCard.liftKey),
            matching: find.byType(DecoratedBox),
          ),
        )
        .decoration as BoxDecoration)
    .border as Border?;

Future<void> _hover(WidgetTester tester) async {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() => FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.automatic);
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await tester.pump();
  await mouse.moveTo(tester.getCenter(find.byType(KubusEntityCard)));
  await tester.pumpAndSettle();
}

double _lift(WidgetTester tester) => tester
    .widget<Transform>(find.byKey(KubusEntityCard.liftKey))
    .transform
    .getTranslation()
    .y;

void main() {
  testWidgets('the picture keeps its ratio and the caption sits below it', (
    tester,
  ) async {
    await _pump(tester, subtitle: ' Painting ');

    final picture = tester.getRect(find.byKey(_fallback.key!));
    expect(picture.size, const Size(200, 250));
    expect(
      tester.getTopLeft(find.text('Sun Garden')),
      picture.bottomLeft + const Offset(0, KubusSpacing.sm),
    );
    final title = tester.widget<Text>(find.text('Sun Garden'));
    expect(title.maxLines, 2);
    expect(title.style!.fontSize, 17);
    expect(title.style!.fontWeight, FontWeight.w800);
    expect(title.style!.color, _roles.foreground);
    final subtitle = tester.widget<Text>(find.text('Painting'));
    expect(subtitle.maxLines, 1);
    expect(subtitle.style!.fontSize, 15);
    expect(subtitle.style!.color, _roles.foregroundMuted);
    expect(_line(tester), isNull);
    expect(
        tester.widget<AspectRatio>(find.byType(AspectRatio)).aspectRatio, .8);
  });

  testWidgets('the card is one button named by its caption', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await _pump(tester, subtitle: 'Painting', onTap: () => taps += 1);

    final card = find.bySemanticsLabel('Sun Garden, Painting');
    expect(card, findsOneWidget);
    expect(tester.getSemantics(card).flagsCollection.isButton, isTrue);
    expect(find.bySemanticsLabel('Sun Garden'), findsNothing);

    await tester.tap(card);
    expect(taps, 1);
    semantics.dispose();
  });

  testWidgets('hover lifts the card and brings the picture forward', (
    tester,
  ) async {
    await _pump(tester);
    await _hover(tester);

    expect(_lift(tester), -KubusHoverResponse.liftDistance);
    expect(
      tester
          .widget<Transform>(find.byKey(KubusEntityCard.mediaScaleKey))
          .transform
          .getMaxScaleOnAxis(),
      KubusEntityCard.hoverMediaScale,
    );
    expect(_line(tester)!.top.color, _roles.active);
    expect(_line(tester)!.top.width, KubusSizes.hairline);
  });

  testWidgets('keyboard focus draws a ring and activates the card', (
    tester,
  ) async {
    var taps = 0;
    await _pump(tester, onTap: () => taps += 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_line(tester)!.top.color, _roles.focus);
    expect(_line(tester)!.top.width, 2);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(taps, 2);
  });

  testWidgets('reduced motion keeps the line and drops the movement', (
    tester,
  ) async {
    await _pump(tester, disableAnimations: true);
    await _hover(tester);

    expect(_line(tester), isNotNull);
    expect(find.byKey(KubusEntityCard.mediaScaleKey), findsNothing);
    expect(_lift(tester), 0);
  });

  testWidgets('an image decodes within its physical display bounds', (
    tester,
  ) async {
    await _pump(
      tester,
      imageUrl: 'https://cdn.example.com/entity-card.png',
      devicePixelRatio: 3,
    );

    expect(find.byType(KubusCachedImage), findsOneWidget);
    final resized =
        tester.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect(resized.width, isNull);
    expect(resized.height, lessThanOrEqualTo(750));
    expect(resized.height, greaterThan(0));
  });
}
