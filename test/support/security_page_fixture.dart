import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';

const securityWalletAddress = '7YgP1dXwz9exampleWallet111111111111111111';

/// A wallet whose security state the security page tests choose.
class SecurityWallet extends WalletProvider {
  SecurityWallet({
    this.pin = false,
    this.biometrics = false,
    this.backup = false,
    this.phraseDue = false,
    this.signer = true,
    this.hasWallet = true,
    this.backupKnown = true,
    this.pinReadFails = false,
    this.passkeys = const <WalletBackupPasskeyDefinition>[],
  }) : super(deferInit: true);

  bool pin;
  bool biometrics;
  bool backup;
  bool phraseDue;
  bool signer;
  bool hasWallet;
  bool backupKnown;
  bool pinReadFails;
  bool backupReadFails = false;
  Object? createBackupFailure;
  int backupCreations = 0;
  int reads = 0;
  int passkeyReads = 0;
  int backupReads = 0;
  List<WalletBackupPasskeyDefinition> passkeys;

  /// Set by a test that changes the wallet while the page is open.
  String address = securityWalletAddress;

  /// Which wallet each backup was deleted for.
  final List<String?> deletedBackups = <String?>[];

  void moveTo(String next) {
    address = next;
    notifyListeners();
  }

  @override
  Future<void> deleteEncryptedWalletBackup({String? walletAddress}) async {
    deletedBackups.add(walletAddress);
  }

  @override
  String? get currentWalletAddress => hasWallet ? address : null;

  @override
  bool get hasLocalSigner => hasWallet && signer;

  @override
  bool get hasSigner => hasWallet && signer;

  @override
  bool get hasEncryptedWalletBackup => backup;

  @override
  WalletAuthoritySnapshot get authority => WalletAuthoritySnapshot(
        state: !hasWallet
            ? WalletAuthorityState.noWallet
            : signer
                ? WalletAuthorityState.localSignerReady
                : WalletAuthorityState.walletReadOnly,
        signerSource:
            hasSigner ? WalletSignerSource.local : WalletSignerSource.none,
        walletAddress: currentWalletAddress,
        hasLocalSigner: hasLocalSigner,
        hasExternalSigner: false,
        externalWalletConnected: false,
        externalWalletName: null,
        hasEncryptedBackup: backup,
        encryptedBackupStatusKnown: backupKnown,
        hasPasskeyProtection: passkeys.isNotEmpty,
        mnemonicBackupRequired: phraseDue,
        recoveryNeeded: hasWallet && !signer,
      );

  @override
  Future<bool> hasPinOrThrow() async {
    reads++;
    if (pinReadFails) throw StateError('unreadable');
    return pin;
  }

  @override
  Future<bool> canUseBiometrics() async => biometrics;

  @override
  Future<bool> isMnemonicBackupRequired({String? walletAddress}) async =>
      phraseDue;

  @override
  List<WalletBackupPasskeyDefinition> get walletRecoveryPasskeys => passkeys;

  @override
  Future<List<WalletBackupPasskeyDefinition>> getWalletRecoveryPasskeys({
    String? walletAddress,
  }) async {
    passkeyReads++;
    return passkeys;
  }

  @override
  Future<EncryptedWalletBackupDefinition?> refreshEncryptedWalletBackupStatus({
    String? walletAddress,
    bool notify = true,
  }) async {
    backupReads++;
    if (backupReadFails) throw StateError('unreadable');
    return null;
  }

  @override
  Future<EncryptedWalletBackupDefinition?> createEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    String? mnemonic,
  }) async {
    backupCreations++;
    final failure = createBackupFailure;
    if (failure != null) throw failure;
    return null;
  }
}

class SecuritySignedIn extends ProfileProvider {
  SecuritySignedIn({this.signedIn = true});

  bool signedIn;

  /// The profile of the held session arrives.
  void arrive() {
    signedIn = true;
    notifyListeners();
  }

  @override
  bool get isSignedIn => signedIn;
}

WalletBackupPasskeyDefinition securityRecoveryPasskey() =>
    WalletBackupPasskeyDefinition(
      id: 'wallet-passkey-1',
      credentialId: 'credential-1',
      transports: const ['internal'],
      nickname: 'Laptop',
      prfSupported: true,
      hasEncryptedRecoveryKey: true,
      createdAt: DateTime(2026, 1, 1),
    );

SecurityGateProvider securityGate() => SecurityGateProvider();
