import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'encrypted_wallet_backup_service.dart';
import '../utils/secure_bytes.dart';

class WalletPasskeyWrappedRecoveryKey {
  const WalletPasskeyWrappedRecoveryKey({
    required this.encryptedWrappedRecoveryKey,
    required this.encryptedWrappedRecoveryKeyNonce,
    required this.wrappingAlgorithm,
  });

  final String encryptedWrappedRecoveryKey;
  final String encryptedWrappedRecoveryKeyNonce;
  final String wrappingAlgorithm;
}

class WalletPasskeyCryptoService {
  static const String wrappingAlgorithm = 'webauthn-prf-hkdf-sha256-aes-gcm-v1';
  static const int _nonceLength = 12;

  final AesGcm _aesGcm = AesGcm.with256bits();

  Future<SecretKey> _deriveWrappingKey({
    required String prfOutputBase64,
    required String walletAddress,
    required String credentialId,
    required int backupVersion,
  }) {
    final hkdf = Hkdf(
      hmac: Hmac.sha256(),
      outputLength: 32,
    );
    final info = utf8.encode(
      'art.kubus.wallet-passkey-recovery.v1|'
      'wallet=${walletAddress.trim()}|'
      'credential=${credentialId.trim()}|'
      'backup=$backupVersion',
    );
    return hkdf.deriveKey(
      secretKey: SecretKey(decodeBase64Url(prfOutputBase64)),
      nonce: utf8.encode('art.kubus passkey wallet recovery'),
      info: info,
    );
  }

  Future<WalletPasskeyWrappedRecoveryKey> wrapMnemonic({
    required String mnemonic,
    required String prfOutputBase64,
    required String walletAddress,
    required String credentialId,
    required int backupVersion,
  }) async {
    final key = await _deriveWrappingKey(
      prfOutputBase64: prfOutputBase64,
      walletAddress: walletAddress,
      credentialId: credentialId,
      backupVersion: backupVersion,
    );
    final nonce = secureRandomBytes(_nonceLength);
    final box = await _aesGcm.encrypt(
      utf8.encode(mnemonic.trim().replaceAll(RegExp(r'\s+'), ' ')),
      secretKey: key,
      nonce: nonce,
    );
    return WalletPasskeyWrappedRecoveryKey(
      encryptedWrappedRecoveryKey: encodeBase64Url(
        box.concatenation(nonce: false),
      ),
      encryptedWrappedRecoveryKeyNonce: encodeBase64Url(nonce),
      wrappingAlgorithm: wrappingAlgorithm,
    );
  }

  Future<String> unwrapMnemonic({
    required String encryptedWrappedRecoveryKey,
    required String encryptedWrappedRecoveryKeyNonce,
    required String prfOutputBase64,
    required String walletAddress,
    required String credentialId,
    required int backupVersion,
    required String wrappingAlgorithm,
  }) async {
    if (wrappingAlgorithm.trim() !=
        WalletPasskeyCryptoService.wrappingAlgorithm) {
      throw EncryptedWalletBackupException(
        'Unsupported passkey wrapping algorithm: $wrappingAlgorithm',
      );
    }
    final combined = decodeBase64Url(encryptedWrappedRecoveryKey);
    final macLength = _aesGcm.macAlgorithm.macLength;
    if (combined.length < macLength) {
      throw const EncryptedWalletBackupException(
        'Passkey recovery material is corrupted.',
      );
    }
    final cipherLength = combined.length - macLength;
    final key = await _deriveWrappingKey(
      prfOutputBase64: prfOutputBase64,
      walletAddress: walletAddress,
      credentialId: credentialId,
      backupVersion: backupVersion,
    );
    try {
      final mnemonicBytes = await _aesGcm.decrypt(
        SecretBox(
          Uint8List.sublistView(combined, 0, cipherLength),
          nonce: decodeBase64Url(encryptedWrappedRecoveryKeyNonce),
          mac: Mac(Uint8List.sublistView(combined, cipherLength)),
        ),
        secretKey: key,
      );
      return utf8.decode(mnemonicBytes).trim();
    } on SecretBoxAuthenticationError {
      throw const EncryptedWalletBackupException(
        'Passkey recovery material could not be decrypted on this device.',
      );
    } on FormatException {
      throw const EncryptedWalletBackupException(
        'Passkey recovery material is corrupted.',
      );
    }
  }
}
