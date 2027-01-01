import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/ar_marker_scanner.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
      'cancelling a scanned model adds nothing and keeps one ink action',
      (tester) async {
    var additions = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
        child: Builder(
          builder: (context) => MaterialApp(
            theme: context.read<ThemeProvider>().lightTheme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ARMarkerScanner(
                cameraSurfaceBuilder: (_) => const SizedBox.expand(),
                onArtworkFound: (_) => additions++,
              ),
            ),
          ),
        ),
      ),
    );

    final dynamic scanner = tester.state(find.byType(ARMarkerScanner));
    final processing = scanner.debugProcessQRCode(
      jsonEncode({
        'modelUrl': 'https://models.example.test/quiet-square.glb',
        'title': 'The quiet square',
      }),
    ) as Future<void>;
    await tester.pump();
    await tester.pumpAndSettle();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(ARMarkerScanner)))!;
    expect(find.text(l10n.arMarkerScannerLaunchViewerPrompt), findsOneWidget);
    expect(find.byType(KubusSquareButton), findsOneWidget);
    expect(find.text(l10n.commonCancel), findsOneWidget);
    expect(find.byType(LiquidGlassPanel), findsNothing);
    expect(additions, 0);

    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    await processing;

    expect(additions, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a camera that does not start is left to the page to say',
      (tester) async {
    const scanner =
        MethodChannel('dev.steenbakker.mobile_scanner/scanner/method');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(scanner,
        (call) async {
      if (call.method == 'state') return 1;
      if (call.method == 'start') {
        throw PlatformException(
            code: 'MOBILE_SCANNER_CAMERA_ERROR', message: 'raw platform text');
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(scanner, null));
    var failures = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ARMarkerScanner(onCameraFailed: () => failures++),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(failures, 1);
    expect(find.textContaining('raw platform text'), findsNothing);
    expect(find.byIcon(Icons.error), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
  });
}
