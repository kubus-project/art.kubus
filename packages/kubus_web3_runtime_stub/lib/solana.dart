import 'dart:typed_data';
import 'web3_unavailable_error.dart';

/// Compile-only Solana SDK surface. Store profile code must never call it.
class Ed25519HDPublicKey {
  Ed25519HDPublicKey.fromBase58(String value) {
    web3Unavailable('Ed25519HDPublicKey.fromBase58');
  }

  Uint8List get bytes => web3Unavailable('Ed25519HDPublicKey.bytes');
  String toBase58() => web3Unavailable('Ed25519HDPublicKey.toBase58');
  String get address => web3Unavailable('Ed25519HDPublicKey.address');
}

class Ed25519HDKeyPair {
  static Future<Ed25519HDKeyPair> fromMnemonic(
    String mnemonic, {
    int account = 0,
    int change = 0,
  }) async =>
      web3Unavailable('Ed25519HDKeyPair.fromMnemonic');

  static Future<Ed25519HDKeyPair> random() async =>
      web3Unavailable('Ed25519HDKeyPair.random');

  String get address => web3Unavailable('Ed25519HDKeyPair.address');
  Ed25519HDPublicKey get publicKey =>
      web3Unavailable('Ed25519HDKeyPair.publicKey');
  Future<ExtractedKeyData> extract() async =>
      web3Unavailable('Ed25519HDKeyPair.extract');
  Future<Ed25519HDPublicKey> extractPublicKey() async =>
      web3Unavailable('Ed25519HDKeyPair.extractPublicKey');
  Future<dynamic> sign(List<int> message) async =>
      web3Unavailable('Ed25519HDKeyPair.sign');
}

class RpcClient {
  RpcClient(String endpoint) {
    web3Unavailable('RpcClient');
  }

  dynamic getBalance(dynamic publicKey, {Commitment? commitment}) =>
      web3Unavailable('RpcClient.getBalance');
  dynamic requestAirdrop(dynamic publicKey, [dynamic lamports]) =>
      web3Unavailable('RpcClient.requestAirdrop');
  dynamic getMinimumBalanceForRentExemption(dynamic space) =>
      web3Unavailable('RpcClient.getMinimumBalanceForRentExemption');
  dynamic getAccountInfo(dynamic publicKey) =>
      web3Unavailable('RpcClient.getAccountInfo');
  dynamic getLatestBlockhash() =>
      web3Unavailable('RpcClient.getLatestBlockhash');
  dynamic getAddressLookupTable(dynamic address) =>
      web3Unavailable('RpcClient.getAddressLookupTable');
  Future<OnChainTokenMetadata?> getMetadata({
    required Ed25519HDPublicKey mint,
    Commitment? commitment,
  }) async =>
      web3Unavailable('RpcClient.getMetadata');
}

enum Commitment { processed, confirmed, finalized }

class Instruction {
  const Instruction(
      {dynamic programId, List<AccountMeta>? accounts, dynamic data});
}

class AccountMeta {
  const AccountMeta({
    dynamic pubKey,
    dynamic isWriteable,
    dynamic isSigner,
  });
  static AccountMeta writeable({
    required dynamic pubKey,
    required bool isSigner,
  }) =>
      web3Unavailable('AccountMeta.writeable');
  static AccountMeta readonly({
    required Ed25519HDPublicKey pubKey,
    required bool isSigner,
  }) =>
      web3Unavailable('AccountMeta.readonly');
  static AccountMeta writable({
    required Ed25519HDPublicKey pubKey,
    required bool isSigner,
  }) =>
      web3Unavailable('AccountMeta.writable');
}

class AddressLookupTableAccount {
  const AddressLookupTableAccount();
}

class SystemProgram {
  static Ed25519HDPublicKey get id => web3Unavailable('SystemProgram.id');
}

class SystemInstruction {
  static Instruction transfer({
    required Ed25519HDPublicKey fundingAccount,
    required Ed25519HDPublicKey recipientAccount,
    required int lamports,
  }) =>
      web3Unavailable('SystemInstruction.transfer');

  static Instruction createAccount({
    required Ed25519HDPublicKey fundingAccount,
    required Ed25519HDPublicKey newAccount,
    required int lamports,
    required int space,
    required Ed25519HDPublicKey owner,
  }) =>
      web3Unavailable('SystemInstruction.createAccount');
}

class TokenProgram {
  static const int neededMintAccountSpace = 82;
  static Ed25519HDPublicKey get id => web3Unavailable('TokenProgram.id');
}

class AssociatedTokenAccountProgram {
  static Ed25519HDPublicKey get id =>
      web3Unavailable('AssociatedTokenAccountProgram.id');
}

class AssociatedTokenAccountInstruction {
  static Instruction createAccount({
    dynamic fundingAccount,
    dynamic wallet,
    dynamic funder,
    dynamic address,
    dynamic owner,
    dynamic mint,
  }) =>
      web3Unavailable('AssociatedTokenAccountInstruction.createAccount');
}

class OnChainTokenMetadata {
  const OnChainTokenMetadata(
      {required this.symbol, required this.name, required this.uri});
  final String symbol;
  final String name;
  final String uri;
}

class TokenInstruction {
  static Instruction initializeMint({
    required Ed25519HDPublicKey mint,
    required int decimals,
    required Ed25519HDPublicKey mintAuthority,
    Ed25519HDPublicKey? freezeAuthority,
  }) =>
      web3Unavailable('TokenInstruction.initializeMint');

  static Instruction mintTo({
    required Ed25519HDPublicKey mint,
    required Ed25519HDPublicKey destination,
    required dynamic amount,
    required Ed25519HDPublicKey authority,
  }) =>
      web3Unavailable('TokenInstruction.mintTo');

  static Instruction transferChecked({
    required dynamic source,
    required dynamic mint,
    required dynamic destination,
    required dynamic owner,
    required dynamic amount,
    required dynamic decimals,
  }) =>
      web3Unavailable('TokenInstruction.transferChecked');
}

class ExtractedKeyData {
  Uint8List get bytes => web3Unavailable('ExtractedKeyData.bytes');
}
