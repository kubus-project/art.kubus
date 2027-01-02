import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/external_link_opener.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Launcher extends UrlLauncherPlatform {
  final List<String> asked = [];
  bool opens = true;
  bool fails = false;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    asked.add(url);
    if (fails) throw StateError('no browser');
    return opens;
  }
}

void main() {
  test('refuses anything that is not https without touching the platform',
      () async {
    expect(await openExternalHttpsLink(Uri.parse('http://example.test/')),
        isFalse);
    expect(
        await openExternalHttpsLink(Uri.parse('file:///etc/passwd')), isFalse);
    expect(
        await openExternalHttpsLink(Uri.parse('javascript:alert(1)')), isFalse);
  });

  group('openExternalLink', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final web = Uri.parse('http://example.test/');
    late _Launcher launcher;
    late BuildContext page;

    Future<void> pumpPage(WidgetTester tester) async {
      final original = UrlLauncherPlatform.instance;
      launcher = _Launcher();
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = original);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Builder(builder: (context) {
          page = context;
          return const SizedBox();
        })),
      ));
    }

    testWidgets('opens a web link and says nothing', (tester) async {
      await pumpPage(tester);
      expect(await openExternalLink(page, web), isTrue);
      await tester.pump();
      expect(launcher.asked, ['$web']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a link the platform will not open is said', (tester) async {
      await pumpPage(tester);
      launcher.opens = false;
      expect(await openExternalLink(page, web), isFalse);
      await tester.pump();
      expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
    });

    testWidgets('a launcher that throws is said in the given words',
        (tester) async {
      await pumpPage(tester);
      launcher.fails = true;
      expect(await openExternalLink(page, web, failure: 'No page'), isFalse);
      await tester.pump();
      expect(find.text('No page'), findsOneWidget);
    });

    testWidgets('anything but a web link is refused and said', (tester) async {
      await pumpPage(tester);
      expect(await openExternalLink(page, Uri.parse('file:///etc/passwd')),
          isFalse);
      expect(await openExternalLink(page, null), isFalse);
      await tester.pump();
      expect(launcher.asked, isEmpty);
      expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
    });
  });
}
