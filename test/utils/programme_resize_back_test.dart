import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/secure_storage_absent.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/utils/creator_shell_navigation.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_phone_detail_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/product_surface_harness.dart';

const _exhibition = Exhibition(
  id: 'resize-programme-show',
  title: 'Rooms for listening',
);

Future<void> _openExhibition(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('open-exhibition')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  // Allow the guest session lookups for the exhibition, collaborators and POAP to finish.
  for (var attempt = 0; attempt < 4; attempt++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

Widget _openButton(BuildContext context) => Center(
      child: TextButton(
        key: const ValueKey('open-exhibition'),
        onPressed: () {
          CreatorShellNavigation.openExhibitionDetailWorkspace(
            context,
            exhibitionId: _exhibition.id,
            initialExhibition: _exhibition,
          );
        },
        child: const Text('Open exhibition'),
      ),
    );

class _HostedShellLauncher extends StatefulWidget {
  const _HostedShellLauncher();

  @override
  State<_HostedShellLauncher> createState() => _HostedShellLauncherState();
}

class _HostedShellLauncherState extends State<_HostedShellLauncher> {
  Widget? _screen;

  @override
  Widget build(BuildContext context) => DesktopShellScope(
        pushScreen: (screen) => setState(() => _screen = screen),
        popScreen: () => setState(() => _screen = null),
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: _screen != null,
        child: _screen ?? Builder(builder: _openButton),
      );
}

void main() {
  installEmptySecureStorage();
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SharedPreferences.getInstance();
  });
  testWidgets(
    'standalone resize to phone keeps Back and detail state',
    (tester) async {
      final renderErrors = await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        child: Builder(builder: _openButton),
      );
      expect(renderErrors, isEmpty);

      await _openExhibition(tester);
      final detail = find.byType(ExhibitionDetailScreen);
      expect(detail, findsOneWidget);
      expect(tester.widget<ExhibitionDetailScreen>(detail).embedded, isFalse);
      final detailState = tester.state(detail);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pump();

      expect(detail, findsOneWidget);
      expect(identical(tester.state(detail), detailState), isTrue);
      expect(find.byType(KubusPhoneDetailFrame), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(find.byType(KubusPhoneIsland), findsOneWidget);
      expect(
        Navigator.of(tester.element(detail)).canPop(),
        isTrue,
        reason: 'the phone island returns to the route underneath the detail',
      );
    },
  );

  testWidgets(
    'phone-width exhibition remains hosted by the live shell',
    (tester) async {
      final renderErrors = await pumpProductSurface(
        tester,
        size: const Size(390, 844),
        child: const _HostedShellLauncher(),
      );
      expect(renderErrors, isEmpty);

      await _openExhibition(tester);
      final detail = find.byType(ExhibitionDetailScreen);
      expect(detail, findsOneWidget);
      expect(tester.widget<ExhibitionDetailScreen>(detail).embedded, isTrue);
      expect(find.byType(DesktopSubScreen), findsOneWidget);
      expect(find.byType(KubusPhoneDetailFrame), findsNothing);
      expect(
        Navigator.of(tester.element(detail)).canPop(),
        isFalse,
        reason: 'the shell stack owns this detail and its Back behavior',
      );
    },
  );
}
