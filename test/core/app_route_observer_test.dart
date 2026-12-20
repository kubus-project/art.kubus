import 'package:art_kubus/core/app_route_observer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Listener with RouteAware {
  final events = <String>[];

  @override
  void didPushNext() => events.add('covered');

  @override
  void didPopNext() => events.add('uncovered');
}

void main() {
  testWidgets('a dialog or sheet over a page does not pause its listeners',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [appRouteObserver],
        home: const Scaffold(body: Text('Map')),
      ),
    );
    final context = tester.element(find.text('Map'));
    final listener = _Listener();
    appRouteObserver.subscribe(
      listener,
      ModalRoute.of(context)! as PageRoute<dynamic>,
    );
    addTearDown(() => appRouteObserver.unsubscribe(listener));

    showDialog<void>(context: context, builder: (_) => const Text('Dialog'));
    await tester.pumpAndSettle();
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => const Text('Sheet'),
    );
    await tester.pumpAndSettle();
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    expect(listener.events, isEmpty);

    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const Text('Page')),
    );
    await tester.pumpAndSettle();
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    expect(listener.events, ['covered', 'uncovered']);
  });
}
