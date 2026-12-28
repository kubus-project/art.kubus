/// Raised when store-profile code reaches an operation that needs Web3.
final class Web3UnavailableError extends Error {
  Web3UnavailableError(this.memberName);

  final String memberName;

  @override
  String toString() =>
      'Web3UnavailableError: $memberName is unavailable in this build.';
}

Never web3Unavailable(String memberName) =>
    throw Web3UnavailableError(memberName);
