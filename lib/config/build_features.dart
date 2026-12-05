/// Compile-time build switches shared by configuration and service facades.
class BuildFeatures {
  static const bool web3Enabled = bool.fromEnvironment(
    'KUBUS_WEB3_ENABLED',
    defaultValue: true,
  );
}
