import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/auth/account_terms_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _TermsLauncher extends UrlLauncherPlatform {
  final List<String> launchedUrls = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async {
    launchedUrls.add(url);
    return true;
  }
}

Widget _host(Locale locale, {double textScale = 1}) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          textScaler: TextScaler.linear(textScale),
        ),
        child: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(21),
            child: AccountTermsLine(),
          ),
        ),
      ),
    );

void main() {
  late UrlLauncherPlatform original;
  late _TermsLauncher launcher;

  setUp(() {
    original = UrlLauncherPlatform.instance;
    launcher = _TermsLauncher();
    UrlLauncherPlatform.instance = launcher;
  });

  tearDown(() => UrlLauncherPlatform.instance = original);

  for (final (locale, terms, privacy, sentence) in const [
    (
      Locale('en'),
      'Terms',
      'Privacy policy',
      'By making an account you accept the Terms and the Privacy policy.'
    ),
    (
      Locale('sl'),
      'Pogoje uporabe',
      'Politiko zasebnosti',
      'Z ustvarjanjem računa sprejmeš Pogoje uporabe in Politiko zasebnosti.'
    ),
  ]) {
    testWidgets('${locale.languageCode}: sentence has two accessible links',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(locale));

      expect(find.bySemanticsLabel(terms), findsOneWidget);
      expect(find.bySemanticsLabel(privacy), findsOneWidget);
      expect(find.bySemanticsLabel(sentence), findsOneWidget);
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(terms))
            .flagsCollection
            .isLink,
        isTrue,
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(privacy))
            .flagsCollection
            .isLink,
        isTrue,
      );
      for (final entry in [
        (terms, 'account-terms-link-$terms'),
        (privacy, 'account-terms-link-$privacy'),
      ]) {
        final button = tester.widget<TextButton>(
          find.byKey(ValueKey<String>(entry.$2)),
        );
        expect(button.onPressed, isNotNull);
        expect(
          button.style?.minimumSize?.resolve({})?.height,
          greaterThanOrEqualTo(44),
        );
        expect(
          tester.getSize(find.byKey(ValueKey<String>(entry.$2))).height,
          44,
        );
        expect(
          tester.getSize(find.byKey(ValueKey<String>(entry.$2))).width,
          greaterThanOrEqualTo(44),
          reason: '${locale.languageCode}: $terms/$privacy press width',
        );
      }
      semantics.dispose();
    });

    testWidgets('${locale.languageCode}: each legal word opens its page',
        (tester) async {
      await tester.pumpWidget(_host(locale));
      await tester.tap(
        find.byKey(ValueKey<String>('account-terms-link-$terms')),
      );
      await tester.pumpAndSettle();
      expect(launcher.launchedUrls, [
        'https://art.kubus.site/terms-of-use.html',
      ]);

      launcher.launchedUrls.clear();
      await tester.tap(
        find.byKey(ValueKey<String>('account-terms-link-$privacy')),
      );
      await tester.pumpAndSettle();
      expect(launcher.launchedUrls, [
        'https://art.kubus.site/privacy-policy.html',
      ]);
    });
  }

  testWidgets('every line of a wrapped legal link opens its page',
      (tester) async {
    var most = 0;
    var besides = 0;
    for (final scale in const [1.0, 1.5, 2.0, 2.5, 3.0]) {
      await tester.pumpWidget(_host(const Locale('sl'), textScale: scale));
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('account-terms-sentence')),
          matching: find.byType(RichText),
        ),
      );
      final text = paragraph.text.toPlainText();
      for (final (label, address) in const [
        ('Pogoje uporabe', 'https://art.kubus.site/terms-of-use.html'),
        ('Politiko zasebnosti', 'https://art.kubus.site/privacy-policy.html'),
      ]) {
        final start = text.indexOf(label);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + label.length),
        );
        if (boxes.length > most) most = boxes.length;
        for (final box in boxes) {
          launcher.launchedUrls.clear();
          await tester.tapAt(paragraph.localToGlobal(box.toRect().center));
          await tester.pumpAndSettle();
          expect(launcher.launchedUrls, [address], reason: '$label at $box');
        }
        // On the link's first line, the words before it are no link.
        final first = boxes.first;
        if (boxes.length > 1 && first.left > 20) {
          launcher.launchedUrls.clear();
          await tester.tapAt(
            paragraph.localToGlobal(
              Offset(first.left - 10, (first.top + first.bottom) / 2),
            ),
          );
          await tester.pumpAndSettle();
          expect(launcher.launchedUrls, isEmpty, reason: 'before $label');
          besides++;
        }
      }
    }
    expect(besides, greaterThan(0));
    expect(most, greaterThan(1), reason: 'one of the links must wrap here');
  });

  testWidgets('wraps at 390 px with 1.3 text scale', (tester) async {
    await tester.pumpWidget(_host(const Locale('sl'), textScale: 1.3));
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Pogoje uporabe'), findsOneWidget);
    expect(find.bySemanticsLabel('Politiko zasebnosti'), findsOneWidget);
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey<String>('account-terms-sentence')),
          )
          .height,
      lessThan(70),
    );
  });
}
