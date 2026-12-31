import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';

String _tamperBase64Url(String value) {
  if (value.isEmpty) {
    return value;
  }

  // The first letter always stands for whole bits of the first byte. The last
  // one may hold spare bits, and changing those makes the text unreadable
  // instead of altered.
  final chars = value.split('');
  chars[0] = chars[0] == 'A' ? 'B' : 'A';
  return chars.join();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SolanaWalletService solanaWalletService;
  late EncryptedWalletBackupService backupService;
  late String mnemonic;
  late String walletAddress;

  setUp(() async {
    solanaWalletService = SolanaWalletService();
    backupService = EncryptedWalletBackupService(
      solanaWalletService: solanaWalletService,
    );
    mnemonic = solanaWalletService.generateMnemonic();
    walletAddress =
        (await solanaWalletService.derivePreferredKeyPair(mnemonic)).address;
  });

  test('encrypts and decrypts a wallet backup round trip', () async {
    final backupDefinition = await backupService.buildEncryptedBackupDefinition(
      walletAddress: walletAddress,
      mnemonic: mnemonic,
      recoveryPassword: 'correct horse battery staple',
    );

    final restoredMnemonic = await backupService.decryptMnemonic(
      backupDefinition: backupDefinition,
      recoveryPassword: 'correct horse battery staple',
      expectedWalletAddress: walletAddress,
    );

    expect(restoredMnemonic, mnemonic);
    expect(backupDefinition.walletAddress, walletAddress);
    expect(backupDefinition.kdfName, EncryptedWalletBackupService.kdfName);
  });

  test('rejects the wrong recovery password', () async {
    final backupDefinition = await backupService.buildEncryptedBackupDefinition(
      walletAddress: walletAddress,
      mnemonic: mnemonic,
      recoveryPassword: 'correct horse battery staple',
    );

    expect(
      () => backupService.decryptMnemonic(
        backupDefinition: backupDefinition,
        recoveryPassword: 'wrong password',
        expectedWalletAddress: walletAddress,
      ),
      throwsA(
        isA<EncryptedWalletBackupException>().having(
          (error) => error.message,
          'message',
          contains('incorrect'),
        ),
      ),
    );
  });

  test('rejects tampered encrypted backup ciphertext', () async {
    final backupDefinition = await backupService.buildEncryptedBackupDefinition(
      walletAddress: walletAddress,
      mnemonic: mnemonic,
      recoveryPassword: 'correct horse battery staple',
    );
    final tamperedDefinition = EncryptedWalletBackupDefinition(
      walletAddress: backupDefinition.walletAddress,
      version: backupDefinition.version,
      kdfName: backupDefinition.kdfName,
      kdfParams: backupDefinition.kdfParams,
      salt: backupDefinition.salt,
      wrappedDekNonce: backupDefinition.wrappedDekNonce,
      wrappedDekCiphertext: backupDefinition.wrappedDekCiphertext,
      mnemonicNonce: backupDefinition.mnemonicNonce,
      mnemonicCiphertext: _tamperBase64Url(backupDefinition.mnemonicCiphertext),
      createdAt: backupDefinition.createdAt,
      updatedAt: backupDefinition.updatedAt,
      lastVerifiedAt: backupDefinition.lastVerifiedAt,
      passkeys: backupDefinition.passkeys,
    );

    expect(
      () => backupService.decryptMnemonic(
        backupDefinition: tamperedDefinition,
        recoveryPassword: 'correct horse battery staple',
        expectedWalletAddress: walletAddress,
      ),
      throwsA(
        isA<EncryptedWalletBackupException>().having(
          (error) => error.message,
          'message',
          contains('tampered'),
        ),
      ),
    );
  });

  test('a damaged copy is not called a wrong password', () async {
    const password = 'correct horse battery staple';
    final whole = await backupService.buildEncryptedBackupDefinition(
      walletAddress: walletAddress,
      mnemonic: mnemonic,
      recoveryPassword: password,
    );
    Future<Object?> open({
      String? nonce,
      String? words,
      Map<String, dynamic>? params,
      String password = password,
    }) async {
      try {
        return await backupService.decryptMnemonic(
          backupDefinition: EncryptedWalletBackupDefinition(
            walletAddress: whole.walletAddress,
            version: whole.version,
            kdfName: whole.kdfName,
            kdfParams: params ?? whole.kdfParams,
            salt: whole.salt,
            wrappedDekNonce: nonce ?? whole.wrappedDekNonce,
            wrappedDekCiphertext: whole.wrappedDekCiphertext,
            mnemonicNonce: whole.mnemonicNonce,
            mnemonicCiphertext: words ?? whole.mnemonicCiphertext,
          ),
          recoveryPassword: password,
          expectedWalletAddress: walletAddress,
        );
      } on EncryptedWalletBackupException catch (error) {
        return error.problem;
      }
    }

    expect(await open(), mnemonic);
    expect(await open(password: 'another'), WalletBackupProblem.password);
    expect(await open(nonce: 'not*base64'), WalletBackupProblem.other);
    // The right password over damaged words.
    final written = whole.mnemonicCiphertext;
    final damaged =
        (written.startsWith('A') ? 'B' : 'A') + written.substring(1);
    expect(await open(words: damaged), WalletBackupProblem.other);
    expect(await open(words: damaged, password: 'another'),
        WalletBackupProblem.password);
  });

  test(
      'rejects recovery when the decrypted mnemonic matches a different wallet',
      () async {
    final backupDefinition = await backupService.buildEncryptedBackupDefinition(
      walletAddress: walletAddress,
      mnemonic: mnemonic,
      recoveryPassword: 'correct horse battery staple',
    );
    final otherMnemonic = solanaWalletService.generateMnemonic();
    final otherWalletAddress =
        (await solanaWalletService.derivePreferredKeyPair(otherMnemonic))
            .address;

    expect(
      () => backupService.decryptMnemonic(
        backupDefinition: backupDefinition,
        recoveryPassword: 'correct horse battery staple',
        expectedWalletAddress: otherWalletAddress,
      ),
      throwsA(
        isA<EncryptedWalletBackupException>().having(
          (error) => error.message,
          'message',
          contains('does not match this account wallet'),
        ),
      ),
    );
  });
}
