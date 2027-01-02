import 'dart:async';

import 'package:art_kubus/core/browser_entry_router.dart';
import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/url_coherence_observer.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A browser: entries in order, the one shown, and an asynchronous Back.
class _Browser {
  final List<(String, Object?)> entries = <(String, Object?)>[];
  int cursor = 0;
  bool left = false;
  late StartupBrowserRouteInformationProvider provider;

  String get url => entries[cursor].$1;
  Object? get state => entries[cursor].$2;
  List<String> get urls => [for (final entry in entries) entry.$1];

  void report(Map<Object?, Object?> call) {
    final entry = (call['uri']! as String, call['state']);
    if (entries.isEmpty) {
      entries.add(entry);
    } else if (call['replace'] == true) {
      entries[cursor] = entry;
    } else {
      entries.removeRange(cursor + 1, entries.length);
      entries.add(entry);
      cursor++;
    }
  }

  /// `history.go`: until the browser gets to it, the address is the old one.
  void go(int by) {
    Timer(const Duration(milliseconds: 5), () {
      if (cursor + by < 0) {
        left = true;
        return;
      }
      if (cursor + by >= entries.length) return;
      cursor += by;
      final (uri, state) = entries[cursor];
      provider.didPushRouteInformation(
          RouteInformation(uri: Uri.parse(uri), state: state));
    });
  }
}

class _App {
  _App(this.tester,
      {String start = '/community', Widget? home, Object? state}) {
    final initial =
        BrowserEntryRoute.fromUri(Uri.parse(start), historyState: state);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      (call) async {
        if (call.method == 'routeInformationUpdated') {
          browser.report(call.arguments as Map<Object?, Object?>);
        }
        return null;
      },
    );
    final history = BrowserHistoryMirror();
    browser.provider = provider = StartupBrowserRouteInformationProvider(
        initial,
        history: history,
        pageState: () => PublicEntryNavigation.instance.shellPlaceState);
    late final BrowserEntryRouterDelegate router;
    observer = UrlCoherenceObserver(
      enabled: true,
      currentBrowserUrl: () => browser.url,
      report: (url) => router.reportVisibleUri(Uri.parse(url)),
      reportBack: (url) => router.reportVisibleBack(Uri.parse(url)),
      reportShellForward: (url) =>
          router.reportVisibleUri(Uri.parse(url), desktopShell: true),
      reportShellBack: (url) =>
          router.reportVisibleBack(Uri.parse(url), desktopShell: true),
      reportReplace: (url) =>
          router.reportVisibleUri(Uri.parse(url), replace: true),
      reportSteps: (url, count) => router.reportSteps(url, count),
    );
    Route<dynamic> page(RouteSettings settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => home ?? _Page(settings.name!, claims: false),
        );
    delegate = router = BrowserEntryRouterDelegate(
      navigatorKey: key,
      initialConfiguration: initial,
      onGenerateInitialRoutes: (name) => [page(RouteSettings(name: name))],
      onGenerateRoute: page,
      observers: [observer],
      restoreRoute: (configuration, navigator) {
        restored.add(configuration.visibleUri.toString());
        if (rebuilds) {
          navigator.pushAndRemoveUntil(
              page(RouteSettings(name: restored.last)), (_) => false);
        }
      },
      history: history,
      stepBrowserBack: (count) => browser.go(-count),
      steps: observer,
      mayAddSteps: () => touched,
    );
  }

  final WidgetTester tester;
  final _Browser browser = _Browser();
  final GlobalKey<NavigatorState> key = GlobalKey<NavigatorState>();
  final List<String> restored = <String>[];
  bool touched = true;

  /// Whether a restored address builds its page, as the app does.
  bool rebuilds = false;
  late final StartupBrowserRouteInformationProvider provider;
  late final UrlCoherenceObserver observer;
  late final BrowserEntryRouterDelegate delegate;

  NavigatorState get navigator => key.currentState!;
  BuildContext get context => navigator.overlay!.context;
  BuildContext get contextOfPage =>
      tester.element(find.byType(TextButton).first);

  Future<void> start() async {
    await tester.pumpWidget(MaterialApp.router(
      routeInformationProvider: provider,
      routeInformationParser: const BrowserEntryRouteInformationParser(),
      routerDelegate: delegate,
    ));
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  /// The Back button of the browser or the phone.
  Future<void> back() async {
    browser.go(-1);
    await settle();
  }

  Future<void> open(String name, {bool claims = false}) async {
    unawaited(navigator.push<void>(
        MaterialPageRoute<void>(builder: (_) => _Page(name, claims: claims))));
    await settle();
  }

  Future<void> sheet() async {
    unawaited(showModalBottomSheet<void>(
        context: context, builder: (_) => const Text('sheet')));
    await settle();
  }

  Future<void> stop() async {
    observer.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
    delegate.dispose();
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.navigation, null);
  }
}

