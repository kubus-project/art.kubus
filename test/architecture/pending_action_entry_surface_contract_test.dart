import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Safe claim and marker entry points must store enough context to reopen the
/// same form after account setup. Provider serialization and executor results
/// are covered by pending-action unit tests.
void main() {
  String read(String path) =>
      File(path).readAsStringSync().replaceAll('\r\n', '\n');

  test('email registration only persists new-account onboarding when new', () {
    final source = read('lib/widgets/auth_methods_panel.dart');
    final start = source.indexOf('final isNewAccount =\n');
    expect(start, isNonNegative);
    final end = source.indexOf('if (!mounted) return;', start);
    expect(end, isNonNegative);
    final registration = source.substring(start, end);

    expect(
      registration,
      contains('accountCreationSignal(registrationResponse) ??'),
    );
    expect(registration, contains('if (isNewAccount)'));
    expect(registration, contains('markAuthOnboardingPending('));
  });
}
