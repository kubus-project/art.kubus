import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_phone_detail_frame.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/island_harness.dart';

void main() {
  testWidgets('standalone compact detail shows one phone island',
      (tester) async {
    await pumpWithIsland(
      tester,
      const KubusPhoneDetailFrame(
        place: KubusPlace.map,
        child: Scaffold(body: Text('detail page')),
      ),
    );

    expect(find.text('detail page'), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    // The page runs on beneath the island to the window's edge.
    expect(tester.getRect(find.byType(Scaffold).last).bottom,
        tester.getRect(find.byType(KubusPhoneDetailFrame)).bottom);
  });

  testWidgets('embedded and desktop detail frames do not add an extra island',
      (tester) async {
    await pumpWithIsland(
      tester,
      const KubusPhoneDetailFrame(
        place: KubusPlace.map,
        showIsland: false,
        child: Scaffold(body: Text('embedded detail')),
      ),
    );
    expect(find.byType(KubusPhoneIsland), findsNothing);

    await pumpWithIsland(
      tester,
      const KubusPhoneDetailFrame(
        place: KubusPlace.map,
        child: Scaffold(body: Text('wide detail')),
      ),
      size: const Size(1024, 800),
    );
    expect(find.byType(KubusPhoneIsland), findsNothing);
  });

  testWidgets('keyboard hides island without removing the frame',
      (tester) async {
    await pumpWithIsland(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          viewInsets: EdgeInsets.only(bottom: 280),
        ),
        child: const KubusPhoneDetailFrame(
          place: KubusPlace.profile,
          child: Scaffold(body: Text('profile detail')),
        ),
      ),
    );

    expect(find.text('profile detail'), findsOneWidget);
    expect(find.byType(KubusPhoneDetailFrame), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsNothing);
  });

  testWidgets('wrapping a pushed page preserves its typed route result',
      (tester) async {
    Future<bool?>? result;
    await pumpWithIsland(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () {
              result = Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (routeContext) => KubusPhoneDetailFrame(
                    place: KubusPlace.map,
                    child: Scaffold(
                      body: TextButton(
                        onPressed: () => Navigator.of(routeContext).pop(true),
                        child: const Text('return detail result'),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: const Text('open detail'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open detail'));
    await tester.pumpAndSettle();
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    await tester.tap(find.text('return detail result'));
    await tester.pumpAndSettle();

    expect(await result, isTrue);
  });
}
