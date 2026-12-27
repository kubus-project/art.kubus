import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const twoFactorError = BackendApiRequestException(
    statusCode: 403,
    path: '/api/auth/login',
    body: '{"errorCode":"TWO_FACTOR_REQUIRED"}',
  );

  test('only the two-factor 403 receives the app update message', () {
    expect(isTwoFactorRequiredError(twoFactorError), isTrue);
    expect(
      signInFailureMessage(
        twoFactorError,
        fallbackMessage: 'Email sign-in failed',
        twoStepMessage: 'Update the app to sign in',
      ),
      'Update the app to sign in',
    );
    expect(
      signInFailureMessage(
        twoFactorError,
        fallbackMessage: 'Google sign-in failed',
        twoStepMessage: 'Update the app to sign in',
      ),
      'Update the app to sign in',
    );

    const otherForbidden = BackendApiRequestException(
      statusCode: 403,
      path: '/api/auth/login',
      body: '{"errorCode":"ACCOUNT_RESTRICTED"}',
    );
    expect(isTwoFactorRequiredError(otherForbidden), isFalse);
    expect(
      signInFailureMessage(
        otherForbidden,
        fallbackMessage: 'Sign-in failed',
        twoStepMessage: 'Update the app to sign in',
      ),
      'Sign-in failed',
    );
  });

  test('status and body must both identify the two-factor response', () {
    expect(
      isTwoFactorRequiredError(const BackendApiRequestException(
        statusCode: 400,
        path: '/api/auth/login',
        body: '{"errorCode":"TWO_FACTOR_REQUIRED"}',
      )),
      isFalse,
    );
    expect(
      isTwoFactorRequiredError(const BackendApiRequestException(
        statusCode: 403,
        path: '/api/auth/login',
        body: 'TWO_FACTOR_REQUIRED',
      )),
      isFalse,
    );
    expect(
      isTwoFactorRequiredError(const BackendApiRequestException(
        statusCode: 403,
        path: '/api/auth/login',
        body: '',
      )),
      isFalse,
    );
  });

  test('keeps the password reset eligibility time from a server refusal', () {
    const refusal = BackendApiRequestException(
      statusCode: 403,
      path: '/api/auth/two-factor/disable',
      body: '{"errorCode":"TWO_FACTOR_PASSWORD_TOO_NEW",'
          '"ineligibleReason":"password_too_new",'
          '"eligibleAt":"2027-01-03T10:25:00.000Z"}',
    );

    final cooldown = TwoFactorPasswordCooldown.tryParse(refusal);
    expect(cooldown?.eligibleAt, DateTime.utc(2027, 1, 3, 10, 25).toLocal());
  });

  test('does not make a cooldown from a different or incomplete refusal', () {
    const unrelated = BackendApiRequestException(
      statusCode: 403,
      path: '/api/auth/two-factor/disable',
      body: '{"errorCode":"TWO_FACTOR_CODE_INVALID",'
          '"eligibleAt":"2027-01-03T10:25:00.000Z"}',
    );
    const noTime = BackendApiRequestException(
      statusCode: 403,
      path: '/api/auth/two-factor/disable',
      body: '{"ineligibleReason":"password_too_new"}',
    );

    expect(TwoFactorPasswordCooldown.tryParse(unrelated), isNull);
    expect(TwoFactorPasswordCooldown.tryParse(noTime), isNull);
  });
}
