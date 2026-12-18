import 'dart:convert';

import '../backend_api_service.dart';

bool isTwoFactorRequiredError(Object error) {
  if (error is! BackendApiRequestException || error.statusCode != 403) {
    return false;
  }
  try {
    final body = jsonDecode(error.body ?? '');
    return body is Map && body['errorCode'] == 'TWO_FACTOR_REQUIRED';
  } on FormatException {
    return false;
  }
}

String signInFailureMessage(
  Object error, {
  required String fallbackMessage,
  required String twoStepMessage,
}) =>
    isTwoFactorRequiredError(error) ? twoStepMessage : fallbackMessage;
