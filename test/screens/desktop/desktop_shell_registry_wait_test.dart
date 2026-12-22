import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final registry = DesktopShellRegistry.instance;

  testWidgets('waits for the desktop shell that is still being built',
      (tester) async {
    var runs = 0;
    registry.runWhenRegistered(() => runs++, expectsShell: () => true);
    expect(runs, 0);

    await tester.pump();
    expect(runs, 0, reason: 'no shell has registered yet');

    late BuildContext shell;
    await tester.pumpWidget(Builder(builder: (context) {
      shell = context;
      registry.register(context);
      return const SizedBox();
    }));
    await tester.pump();
    expect(runs, 1);

    await tester.pump();
    expect(runs, 1, reason: 'the action runs once');
    registry.unregister(shell);
  });

  testWidgets('runs at once where no desktop shell will come', (tester) async {
    var runs = 0;
    registry.runWhenRegistered(() => runs++, expectsShell: () => false);
    expect(runs, 1);
  });

  testWidgets('a shell that never arrives does not hold the action for ever',
      (tester) async {
    var runs = 0;
    registry.runWhenRegistered(
      () => runs++,
      expectsShell: () => true,
      maxFrames: 3,
    );
    for (var frame = 0; frame < 3; frame++) {
      expect(runs, 0);
      await tester.pump();
    }
    expect(runs, 1);
  });
}
