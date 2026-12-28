import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget home) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: home),
    );

const _question = 'Leave without saving?';

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => CreatorUnsavedGuard.afterLeave = null);

  testWidgets('a clean guard is silent when another part of the page refuses',
      (tester) async {
    var went = false;
    await tester.pumpWidget(_app(const PopScope(
      canPop: false,
      child: CreatorUnsavedGuard(dirty: false, child: SizedBox()),
    )));
    CreatorUnsavedGuard.afterLeave = () => went = true;
    await _back(tester);
    expect(find.text(_question), findsNothing);
    expect(went, isFalse);
    expect(CreatorUnsavedGuard.afterLeave, isNotNull);
  });

  testWidgets('blocks says whether a route has something to lose',
      (tester) async {
    ModalRoute<Object?>? route;
    Widget page({required bool dirty}) => _app(CreatorUnsavedGuard(
          dirty: dirty,
          child: Builder(builder: (context) {
            route = ModalRoute.of(context);
            return const SizedBox();
          }),
        ));
    await tester.pumpWidget(page(dirty: false));
    expect(CreatorUnsavedGuard.blocks(route), isFalse);
    await tester.pumpWidget(page(dirty: true));
    expect(CreatorUnsavedGuard.blocks(route), isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(CreatorUnsavedGuard.blocks(route), isFalse);
  });

  testWidgets('with nothing to pop, Leave still goes on', (tester) async {
    var went = 0;
    var left = 0;
    await tester.pumpWidget(_app(CreatorUnsavedGuard(
      dirty: true,
      onLeft: () => left++,
      child: const SizedBox(),
    )));
    CreatorUnsavedGuard.afterLeave = () => went++;
    await _back(tester);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(went, 1);
    expect(left, 1);
  });

  testWidgets('busy says the message it was given', (tester) async {
    await tester.pumpWidget(_app(const CreatorUnsavedGuard(
      dirty: false,
      busy: true,
      busyMessage: 'Own words',
      child: SizedBox(),
    )));
    await _back(tester);
    expect(find.text('Own words'), findsOneWidget);
  });

  group('the browser goes elsewhere', () {
    testWidgets('nothing to lose: no question', (tester) async {
      await tester.pumpWidget(
          _app(const CreatorUnsavedGuard(dirty: false, child: SizedBox())));
      expect(CreatorUnsavedGuard.confirmLeave(), isNull);
    });

    for (final leave in [true, false]) {
      testWidgets('typed text: ${leave ? 'Leave' : 'Keep editing'}',
          (tester) async {
        var left = 0;
        await tester.pumpWidget(_app(CreatorUnsavedGuard(
          dirty: true,
          onLeft: () => left++,
          child: const SizedBox(),
        )));
        bool? answer;
        CreatorUnsavedGuard.confirmLeave()!.then((value) => answer = value);
        await tester.pumpAndSettle();
        expect(find.text(_question), findsOneWidget);
        await tester.tap(find.text(leave ? 'Leave' : 'Keep editing'));
        await tester.pumpAndSettle();
        expect(answer, leave);
        expect(left, leave ? 1 : 0);
      });
    }

    testWidgets('a running save says why and stays', (tester) async {
      await tester.pumpWidget(_app(const CreatorUnsavedGuard(
        dirty: false,
        busy: true,
        busyMessage: 'Own words',
        child: SizedBox(),
      )));
      expect(await CreatorUnsavedGuard.confirmLeave(), isFalse);
      await tester.pump();
      expect(find.text('Own words'), findsOneWidget);
    });
  });
}
