import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/home/home_panels.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/product_surface_harness.dart';

void main() {
  testWidgets(
      'desktop panels wait for the first reads before composing empties',
      (tester) async {
    var firstReadsComplete = false;
    var artistsEmpty = false;
    late StateSetter updatePanels;

    final errors = await pumpProductSurface(
      tester,
      size: const Size(1200, 1000),
      child: StatefulBuilder(
        builder: (context, setState) {
          updatePanels = setState;
          return HomePanels(
            initialReadsComplete: firstReadsComplete,
            art: const _Panel('art', key: ValueKey('art')),
            artists: artistsEmpty
                ? null
                : const _Panel('artists', key: ValueKey('artists')),
            platform: const _Panel('platform', key: ValueKey('platform')),
            activity: const _Panel('activity', key: ValueKey('activity')),
          );
        },
      ),
    );
    expect(errors, isEmpty);

    expect(find.byKey(const ValueKey('art')), findsNothing);
    expect(find.byKey(const ValueKey('platform')), findsNothing);
    expect(find.byType(HomePanelPair), findsNothing);

    updatePanels(() {
      artistsEmpty = true;
      firstReadsComplete = true;
    });
    await tester.pump();

    final artTop = tester.getTopLeft(find.byKey(const ValueKey('art'))).dy;
    final platformTop =
        tester.getTopLeft(find.byKey(const ValueKey('platform'))).dy;
    final activityTop =
        tester.getTopLeft(find.byKey(const ValueKey('activity'))).dy;
    expect(find.byKey(const ValueKey('artists')), findsNothing);
    expect(platformTop, artTop);
    expect(activityTop, greaterThan(platformTop));
    expect(find.byType(HomePanelPair), findsNWidgets(2));
  });

  testWidgets('a head without a link stands level with a head that has one',
      (tester) async {
    for (final scale in [1.0, 1.4]) {
      final errors = await pumpProductSurface(
        tester,
        size: const Size(1440, 1000),
        textScale: scale,
        child: HomePanelPair(
          _headed(const HomePanelHead('On kubus'), const ValueKey('left')),
          _headed(
            Column(children: [
              HomeHeading('Lately', press: () {}),
              const SizedBox(height: KubusSpace.s8),
            ]),
            const ValueKey('right'),
          ),
        ),
      );
      expect(errors, isEmpty);
      expect(
        tester.getCenter(find.text('On kubus', findRichText: true)).dy,
        moreOrLessEquals(
            tester.getCenter(find.text('Lately', findRichText: true)).dy,
            epsilon: .5),
      );
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('left'))).dy,
        tester.getTopLeft(find.byKey(const ValueKey('right'))).dy,
      );
    }
  });
}

/// The one test below that needs real heads.
Widget _headed(Widget head, Key content) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [head, SizedBox(key: content, height: 40)],
    );

class _Panel extends StatelessWidget {
  const _Panel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 100,
        child: Text(label),
      );
}
