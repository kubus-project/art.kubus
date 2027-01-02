import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/common/kubus_atmosphere.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/forms/kubus_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Account entry is the family page: flat ground, one heading, one Back, and
/// the form bare on it (R47; no glass, gradients or cards).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget shell({Brightness brightness = Brightness.dark}) {
    final theme = ThemeProvider();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: theme),
        ChangeNotifierProvider<LocaleProvider>(
          create: (_) => LocaleProvider(),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme:
            brightness == Brightness.dark ? theme.darkTheme : theme.lightTheme,
        home: AuthEntryShell(
          title: 'Sign in',
          lead: 'Continue to art.kubus',
          onBack: () {},
          form: const KubusFormTextField(label: 'Email'),
        ),
      ),
    );
  }

  for (final brightness in Brightness.values) {
    for (final width in [390.0, 1440.0]) {
      testWidgets('the family frame ${brightness.name} ${width.round()}',
          (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(shell(brightness: brightness));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(KubusAtmosphere), findsNothing);
        expect(find.byType(Card), findsNothing);
        expect(find.byType(KubusSquareTitle), findsOneWidget);
        expect(find.byKey(const Key('page_back')), findsOneWidget);
        expect(find.byKey(const Key('island_home')), findsNothing);
        expect(find.text('Continue to art.kubus'), findsOneWidget);
        expect(find.byType(KubusFormTextField), findsOneWidget);
      });
    }
  }
}
