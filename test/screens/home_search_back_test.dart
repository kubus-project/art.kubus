import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:flutter/foundation.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:art_kubus/widgets/mobile_shell_exit_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Back and Escape close the Home search and return the focus; only Android
/// asks twice before leaving.
class _Home extends StatefulWidget {
  const _Home();
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  bool searching = false;
  final opener = FocusNode(debugLabel: 'opener');
  @override
  Widget build(BuildContext context) => Scaffold(
          body: Stack(children: [
        TextButton(
            focusNode: opener,
            onPressed: () => setState(() => searching = true),
            child: const Text('open')),
        if (searching)
          Positioned.fill(
              child: HomeSearch(
                  close: () => setState(() => searching = false),
                  select: (_) {})),
      ]));
}

Future<void> _pump(WidgetTester tester) => tester.pumpWidget(const MaterialApp(
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: MobileShellExitScope(child: _Home())));

Future<_HomeState> _open(WidgetTester tester) async {
  await _pump(tester);
  final state = tester.state<_HomeState>(find.byType(_Home));
  state.opener.requestFocus();
  await tester.pump();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  expect(find.byType(HomeSearch), findsOneWidget);
  return state;
}

class _Hit extends HomeSearchService {
  @override
  Future<List<KubusSearchResult>> fetchResults(
          {required SearchContextSnapshot snapshot,
          required String query,
          required KubusSearchConfig config}) async =>
      const [
        KubusSearchResult(
            label: 'Riverside mural',
            kind: KubusSearchResultKind.artwork,
            id: 'a1')
      ];
}

class _Choose extends StatefulWidget {
  const _Choose();
  @override
  State<_Choose> createState() => _ChooseState();
}

class _ChooseState extends State<_Choose> {
  bool searching = false;
  final opener = FocusNode(debugLabel: 'opener');
  @override
  Widget build(BuildContext context) => Scaffold(
          body: Stack(fit: StackFit.expand, children: [
        TextButton(
            focusNode: opener,
            onPressed: () => setState(() => searching = true),
            child: const Text('open')),
        if (searching)
          Positioned.fill(
              child: HomeSearch(
                  service: _Hit(),
                  close: () => setState(() => searching = false),
                  // In the order of HomeScreen's own handler: close, let go of
                  // the focus, open.
                  select: (_) {
                    setState(() => searching = false);
                    FocusScope.of(context).unfocus();
                    Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => const Scaffold(body: Text('page'))));
                  })),
      ]));
}

void main() {
  testWidgets('choosing a result leaves the focus on the opened page',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: _Choose()));
    final state = tester.state<_ChooseState>(find.byType(_Choose));
    state.opener.requestFocus();
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'mural');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Riverside mural'));
    await tester.pumpAndSettle();
    expect(find.text('page'), findsOneWidget);
    expect(state.opener.hasFocus, isFalse);
  });

  testWidgets('Escape closes the search and returns the focus', (tester) async {
    final state = await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(HomeSearch), findsNothing);
    expect(state.opener.hasFocus, isTrue);
  });

  testWidgets('system Back closes the search before the page', (tester) async {
    final state = await _open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(HomeSearch), findsNothing);
    expect(state.opener.hasFocus, isTrue);
    expect(find.byType(SnackBar), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('only Android holds Back to confirm the exit', (tester) async {
    await _pump(tester);
    final scope = tester
        .widget(find.byWidgetPredicate((w) => w is PopScope).first) as PopScope;
    expect(scope.canPop, defaultTargetPlatform != TargetPlatform.android);
  },
      variant: const TargetPlatformVariant(
          {TargetPlatform.android, TargetPlatform.iOS}));
}
