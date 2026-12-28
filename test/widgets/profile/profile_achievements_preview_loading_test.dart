import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/achievement_preview_data_state.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/profile/profile_achievements_preview_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('achievement preview loading is one inline loader',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ProfileAchievementsPreviewSection(
            mode: ProfileAchievementsPreviewMode.publicProfile,
            dataState: AchievementPreviewDataState.loading,
          ),
        ),
      ),
    );

    final loading = tester.widget<InlineLoading>(
      find.byKey(const ValueKey<String>('profile-achievements-loading')),
    );
    expect(loading, isA<InlineLoading>());
    expect(find.byType(InlineLoading), findsOneWidget);
  });

  testWidgets(
      'achievement heading reflows at 320px with 2x English and Slovene',
      (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(640, 1280);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final locale in const [Locale('en'), Locale('sl')]) {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => TaskProvider()),
            ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(2),
              ),
              child: child!,
            ),
            home: const Scaffold(
              body: ProfileAchievementsPreviewSection(
                mode: ProfileAchievementsPreviewMode.ownProfile,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: locale.languageCode);
    }
  });
}
