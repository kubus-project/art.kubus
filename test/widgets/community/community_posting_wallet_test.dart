import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/widgets/community/community_posting_wallet.dart';

void main() {
  group('isCommunityWalletRequiredError', () {
    test('matches an error mentioning WALLET_REQUIRED', () {
      expect(
        isCommunityWalletRequiredError(
          Exception('{"errorCode":"WALLET_REQUIRED"}'),
        ),
        isTrue,
      );
    });

    test('does not match other errors', () {
      expect(
        isCommunityWalletRequiredError(Exception('Request failed: 500')),
        isFalse,
      );
    });
  });
}
