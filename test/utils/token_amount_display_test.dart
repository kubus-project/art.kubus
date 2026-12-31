import 'package:art_kubus/utils/token_amount_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('truncates, never rounds up', () {
    expect(formatTokenRawFloor(BigInt.from(9996000), 6), '9.996');
    expect(formatTokenRawFloor(BigInt.from(9999999), 6, maxFractionDigits: 2),
        '9.99');
    expect(formatTokenRawFloor(BigInt.from(69999600), 6), '69.9996');
    expect(formatTokenRawFloor(BigInt.from(70000000), 6), '70');
  });

  test('a held balance is not shown a step too low', () {
    // 18 decimals ask more of a double than it knows.
    expect(formatTokenAmount(1.2345, decimals: 18), '1.2345');
    expect(formatTokenAmount(0.1235, decimals: 18), '0.1235');
    expect(formatTokenAmount(123456.2345, decimals: 18), '123456.2345');
    expect(formatTokenAmount(1.23449, decimals: 18), '1.2344');
    expect(formatTokenAmount(-0.249995, decimals: 9, places: 6), '-0.249995');
    // Nor a step too high, where the last decimals of a large one still count.
    expect(formatTokenAmount(1234567.129999996, decimals: 9), '1234567.1299');
    expect(formatTokenAmount(1234567.129999996, decimals: 9, places: 2),
        '1234567.12');
    expect(formatTokenAmount(9.999999999, decimals: 9), '9.9999');
    expect(formatTokenAmount(0.3, decimals: 18, places: 18), '0.3');
    // Something is never shown as nothing.
    expect(formatTokenAmount(0.00000001, decimals: 9), '0.00000001');
    expect(formatTokenAmount(0, decimals: 18), '0');
  });

  test('handles zero, whole units and no decimals', () {
    expect(formatTokenRawFloor(BigInt.zero, 6), '0');
    expect(formatTokenRawFloor(BigInt.from(250000000), 6), '250');
    expect(formatTokenRawFloor(BigInt.from(42), 0), '42');
    expect(formatTokenRawFloor(BigInt.from(1), 6), '0');
    expect(formatTokenRawFloor(BigInt.from(1), 6, maxFractionDigits: 6),
        '0.000001');
  });
}
