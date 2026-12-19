import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web shell leaves the Google SDK loader to google_sign_in_web', () {
    final shell = File('web/index.html').readAsStringSync();
    expect(shell, contains('name="google-signin-client_id"'));
    expect(shell, isNot(contains('accounts.google.com/gsi/client')));
  });
}
