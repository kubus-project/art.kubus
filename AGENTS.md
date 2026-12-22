# art.kubus agent entry point

Checked against the code on 2026-12-04 (release 0.8.9 in progress).

Read this file, applicable nested `AGENTS.md`, and the relevant canonical contracts
before editing. Current explicit user requirements take precedence; verified source
and functioning behavior distinguish implementation reality from intended behavior.
Active security/data/engineering contracts come next, followed by the design system,
architecture and roadmap. Historical research explains decisions and is not authority.

## Canonical references

- [Architecture](docs/ARCHITECTURE.md): boot, state, API, identity and media boundaries.
- [Design system](docs/DESIGN_SYSTEM.md): type, color, composition, controls and motion.
- [Roadmap](docs/ROADMAP.md): product outcomes, dependencies and measurable completion.
- [Map system](docs/map-system.md): controller, renderer, selection, covers and continuity.
- [Branching and deployment](docs/engineering/branching-and-deployment.md): exact-SHA CI, deployment and release rules.
- [Agent orchestration](docs/engineering/agent-orchestration.md): bounded delegation and evidence.
- [Security policy](SECURITY.md): security reporting and repository security boundaries.
- [Documentation index](docs/README.md): setup and independent domain contracts.

## Work and release discipline

`master` is production-only; `dev` is integration. Never develop directly on either.
Fetch first, inspect worktrees/status/current branch, preserve unrelated changes,
and use an isolated topic branch from current `origin/dev`. Ordinary PRs target
`dev`; release and emergency hotfix PRs alone may target `master`. Reconcile release
ancestry back into `dev` according to the branching guide.

Name one coordinator and exclusive file owners. Independent writers use separate
worktrees. Delegate bounded tasks with start SHA, owned/excluded files, acceptance
criteria, tests and concrete output. Follow explicitly requested model/worker limits;
report unavailable configurations instead of silently substituting an expensive model.
Do not repeat completed investigations or restart idle workers without cause.

Merges, production deployment, protected approvals, secrets changes and release
publication require explicit authorization. Required checks and review findings must
pass on the exact head; never weaken CI to obtain green. Keep immutable artifacts,
verified hosts/paths, credentials protected, revision-aware smoke checks and rollback.
A merge is not deployment proof. Report implemented, tested, pushed, merged, deployed,
owner-accepted and released separately. The production web release is a GitHub
workflow with an approval gate.

For a local store-profile check, activate `pubspec.store.yaml` and
`pubspec.store.lock`, run `flutter pub get --enforce-lockfile`,
`node scripts/assert_store_lock.mjs pubspec.store.lock`, then
`node scripts/prepare_store_native.mjs --apply` and `--check`. Build with
`flutter build apk --release --dart-define=KUBUS_WEB3_ENABLED=false`; restore the
normal pubspec files and native inputs afterwards. The dispatch-only store test
workflow uploads artifacts only. A store job never receives
`KUBUS_WALLETCONNECT_PROJECT_ID` and never signs with a store key without the
owner's yes.

Nothing destructive to tidy up: no bulk worktree removal, no `--force`, no `git clean`
outside your own worktree, no closing unrelated pull requests. Never read, print or
commit env files, key files or dumps; test fixtures use obviously fake values.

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

## Owner product rules

- web3 features (NFT, DAO, market) run on devnet only, and store builds (Play, App
  Store) pass `--dart-define=KUBUS_WEB3_ENABLED=false`. The island and desktop
  destinations honor this switch. Store packaging still needs separate proof.
- Analytics is opt-in through a toggle in settings and never shows a prompt. Target:
  the code does not do this yet.
- Keep the public version line at 0.8.x-alpha until the whole platform is beta quality.
- Accounts work without a wallet for sign-in and ordinary community use; a wallet is
  required only for wallet-scoped actions. Target: the full wallet-optional account
  architecture (for example institution applications without a wallet signature) is a 0.9
  item; do not remove a wallet requirement that the code still enforces.
- Brand names are written in lower case and the word `kubus` is always bold italic (see
  the wordmark convention below).
- New UI adds no eyebrow labels, pills, mono captions, gradients or glass. Target:
  not yet enforced by lints or review tooling.
- Reduced motion must look right: inspect that mode first.

## Essential guardrails

- Providers own state. Create them in `lib/main.dart`; initialize centrally through
  `app_initializer.dart` / `app_bootstrap_service.dart`, idempotently. No widget-level
  provider initialization or refresh binding. Reuse shared models/services/widgets.
- Honor `AppConfig.isFeatureEnabled` and backend toggles; do not fake unavailable
  capabilities, success, rewards, balances or data. No placeholder/dead actions.
- Use shared theme, semantic color, typography, spacing and border tokens. Domain
  models contain no UI colors. Preserve desktop/mobile feature and permission parity.
- Use `BackendApiService`, `StorageConfig.resolveUrl(raw)`, `MediaUrlResolver`,
  `ArtworkMediaResolver`, safe avatar helpers and established AR services. No inline
  gateway construction. Keep local cache and read-only public-snapshot behavior; see
  Architecture.
- Map sources/layers go through `MapLayersManager`; camera/selection go through
  `KubusMapController`. Preserve style epochs, bounded cover work, selected markers,
  map session memory and gesture/engagement semantics. No parallel map architecture.
- Public entities retain canonical stable IDs, real renderer status codes and exact
  client continuation. Artwork authorship, contribution/ownership and provenance
  are separate. Preserve guest discovery and protected-action auth continuation.
- Backend public-entity mutations use `publicSyncService` and `ORBITDB_SYNC_MODE`.
  Schema changes update both `schema.sql` and `schema_complete.sql`. The `backend`
  folder is a submodule pointer to a separate repository: change it only through that
  repository, never as incidental cleanup here.
- Guard `BuildContext` after awaits, dispose listeners/timers, gate polling by
  visibility and feature flags, and never return from `finally`. Web-only code uses
  conditional `*_web.dart` imports and `package:web`, not `dart:html`.
- **No legacy code paths:** do not introduce duplicate obsolete implementations or
  migration shims unless explicitly required. Explain substantial function-contract
  changes and caller/test/data follow-up in the handoff. Useful debug logs are guarded.

## Verification and documentation

Completion requires relevant regression tests (a behaviour change comes with a test that
fails without it), formatting and that flutter analyze passes, plus exact-head required CI.
Appearance changes require inspected responsive visual
proof; browser emulation, compilation, emulator and physical-device evidence differ.
PRODUCT hover changes update the Design system, primitives, widget tests and painted
Chromium/Firefox gate together. Verify reduced motion first; honor OS preferences.

Update an existing document before creating another. A new Markdown file needs an
independent purpose. Keep living documents unversioned, historical analysis separate,
entry points concise, and requirements in one canonical owner. Do not create permanent
implementation waves. Use issues/PRs for transient work; validate references and migrate
meaningful contract tests when documentation moves. Never discard security, compatibility
or measured engineering knowledge merely to reduce a file count.

## Toolchain traps

- CI pins Flutter 3.44.2 in `.github/workflows/pr-validation.yml`. Dart is bundled with
  Flutter; `pubspec.yaml` accepts Dart `>=3.6.0 <4.0.0` and pins no Dart patch version.
- In a fresh checkout run `flutter pub get` before formatting; format only the files you
  changed.
- Regenerating localization removes the hand-kept `_supportedLocaleName` guard in
  `lib/l10n/app_localizations.dart`: put it back.
- A test file named `*host.dart` hangs Flutter browser test suites; use `*_test.dart`.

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
