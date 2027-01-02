import 'package:art_kubus/core/document_title_observer.dart';
import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/public_entity_takeover_ready.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Search engines read a page's title after the app has loaded. A public page
/// opens as an unnamed route above the app shell, so its server title was lost
/// as soon as the shell replaced the first page.
void main() {
  final entry = PublicEntryNavigation.instance;
  setUp(entry.resetForTest);
  tearDown(entry.resetForTest);

  const cases = <(ShareEntityType, String)>[
    (ShareEntityType.institution, '/en/institutions/one'),
    (ShareEntityType.institution, '/sl/institucije/one'),
    (ShareEntityType.event, '/en/events/one'),
    (ShareEntityType.exhibition, '/en/exhibitions/one'),
    (ShareEntityType.profile, '/en/profiles/one'),
    (ShareEntityType.collection, '/en/collections/one'),
    (ShareEntityType.post, '/en/posts/one'),
    (ShareEntityType.artwork, '/en/artworks/one'),
  ];
  const serverTitle = 'artKIT — Gallery · Maribor | art.kubus';

  Future<(DocumentTitleObserver, NavigatorState)> openEntry(
    WidgetTester tester,
    ShareEntityType type,
    String path,
  ) async {
    final observer = DocumentTitleObserver(
      retainedTitle: serverTitle,
      retainedPath: path,
      fallbackTitle: () => null,
      shownEntryPath: () => entry.shownEntryPath,
    );
    entry.addListener(observer.shownEntryChanged);
    addTearDown(() => entry.removeListener(observer.shownEntryChanged));
    entry.setEntry(
      type: type,
      entityId: 'one',
      browserRoute: path,
      shellRoute: '/main',
    );
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      locale: Locale(path.substring(1, 3)),
      supportedLocales: const [Locale('en'), Locale('sl')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorKey: navigator,
      navigatorObservers: [observer],
      initialRoute: path,
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(
          settings: RouteSettings(name: path),
          builder: (_) => const SizedBox(),
        ),
      ],
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Text(settings.name ?? ''),
      ),
    ));
    await tester.pump();
    expect(observer.title.value, serverTitle);

    // The shell takes the first page's place; the record is still loading.
    navigator.currentState!.pushReplacementNamed('/main');
    await tester.pumpAndSettle();
    expect(observer.title.value, serverTitle);

    navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => PublicEntityTakeoverReady(
        type: type,
        entityId: 'one',
        child: const Text('the record'),
      ),
    ));
    await tester.pumpAndSettle();
    // The app's address observer reads this whenever the visible page changes.
    expect(entry.visibleEntityUrl, path);
    return (observer, navigator.currentState!);
  }

  for (final (type, path) in cases) {
    testWidgets('$path keeps the server title after the app has loaded',
        (tester) async {
      final (observer, _) = await openEntry(tester, type, path);
      expect(observer.title.value, serverTitle);
    });
  }

  testWidgets('trailing slash event entry keeps its title through navigation',
      (tester) async {
    final (observer, navigator) = await openEntry(
      tester,
      ShareEntityType.event,
      '/en/events/one/',
    );
    expect(entry.shownEntryPath, '/en/events/one/');
    expect(observer.title.value, serverTitle);

    navigator.pushNamed('/settings');
    await tester.pumpAndSettle();
    expect(observer.title.value, isNull);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(observer.title.value, serverTitle);
  });

  testWidgets('other pages above it get their own title, and Back restores it',
      (tester) async {
    final (observer, navigator) = await openEntry(
        tester, ShareEntityType.institution, '/en/institutions/one');

    navigator.pushNamed('/settings');
    await tester.pumpAndSettle();
    expect(observer.title.value, isNull);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(observer.title.value, serverTitle);

    navigator.push(MaterialPageRoute<void>(
      builder: (_) => PublicEntityTakeoverReady(
        type: ShareEntityType.artwork,
        entityId: 'two',
        child: DocumentTitle(
          observer: observer,
          title: 'Another work | art.kubus',
          child: const Text('another work'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(observer.title.value, 'Another work | art.kubus');

    navigator.pop();
    await tester.pumpAndSettle();
    expect(observer.title.value, serverTitle);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(observer.title.value, isNull);
  });

  test('reading the shown entry changes nothing', () {
    entry.setEntry(
      type: ShareEntityType.event,
      entityId: 'one',
      browserRoute: '/en/events/one?from=mail',
      shellRoute: '/main',
    );
    expect(entry.shownEntryPath, '/en/events/one');
    expect(entry.pendingEntryUrl, '/en/events/one?from=mail');
    expect(entry.takeReplaceNextAddress(), isFalse);
  });
}
