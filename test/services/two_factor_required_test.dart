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
}
