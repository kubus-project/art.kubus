import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth/contextual_activation_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The activation gate sits over the community screen. Its surface must be
/// opaque: a translucent fill let the composer text and action icons show
/// through the copy and the buttons (seen in light and dark).
void main() {
  Future<void> openGate(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    Brightness brightness = Brightness.light,
    PendingActionType? action = PendingActionType.like,
    PendingActionTargetType? target = PendingActionTargetType.post,
    Size size = const Size(390, 844),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        theme: ThemeData(
          brightness: brightness,
          splashFactory: NoSplash.splashFactory,
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showContextualActivationSheet(
                  context,
                  actionType: action,
                  targetType: target,
                  fallbackActionLabel: 'like',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
        'the activation gate surface is opaque (${brightness.name} theme)',
        (tester) async {
      await openGate(tester, brightness: brightness);
      expect(find.text('Like this post'), findsOneWidget);

      final surface = tester.widget<Material>(
        find
            .ancestor(
              of: find.byType(SingleChildScrollView),
              matching: find.byWidgetPredicate(
                (w) => w is Material && w.type == MaterialType.canvas,
              ),
            )
            .first,
      );
      expect(surface.color, isNotNull);
      expect(surface.color!.a, 1.0);
    });
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('"Not now" is a text action (${brightness.name} theme)',
        (tester) async {
      await openGate(tester, brightness: brightness);
      final words = find.descendant(
        of: find.text('Not now'),
        matching: find.byType(RichText),
      );
      final style = tester.widget<RichText>(words).text.style!;
      expect(style.color,
          KubusFamilyColors.of(tester.element(find.text('Not now'))).active);
      expect(style.decoration, TextDecoration.underline);
    });
  }

  testWidgets('a pressed action is said to be kept, a page only names the use',
      (tester) async {
    const kept = 'What you started is kept. It goes on once you have an '
        'account.';
    await openGate(tester,
        action: PendingActionType.addMarker,
        target: PendingActionTargetType.marker);
    expect(find.text('Add a place to the map'), findsOneWidget);
    expect(find.text(kept), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Add a place to the map'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await openGate(tester, action: null, target: null);
    expect(find.text('Create a free account to like'), findsOneWidget);
    expect(find.text(kept), findsNothing);
  });

  testWidgets('the panel on a wide window has one way of closing beside it',
      (tester) async {
    await openGate(tester, size: const Size(1440, 900));
    expect(find.text('Like this post'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Like this post'), findsNothing);
  });

  testWidgets('the Slovenian like button names the action, as the heart does',
      (tester) async {
    final sl = AppLocalizationsSl();
    // The heart reads "Všečkaj"; the confirmation button must use the same verb.
    expect(sl.activationConfirmLikeCta, 'Všečkaj');
  });
}