/// A page; with [claims] it names the record it shows in the address.
class _Page extends StatefulWidget {
  const _Page(this.name, {required this.claims});
  final String name;
  final bool claims;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  Object? _claim;
  int taps = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.claims) {
      _claim ??= PublicEntryNavigation.instance.claim(
        context,
        type: ShareEntityType.artwork,
        entityId: widget.name,
        localizedPath: (language) => '/$language/artworks/${widget.name}',
      );
    }
  }

  @override
  void dispose() {
    PublicEntryNavigation.instance.release(_claim);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: TextButton(
          onPressed: () => setState(() => taps++),
          child: Text('${widget.name} $taps'),
        ),
      );
}

/// A page that shows a record in a card of its own, as the map does.
class _CardPage extends StatefulWidget {
  const _CardPage();

  @override
  State<_CardPage> createState() => _CardPageState();
}

class _CardPageState extends State<_CardPage> {
  final _urls = PublicEntryNavigation.instance;
  Object? _claim, _step;
  bool open = false;

  void show(bool value) {
    setState(() => open = value);
    if (value) {
      _claim = _urls.claim(
        context,
        type: ShareEntityType.marker,
        entityId: 'm1',
        localizedPath: (language) => '/$language/map/m1',
      );
    } else {
      _urls.release(_claim);
      _claim = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _step ??= _urls.claimBackStep(ModalRoute.of(context), () => false,
        takesBack: () => mounted && open);
  }

  @override
  void dispose() {
    _urls
      ..release(_claim)
      ..releaseBackStep(_step);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !open,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) show(false);
        },
        child: Text(open ? 'card' : 'map'),
      );
}

enum _Names { record, address, nothing }

/// The desktop shell's own stack: every page stays mounted under the next.
class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  final _urls = PublicEntryNavigation.instance;
  final List<(String, _Names)> pages = [('p1', _Names.record)];
  final List<BackStepEntry> _history = [];

  void push(String name, _Names names) {
    _urls.recordShellRouteNavigation(ShellRouteNavigation.forward);
    _history.add(BackStepEntry.open(ModalRoute.of(context)!, onRemove: (entry) {
      if (mounted && identical(_history.lastOrNull, entry)) pop();
    }));
    setState(() => pages.add((name, names)));
  }

  void pop() {
    // The first page is the one the app was entered with.
    pages.length > 2
        ? _urls.recordShellRouteNavigation(ShellRouteNavigation.back)
        : _urls.visibilityChanged();
    setState(() {
      _history.removeLast().remove();
      pages.removeLast();
    });
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        for (final (index, (name, names)) in pages.indexed)
          Offstage(
            key: ValueKey<String>(name),
            offstage: index != pages.length - 1,
            child: _ShellPage(name, names, () => pages.length - 1 - index),
          ),
      ]);
}

class _ShellPage extends StatefulWidget {
  const _ShellPage(this.name, this.names, this.pagesAbove);
  final String name;
  final _Names names;
  final int Function() pagesAbove;

