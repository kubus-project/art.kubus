import 'dart:typed_data';
import 'solana.dart'
    show AddressLookupTableAccount, Ed25519HDKeyPair, Instruction;
import 'web3_unavailable_error.dart';

class Signature {
  Signature(List<int> bytes, {dynamic publicKey}) {
    web3Unavailable('Signature');
  }

  Uint8List get bytes => web3Unavailable('Signature.bytes');
}

class CompiledMessage {
  const CompiledMessage();
  int get requiredSignatureCount =>
      web3Unavailable('CompiledMessage.requiredSignatureCount');
  List<dynamic> get accountKeys =>
      web3Unavailable('CompiledMessage.accountKeys');
  Uint8List toByteArray() => web3Unavailable('CompiledMessage.toByteArray');
}

class SignedTx {
  const SignedTx({
    this.signatures = const <Signature>[],
    dynamic compiledMessage,
  });
  final List<Signature> signatures;
  CompiledMessage get compiledMessage =>
      web3Unavailable('SignedTx.compiledMessage');

  static SignedTx decode(String encoded) => web3Unavailable('SignedTx.decode');

  String encode() => web3Unavailable('SignedTx.encode');

  SignedTx copyWith({List<Signature>? signatures}) =>
      web3Unavailable('SignedTx.copyWith');
}

class Message {
  const Message({required List<Instruction> instructions});
  dynamic compile(
          {required String recentBlockhash, required dynamic feePayer}) =>
      web3Unavailable('Message.compile');
  dynamic compileV0({
    required String recentBlockhash,
    required dynamic feePayer,
    required List<AddressLookupTableAccount> addressLookupTableAccounts,
  }) =>
      web3Unavailable('Message.compileV0');
}

Future<SignedTx> signTransaction(
  String blockhash,
  Message message,
  List<Ed25519HDKeyPair> signers,
) async =>
    web3Unavailable('signTransaction');

class ByteArray {
  ByteArray(List<int> bytes) {
    web3Unavailable('ByteArray');
  }

  static ByteArray merge(List<dynamic> chunks) =>
      web3Unavailable('ByteArray.merge');
  static ByteArray u8(int value) => web3Unavailable('ByteArray.u8');
  static ByteArray u64(dynamic value) => web3Unavailable('ByteArray.u64');
}
