import 'dart:convert';

import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/security/recent_sign_in_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Made-up values only: nothing here is a real token or code.
const String samplePendingToken = 'made-up-pending-token';

String confirmationStatus([String account = 'sample']) => jsonEncode({
      'accountId': account,
      'hasEmail': true,
      'email': 'person@example.test',
    });

http.Response jsonAnswer(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status,
        headers: const {'content-type': 'application/json'});

/// The 403 a first step answers when the account has two-step sign-in on.
http.Response twoFactorChallenge({
  List<String> methods = const ['totp', 'recovery_code'],
  int expiresInSeconds = 300,
}) =>
    jsonAnswer(403, {
      'success': false,
      'errorCode': 'TWO_FACTOR_REQUIRED',
      'requiresTwoFactor': true,
      'twoFactor': {
        'pendingToken': samplePendingToken,
        'expiresInSeconds': expiresInSeconds,
        'methods': methods,
        'recovery': {
          'requestedAt': null,
          'availableAt': null,
          'expiresAt': null,
        },
      },
    });

http.Response signInSuccess() => jsonAnswer(200, {
      'success': true,
      'data': {
        'token': 'made-up-session-token',
        'user': {'id': 'sample', 'email': 'person@example.test'},
      },
    });

/// An action that wants a sign-in of the last ten minutes.
http.Response reauthRequired() =>
    jsonAnswer(401, {'success': false, 'errorCode': 'REAUTH_REQUIRED'});

/// A recent password reset delays disabling two-step sign-in.
http.Response passwordTooNew(DateTime eligibleAt) => jsonAnswer(403, {
      'success': false,
      'errorCode': 'TWO_FACTOR_PASSWORD_TOO_NEW',
      'ineligibleReason': 'password_too_new',
      'eligibleAt': eligibleAt.toUtc().toIso8601String(),
    });

/// Answers the "Sign in again" sheet with the password. The page behind it may
/// keep spinning, so this pumps instead of settling.
Future<void> confirmWithPassword(WidgetTester tester) async {
  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  await settle();
  final sheet = find.byType(RecentSignInSheet);
  expect(sheet, findsOneWidget);
  await tester.enterText(
      find.byKey(const ValueKey('reauth_password')), 'made-up-password');
  await tester.pump();
  final confirm =
      find.descendant(of: sheet, matching: find.byType(KubusButton));
  await tester.ensureVisible(confirm.first);
  await tester.tap(confirm.first);
  await settle();
}
