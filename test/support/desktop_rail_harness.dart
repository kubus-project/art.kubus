import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import 'product_surface_harness.dart';
import 'product_v5_qa_fixtures.dart';

const railCapture = Key('rail_capture');

Finder get railPlates => find.descendant(
      of: find.byType(KubusUprightIslands),
      matching: find.byType(KubusIsland),
    );

DesktopShellScope railScope(WidgetTester tester) =>
    DesktopShellScope.of(tester.element(railPlates.first))!;

Future<void> withRail(
  WidgetTester tester, {
  required Size size,
  required Locale locale,
  required Brightness brightness,
  required Future<void> Function() run,
  bool signedIn = true,
  bool reducedMotion = true,
}) async {
  installEmptySecureStorage();
  SharedPreferences.setMockInitialValues({});
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reducedMotion);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  BackendApiService().setHttpClient(MockClient((_) async => http.Response(
      '{"success":true,"data":[]}', 200,
      headers: {'content-type': 'application/json'})));
  addTearDown(
      () => BackendApiService().setHttpClient(createPlatformHttpClient()));
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    brightness: brightness,
    signedInProfile: signedIn ? qaOwner() : null,
    extraProviders: [
      ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
      ChangeNotifierProvider(create: (_) => DeepLinkProvider()),
      ChangeNotifierProvider(create: (_) => PlatformProvider()),
      qaEmailPreferences(),
      if (signedIn) qaWalletProvider(),
    ],
    child: const RepaintBoundary(
      key: railCapture,
      child: DesktopShell(initialIndex: 1),
    ),
  );
  FlutterError.onError = prior;
  try {
    expect(errors, isEmpty);
    await run();
  } finally {
    tester
        .element(find.byType(DesktopShell))
        .read<CollabProvider>()
        .stopInvitePolling();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(seconds: 21));
  }
}
