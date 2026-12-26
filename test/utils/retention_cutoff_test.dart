import 'package:art_kubus/utils/retention_cutoff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('is whole days of 24 hours before now, in UTC', () {
    final now = DateTime.utc(2026, 12, 22, 9, 30);

    expect(retentionCutoff(90, now), DateTime.utc(2026, 9, 23, 9, 30));
    expect(
        retentionCutoff(365, now.toLocal()), DateTime.utc(2025, 12, 22, 9, 30));
    expect(retentionCutoff(730, now).isUtc, isTrue);
    expect(now.difference(retentionCutoff(180, now)),
        const Duration(hours: 180 * 24));
  });
}
