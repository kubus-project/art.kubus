import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizes whitespace and accepts only 12 or 24 words', () {
    final twelve = List<String>.filled(12, 'word').join('\t');
    final twentyFour = List<String>.filled(24, 'word').join('\n');

    expect(WalletUtils.normalizeRecoveryPhrase('  $twelve  '),
        List<String>.filled(12, 'word').join(' '));
    expect(WalletUtils.recoveryPhraseWordCount(twelve), 12);
    expect(WalletUtils.recoveryPhraseWordCounts, contains(12));
    expect(WalletUtils.recoveryPhraseWordCount(twentyFour), 24);
    expect(WalletUtils.recoveryPhraseWordCounts, contains(24));
    expect(WalletUtils.recoveryPhraseWordCounts,
        isNot(contains(WalletUtils.recoveryPhraseWordCount('one two three'))));
  });
}
