import 'solana.dart';
import 'web3_unavailable_error.dart';

class MetadataCreator {
  const MetadataCreator({
    required this.address,
    required this.verified,
    required this.share,
  });
  final Ed25519HDPublicKey address;
  final bool verified;
  final int share;
}

class MetadataCollection {
  const MetadataCollection({required this.key, required this.verified});
  final Ed25519HDPublicKey key;
  final bool verified;
}

class CreateMetadataAccountV3Data {
  const CreateMetadataAccountV3Data({
    dynamic name,
    dynamic symbol,
    dynamic uri,
    dynamic sellerFeeBasisPoints,
    dynamic creators,
    dynamic collection,
    dynamic uses,
    dynamic isMutable,
    dynamic collectionDetails,
    dynamic colectionDetails,
  });
}

class CreateMasterEditionV3Data {
  const CreateMasterEditionV3Data({required this.maxSupply});
  final BigInt maxSupply;
}

class Metaplex {
  static Ed25519HDPublicKey get programId =>
      web3Unavailable('Metaplex.programId');
}

Future<Ed25519HDPublicKey> findAssociatedTokenAddress({
  required dynamic owner,
  required dynamic mint,
}) async =>
    web3Unavailable('findAssociatedTokenAddress');

Future<Instruction> createMetadataAccountV3({
  required dynamic mint,
  required dynamic mintAuthority,
  required dynamic payer,
  required dynamic updateAuthority,
  required CreateMetadataAccountV3Data data,
}) async =>
    web3Unavailable('createMetadataAccountV3');

Future<Instruction> createMasterEditionV3({
  required dynamic mint,
  required dynamic updateAuthority,
  required dynamic mintAuthority,
  required dynamic payer,
  required CreateMasterEditionV3Data data,
}) async =>
    web3Unavailable('createMasterEditionV3');
