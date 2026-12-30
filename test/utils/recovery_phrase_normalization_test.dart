import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizes whitespace and accepts only 12 or 24 words', () {
    final twelve = List<String>.filled(12, 'word').join('\t');
    final twentyFour = List<String>.filled(24, 'word').join('\n');

    expect(WalletUtils.normalizeRecoveryPhrase('  $twelve  '),
        List<String>.filled(12, 'word').join(' '));
    expect(WalletUtils.recoveryPhraseWordCount(twelve), 12);
    expect(WalletUtils.hasSupportedRecoveryPhraseWordCount(twelve), isTrue);
    expect(WalletUtils.recoveryPhraseWordCount(twentyFour), 24);
    expect(WalletUtils.hasSupportedRecoveryPhraseWordCount(twentyFour), isTrue);
    expect(WalletUtils.hasSupportedRecoveryPhraseWordCount('one two three'),
        isFalse);
  });
}
