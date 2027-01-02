import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/programme_cover_fallback.dart';
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

Widget _buildApp({
  Size size = const Size(390, 844),
  bool embedded = false,
  Map<String, WidgetBuilder> routes = const <String, WidgetBuilder>{},
  ValueChanged<String>? onSwitchToRegister,
  Key? signInKey,
  WalletProvider? walletProvider,
  PostAuthCoordinator postAuthCoordinator = const PostAuthCoordinator(),
}) {
  return MultiProvider(
    providers: <SingleChildWidget>[
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
      if (walletProvider != null)
        ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      routes: routes,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: Scaffold(
          body: SignInScreen(
            key: signInKey,
            embedded: embedded,
            onSwitchToRegister: onSwitchToRegister,
            postAuthCoordinator: postAuthCoordinator,
          ),
        ),
      ),
    ),
  );
}

class _SupersededPostAuthCoordinator extends PostAuthCoordinator {
  const _SupersededPostAuthCoordinator();

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool registrationOpenedFromSignIn = false,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async {
    onStageChanged(PostAuthStage.preparingSession);
    return PostAuthResult(
      completed: false,
      superseded: true,
      isSessionCurrent: () => false,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('login form shows password visibility toggle', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildApp(size: const Size(390, 844)));
    await tester.pump(const Duration(milliseconds: 700));

    var openEmailForm = find.text('Continue with email');
    if (openEmailForm.evaluate().isEmpty) {
      openEmailForm = find.text('Sign in with email');
    }
    if (openEmailForm.evaluate().isNotEmpty) {
      await tester.tap(openEmailForm.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
    } else {
      final showOtherOptions = find.text('Show other options');
      if (showOtherOptions.evaluate().isNotEmpty) {
        await tester.tap(showOtherOptions.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
      }
      final fallbackOpenEmailForm = find.text('Sign in with email');
      if (fallbackOpenEmailForm.evaluate().isNotEmpty) {
        await tester.tap(fallbackOpenEmailForm.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    expect(
        find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.eye),
        findsOneWidget);

    await tester.tap(find
        .byWidgetPredicate((w) => w is KubusIcon && w.glyph == KubusGlyph.eye)
        .first);
    await tester.pump();

    expect(
        find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.eyeoff),
        findsOneWidget);
  });

  for (final embedded in [false, true]) {
    testWidgets(
        'a shown password is hidden again after Back, '
        '${embedded ? "inside another flow" : "own page"}', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildApp(embedded: embedded));
      await tester.pump(const Duration(milliseconds: 700));

      Future<void> press(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await tester.pump(const Duration(milliseconds: 400));
      }

      Finder eye(KubusGlyph glyph) =>
          find.byWidgetPredicate((w) => w is KubusIcon && w.glyph == glyph);
      final openForm = find.text('Continue with email');
      final password = find.byType(EditableText).last;

      await press(openForm);
      await tester.enterText(password, 'river-lane-12');
      await press(eye(KubusGlyph.eye));
      expect(tester.widget<EditableText>(password).obscureText, isFalse);

      await press(
          embedded ? find.text('Show other options') : find.byTooltip('Back'));
      expect(find.byType(EditableText), findsNothing);
      await press(openForm);
      final again = tester.widget<EditableText>(password);
      expect(again.controller.text, 'river-lane-12');
      expect(again.obscureText, isTrue);
    });
  }

  for (final route in ['/forgot-password', '/register']) {
    testWidgets('a shown password is obscured behind $route and retained',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildApp(
        routes: <String, WidgetBuilder>{
          route: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Return to sign-in'),
                ),
              ),
        },
      ));
      await tester.pump(const Duration(milliseconds: 700));

      Future<void> press(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await tester.pump(const Duration(milliseconds: 400));
      }

      Finder eye(KubusGlyph glyph) =>
          find.byWidgetPredicate((w) => w is KubusIcon && w.glyph == glyph);
      await press(find.text('Continue with email'));
      var password = find.byType(EditableText).last;
      await tester.enterText(password, 'kept-password-19');
      await press(eye(KubusGlyph.eye));
      expect(tester.widget<EditableText>(password).obscureText, isFalse);

      await press(find.text(
        route == '/forgot-password'
            ? 'Forgot password?'
            : 'No account yet? Create one',
      ));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Return to sign-in'), findsOneWidget);
      await press(find.text('Return to sign-in'));
      await tester.pump(const Duration(milliseconds: 400));

