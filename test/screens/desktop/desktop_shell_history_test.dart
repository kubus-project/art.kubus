import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

void main() {
  testWidgets('shell removes the exact screen entry below the current page',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    expect(errors, isEmpty);

    var scope =
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    scope.pushScreen(const DesktopSubScreen(
      title: 'Following',
      child: Text('Following entry'),
    ));
    await tester.pumpAndSettle();
    final followingIdentity = tester
        .widget<DesktopShellScope>(find.byType(DesktopShellScope))
        .currentScreenIdentity!;

    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    scope.pushScreen(const DesktopSubScreen(
      title: 'Unrelated page',
      child: Text('Upper shell entry'),
    ));
    await tester.pumpAndSettle();
    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    final upperIdentity = scope.currentScreenIdentity!;

    expect(scope.containsScreen!(followingIdentity), isTrue);
    expect(scope.removeScreen!(followingIdentity), isTrue);
    await tester.pumpAndSettle();

    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    expect(scope.containsScreen!(followingIdentity), isFalse);
    expect(scope.containsScreen!(upperIdentity), isTrue);
    expect(scope.currentScreenIdentity, same(upperIdentity));
    expect(find.text('Upper shell entry'), findsOneWidget);
    expect(find.text('Following entry'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('outgoing desktop shell leaves restored venue for the new route',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    const venue = ShareDeepLinkTarget(
        type: ShareEntityType.institution,
        id: '98cd5f6f-7a0a-4306-a25e-08e292d647a1',
        localeCode: 'en');
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    expect(errors, isEmpty);
    final scope =
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    scope.pushScreen(const Text('Exhibition'));
    await tester.pump();
    expect(find.text('Exhibition'), findsOneWidget);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    // Reproduce browser restoration while the outgoing route remains mounted.
    nav.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (context) {
      links.setPending(venue);
      return const Text('Restoring venue');
    }), (_) => false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    expect(links.pending, same(venue));
    await tester.pump(const Duration(milliseconds: 500));
    nav.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const DesktopShell()));
    await tester.pump();
    await tester.pump();
    expect(links.pending, isNull);
    expect(
        tester
            .widget<InstitutionDetailScreen>(
                find.byType(InstitutionDetailScreen))
            .institutionId,
        venue.id);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
