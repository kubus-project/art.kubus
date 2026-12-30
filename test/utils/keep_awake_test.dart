import 'package:art_kubus/utils/keep_awake.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a system that refuses to stay awake is not an error',
      (tester) async {
    var asked = 0;
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async {
        asked++;
        return const StandardMessageCodec()
            .encodeMessage(<Object?>['NotAllowedError', 'denied', null]);
      },
    );

    KeepAwake.start();
    await tester.pump();
    KeepAwake.stop();
    await tester.pump();

    expect(asked, 2);
    expect(tester.takeException(), isNull);
  });
}
