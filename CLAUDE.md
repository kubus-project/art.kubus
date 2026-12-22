# art.kubus Claude entry point

Checked against the code on 2026-12-04 (release 0.8.9 in progress).

Read [AGENTS.md](AGENTS.md) and applicable nested instructions before editing.
The same permanent contracts govern every tool:

- [Design system](docs/DESIGN_SYSTEM.md), including PRODUCT hover and reduced motion.
- [Roadmap](docs/ROADMAP.md), organized by product domain and evidence gates.
- [Architecture](docs/ARCHITECTURE.md) and [Map system](docs/map-system.md).
- [Branching/deployment](docs/engineering/branching-and-deployment.md) and
  [Agent orchestration](docs/engineering/agent-orchestration.md).
- [Documentation index](docs/README.md) for security and domain-specific contracts.

Follow explicit user model/worker configuration. Claude-specific routing and lifecycle
are described in the orchestration guide; do not maintain a second design philosophy,
roadmap or release policy here. Fetch current heads, inspect existing worktrees and
preserve previous work. Keep task ownership exclusive and use bounded workers with
concise evidence-based handoffs. Production actions and PR merges require authorization;
implementation, tests, merge, deployment, owner acceptance and release are separate states.
Read the nearest scoped `AGENTS.md` before editing a folder that has one.

For a local store-profile check, activate `pubspec.store.yaml` and
`pubspec.store.lock`, run `flutter pub get --enforce-lockfile`,
`node scripts/assert_store_lock.mjs pubspec.store.lock`, then
`node scripts/prepare_store_native.mjs --apply` and `--check`. Build with
`flutter build apk --release --dart-define=KUBUS_WEB3_ENABLED=false`; restore the
normal pubspec files and native inputs afterwards. The dispatch-only store test
workflow uploads artifacts only. A store job never receives
`KUBUS_WALLETCONNECT_PROJECT_ID` and never signs with a store key without the
owner's yes.

## One API

- There is one production API host, `https://api.kubus.site`. The app takes a single
  API base URL from configuration (`BACKEND_BASE_URL`, `AppConfig.baseApiUrl`). It has
  no fallback host and no health-based host switching.
- The second API host and failover between API hosts were removed from the app in
  release 0.8.9 (owner decision, 4 December 2026); the standby behind that host is
  being retired on the server. Add no new reference to a standby, peer, fallback host
  or second API host in code, configuration, tests, build defines or documentation.
  A server response never chooses where the next request goes. The choice between a
  person's own Node routes (`lib/services/node/`) is a separate mechanism and stays.
- When the API is unreachable the app may show eligible public data from the read-only
  public snapshot (DNSLink/IPFS); writes are never sent to another origin.

## Family shell

Use `KubusPage`, `KubusIslandMetrics`, `KubusSquareTitle` and `KubusIcon` for
family screens. Read the shared family tokens and keep the island clear.
The family switcher uses `KubusFamilyWord` for drawn marks and sentinel's eyes.
The following convention governs authored text.

## Official wordmark convention

Official wordmarks are art.***kubus***, ***kubus*** and ***kubus*** Node: only `kubus` is bold
italic; `art.` and capitalized `Node` are regular upright. Brand names are otherwise written
in lower case. In authored product copy the word `kubus` is always bold italic, in headers,
brand compositions and running text alike, rendered through `KubusFamilyBrandText`; technical
identifiers (URLs, package ids, signing values, user content) retain exact spelling. The design
system says the same in its "kubus family wordmark" and "Brand Identity" sections. Future
frontend, redesign and branding work must preserve the [canonical wordmark
specification](docs/DESIGN_SYSTEM.md#brand-identity--wordmark-typography), including genuine
font faces, responsive alignment and one combined accessible name.

## Keeping this file true

A change that makes this file wrong (a host, endpoint, environment variable name, command,
toolchain version, branch rule or design rule) updates it in the same pull request. At each
release it is read against the code once and re-dated.
