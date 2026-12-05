// Keep the package lock and compiled-artifact checks on one forbidden package list.
export const FORBIDDEN_STORE_PACKAGES = Object.freeze([
  'solana',
  'bip39',
  'bs58',
  'reown_appkit',
  'coinbase_wallet_sdk',
  'qr_flutter',
]);

// Every literal is package-shaped or an explicit network/scheme identifier. The
// framework-name rule is scoped to iOS framework paths, and query-scheme rules
// are scoped to Info.plist's LSApplicationQueriesSchemes property.
export const FORBIDDEN_STORE_ARTIFACT_PATTERNS = Object.freeze([
  { pattern: 'com/reown', kind: 'literal' },
  { pattern: 'com.reown', kind: 'literal' },
  { pattern: 'com/walletconnect', kind: 'literal' },
  { pattern: 'com.walletconnect', kind: 'literal' },
  { pattern: 'foundation/walletconnect', kind: 'literal' },
  { pattern: 'foundation.walletconnect', kind: 'literal' },
  { pattern: 'reown_', kind: 'literal' },
  { pattern: 'walletconnect_', kind: 'literal' },
  { pattern: 'relay.walletconnect', kind: 'literal' },
  { pattern: 'com/coinbase', kind: 'literal' },
  { pattern: 'com.coinbase', kind: 'literal' },
  { pattern: 'phantom://', kind: 'literal' },
  { pattern: 'solflare://', kind: 'literal' },
  { pattern: 'metamask://', kind: 'literal' },
  { pattern: 'artkubus://walletconnect', kind: 'literal' },
  { pattern: 'api.mainnet-beta.solana.com', kind: 'literal' },
  { pattern: 'api.devnet.solana.com', kind: 'literal' },
  { pattern: 'api.testnet.solana.com', kind: 'literal' },
  ...FORBIDDEN_STORE_PACKAGES.flatMap((name) => [
    { pattern: `package:${name}/`, kind: 'literal' },
    { pattern: `packages/${name}/`, kind: 'literal' },
  ]),
  { pattern: 'org/sol4k', kind: 'literal' },
  { pattern: 'org.sol4k', kind: 'literal' },
  {
    pattern: '(?:reown|walletconnect|coinbase|solana|sol4k)[^/\\\\]*\\.framework',
    kind: 'regex',
    nameOnly: true,
  },
  ...['metamask', 'phantom', 'solflare'].map((scheme) => ({
    pattern: `LSApplicationQueriesSchemes:${scheme}`,
    kind: 'plist_query_scheme',
    value: scheme,
  })),
  {
    pattern: 'artkubus://walletconnect',
    kind: 'android_manifest_scheme_host',
    scheme: 'artkubus',
    host: 'walletconnect',
  },
]);
