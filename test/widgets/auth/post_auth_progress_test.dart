import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

/// Hands the test the run's stage callback and never finishes on its own.
class _Staged extends PostAuthCoordinator {
  final result = Completer<PostAuthResult>();
  late ValueChanged<PostAuthStage> stage;

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) {
    stage = onStageChanged;
    return result.future;
  }
}

PostAuthStep _state(WidgetTester tester, int index) => tester
    .widget<PostAuthStepSquare>(find.byKey(ValueKey('post_auth_step_$index')))
    .state;

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  // Step 2, item 2: every title is in squares on a 390 px phone.
  testWidgets('every account title fits in squares at 390', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final lang in ['en', 'sl']) {
      final l = await AppLocalizations.delegate.load(Locale(lang));
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        for (final title in [
          l.commonSignIn,
          l.authTitleRegister,
          l.authTitleVerify,
          l.authTitleNewPassword,
          l.commonPassword,
          l.authTitleDone,
          l.postAuthTitle,
        ]) {
          expect(
              KubusSquareTitle.rampOf(context, title,
                  slant: KubusSlant.rising, room: 390 - 2 * 21),
              isNotNull,
              reason: title);
        }
        return const SizedBox.shrink();
      })));
    }
  });

  testWidgets('one square for each step a visitor can tell apart',
      (tester) async {
    final coordinator = _Staged();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: PostAuthLoadingScreen(
        payload: const {},
        origin: AuthOrigin.emailPassword,
        coordinator: coordinator,
      ),
    ));
    await tester.pump();
    final l = AppLocalizations.of(
        tester.element(find.byType(PostAuthLoadingScreen)))!;
    expect(
        find.byWidgetPredicate(
            (w) => w is KubusSquareTitle && w.title == l.postAuthTitle),
        findsOneWidget);

    final lines = [
      l.postAuthStepSignIn,
      l.postAuthStepProfile,
      l.postAuthStepSaved,
      l.postAuthStepNearly,
    ];
    final stages = [
      PostAuthStage.securingAccount,
      PostAuthStage.loadingProfile,
      PostAuthStage.syncingSavedItems,
      PostAuthStage.openingWorkspace,
    ];
    for (var present = 0; present < 4; present++) {
      coordinator.stage(stages[present]);
      await tester.pump(const Duration(milliseconds: 250));
      for (var i = 0; i < 4; i++) {
        expect(
            _state(tester, i),
            i < present
                ? PostAuthStep.done
                : i == present
                    ? PostAuthStep.present
                    : PostAuthStep.coming);
        expect(tester.getSize(find.byKey(ValueKey('post_auth_step_$i'))),
            const Size(13, 13));
      }
      expect(find.text(lines[present]), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        if (i != present) expect(find.text(lines[i]), findsNothing);
      }
    }

    coordinator.result.complete(const PostAuthResult(completed: false));
    await tester.pump();
    expect(find.text(l.postAuthFailedTitle), findsOneWidget);
    expect(find.text(l.postAuthRetry), findsOneWidget);
    expect(find.text(l.commonBack), findsOneWidget);
  });
}
