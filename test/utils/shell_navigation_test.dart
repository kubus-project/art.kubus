import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/navigation/kubus_phone_detail_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('openInShell keeps a page inside DesktopShellScope',
      (tester) async {
    Widget? currentScreen;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => DesktopShellScope(
            pushScreen: (screen) => setState(() => currentScreen = screen),
            popScreen: () => setState(() => currentScreen = null),
            navigateToRoute: (_) {},
            openNotifications: () {},
            openFunctionsPanel: (_, {content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: currentScreen != null,
            child: Scaffold(
              body: currentScreen ??
                  Builder(
                    builder: (pageContext) => Center(
                      child: TextButton(
                        onPressed: () => openInShell(
                          pageContext,
                          page: const Text('Shell page content'),
                          title: 'Shell page',
                        ),
                        child: const Text('Open in shell'),
                      ),
                    ),
                  ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open in shell'));
    await tester.pumpAndSettle();

    expect(currentScreen, isA<DesktopSubScreen>());
    expect(find.text('Shell page'), findsOneWidget);
    expect(find.text('Shell page content'), findsOneWidget);
  });

  testWidgets('openInShell replace replaces the desktop entry after save',
      (tester) async {
    final stack = <Widget>[];

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => DesktopShellScope(
            pushScreen: (screen) => setState(() => stack.add(screen)),
            replaceScreen: (screen) =>
                setState(() => stack[stack.length - 1] = screen),
            popScreen: () => setState(() => stack.removeLast()),
            navigateToRoute: (_) {},
            openNotifications: () {},
            openFunctionsPanel: (_, {content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: stack.isNotEmpty,
            child: Scaffold(
              body: stack.isEmpty
                  ? Builder(
                      builder: (shellContext) => Center(
                        child: TextButton(
                          onPressed: () => openInShell(
                            shellContext,
                            page: Builder(
                              builder: (creatorContext) => Scaffold(
                                body: Center(
                                  child: TextButton(
                                    onPressed: () => openInShell(
                                      creatorContext,
                                      page: const Scaffold(
                                        body: Center(
                                          child:
                                              Text('Saved exhibition detail'),
                                        ),
                                      ),
                                      title: 'Saved exhibition',
                                      replace: true,
                                    ),
                                    child: const Text('Save and view'),
                                  ),
                                ),
                              ),
                            ),
                            title: 'Exhibition creator',
                          ),
                          child: const Text('Create exhibition'),
                        ),
                      ),
                    )
                  : stack.last,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Create exhibition'));
    await tester.pumpAndSettle();
    expect(find.text('Exhibition creator'), findsOneWidget);
    expect(stack, hasLength(1));

    await tester.tap(find.text('Save and view'));
    await tester.pumpAndSettle();

    expect(stack, hasLength(1));
    expect(find.text('Saved exhibition'), findsOneWidget);
    expect(find.text('Saved exhibition detail'), findsOneWidget);
    expect(find.text('Exhibition creator'), findsNothing);

    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pumpAndSettle();
    expect(stack, isEmpty);
    expect(find.text('Create exhibition'), findsOneWidget);
    expect(find.text('Exhibition creator'), findsNothing);
  });

  testWidgets('openInShell pushes a phone detail frame as a route',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => openInShell(
                  context,
                  page: Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Close detail'),
                      ),
                    ),
                  ),
                  title: 'Phone detail',
                ),
                child: const Text('Open phone detail'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open phone detail'));
    await tester.pumpAndSettle();

    expect(find.byType(KubusPhoneDetailFrame), findsOneWidget);
    expect(find.text('Close detail'), findsOneWidget);

    await tester.tap(find.text('Close detail'));
    await tester.pumpAndSettle();
    expect(find.text('Open phone detail'), findsOneWidget);
  });

  testWidgets(
      'standalone shell route tracks width changes and keeps phone Back',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => openInShell(
                  context,
                  page: const Scaffold(
                    body: Center(child: Text('Desktop detail content')),
                  ),
                  phonePage: Builder(
                    builder: (pageContext) => Scaffold(
                      appBar: AppBar(
                        leading: IconButton(
                          key: const Key('phone_native_back'),
                          onPressed: () => Navigator.of(pageContext).pop(),
                          icon: const Icon(Icons.arrow_back),
                        ),
                        title: const Text('Phone native detail'),
                      ),
                      body: const Center(child: Text('Phone detail content')),
                    ),
                  ),
                  title: 'Responsive detail',
                ),
                child: const Text('Open responsive detail'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open responsive detail'));
    await tester.pumpAndSettle();
    expect(find.byType(KubusPhoneDetailFrame), findsOneWidget);
    expect(find.text('Phone detail content'), findsOneWidget);
    expect(find.byType(DesktopSubScreen), findsNothing);

    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();
    expect(find.byType(KubusPhoneDetailFrame), findsNothing);
    expect(find.byType(DesktopSubScreen), findsOneWidget);
    expect(find.text('Desktop detail content'), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(KubusPhoneDetailFrame), findsOneWidget);
    expect(find.text('Phone detail content'), findsOneWidget);
    await tester.tap(find.byKey(const Key('phone_native_back')));
    await tester.pumpAndSettle();
    expect(find.text('Open responsive detail'), findsOneWidget);
  });

  testWidgets('standalone wide shell route has desktop Back on first frame',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => openInShell(
                  context,
                  page: const Scaffold(
                    body: Center(child: Text('Wide detail content')),
                  ),
                  title: 'Wide detail',
                ),
                child: const Text('Open wide detail'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open wide detail'));
    await tester.pumpAndSettle();
    expect(find.byType(DesktopSubScreen), findsOneWidget);
    expect(find.text('Wide detail'), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);

    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pumpAndSettle();
    expect(find.text('Open wide detail'), findsOneWidget);
  });
}
