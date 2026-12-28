import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('short phone keeps the empty message and action above the island',
      (tester) async {
    const size = Size(360, 669);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = ThemeProvider();
    addTearDown(theme.dispose);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme.lightTheme,
      home: MediaQuery(
        data: const MediaQueryData(size: size),
        child: Builder(builder: (context) {
          final clearance = KubusIslandMetrics.contentClearance(context);
          return Scaffold(
            body: Column(
              children: [
                const SizedBox(height: 169),
                Expanded(
                  child: SingleChildScrollView(
                    child: KubusEmptyState(
                      message: 'No editions yet.',
                      actionLabel: 'Open map',
                      onAction: () {},
                    ),
                  ),
                ),
                SizedBox(
                  key: const Key('empty-island-clearance'),
                  height: clearance,
                ),
              ],
            ),
          );
        }),
      ),
    ));
    await tester.pump();

    final message = find.text('No editions yet.');
    final action = find.text('Open map');
    final cube = find.byKey(const ValueKey<String>('kubus-empty-open-cube'));
    final island =
        tester.getRect(find.byKey(const Key('empty-island-clearance')));
    expect(tester.getSize(cube).height, lessThan(KubusEmptyState.phoneCube));
    expect(message.hitTestable(), findsOneWidget);
    expect(action.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(action).dy, lessThanOrEqualTo(island.top));
    expect(tester.takeException(), isNull);
  });
}
