import 'web3_unavailable_error.dart';

class Base58Codec {
  const Base58Codec();
  String encode(List<int> bytes) => web3Unavailable('base58.encode');
}

const Base58Codec base58 = Base58Codec();