  @override
  State<_ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<_ShellPage> {
  final _urls = PublicEntryNavigation.instance;
  Object? _claim;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _claim ??= switch (widget.names) {
      _Names.record => _urls.claim(
          context,
          type: ShareEntityType.profile,
          entityId: widget.name,
          localizedPath: (language) => '/$language/profiles/${widget.name}',
          pagesAbove: () => widget.pagesAbove(),
        ),
      _Names.address => _urls.claimPageAddress(
          context,
          address: () => widget.pagesAbove() == 0 ? '/${widget.name}' : null,
          restore: (_) => false,
        ),
      _Names.nothing => null,
    };
  }

  @override
  void dispose() {
    final claim = _claim;
    widget.names == _Names.address
        ? WidgetsBinding.instance
            .addPostFrameCallback((_) => _urls.releasePageAddress(claim))
        : _urls.release(claim);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(widget.name);
}

void main() {
  tearDown(() => PublicEntryNavigation.instance.resetForTest());

  /// The app entered at a person's address, on a wide window.
  Future<(_App, _ShellState)> atProfile(WidgetTester tester) async {
    PublicEntryNavigation.instance.setEntry(
      type: ShareEntityType.profile,
      entityId: 'p1',
      browserRoute: '/en/profiles/p1',
      shellRoute: '/main',
    );
    final app = _App(tester, start: '/en/profiles/p1', home: const _Shell());
    await app.start();
    return (app, tester.state<_ShellState>(find.byType(_Shell)));
  }

  testWidgets('a post opened from a person\'s posts goes back to those posts',
      (tester) async {
    final (app, shell) = await atProfile(tester);
    shell.push('posts', _Names.nothing);
    await app.settle();
    expect(app.browser.urls, ['/en/profiles/p1', '/en/profiles/p1'],
        reason: 'the posts are one step above the person');

    shell.push('p2', _Names.record);
    await app.settle();
    expect(app.browser.url, '/en/profiles/p2');
    shell.pop();
    await app.settle();
    expect(shell.pages.last.$1, 'posts');
    expect(app.restored, isEmpty, reason: 'nothing is built again');
    expect(app.browser.cursor, 1);

    await app.back();
    expect(shell.pages.last.$1, 'p1');
    expect(app.browser.left, isFalse);
    expect(app.restored, isEmpty);
    await app.back();
    expect(app.browser.left, isTrue);
    await app.stop();
  });

  testWidgets('a page with an address names it over a person', (tester) async {
    final (app, shell) = await atProfile(tester);
    shell.push('saved', _Names.address);
    await app.settle();
    expect(app.browser.urls, ['/en/profiles/p1', '/saved']);
    expect(PublicEntryNavigation.instance.entryIsTop, isFalse);

    shell.push('settings', _Names.nothing);
    await app.settle();
    expect(PublicEntryNavigation.instance.shownEntryPath, isNull);
    shell.pop();
    await app.settle();
    expect(app.browser.url, '/saved');

    shell.pop();
    await app.settle();
    expect(shell.pages, hasLength(1));
    expect(app.browser.url, '/en/profiles/p1');
    expect(app.browser.cursor, 0);
    expect(app.restored, isEmpty);
    expect(PublicEntryNavigation.instance.entryIsTop, isTrue);
    await app.stop();
  });

  testWidgets('Back closes a page without an address, not the app',
      (tester) async {
    final app = _App(tester);
    await app.start();
    await tester.tap(find.byType(TextButton));
    await app.open('composer');
    expect(app.browser.urls, ['/community', '/community']);

    await app.back();
    expect(find.text('composer 0'), findsNothing);
    expect(find.text('/community 1'), findsOneWidget,
        reason: 'the page below keeps what it had');
    expect(app.restored, isEmpty);
    expect(app.browser.left, isFalse);

    await app.back();
    expect(app.browser.left, isTrue);
    await app.stop();
  });

  testWidgets('Back closes a sheet, then the page under it, then leaves',
      (tester) async {
    final app = _App(tester);
    await app.start();
    await app.open('composer');
    await app.sheet();
    expect(app.browser.entries, hasLength(3));

    await app.back();
    expect(find.text('sheet'), findsNothing);
    expect(find.text('composer 0'), findsOneWidget);
    await app.back();
    expect(find.text('composer 0'), findsNothing);
    expect(app.browser.left, isFalse);
    await app.back();
    expect(app.browser.left, isTrue);
    await app.stop();
  });

  testWidgets('Back from a record returns to the page as it was left',
      (tester) async {
    final app = _App(tester);
    await app.start();
    await tester.tap(find.byType(TextButton));
    await app.open('a1', claims: true);
    expect(app.browser.urls, ['/community', '/en/artworks/a1']);

    await app.back();
    expect(find.text('/community 1'), findsOneWidget);
    expect(app.restored, isEmpty, reason: 'nothing is rebuilt');
    expect(app.browser.url, '/community');
    await app.stop();
  });

  testWidgets('closing in the app leaves no dead Back behind', (tester) async {
    final app = _App(tester);
    await app.start();
    await app.open('composer');
    await app.sheet();
    app.navigator.pop();
    await app.settle();
    expect(app.browser.cursor, 1);
    app.navigator.pop();
    await app.settle();
    expect(app.browser.cursor, 0);
    await app.back();
    expect(app.browser.left, isTrue);
    await app.stop();
  });

  testWidgets('both closed at once leaves no dead Back behind', (tester) async {
    final app = _App(tester);
    await app.start();
    await app.open('composer');
    await app.sheet();
    app.navigator.popUntil((route) => route.isFirst);
    await app.settle();
    expect(app.browser.cursor, 0);
    await app.stop();
  });

  testWidgets('a record opened from a sheet takes the place of its step',
      (tester) async {
    final app = _App(tester);
    await app.start();
    await app.sheet();
    app.navigator.pop();
    await app.open('a1', claims: true);
    expect(app.browser.urls, ['/community', '/en/artworks/a1']);
    await app.back();
    expect(find.text('/community 0'), findsOneWidget);
    expect(app.restored, isEmpty);
    await app.back();
    expect(app.browser.left, isTrue);
    await app.stop();
  });

  testWidgets('a menu closed just before a record opens keeps the order',
      (tester) async {
    final app = _App(tester);
    await app.start();
    await app.sheet();
    app.navigator.pop();
    await tester.pump(const Duration(milliseconds: 16));
    await app.open('a1', claims: true);
    expect(app.browser.url, '/en/artworks/a1');
    await app.back();
    expect(app.browser.url, '/community');
    expect(app.restored, isEmpty);
    await app.stop();
  });

  testWidgets('a record opened from a page without an address keeps that page',
      (tester) async {
    final app = _App(tester);
    await app.start();
    await app.open('saved');
    await app.open('a1', claims: true);
    expect(app.browser.urls, ['/community', '/community', '/en/artworks/a1']);
    await app.back();
    expect(find.text('saved 0'), findsOneWidget);
    await app.back();
    expect(find.text('/community 0'), findsOneWidget);
    expect(app.browser.left, isFalse);
    expect(app.restored, isEmpty);
    await app.stop();
  });

  testWidgets('a page that looks twice while Back is on its way goes back once',
      (tester) async {
    // "Following" over Home, a post over both: the arrow of the desktop shell.
    final app = _App(tester)..rebuilds = true;
    final urls = PublicEntryNavigation.instance;
    await app.start();
    await app.open('following');
    urls.recordShellRouteNavigation(ShellRouteNavigation.forward);
    await app.open('p0', claims: true);
    expect(app.browser.urls, ['/community', '/community', '/en/artworks/p0']);

    urls.recordShellRouteNavigation(ShellRouteNavigation.back);
    app.navigator.pop();
    await tester.pump();
    // The browser has not answered yet, and the page below reads its rows.
    urls.visibilityChanged();
    await tester.pump();
    await app.settle();

    expect(find.text('following 0'), findsOneWidget);
    expect(app.browser.cursor, 1);
    expect(app.restored, isEmpty);
    await app.stop();
  });

  testWidgets('a page that asks before it is left keeps its place',
      (tester) async {
    final app = _App(tester);
    await app.start();
    var asked = 0;
    unawaited(app.navigator.push<void>(MaterialPageRoute<void>(
      builder: (_) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) => asked++,
        child: const Text('draft'),
      ),
    )));
    await app.settle();
    await app.back();
    expect(asked, 1);
    expect(find.text('draft'), findsOneWidget);
    expect(app.browser.cursor, 1, reason: 'Back asks again, it does not leave');
    await app.back();
    expect(asked, 2);
    expect(app.browser.left, isFalse);
    await app.stop();
  });

  testWidgets('Back on the question of a page closes the question only',
      (tester) async {
    final app = _App(tester);
    await app.start();
    var asked = 0;
    unawaited(app.navigator.push<void>(MaterialPageRoute<void>(
      builder: (context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) {
          asked++;
          unawaited(showDialog<void>(
              context: context, builder: (_) => const Text('discard?')));
        },
        child: const Text('draft'),
      ),
    )));
    await app.settle();
    await app.back();
    expect(find.text('discard?'), findsOneWidget);
    await app.back();
    expect(find.text('discard?'), findsNothing);
    expect(find.text('draft'), findsOneWidget);
    expect(asked, 1);
    await app.back();
    expect(find.text('discard?'), findsOneWidget);
    expect(app.browser.left, isFalse);
    await app.stop();
  });

  testWidgets('a record that asks with a dialog gets its address back',
      (tester) async {
    final app = _App(tester);
    await app.start();
    unawaited(app.navigator.push<void>(MaterialPageRoute<void>(
      builder: (_) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          unawaited(showDialog<void>(
              context: app.context, builder: (_) => const Text('leave?')));
        },
        child: const _Page('a1', claims: true),
      ),
    )));
    await app.settle();
    await app.back();
    expect(find.text('leave?'), findsOneWidget);
    app.navigator.pop();
    await app.settle();
    expect(app.browser.url, '/en/artworks/a1');
    expect(find.text('a1 0'), findsOneWidget);
    expect(app.restored, isEmpty);
    expect(app.browser.urls, ['/community', '/en/artworks/a1']);
    await app.back();
    expect(find.text('leave?'), findsOneWidget, reason: 'it asks again');
    await app.stop();
  });

  testWidgets('a panel inside the page is a step too', (tester) async {
    final app = _App(tester);
    await app.start();
    var open = false;
    final route = ModalRoute.of(tester.element(find.byType(TextButton)))!;
    final entry = BackStepEntry.open(route, onRemove: (_) => open = false);
    open = true;
    await app.settle();
    expect(app.browser.entries, hasLength(2));
    await app.back();
    expect(open, isFalse);
    expect(app.browser.left, isFalse);
    expect(entry, isNotNull);
    await app.stop();
  });

  testWidgets('a card the page closes itself does not rebuild the page',
      (tester) async {
    final app = _App(tester, start: '/en/map', home: const _CardPage());
    await app.start();
    final page = tester.state<_CardPageState>(find.byType(_CardPage));
    page.show(true);
    await app.settle();
    expect(app.browser.urls, ['/en/map', '/en/map/m1']);

    await app.back();
    expect(find.text('map'), findsOneWidget);
    expect(app.browser.url, '/en/map');
    expect(app.restored, isEmpty);
    expect(tester.state(find.byType(_CardPage)), same(page));
    await app.stop();
  });

  testWidgets('a visitor who only looked leaves with one Back', (tester) async {
    final app = _App(tester)..touched = false;
    await app.start();
    await app.sheet();
    expect(app.browser.entries, hasLength(1));
    await app.stop();
  });

  testWidgets('Forward to a closed step waits; the next one still closes',
      (tester) async {
    final app = _App(tester);
    await app.start();
    await app.sheet();
    await app.back();
    app.browser.go(1);
    await app.settle();
    expect(app.browser.cursor, 1);
    expect(find.text('sheet'), findsNothing);
    await app.sheet();
    await app.back();
    expect(find.text('sheet'), findsNothing);
    expect(app.browser.left, isFalse);
    await app.stop();
  });

  testWidgets('every place of the shell is written into its entry',
      (tester) async {
    final app = _App(tester);
    final urls = PublicEntryNavigation.instance;
    var place = 'community';
    await app.start();
    final step = urls.claimBackStep(ModalRoute.of(app.contextOfPage), () {
      return place != 'community';
    });
    Future<void> go(String to) async {
      place = to;
      urls.shellPlace = (name: to, first: 'community', below: null);
      urls.visibilityChanged();
      await app.settle();
    }

    Object? shown() => unwrapEngineHistoryState(app.browser.state);
    await go('home');
    expect(app.browser.entries, hasLength(2));
    expect(shown(), containsPair('place', 'home'));
    await go('profile');
    expect(app.browser.entries, hasLength(2), reason: 'one step, not two');
    expect(shown(), containsPair('place', 'profile'));

    urls.rememberReloadedPlace(shown());
    expect(urls.takeReloadedPlace(),
        (name: 'profile', first: 'community', below: null));
    expect(urls.takeReloadedPlace(), isNull);
    urls.rememberReloadedPlace(
        const {'place': 'profile', 'firstPlace': 'map', 'belowPlace': 'home'});
    // An entry that names no place forgets the one before it.
    urls.rememberReloadedPlace(const {'place': 9});
    expect(urls.takeReloadedPlace(), isNull);
    urls.rememberReloadedPlace(
        const {'place': 'profile', 'firstPlace': 'map', 'belowPlace': 'home'});
    expect(urls.takeReloadedPlace(),
        (name: 'profile', first: 'map', below: 'home'));
    urls.releaseBackStep(step);
    await app.settle();
    await app.stop();
  });

  testWidgets('a second quick Back closes the next thing', (tester) async {
    final app = _App(tester);
    await app.start();
    await app.open('settings');
    await app.sheet();
    app.browser.go(-1);
    await tester.pump(const Duration(milliseconds: 6));
    app.browser.go(-1);
    await app.settle();
    expect(find.text('sheet'), findsNothing);
    expect(find.text('/community 0'), findsOneWidget);
    expect(app.browser.cursor, 0);
    expect(app.browser.left, isFalse);
    await app.stop();
  });

  testWidgets('two quick Backs close a sheet and the card under it',
      (tester) async {
    final app = _App(tester, start: '/map', home: const _CardPage());
    await app.start();
    tester.state<_CardPageState>(find.byType(_CardPage)).show(true);
    await app.settle();
    expect(app.browser.url, '/en/map/m1');
    await app.sheet();
    app.browser.go(-1);
    await tester.pump(const Duration(milliseconds: 6));
    app.browser.go(-1);
    await app.settle();
    expect(find.text('sheet'), findsNothing);
    expect(find.text('map'), findsOneWidget);
    expect(app.browser.cursor, 0);
    expect(app.browser.left, isFalse);
    await app.stop();
  });

  testWidgets('a shell that goes away takes only its own place along',
      (tester) async {
    final urls = PublicEntryNavigation.instance;
    void first(String _) {}
    void second(String _) {}
    urls
      ..openShellPlace = second
      ..shellPlace = (name: 'home', first: null, below: null)
      ..releaseShellPlace(first);
    expect(urls.shellPlace?.name, 'home');
    urls.releaseShellPlace(second);
    expect(urls.openShellPlace, isNull);
    expect(urls.shellPlace, isNull);
  });

  testWidgets('a panel opened on a page just restored closes with Back',
      (tester) async {
    final app = _App(tester)..rebuilds = true;
    await app.start();
    Future<void> shortly() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    // A link typed by hand: the browser adds the entry, the page is restored.
    app.browser.entries.add(('/marketplace', null));
    app.browser.go(1);
    await shortly();
    expect(app.restored, ['/marketplace']);
    var open = true;
    BackStepEntry.open(
        ModalRoute.of(tester.element(find.text('/marketplace 0')))!,
        onRemove: (_) => open = false);
    await shortly();
    expect(app.browser.entries, hasLength(3));
    app.browser.go(-1);
    await shortly();
    expect(open, isFalse);
    expect(app.browser.cursor, 1);
    expect(app.restored, ['/marketplace']);
    await app.settle();
    await app.stop();
  });

  testWidgets('a reloaded entry counts only what is open', (tester) async {
    // Reloaded on the third entry, with a sheet over a page over the first.
    const state = {'step': 2, 'historyIndex': 2, 'historyBack': '/community'};
    final app = _App(tester, state: state)..touched = false;
    app.browser.entries.insertAll(0, [
      ('/community', const {'historyIndex': 0}),
      (
        '/community',
        const {'historyIndex': 1, 'step': 1, 'historyBack': '/community'}
      ),
    ]);
    app.browser.cursor = 2;
    await app.start();
    expect(app.browser.cursor, 2, reason: 'the page may still be starting');
    app.touched = true;
    app.observer.refresh();
    await app.settle();
    expect(app.browser.cursor, 0, reason: 'no Back stops at what is gone');
    await app.sheet();
    await app.back();
    expect(find.text('sheet'), findsNothing);
    expect(app.browser.left, isFalse);
    await app.back();
    expect(app.browser.left, isTrue);
    await app.stop();
  });

  testWidgets('Forward opens the place of the shell again', (tester) async {
    final app = _App(tester);
    final urls = PublicEntryNavigation.instance;
    var place = 'community';
    await app.start();
    void show(String to) {
      place = to;
      urls.shellPlace = (name: to, first: 'community', below: null);
      urls.visibilityChanged();
    }

    urls.openShellPlace = show;
    final step = urls.claimBackStep(
        ModalRoute.of(app.contextOfPage), () => place != 'community');
    show('home');
    await app.settle();
    expect(app.browser.entries, hasLength(2));
    // The shell's own Back.
    show('community');
    await app.settle();
    expect(app.browser.cursor, 0);
    app.browser.go(1);
    await app.settle();
    expect(place, 'home');
    expect(app.browser.cursor, 1);
    expect(app.browser.entries, hasLength(2));
    urls.releaseBackStep(step);
    await app.settle();
    await app.stop();
  });

  testWidgets('a page taken away leaves no step behind', (tester) async {
    final app = _App(tester);
    final urls = PublicEntryNavigation.instance;
    await app.start();
    unawaited(app.navigator.push<void>(MaterialPageRoute<void>(
        builder: (_) => const _Page('messages', claims: false))));
    await app.settle();
    final gone = ModalRoute.of(tester.element(find.text('messages 0')))!;
    urls.claimBackStep(gone, () => true);
    app.navigator.removeRoute(gone);
    await app.settle();
    urls.claimBackStep(ModalRoute.of(app.contextOfPage), () => false);
    expect(urls.openBackStepsOn(gone), 0);
    await app.stop();
  });

  testWidgets('five steps back at once close five things', (tester) async {
    final app = _App(tester);
    await app.start();
    for (var i = 0; i < 5; i++) {
      await app.open('page$i');
    }
    app.browser.go(-5);
    await app.settle();
    expect(find.text('/community 0'), findsOneWidget);
    expect(app.browser.cursor, 0);
    expect(app.restored, isEmpty);
    await app.stop();
  });
}
