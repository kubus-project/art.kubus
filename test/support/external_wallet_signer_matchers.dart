import 'package:flutter_test/flutter_test.dart';

Matcher get externalWalletNotConnectedError => isA<StateError>().having(
      (error) => error.message,
      'message',
      'External wallet signer is not connected.',
    );
