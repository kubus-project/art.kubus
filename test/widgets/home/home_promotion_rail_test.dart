import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/home/home_promotion_rail.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

HomeRailItem _item(PromotionEntityType type, String title) {
  return HomeRailItem.fromJson(<String, dynamic>{
    'id': title,
    'entityType': type.apiValue,
    'title': title,
    'stats': <String, dynamic>{},
  });
}

IconData _iconFor(PromotionEntityType type) {
  switch (type) {
    case PromotionEntityType.artwork:
      return Icons.palette_outlined;
    case PromotionEntityType.profile:
      return Icons.person_outline;
    case PromotionEntityType.institution:
      return Icons.apartment_outlined;
    case PromotionEntityType.event:
      return Icons.event_outlined;
    case PromotionEntityType.exhibition:
      return Icons.museum_outlined;
  }
}

Widget _harness(Widget child, {double width = 900}) {
  return MaterialApp(
    theme: ThemeData.dark().copyWith(
      extensions: const [KubusColorRoles.dark],
    ),
    home: Scaffold(
      body: Center(child: SizedBox(width: width, child: child)),
    ),
  );
}

// The rail also works in a standalone MaterialApp without the product's
// localization delegate. The institution still has a named role badge.
const _mediaTypes = <PromotionEntityType>[
  PromotionEntityType.artwork,
  PromotionEntityType.institution,
  PromotionEntityType.event,
  PromotionEntityType.exhibition,
];

void main() {
  testWidgets('renders a card per entity type with a non-colour icon signal',
      (tester) async {
    final items = _mediaTypes.map((t) => _item(t, t.apiValue)).toList();
    await tester.pumpWidget(
      _harness(
        HomePromotionRailList(
          items: items,
          placeholderIconBuilder: _iconFor,
          profileFallbackLabel: 'Creator',
          enableHover: true,
        ),
      ),
    );
    await tester.pump();

    for (final t in _mediaTypes) {
      expect(find.text(t.apiValue), findsOneWidget);
      // Entity type stays identifiable without colour via the placeholder icon.
      expect(find.byIcon(_iconFor(t)), findsOneWidget);
    }
    final portrait =
        tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
    expect(portrait.subjectId, PromotionEntityType.institution.apiValue);
    expect(portrait.isInstitution, isTrue);
    expect(find.byKey(const ValueKey('profile-avatar-role-badge')),
        findsOneWidget);
    expect(find.bySemanticsLabel('Institution'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cards are keyboard-focusable and activate on Enter',
      (tester) async {
    final tapped = <String>[];
    await tester.pumpWidget(
      _harness(
        HomePromotionRailList(
          items: [_item(PromotionEntityType.artwork, 'Artwork')],
          placeholderIconBuilder: _iconFor,
          profileFallbackLabel: 'Creator',
          onItemTap: (item) => tapped.add(item.title),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(FocusableActionDetector), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(tapped, contains('Artwork'));
  });

  testWidgets('tapping a card invokes the tap handler', (tester) async {
    final tapped = <String>[];
    await tester.pumpWidget(
      _harness(
        HomePromotionRailList(
          items: [_item(PromotionEntityType.event, 'Event')],
          placeholderIconBuilder: _iconFor,
          profileFallbackLabel: 'Creator',
          onItemTap: (item) => tapped.add(item.title),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Event'));
    expect(tapped, contains('Event'));
  });

  testWidgets('an item with empty promotion metadata shows no promoted mark',
      (tester) async {
    final item = HomeRailItem.fromJson(<String, dynamic>{
      'id': 'plain-artwork',
      'entityType': 'artwork',
      'title': 'Plain artwork',
      'stats': <String, dynamic>{},
      'promotion': <String, dynamic>{},
    });
    await tester.pumpWidget(
      _harness(
        HomePromotionRailList(
          items: [item],
          placeholderIconBuilder: _iconFor,
          profileFallbackLabel: 'Creator',
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.star,
      ),
      findsNothing,
    );
  });
}
