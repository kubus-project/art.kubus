import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../helpers/secure_storage_absent.dart';

Rect railBounds(WidgetTester tester) =>
    tester.getRect(find.byType(KubusUprightIslands));

Future<void> withDesktopShell(
  WidgetTester tester, {
  required double width,
  int initialIndex = 0,
  required Future<void> Function(List<String> errors) run,
}) async {
  installEmptySecureStorage();
  SharedPreferences.setMockInitialValues({});
  BackendApiService().setHttpClient(MockClient((_) async => http.Response(
      '{"success":true,"data":[]}', 200,
      headers: {'content-type': 'application/json'})));
  final previousOnError = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: Size(width, 900),
    extraProviders: [
      ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
    ],
    child: DesktopShell(initialIndex: initialIndex),
  );
  FlutterError.onError = previousOnError;
  try {
    await run(errors);
  } finally {
    await tester.pump(const Duration(milliseconds: 1500));
    tester
        .element(find.byType(DesktopShell))
        .read<CollabProvider>()
        .stopInvitePolling();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(errors, isEmpty);
  }
}

/// Ruling R1: the rail stands 40 px from the window edge at every desktop
/// width. A literal on purpose, so the test cannot follow the shared helper if
/// it drifts.
const double railWindowX = 40;

void main() {
  for (final width in const [1440.0, 1920.0, 2422.0]) {
    testWidgets('rail x is shared by Map and Home at $width px',
        (tester) async {
      await withDesktopShell(
        tester,
        width: width,
        initialIndex: 1,
        run: (errors) async {
          expect(errors, isEmpty);

          final mapLeft = railBounds(tester).left;
          expect(
            mapLeft,
            closeTo(railWindowX, 0.01),
          );

          final scope = DesktopShellScope.of(
            tester.element(find.byKey(const ValueKey('island_home'))),
          )!;
          scope.openPlace!(KubusPlace.home);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));

          final homeLeft = railBounds(tester).left;
          expect(homeLeft, closeTo(mapLeft, 0.01));
          expect(
            homeLeft,
            closeTo(railWindowX, 0.01),
          );
        },
      );
    });
  }

  testWidgets('switching Map to Home does not move the rail at 2422 px',
      (tester) async {
    await withDesktopShell(
      tester,
      width: 2422,
      initialIndex: 1,
      run: (errors) async {
        expect(errors, isEmpty);

        final mapLeft = railBounds(tester).left;
        final scope = DesktopShellScope.of(
          tester.element(find.byKey(const ValueKey('island_home'))),
        )!;
        scope.openPlace!(KubusPlace.home);
        await tester.pump();
        final firstHomeFrameLeft = railBounds(tester).left;
        await tester.pump(const Duration(milliseconds: 500));
        final settledHomeLeft = railBounds(tester).left;

        expect(firstHomeFrameLeft, closeTo(mapLeft, 0.01));
        expect(settledHomeLeft, closeTo(mapLeft, 0.01));
      },
    );
  });

  testWidgets('wide Home panel opens on the tappable rail at 2422 px',
      (tester) async {
    await withDesktopShell(
      tester,
      width: 2422,
      run: (errors) async {
        expect(errors, isEmpty);

        final rail = railBounds(tester);
        final activeCell = tester.getRect(
          find.byKey(const ValueKey('island_home')),
        );
        expect(rail.center.dx,
            inInclusiveRange(activeCell.left, activeCell.right));
        await tester.tapAt(Offset(rail.center.dx, activeCell.center.dy));
        await tester.pump(const Duration(milliseconds: 500));

        final panel = tester.getRect(find.byType(KubusIslandPanel));
        expect(panel.left, closeTo(rail.left, 0.01));
      },
    );
  });

  for (final width in const [1200.0, 1440.0]) {
    testWidgets('parent content geometry is preserved at $width px',
        (tester) async {
      await withDesktopShell(
        tester,
        width: width,
        run: (errors) async {
          expect(errors, isEmpty);

          final railLeft = railBounds(tester).left;
          final frame = tester.getRect(find.byType(DesktopHomeSlot));
          final firstTitle =
              tester.getRect(find.byType(KubusSquareTitle).first);
          final expectedTitleLeft = width == 1200 ? 135.0833 : 155.0833;

          expect(railLeft, 40);
          expect(frame.left, 0);
          expect(frame.width, width);
          expect(firstTitle.left, closeTo(expectedTitleLeft, 0.01));
        },
      );
    });
  }

  testWidgets('2400 px Home keeps its centred 1440 px content frame',
      (tester) async {
    await withDesktopShell(
      tester,
      width: 2400,
      run: (errors) async {
        expect(errors, isEmpty);

        final railLeft = railBounds(tester).left;
        final frame = tester.getRect(find.byType(DesktopHomeSlot));
        final firstTitle = tester.getRect(find.byType(KubusSquareTitle).first);

        expect(
          railLeft,
          closeTo(railWindowX, 0.01),
        );
        expect(frame.left, 480);
        expect(frame.width, 1440);
        expect(firstTitle.left, closeTo(635.0833, 0.01));
      },
    );
  });
}
