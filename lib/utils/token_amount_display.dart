// Display helpers for token amounts held as raw integer base units.
//
// Economic figures shown next to an eligibility decision must come from the
// same raw units the decision used, and must never round up: a balance of
// 9.996 KUB8 against a 10 KUB8 requirement is insufficient and must not be
// displayed as "10.00".
import 'dart:math' as math;

import 'token_amounts.dart';

/// Formats [raw] base units with [decimals] as a decimal string, TRUNCATED
/// (never rounded up) to at most [maxFractionDigits], trailing zeros
/// removed. `formatTokenRawFloor(BigInt.from(9996000), 6)` → `9.996`;
/// with `maxFractionDigits: 2` → `9.99`.
String formatTokenRawFloor(
  BigInt raw,
  int decimals, {
  int maxFractionDigits = 4,
}) {
  final negative = raw.isNegative;
  final value = raw.abs();
  if (decimals <= 0) return '${negative ? '-' : ''}$value';
  final scale = BigInt.from(10).pow(decimals);
  final whole = value ~/ scale;
  final fraction = value % scale;
  var fractionText = fraction.toString().padLeft(decimals, '0');
  if (fractionText.length > maxFractionDigits) {
    fractionText = fractionText.substring(0, maxFractionDigits);
  }
  fractionText = fractionText.replaceFirst(RegExp(r'0+$'), '');
  final sign = negative ? '-' : '';
  return fractionText.isEmpty ? '$sign$whole' : '$sign$whole.$fractionText';
}

/// How many decimals of [amount] a double really holds. The ones after them are
/// noise and would turn 1.2345 of a token with 18 decimals into 1.2344; one
/// fewer could round 1234567.129999996 up to the next step.
int _knownDecimals(double amount) {
  final value = amount.abs();
  if (value == 0) return 0;
  final power = (math.log(value) / math.ln2).floor();
  return math.max(0, ((51 - power) * math.log(2) / math.ln10).floor());
}

/// An amount as every row writes it: at most [places] decimals, no zeros at
/// its end, never rounded up, and never nothing where there is something.
String formatTokenAmount(double amount, {int decimals = 9, int places = 4}) {
  if (!amount.isFinite || decimals < 0 || decimals > 18) return '–';
  final known = math.min(decimals, _knownDecimals(amount));
  final text = formatTokenRawFloor(
    TokenAmounts.fromDouble(amount, known),
    known,
    maxFractionDigits: places,
  );
  if (text != '0' && text != '-0') return text;
  final units = TokenAmounts.fromDouble(amount, decimals);
  return units == BigInt.zero
      ? text
      : TokenAmounts.fromRawUnits(units, decimals);
}
