import 'dart:async';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/services/spatial_capture_store.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../spatial/spatial_test_fixtures.dart';

void main() {
  final l10n = AppLocalizationsEn();

  testWidgets('a failed resume stays open with the sentence and Retry',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    signOutSpatialAccount();
    final capture = _RetryCapture();
    addTearDown(() {
      capture.dispose();
      signOutSpatialAccount();
    });
    final candidate = InterruptedSpatialCapture(
      captureId: 'capture-1',
      directory: Directory.systemTemp,
      startedAt: DateTime.utc(2026, 12, 24),
      sampleCount: 1,
      transferred: false,
      state: SpatialCaptureDirectoryState.capturing,
    );
    bool? result;
    final pendingResume = Completer<bool>();
    capture.pending = pendingResume;

    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showSpatialCaptureRecoveryDialog(
                  context: context,
                  capture: capture,
                  candidate: candidate,
                );
              },
              child: const Text('Open recovery'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open recovery'));
    await tester.pumpAndSettle();
    expect(find.byType(KubusSquareButton), findsOneWidget);
    expect(find.text(l10n.commonCancel), findsOneWidget);
    await tester.tap(find.text(l10n.spatialRecoveryResume));
    await tester.pump();
    expect(find.text(l10n.spatialRecoveryTitle), findsOneWidget);
    expect(capture.attempts, 1);
    await tester.tapAt(const Offset(4, 4));
    await tester.pump();
    expect(find.text(l10n.spatialRecoveryTitle), findsOneWidget);

    pendingResume.complete(false);
    await tester.pumpAndSettle();

    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.byType(KubusSquareButton), findsOneWidget);
    expect(find.text(l10n.commonCancel), findsOneWidget);
    expect(find.text(l10n.spatialRecoveryTitle), findsOneWidget);
    expect(capture.attempts, 1);

    capture.succeed = true;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(capture.attempts, 2);
    expect(find.text(l10n.spatialRecoveryTitle), findsNothing);
  });

  testWidgets('the recovery dialog closes when its account changes',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    signOutSpatialAccount();
    signInSpatialAccount('account-a', 'wallet-a');
    final capture = _RetryCapture();
    addTearDown(() {
      capture.dispose();
      signOutSpatialAccount();
    });
    final candidate = InterruptedSpatialCapture(
      captureId: 'capture-1',
      directory: Directory.systemTemp,
      startedAt: DateTime.utc(2026, 12, 24),
      sampleCount: 1,
      transferred: false,
      state: SpatialCaptureDirectoryState.capturing,
    );
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showSpatialCaptureRecoveryDialog(
                  context: context,
                  capture: capture,
                  candidate: candidate,
                );
              },
              child: const Text('Open recovery'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open recovery'));
    await tester.pumpAndSettle();
    signInSpatialAccount('account-b', 'wallet-b');
    await tester.pumpAndSettle();

    expect(find.text(l10n.spatialRecoveryTitle), findsNothing);
    expect(result, isNull);
    expect(capture.attempts, 0);
  });
}

class _RetryCapture extends SpatialCaptureProvider {
  int attempts = 0;
  bool succeed = false;
  Completer<bool>? pending;

  @override
  Future<bool> resumeInterrupted(InterruptedSpatialCapture capture) async {
    attempts++;
    final waiting = pending;
    pending = null;
    if (waiting != null) return waiting.future;
    return succeed;
  }
}
