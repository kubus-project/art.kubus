// Pictures of the Badges page. Writes frames only when KUBUS_VISUAL_OUT names a
// folder.
import 'dart:io';

import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/web3/promotions/promotion_checkout_return_screen.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/achievement/badge_board.dart';
import 'package:art_kubus/widgets/achievement/badge_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/badge_fixtures.dart';
import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../support/qa_font_loader.dart';

/// Every drawing at page size, earned and unpainted.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.earned});

  final bool earned;

  @override
  Widget build(BuildContext context) {
    final all = [
      ...badgeDefinitions,
      ...comingDefinitions,
      ...eventDefinitions,
      badgeDefinition('new_on_the_server', 'night_walks', 'rare', 3,
          title: 'Unknown badge'),
    ];
    final board = BadgeBoard.from(
      all,
      earned ? allEarned(all) : const [],
    );
    return Scaffold(
      backgroundColor: KubusFamilyColors.of(context).ground,
      body: ListView(
        padding: const EdgeInsets.all(34),
        children: [
          for (final series in board.series) ...[
            Text(series.category,
                style: badgeText(context, 21, 26, FontWeight.w800)),
            const SizedBox(height: 13),
            BadgeGrid(
              badges: series.badges,
              columns: 7,
              unit: 16,
              gap: 0,
              cell: (badge, height) => BadgeCell(
                badge: badge,
                unit: 16,
                drawingHeight: height,
              ),
            ),
            const SizedBox(height: 21),
          ],
        ],
      ),
    );
  }
}

void main() {
  final out = Platform.environment['KUBUS_VISUAL_OUT'];
  if (out == null || out.isEmpty) {
    test('badges pictures', () {},
        skip: 'Set KUBUS_VISUAL_OUT to a folder to render.');
    return;
  }
  installEmptySecureStorage();
  setUpAll(QaFontLoader.ensureLoaded);

  BadgeTasks drawn() => BadgeTasks(
        definitions: [...badgeDefinitions, ...comingDefinitions],
        progress: drawnProgress(),
      );
  BadgeTasks none() => BadgeTasks(
        definitions: [...badgeDefinitions, ...comingDefinitions],
      );

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    required Size size,
    Brightness brightness = Brightness.light,
    double scale = 1,
    String locale = 'en',
    BadgeTasks? tasks,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final handler = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: size,
      brightness: brightness,
      textScale: scale,
      locale: Locale(locale),
      signedInProfile: qaOwner(),
      extraProviders: [
        if (tasks != null)
          ChangeNotifierProvider<TaskProvider>(create: (_) => tasks),
      ],
      child: child,
    );
    FlutterError.onError = handler;
    expect(errors, isEmpty);
  }

  // Name, size, theme, text scale, language, data.
  final frames =
      <(String, Size, Brightness, double, String, BadgeTasks Function())>[
    ('390-light-en', const Size(390, 844), Brightness.light, 1, 'en', drawn),
    (
      '390-light-en-full',
      const Size(390, 2076),
      Brightness.light,
      1,
      'en',
      drawn
    ),
    ('390-dark-sl', const Size(390, 844), Brightness.dark, 1, 'sl', drawn),
    (
      '390-dark-sl-full',
      const Size(390, 2200),
      Brightness.dark,
      1,
      'sl',
      drawn
    ),
    (
      '390-dark-en-full',
      const Size(390, 2076),
      Brightness.dark,
      1,
      'en',
      drawn
    ),
    ('320-x2-sl', const Size(320, 1800), Brightness.light, 2, 'sl', drawn),
    ('320-x2-sl-full', const Size(320, 6400), Brightness.light, 2, 'sl', drawn),
    ('800-light-en', const Size(800, 1500), Brightness.light, 1, 'en', drawn),
    ('1440-light-en', const Size(1440, 1034), Brightness.light, 1, 'en', drawn),
    ('1440-dark-sl', const Size(1440, 1034), Brightness.dark, 1, 'sl', drawn),
    ('1024-light-sl', const Size(1024, 900), Brightness.light, 1, 'sl', drawn),
    (
      'none-390-light-en',
      const Size(390, 844),
      Brightness.light,
      1,
      'en',
      none
    ),
    (
      'none-1440-light-en',
      const Size(1440, 900),
      Brightness.light,
      1,
      'en',
      none
    ),
  ];

  for (final (name, size, brightness, scale, locale, data) in frames) {
    testWidgets(name, (tester) async {
      await show(
        tester,
        const AchievementsPage(),
        size: size,
        brightness: brightness,
        scale: scale,
        locale: locale,
        tasks: data(),
      );
      await writeFrame(tester, name);
    });
  }

  testWidgets('the opened badge on the phone', (tester) async {
    await show(tester, const AchievementsPage(),
        size: const Size(390, 2076), tasks: drawn());
    await tester.tap(find.byKey(const Key('badge_art_master')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await writeFrame(tester, 'opened-390-light-en');
  });

  testWidgets('the opened badge on the desktop', (tester) async {
    await show(tester, const AchievementsPage(),
        size: const Size(1440, 1034), tasks: drawn());
    await tester.tap(find.byKey(const Key('badge_art_master')));
    await tester.pumpAndSettle();
    await writeFrame(tester, 'opened-1440-light-en');
  });

  for (final brightness in Brightness.values) {
    for (final earned in [true, false]) {
      final name =
          'sheet-${earned ? 'earned' : 'unpainted'}-${brightness.name}';
      testWidgets(name, (tester) async {
        await show(tester, _Sheet(earned: earned),
            size: const Size(980, 1450), brightness: brightness);
        await writeFrame(tester, name);
      });
    }
  }

  testWidgets('the arrival at three moments', (tester) async {
    final tasks = drawn();
    await show(tester, const AchievementsPage(),
        size: const Size(390, 1100), tasks: tasks);
    tasks.progress = drawnProgress(also: ['art_legend']);
    tasks.change();
    await tester.pump();
    await tester.pump();
    for (final (index, ms) in const [300, 350, 300].indexed) {
      await tester.pump(Duration(milliseconds: ms));
      await writeFrame(tester, 'arrival-${index + 1}-390-light');
    }
    await tester.pumpAndSettle();
  });

  for (final status in const ['success', 'cancelled', 'pending']) {
    testWidgets('checkout return $status', (tester) async {
      await show(
        tester,
        PromotionCheckoutReturnScreen(status: status, sessionId: 'cs_test_1'),
        size: const Size(390, 844),
      );
      await writeFrame(tester, 'checkout-$status-390-light');
    });
  }
}
