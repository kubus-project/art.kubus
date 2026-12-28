import 'package:art_kubus/utils/programme_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('browser schedule clock is 24-hour regardless of device preference', () {
    expect(
      programmeUses24HourClock(isBrowser: true, devicePreference: false),
      isTrue,
    );
  });

  test('installed schedule clock follows the device preference', () {
    expect(
      programmeUses24HourClock(isBrowser: false, devicePreference: true),
      isTrue,
    );
    expect(
      programmeUses24HourClock(isBrowser: false, devicePreference: false),
      isFalse,
    );
  });
}
