import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/auth/forgot_password_screen.dart';
import 'package:art_kubus/screens/auth/register_screen.dart';
import 'package:art_kubus/screens/auth/reset_password_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/auth/account_terms_line.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/utils/app_color_utils.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

/// The design rules of account entry, each in one place.
const _desktop = Size(1440, 900);
const _sentence = 'A sentence.';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = _desktop,
  Locale locale = const Locale('en'),
}) async {
  final prior = FlutterError.onError;
  await pumpProductSurface(tester, child: child, size: size, locale: locale);
  FlutterError.onError = prior;
}

/// The middle height of the stop, read off the picture itself.
Future<double> _stopCentre(
    WidgetTester tester, GlobalKey key, Color stop, double right) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    var top = image.height;
    var bottom = -1;
    final want = stop.toARGB32();
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < right; x++) {
        final i = (y * image.width + x) * 4;
        final rgb = (data!.getUint8(i) << 16) |
            (data.getUint8(i + 1) << 8) |
            data.getUint8(i + 2);
        if (rgb == (want & 0xffffff)) {
          if (y < top) top = y;
          if (y > bottom) bottom = y;
        }
      }
    }
    image.dispose();
    expect(bottom, greaterThanOrEqualTo(0), reason: 'no stop in the picture');
    return (top + bottom + 1) / 2;
  }))!;
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        '${locale.languageCode}: sign-in methods carry account terms, '
        'the e-mail form does not', (tester) async {
      await _pump(tester, const SignInScreen(), locale: locale);
      expect(find.byType(AccountTermsLine), findsOneWidget);

      final l10n = await AppLocalizations.delegate.load(locale);
      await tester.tap(find.text(l10n.authContinueWithEmail));
      await tester.pumpAndSettle();
      expect(find.byType(AccountTermsLine), findsNothing);
    });
  }

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        'the stop stands on the first line of the reading column, '
        'every title, ${locale.languageCode}', (tester) async {
      final l = await AppLocalizations.delegate.load(locale);
      for (final title in [
        l.commonSignIn,
        l.authTitleRegister,
        l.authTitleVerify,
        l.authTitleNewPassword,
        l.commonPassword,
        l.authTitleDone,
        l.postAuthTitle,
        l.postAuthNotYet,
      ]) {
        final picture = GlobalKey();
        await _pump(
          tester,
          RepaintBoundary(
            key: picture,
            child: AuthEntryShell(
              key: ValueKey(title),
              title: title,
              lead: _sentence,
              onBack: () {},
              form: const SizedBox(height: 55),
            ),
          ),
          locale: locale,
        );
        await tester.pump(const Duration(seconds: 3));
        final sentence = find.textContaining(_sentence, findRichText: true);
        final context = tester.element(sentence.first);
        final style = KubusFamilyType.of(context).lede;
        final line = style.fontSize! * style.height!;
        final wanted = tester.getTopLeft(sentence.first).dy + line / 2;
        final stop = await _stopCentre(
          tester,
          picture,
          KubusFamilyColors.of(context).stop,
          tester.getTopLeft(sentence.first).dx,
        );
        expect(stop, closeTo(wanted, 3), reason: title);
      }
    });
  }

  testWidgets('13 between fields and between methods, 21 before the action',
      (tester) async {
    final fields = find.byType(TextField);
    final methods = find.byType(KubusAuthMethodButton);
    final action = find.byType(KubusButton);
    final l = await AppLocalizations.delegate.load(const Locale('en'));

    // page, what opens it, then the pairs that must stand apart.
    final table =
        <(String, Widget, String?, List<(Finder, Finder, double)> Function())>[
      (
        'sign in',
        const SignInScreen(),
        null,
        () => [(methods.at(0), methods.at(1), 13)],
      ),
      (
        'sign in with email',
        const SignInScreen(),
        l.authContinueWithEmail,
        () => [
              (fields.at(0), fields.at(1), 13),
              (fields.at(1), action.first, 21),
            ],
      ),
      (
        'register',
        const RegisterScreen(),
        null,
        () => [(methods.at(0), methods.at(1), 13)],
      ),
      (
        'register with email',
        const RegisterScreen(),
        l.authContinueWithEmail,
        () => [
              (fields.at(0), fields.at(1), 13),
              (fields.at(1), fields.at(2), 13),
              (fields.at(2), fields.at(3), 13),
              (fields.at(3), action.first, 21),
            ],
      ),
      (
        'verify',
        const VerifyEmailScreen(email: 'person@example.invalid'),
        null,
        () => [(fields.at(0), action.first, 21)],
      ),
      (
        'forgot',
        const ForgotPasswordScreen(),
        null,
        () => [(fields.at(0), action.first, 21)],
      ),
      (
        'reset',
        const ResetPasswordScreen(token: 'made-up'),
        null,
        () => [
              (fields.at(0), fields.at(1), 13),
              (fields.at(1), action.first, 21),
            ],
      ),
    ];
    final wrong = <String>[];
    for (final (name, page, open, pairs) in table) {
      await _pump(tester, KeyedSubtree(key: ValueKey(name), child: page),
          size: const Size(390, 1200));
      if (open != null) {
        await tester.tap(find.text(open));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
      for (final (above, below, gap) in pairs()) {
        final found = tester.getRect(below).top - tester.getRect(above).bottom;
        if ((found - gap).abs() > 0.5) wrong.add('$name: $found, not $gap');
      }
    }
    expect(wrong, isEmpty);
  });

  testWidgets('a check never tells of a mail that did not leave',
      (tester) async {
    BackendApiService().setHttpClient(MockClient(
        (_) async => http.Response('{"success":true,"verified":false}', 200)));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    await _pump(
        tester,
        const VerifyEmailScreen(
            email: 'person@example.invalid', mailNotSent: true),
        size: const Size(390, 1200));
    await tester.tap(find.text(l.authVerifyLinkOpened));
    await tester.pumpAndSettle();
    expect(find.text(l.authVerifyEmailNotSent), findsOneWidget);
    expect(find.text(l.authVerifyEmailNotConfirmedYet), findsNothing);
  });

  for (final sent in const [false, true]) {
    testWidgets(
        'after a failed first mail the next is called sent only when it was '
        '($sent)', (tester) async {
      BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          sent
              ? '{"success":true,"data":{"emailVerificationSent":true}}'
              : '{"success":true,"message":"If an account exists"}',
          200)));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final l = await AppLocalizations.delegate.load(const Locale('en'));
      const email = 'person@example.invalid';
      await _pump(
          tester, const VerifyEmailScreen(email: email, mailNotSent: true),
          size: const Size(390, 1200));
      await tester.tap(find.text(l.authVerifyEmailResendButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(l.authVerifyEmailNotSent), findsNothing);
      expect(find.text(l.authVerifyEmailSentTo(email)),
          sent ? findsOneWidget : findsNothing);
      // The page and the short notice both say it conditionally.
      expect(find.text(l.authVerifyEmailResendToast),
          sent ? findsOneWidget : findsNWidgets(2));
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  }

  testWidgets('a long action wraps at large text, it is never shrunk',
      (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('sl'));
    final prior = FlutterError.onError;
    await pumpProductSurface(tester,
        child: const VerifyEmailScreen(email: 'person@example.invalid'),
        size: const Size(320, 1600),
        locale: const Locale('sl'),
        textScale: 2);
    FlutterError.onError = prior;
    final label = find.text(l.authVerifyEmailResendButton);
    // What is painted is as large as what was laid out.
    expect(tester.getRect(label).height,
        closeTo(tester.getSize(label).height, 0.5));
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
        'the form action is ink, or the chosen accent, ${brightness.name}',
        (tester) async {
      final prior = FlutterError.onError;
      await pumpProductSurface(tester,
          child: Scaffold(
            body: Center(
              child: KubusButton(form: true, label: 'Go', onPressed: () {}),
            ),
          ),
          brightness: brightness);
      FlutterError.onError = prior;
      (Color, Color) painted() {
        final fill = tester
            .widgetList<DecoratedBox>(find.descendant(
                of: find.byType(KubusButton),
                matching: find.byType(DecoratedBox)))
            .map((b) => (b.decoration as BoxDecoration).color)
            .nonNulls
            .first;
        final text = tester.widget<RichText>(find.descendant(
            of: find.byType(KubusButton), matching: find.byType(RichText)));
        return (fill, text.text.style!.color!);
      }

      double contrast((Color, Color) pair) {
        final a = pair.$1.computeLuminance();
        final b = pair.$2.computeLuminance();
        return (math.max(a, b) + .05) / (math.min(a, b) + .05);
      }

      final context = tester.element(find.byType(KubusButton));
      expect(painted().$1, KubusFamilyColors.of(context).ink);
      expect(contrast(painted()), greaterThanOrEqualTo(4.5));

      const accent = Color(0xFF8E24AA);
      final theme = Theme.of(context);
      final prior2 = FlutterError.onError;
      await pumpProductSurface(tester,
          child: Theme(
            data: theme.copyWith(extensions: [
              ...theme.extensions.values.where((e) => e is! KubusColorRoles),
              KubusColorRoles.of(context).copyWith(
                  userAccent: accent,
                  onUserAccent: AppColorUtils.onColor(accent)),
            ]),
            child: Scaffold(
              body: Center(
                child: KubusButton(form: true, label: 'Go', onPressed: () {}),
              ),
            ),
          ),
          brightness: brightness);
      FlutterError.onError = prior2;
      expect(painted().$1, accent);
      expect(contrast(painted()), greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('links and fields share one left edge', (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    final wrong = <String>[];
    var measured = 0;
    for (final (name, page, open) in <(String, Widget, String?)>[
      ('sign in', const SignInScreen(), null),
      ('sign in with email', const SignInScreen(), l.authContinueWithEmail),
      ('register', const RegisterScreen(), null),
      ('verify', const VerifyEmailScreen(email: 'p@example.invalid'), null),
      ('forgot', const ForgotPasswordScreen(), null),
      (
        'failed',
        PostAuthLoadingScreen(
          payload: const {},
          origin: AuthOrigin.emailPassword,
          coordinator: const _Failing(),
        ),
        null,
      ),
    ]) {
      await _pump(tester, KeyedSubtree(key: ValueKey(name), child: page),
          size: const Size(390, 1200));
      if (open != null) {
        await tester.tap(find.text(open));
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 1));
      final words = find.descendant(
          of: find.byType(TextButton), matching: find.byType(Text));
      for (var i = 0; i < words.evaluate().length; i++) {
        measured++;
        // 21 is the phone's gutter, where fields and buttons start.
        final left = tester.getTopLeft(words.at(i)).dx;
        if (left != 21) {
          wrong.add('$name "${tester.widget<Text>(words.at(i)).data}": $left');
        }
      }
      final fields = find.byType(TextField);
      for (var i = 0; i < fields.evaluate().length; i++) {
        expect(tester.getTopLeft(fields.at(i)).dx, 21, reason: name);
      }
    }
    expect(measured, greaterThan(5));
    expect(wrong, isEmpty);
  });

  testWidgets('the pages draw the family icons and name the language on show',
      (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('sl'));
    for (final (page, open) in <(Widget, bool)>[
      (const SignInScreen(), false),
      (const SignInScreen(), true),
      (const RegisterScreen(), false),
      (const RegisterScreen(), true),
      (const ResetPasswordScreen(token: 'made-up'), false),
    ]) {
      await _pump(tester, KeyedSubtree(key: UniqueKey(), child: page),
          locale: const Locale('sl'));
      if (open) {
        await tester.tap(find.text(l.authContinueWithEmail));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.byType(Icon), findsNothing, reason: '$page $open');
      expect(find.text('SL'), findsOneWidget);
    }
  });

  testWidgets('art.kubus in the sentence carries its mark', (tester) async {
    await _pump(
      tester,
      AuthEntryShell(
        title: 'Done',
        lead: 'Your art.kubus account.',
        onBack: () {},
        form: const SizedBox(),
      ),
    );
    final text = tester
        .widgetList<RichText>(find.byType(RichText))
        .firstWhere((w) => w.text.toPlainText().contains('art.kubus'));
    final marked = <String>[];
    text.text.visitChildren((span) {
      if (span is TextSpan && span.style?.fontStyle == FontStyle.italic) {
        marked.add(span.text ?? '');
      }
      return true;
    });
    expect(marked, ['kubus']);
  });

  testWidgets('a link that no longer works says one thing', (tester) async {
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
        '{"success":false,"error":"Invalid token"}', 400,
        headers: {'content-type': 'application/json'})));
    await _pump(
      tester,
      const VerifyEmailScreen(email: 'person@example.invalid', token: 'dead'),
      size: const Size(390, 1200),
    );
    await tester.pump(const Duration(seconds: 1));
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l.authVerifyLinkDeadLead), findsOneWidget);
    expect(find.text(l.authVerifyEmailSentTo('person@example.invalid')),
        findsNothing);
    expect(find.text(l.authVerifyEmailStatusPending), findsNothing);
    expect(find.text(l.authVerifyEmailFailedInline), findsNothing);
    expect(find.text(l.authVerifyLinkOpened), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(KubusButton), findsOneWidget);
    expect(find.text(l.commonSignIn), findsOneWidget);
    expect(
        tester.getRect(find.byType(KubusButton)).top -
            tester.getRect(find.byType(TextField)).bottom,
        closeTo(21, 0.5));
  });

  testWidgets('desktop progress stands on the grid and says when it failed',
      (tester) async {
    await _pump(
      tester,
      PostAuthLoadingScreen(
        payload: const {},
        origin: AuthOrigin.emailPassword,
        coordinator: const _Failing(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    final shell = tester.widget<AuthEntryShell>(find.byType(AuthEntryShell));
    expect(shell.title, l.postAuthNotYet);
    expect(find.byType(KubusSquareTitle), findsOneWidget);
    // Word, reading column, drawing: the column starts right of the middle
    // of the first third and ends left of the last.
    final retry = tester.getRect(find.byType(KubusButton));
    final word = tester.getRect(find.byType(KubusSquareTitle));
    expect(retry.left, greaterThan(word.left + 400));
    expect(retry.right, lessThan(1000));
    expect(find.byKey(const Key('page_back')), findsNothing);
  });
}

class _Failing extends PostAuthCoordinator {
  const _Failing();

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
    requirements = ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async =>
      const PostAuthResult(completed: false);
}
