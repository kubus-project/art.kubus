import 'solana.dart';
import 'web3_unavailable_error.dart';

class Metaplex {
  static Ed25519HDPublicKey get programId =>
      web3Unavailable('Metaplex.programId');
}

Future<Ed25519HDPublicKey> findAssociatedTokenAddress({
  required dynamic owner,
  required dynamic mint,
}) async =>
    web3Unavailable('findAssociatedTokenAddress');
