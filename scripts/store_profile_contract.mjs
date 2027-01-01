// Keep the package lock and compiled-artifact checks on one forbidden package list.
export const FORBIDDEN_STORE_PACKAGES = Object.freeze([
  'solana',
  'bip39',
  'bs58',
  'reown_appkit',
  'coinbase_wallet_sdk',
  'qr_flutter',
]);

// Every literal is package-shaped, an explicit network/scheme identifier, or
// precise wallet-only wording. Generic words such as "wallet" are excluded.
// The framework-name rule is scoped to iOS framework paths, and query-scheme
// rules are scoped to Info.plist's LSApplicationQueriesSchemes property.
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
  { pattern: 'walletconnect', kind: 'literal' },
  { pattern: 'metamask', kind: 'literal' },
  { pattern: 'solflare', kind: 'literal' },
  { pattern: 'phantom, solflare', kind: 'literal' },
  { pattern: 'install phantom', kind: 'literal' },
  { pattern: 'namesti phantom', kind: 'literal' },
  { pattern: 'metamask, phantom', kind: 'literal' },
  { pattern: 'solana wallet', kind: 'literal' },
  { pattern: 'recovery phrase', kind: 'literal' },
  { pattern: 'obnovitvene fraze', kind: 'literal' },
  { pattern: 'mainnet', kind: 'literal' },
  { pattern: 'devnet', kind: 'literal' },
  { pattern: 'testnet', kind: 'literal' },
  { pattern: 'artkubus://walletconnect', kind: 'literal' },
  { pattern: 'api.mainnet-beta.solana.com', kind: 'literal' },
  { pattern: 'api.devnet.solana.com', kind: 'literal' },
  { pattern: 'api.testnet.solana.com', kind: 'literal' },
  { pattern: 'lite-api.jup.ag/swap/v1', kind: 'literal' },
  { pattern: 'explorer.solana.com', kind: 'literal' },
  { pattern: 'app.kubus.site/walletconnect', kind: 'literal' },
  {
    pattern: 'raw.githubusercontent.com/solana-labs/token-list/main/assets/mainnet',
    kind: 'literal',
  },
  { pattern: 'mainnet.infura.io/v3/', kind: 'literal' },
  { pattern: 'goerli.infura.io/v3/', kind: 'literal' },
  { pattern: 'polygon-rpc.com/', kind: 'literal' },
  { pattern: 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA', kind: 'literal' },
  { pattern: 'BnRyTep3pLBJrBDt9UxbRYeh3jzQt4nrG99FT3yoKXrm', kind: 'literal' },
  { pattern: 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2', kind: 'literal' },
  { pattern: 'F81jSXoiB15kcEERt8nxYabm5kgZ37jGbC9fmAQZMSws', kind: 'literal' },
  { pattern: 'So11111111111111111111111111111111111111112', kind: 'literal' },
  { pattern: 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp', kind: 'literal' },
  { pattern: 'solana:4uhcVJyU9pJkvQyS88uRDiswHXSCkY3z', kind: 'literal' },
  { pattern: 'solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1', kind: 'literal' },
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
  // Read in Android manifests only: wallet apps under <queries> and permissions
  // the store build's picker, upload, and attendance flows do not need.
  ...[
    'io.metamask',
    'app.phantom',
    'com.solflare.mobile',
    'android.permission.READ_MEDIA_IMAGES',
    'android.permission.READ_MEDIA_VIDEO',
    'android.permission.READ_MEDIA_AUDIO',
    'android.permission.RECORD_AUDIO',
    'android.permission.WRITE_EXTERNAL_STORAGE',
  ].map((pattern) => ({ pattern, kind: 'android_manifest_literal' })),
  {
    pattern: 'artkubus://walletconnect',
    kind: 'android_manifest_scheme_host',
    scheme: 'artkubus',
    host: 'walletconnect',
  },
]);

// Names inside Android libraries that hold a forbidden word by chance: a mask
// constant of Compose's collections, a field of Android's network security
// reader, Adobe's address in Tika's list of file types. Only the exact name is
// passed over; the same word anywhere else is still a hit.
export const LIBRARY_NAMES_HOLDING_A_FORBIDDEN_WORD = Object.freeze([
  { pattern: 'metamask', name: 'NodeMetaMask' },
  { pattern: 'mainnet', name: 'domainNetworkPolicy' },
  { pattern: 'devnet', name: 'http://www.adobe.com/devnet/' },
]);