      password = find.byType(EditableText).last;
      expect(tester.widget<EditableText>(password).controller.text,
          'kept-password-19');
      expect(tester.widget<EditableText>(password).obscureText, isTrue);
    });
  }

  testWidgets('Skip obscures the retained password on its way out',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildApp(routes: <String, WidgetBuilder>{
      '/main': (_) => const Scaffold(),
    }));
    await tester.pump(const Duration(milliseconds: 700));

    Future<void> press(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pump(const Duration(milliseconds: 400));
    }

    await press(find.text('Continue with email'));
    final password = find.byType(EditableText).last;
    await tester.enterText(password, 'kept-password-20');
    await press(find
        .byWidgetPredicate((w) => w is KubusIcon && w.glyph == KubusGlyph.eye));
    expect(tester.widget<EditableText>(password).obscureText, isFalse);

    await tester.ensureVisible(find.text('Skip'));
    await tester.pump();
    await tester.tap(find.text('Skip'));
    // The page is still in sight while the next one comes in.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(password, findsOneWidget);
    expect(tester.widget<EditableText>(password).obscureText, isTrue);
    expect(tester.widget<EditableText>(password).controller.text,
        'kept-password-20');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('switching to registration obscures the retained password',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    var registerOpened = false;
    await tester.pumpWidget(_buildApp(
      onSwitchToRegister: (_) => registerOpened = true,
    ));
    await tester.pump(const Duration(milliseconds: 700));

    Future<void> press(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pump(const Duration(milliseconds: 400));
    }

    Finder eye(KubusGlyph glyph) =>
        find.byWidgetPredicate((w) => w is KubusIcon && w.glyph == glyph);
    await press(find.text('Continue with email'));
    final password = find.byType(EditableText).last;
    await tester.enterText(password, 'kept-password-20');
    await press(eye(KubusGlyph.eye));
    expect(tester.widget<EditableText>(password).obscureText, isFalse);

    await press(find.text('No account yet? Create one'));
    expect(registerOpened, isTrue);
    expect(tester.widget<EditableText>(password).controller.text,
        'kept-password-20');
    expect(tester.widget<EditableText>(password).obscureText, isTrue);
  });

  testWidgets(
      'a superseded embedded sign-in hides the retained password on '
      'return', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final signInKey = GlobalKey();
    final walletProvider = WalletProvider(deferInit: true);
    addTearDown(walletProvider.dispose);
    await tester.pumpWidget(
      _buildApp(
        embedded: true,
        signInKey: signInKey,
        walletProvider: walletProvider,
        postAuthCoordinator: const _SupersededPostAuthCoordinator(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));

    await tester.tap(find.text('Continue with email'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final password = find.byType(EditableText).last;
    await tester.enterText(password, 'kept-after-sign-in-21');
    final eye = find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.eye,
    );
    await tester.tap(eye);
    await tester.pump();
    expect(tester.widget<EditableText>(password).obscureText, isFalse);

    await (signInKey.currentState as dynamic).debugTriggerAuthSuccess(
      const <String, dynamic>{
        'data': <String, dynamic>{
          'user': <String, dynamic>{'id': 'account-a'},
        },
      },
    );
    expect(
      (signInKey.currentState as dynamic).debugEmailPasswordObscured,
      isTrue,
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final returnedPassword = find.byType(EditableText).last;
    expect(
      tester.widget<EditableText>(returnedPassword).controller.text,
      'kept-after-sign-in-21',
    );
    expect(tester.widget<EditableText>(returnedPassword).obscureText, isTrue);
  });

  testWidgets(
      'desktop sign-in keeps the left auth divider and explicit hover overlay',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 900));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildApp(size: const Size(1366, 900)));
    await tester.pump(const Duration(milliseconds: 700));

    final orLabel = find.byWidgetPredicate(
      (widget) =>
          widget is Text && (widget.data ?? '').trim().toLowerCase() == 'or',
      description: 'localized "or" divider label',
    );
    if (!AppConfig.enableWeb3) {
      expect(orLabel, findsNothing);
    } else {
      expect(orLabel, findsWidgets);

      // Step 2, item 9: "or" starts on the edge of the buttons it separates.
      expect(
          tester.getRect(orLabel.first).left,
          moreOrLessEquals(
              tester.getRect(find.byType(KubusAuthMethodButton).first).left,
              epsilon: 1));
    }

    // R47 and the lead's note of 22 December: the desktop page is title, form
    // and one drawing, side by side.
    final drawing = tester.getRect(find.byType(ProgrammeCoverFallback));
    final method = tester.getRect(find.byType(KubusAuthMethodButton).first);
    expect(method.left, greaterThan(1366 / 4));
    expect(drawing.left, greaterThan(method.right));
    final ElevatedButton primaryAction =
        tester.widget<ElevatedButton>(find.byType(ElevatedButton).first);
    final hoverOverlay = primaryAction.style?.overlayColor
        ?.resolve(<WidgetState>{WidgetState.hovered});
    expect(hoverOverlay, isNotNull);
  });
}
