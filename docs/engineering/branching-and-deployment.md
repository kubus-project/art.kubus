# Branching, CI, and deployment

This document is the canonical engineering contract for the `kubus-project/art.kubus` repository. When another instruction disagrees with it, stop and reconcile the documentation before changing code or repository settings.

## Branch roles

`master` is production-only. `dev` is the integration branch.

| Branch | Purpose | Accepted pull requests | Deployment |
| --- | --- | --- | --- |
| `dev` | Protected integration branch | Ordinary topic branches | Push or manual protected web staging to `development-web` / `https://dev.kubus.site` during the Netcup migration |
| `master` | Protected production release branch | `dev` release PRs and `hotfix/*` emergency PRs only | Protected web production to `production-web` / `https://app.kubus.site` |

Direct development and direct commits on both long-lived branches are forbidden. Ordinary branches use `feature/`, `fix/`, `refactor/`, `ci/`, `docs/`, or `chore/`. Emergency branches use `hotfix/`; coordinated release preparation may use `release/` when needed.

## Preflight and worktrees

Before editing:

```bash
git status
git branch --show-current
git fetch origin
```

Stop if the active branch is `dev` or `master`. Create a topic branch and preferably a dedicated worktree from the current integration head:

```bash
git fetch origin
git worktree add ../art.kubus-my-change -b fix/my-change origin/dev
git -C ../art.kubus-my-change merge-base --is-ancestor origin/dev HEAD
```

The ancestry command is a starting-state check, not a permanent branch rule. After the branch gains commits, confirm that `git merge-base HEAD origin/dev` resolves and report how far the branch has diverged with `git rev-list --left-right --count origin/dev...HEAD`.

## Feature and release flows

Ordinary work follows:

```text
origin/dev -> topic branch -> pull request to dev -> staging deployment
```

Production releases follow:

```text
dev -> release-candidate pull request -> merge commit on master -> protected production deployment
```

Use a merge commit for `dev -> master`. Squashing a long-lived branch release makes `dev` and `master` histories incompatible and creates misleading future release diffs. Ordinary topic PRs into `dev` may be squash-merged.

Every `dev -> master` release must be reconciled back into `dev` immediately after it merges — this is not optional and is the mirror image of the hotfix rule below. The release merge commit created on `master` is not an ancestor of `dev`, so until it is reconciled `master` diverges: it carries the release merge (and anything merged directly to `master`) as commits that are not on `dev`. See [Post-release reconciliation](#post-release-reconciliation).

Emergency production fixes follow:

```text
master -> hotfix/specific-name -> pull request to master -> production
                                           |
                                           +-> reconcile into dev
```

After a hotfix reaches `master`, merge or cherry-pick it into `dev` promptly and record the reconciliation PR. Agents do not merge PRs without explicit authorization.

## Post-release reconciliation

A successful `dev -> master` release (or any commit that lands on `master`, such as a hotfix) leaves `master` ahead of `dev` by at least the release merge commit. Ordinary development must not resume on `dev` until that ancestry is reconciled back, or the branches drift apart and the next release diff becomes misleading.

The authoritative divergence signal is:

```bash
git fetch --prune origin
git rev-list --left-right --cherry-pick --count origin/master...origin/dev
# output: "<commits only on master>\t<commits only on dev>"
```

`--cherry-pick` omits patch-equivalent commits, so a hotfix that was reconciled into `dev` by cherry-pick (a new SHA with the same change) does not count and a genuine unreconciled release merge still does. A nonzero first number ("commits only on `master`") means reconciliation is required. Treat it as a release blocker for further `dev` work.

Reconcile with exactly one of these non-rewriting actions, then open a PR to `dev`:

- merge the resulting `master` release merge commit back into `dev`:

  ```bash
  git switch --create chore/sync-master-into-dev-<date> origin/dev
  git merge --no-ff origin/master   # ancestry-only when master carries no unique content
  ```

- or an equivalent non-rewriting ancestry reconciliation PR.

Rules:

- Use a merge commit. Never squash a reconciliation and never rebase a protected branch — either would drop the `master` parent link and leave the divergence open.
- Never "fix" the count by changing the default branch, force-updating a ref, or resetting `dev`/`master`.
- Inspect merge conflicts semantically: preserve the newer validated `dev` architecture and any genuine production-only fix from `master`.

Enforcement:

- `npm run verify:branch-reconciliation` runs `scripts/ci/check_branch_reconciliation.mjs`, which fails when `origin/master` has commits not yet reconciled into `origin/dev`. Override the compared refs with `RECONCILE_BASE_REF` / `RECONCILE_HEAD_REF`.
- The weekly `scheduled-quality.yml` **Release ancestry reconciliation guard** job runs this check so unreconciled divergence surfaces automatically.
- The parsing/verdict logic is unit-tested in `scripts/ci/branch_reconciliation.test.mjs` (part of `npm run verify:ci`).

## CI tiers

`pr-validation.yml` is the only ordinary pull-request workflow. It classifies changed paths into `full`, `frontend`, `web`, `backend`, `android`, `ios`, `docs`, `versioning`, `ci`, `deployment`, and `agents`.

- PRs to `dev` that are **ready for review** run the full tier: affected guardrails, Flutter/Node tests, the PRODUCT motion browser gate, web smoke, routing, platform compilation, backend compatibility, and documentation checks.
- **Draft** PRs to `dev` run the inexpensive draft tier: guardrails, path classification, documentation checks, Flutter analysis/format/lint, the Flutter test suite, backend compatibility, and the Apache routing contract. They skip the Android build, the iOS build, the release web build with browser smoke, the PRODUCT motion browser gate, and the second community feature-flag test pass. Marking the PR ready fires `ready_for_review`, which runs the full tier on the same head automatically.
- PRs to `master` are release candidates. Only same-repository `dev` and `hotfix/*` heads are accepted, and the complete release validation tier runs whether or not the PR is a draft.
- The aggregate job always runs and accepts only `success` or legitimate `skipped` results from every declared dependency. It reports under one of two check contexts. A full-tier run reports as **`PR validation required`**, the only context branch protection requires. A draft-tier run reports as `PR validation (draft tier, not merge evidence)`, a different and non-required context, so a green draft run can never satisfy the required check. Only an explicit `draft` tier selects the draft name; a missing or unknown tier keeps the required name and is rejected by the aggregator. Both tiers state their tier in the job summary and in the `tier`/`scope` outputs; a draft run reports `draft tier: platform builds not run`. On a full-tier run whose classifier set `full` (master PRs, manual runs, and CI or workflow changes), a skipped job is rejected, so a skip can never stand in for a build. A draft-tier run skips the platform jobs by design, even when the classifier selected them, and lists each one as `not run by tier`.
- PR jobs never reference deployment, Basic Auth, or mobile-signing secrets. The read-only backend checkout key is used only by the backend compatibility boundary, never by deployment jobs or fork PRs.
- The Flutter check runs as parts side by side: `flutter_static` (generated files, format, analysis, lint), `flutter_tests` (the suite, four shards of whole test files dealt by `scripts/ci/flutter_test_shard.mjs`), `flutter_contracts` (store profile, analytics, Community flags) and `flutter_motion` (one job per browser, full tier only). `flutter_quality` keeps the name `Flutter analysis, lint, format, and tests` and fails when a part did not pass (`scripts/ci/flutter_quality_gate.mjs`); on `master` PRs it merges the shard coverage into `flutter-coverage-<sha>`.
- Weekly/manual `scheduled-quality.yml` owns expensive browser, dependency, platform, migration, architecture, and documentation checks.

### Why a draft-tier result can never merge a PR

- The tier is decided in `changes` by `scripts/ci/pr_validation_tier.mjs`, which reads the PR's **live** draft state from the API at run start, not the event payload alone. A stale payload therefore cannot downgrade a PR that is now ready (it runs full), and an unreadable state fails closed to full.
- The aggregator re-reads the live state after all jobs finish and fails when a draft-tier run finds the PR ready for review, so a run that started while the PR was a draft cannot go green for a ready PR. If this race is hit, the `ready_for_review` run (or a new push) supplies the verdict; re-run the failed aggregator only after that run is green.
- Draft PRs cannot be merged. Readiness always fires `ready_for_review`, which starts a full-tier run that cancels any in-flight draft-tier run.
- Because the draft result lives on its own context, the window between a green draft-tier run and the `ready_for_review` run registering its check no longer leaves a satisfied `PR validation required` on the SHA: that context has no result at all until the full-tier aggregate completes, and stays unsatisfied (blocking the merge) if the `ready_for_review` run never starts. Branch protection must require the exact `PR validation required` context and never the draft one.
- Concurrency stays one group per PR with cancellation. Because the tier follows live state, a full-tier run is only ever superseded by a newer run of the same PR (a newer push or `ready_for_review`), never by a stale draft-tier run. `converted_to_draft` is intentionally not a trigger.

CI failures must be investigated. Do not bypass a required check, convert failure to success, or weaken validation to make a branch mergeable.

## Staging deployment

Both web environments verify a pinned static Linux amd64 BusyBox on the runner and again under the private release root. Before bootstrap or live access, the action publishes a complete `tools/<SHA>` directory and checks the combined PATH with host commands first. The retained helper and watchdog select the same tools independently. Discard leaves them intact. Finalization removes unused versions only after checking retained rollbacks, uploads and active locks.

`deploy-development.yml` runs on every push to `dev` and can also be dispatched manually on the exact `dev` head. It builds web from that SHA, adds `kubus-web-revision.txt`, creates per-file checksums, applies staging-only noindex/robots policy, validates locally, and uploads a versioned release. The deploy action checks the remote `dev` SHA before remote changes and again immediately before switching. A superseded attempt fails without promotion.

The privileged job uses only the `development-web` environment. Promotion is serialized by `deploy-development` with cancellation disabled. An unauthenticated smoke requires the configured protected response and authentication challenge. Authenticated smoke checks `/app`, localized routes, the revision, `X-Robots-Tag`, and the deny-all `robots.txt`. If smoke fails after promotion, the previous physical document root is restored automatically.

After successful development promotion, a separate Chromium job reaches the protected site through normal DNS and checks Community as a Flutter guest at phone and desktop sizes. It verifies the served revision and the two entry scripts against the promoted artifact. Its result and redacted report are recorded separately from promotion and its origin-pinned smoke. To rerun the browser check without deploying, dispatch `deploy-development.yml` on `dev` with `community_smoke_only=true` and `expected_deployed_sha` set to the full served revision. That run uses a separate queue and checks the revision before and after each visit.

### Netcup development protection and physical releases

Netcup returned HTTP 403 for symlinked `httpdocs` on both app and dev, including a symlink inside the domain directory. A physical directory moved into `httpdocs` returned HTTP 200. The release script verifies a complete immutable release in `/deploy/<site>/releases/<SHA>`, stages a physical copy on the same filesystem and attempts a directory exchange. Where exchange is unavailable, two adjacent renames leave a small gap. Automatic recovery restores the predecessor identified by the journal’s device and inode, even if the new revision file is unreadable. It needs no new file before restoration. It clears the pending record and then checks the restored inventory. A mismatch or unreadable inventory raises a warning. If a directory identity differs, preserve the journal, investigate the paths and retry `recover <run_id>-<run_attempt>` with the original SHA and paths. A manual command cannot claim a numbered attempt.

Immediately before the switch, the host rehashes the live files. Drift cancels staging and requires a fresh run. Only `.well-known/acme-challenge` and `.well-known/pki-validation` belong to certificate automation. Both inventory walks skip these folders and their contents, including links. Every other file, including association files, remains inventoried. Promotion and rollback copy current challenges, including changes made during smoke. An interrupted recovery can repeat the copy from the live root. A matching live SHA with the same verified manifest and host policy runs smoke again without switching. Finalization checks the retained rollback and warns if unusable. The disposable upload is removed independently of the protected shared release.

The runner sends a fingerprint-verified SSH heartbeat before, during (every minute) and after smoke and pinned production origin verification. Under the deployment lock only the matching SHA and run attempt can renew the host timestamp on `promotion.pending`. An explicit refusal (exit 42) stops the check. Transport failures get up to three attempts with two-second pauses and preserve the check's exit status. Cancellation stops the check's entire process group. The detached watchdog checks every five seconds and recovers after 20 minutes without renewal. A failure while the switch is pending requests immediate recovery. Finalization renews a valid lease under the lock, checks the directory pair, immutable and live releases, predecessor inventory and lease, then removes the pending record. An expired lease cannot be renewed or finalized. Pruning runs last. Its failure raises a warning and leaves the release final.

Development protection uses the hashed password database at `/deploy/dev.kubus.site/auth/passwd`, outside `httpdocs`. SSH is chrooted; Apache is not. Its `AuthUserFile` must therefore use `/var/www/vhosts/hosting249437.a153b.netcup.net/deploy/dev.kubus.site/auth/passwd`. The password file must be readable by Apache; the subscription home prevents other hosting accounts from traversing it. The source artifact must contain only application routing rules. Before promotion, the remote script verifies the password file through its SSH path and prepends one deterministic Basic Auth block with the Apache path to a copy of the application's `.htaccess`. It verifies the original application rules against the CI checksum manifest and records the final policy digest privately. Production rejects all development-auth directives. A missing password file, altered application rules, or invalid host policy stops deployment before promotion. The development smoke checks the unauthenticated challenge and an authenticated response using `HTTP_BASIC_USERNAME` and `HTTP_BASIC_PASSWORD` from the `development-web` Environment.

No password file or plaintext credential belongs in the repository, public artifact or document root. The existing hashed development password database was transferred to the Netcup private path without logging its contents during the initial mirror; rotate it later through a separately approved credential change.

Staging must emit:

```text
X-Robots-Tag: noindex, nofollow, noarchive
```

and:

```text
User-agent: *
Disallow: /
```

Staging pages must not name `dev.kubus.site` as a production canonical or publish a staging sitemap.

To verify that the Imunify360 exception bypasses only the WAF rule and never Basic Auth, prepare a private curl netrc file containing the development credentials and, separately, a mode-`0600` curl config containing the `X-Deploy-Smoke` header. Do not print either file or pass secret values directly in a URL. Run these four probes:

```bash
curl --head https://dev.kubus.site/app
curl --head --netrc-file "$DEV_NETRC" https://dev.kubus.site/app
curl --head --config "$DEV_SMOKE_HEADER_CONFIG" https://dev.kubus.site/app
curl --head --config "$DEV_SMOKE_HEADER_CONFIG" --netrc-file "$DEV_NETRC" https://dev.kubus.site/app
```

The results must be `401`, `200`, `401`, and `200`, respectively; both `401` responses must include `WWW-Authenticate`. The authenticated responses must retain staging `X-Robots-Tag`, and `kubus-web-revision.txt` must equal the deployed `dev` SHA.

Run the workflow manually from the `dev` ref with:

```bash
gh workflow run deploy-development.yml --ref dev -f bootstrap_web_root=false
```

The bootstrap input remains `false` for ordinary retries. Its Netcup preflight validates only the approved physical document root and private release pair; it never replaces `httpdocs` with a symlink.

## Production deployment

`release-production.yml` runs only after a manual dispatch selected on the exact `master` head during the Netcup migration. It builds a fresh immutable artifact for that exact commit, validates checksums and deployment scripts locally, then enters `production-web`. Repository settings should require an approval before the privileged job continues.

Production requires immutable SHA directories, a verified SSH fingerprint, safe absolute paths, archive and per-file SHA-256 verification, guarded physical-directory promotion, exact revision verification, app/routing/canonical/SEO/takeover smoke, and rollback on failure while the switch is pending. Before promotion the privileged runner installs the takeover tools, starts Chromium and Firefox and proves the heartbeat SSH connection. Each public takeover browser visit keeps the server-rendered entity readable for five seconds, then taps its own app link and verifies that the exact entity is ready in place. These live takeover checks run under the heartbeat with 50 minutes for HTTP, browser visits and teardown. The 12-minute SEO limit covers 24 sequential requests at 25 seconds each. The 240-minute job limit also covers preparation, bounded retries, origin verification and the public receipt. Production deployment is never authorized merely because a workflow or PR exists.

After a successful release, the private `host-scripts/<SHA>.sh` under the site's release root rolls that revision back to its captured `rollback-<SHA>`. Manual `rollback` requires a finalized release, the exact environment, SHA and approved paths, the current revision, both recorded directory identities and a matching predecessor inventory. Only after verification does it arm its watchdog and record ownership. For an interrupted manual rollback, use `recover` without a numbered attempt. After `rollback` or `recover`, read `kubus-web-revision.txt`; if it still names the faulty release, run rollback again. Finalization keeps the current rollback plus up to `RETAIN_RELEASE_COUNT` older states. The immediate predecessor takes the first history slot and stays protected even at zero. Keep the current and previous helpers and the helper for each remaining rollback directory. Finalization removes orphaned SHA helpers, including those from failed attempts. Pruning the last failed snapshot for an inactive SHA removes its journal, inventory and watchdog log unless a retained rollback still needs them. Operator files outside that naming convention stay untouched.

### Netcup origin and public delivery

The runner pins the approved Netcup IP for `app.kubus.site` or `dev.kubus.site` in its local hosts file, preserving the real hostname and SNI for origin smoke. TLS verification remains enabled. The existing application smoke, source revision and rollback behavior remain in force. The Netcup origin now presents a trusted certificate (verified on 2026-10-17 by pinning `89.58.21.59` for `app.kubus.site` with verification on) and three protected production deployments succeeded on 2026-10-15; TLS verification must stay enabled. The old Domenca LiteSpeed/Imunify360 `415` incident and its WAF exception runbook are historical; do not copy its bypass configuration to Netcup without a new observed filter requirement.

The production receipt identifies the pinned origin, its revision and the entry and runtime-prefetch asset hashes. After finalization the runner removes its own hosts entry, rejects other local aliases and checks `/kubus-web-revision.txt`, the Flutter entry scripts, font and asset manifests, and both CanvasKit variants over ordinary public HTTPS without credentials, bypass headers, cache overrides or proxies. The revision and all SHA-256 hashes must match the sealed build within a shared 180-second deadline. Public failure is reported separately and fails the job. The verified origin stays live. Investigate DNS and intermediary caching before retrying.

## Mobile releases

`mobile-release.yml` is independent from web deployment. A `v*` tag push builds both platforms; a manual run dispatched from `master` names an existing `v*` tag, which must be contained by `master`, and selects `targets=android`, `ios` or `both`. With `targets=android`, the workflow produces an APK and does not run iOS. With `targets=ios`, the workflow runs iOS and does not produce an APK or AAB. With `targets=both`, the workflow requests the APK, the store AAB and an iOS IPA. The iOS job runs only for `targets=ios` or `targets=both`. A source without store scripts can build the standard iOS profile, but its store iOS profile fails. The selected iOS profile is signed when `IOS_RELEASE_ENABLED=true`; otherwise its IPA is unsigned. A stable numeric tag push selects publication automatically after successful jobs. A hyphenated candidate tag push is an unpublished prerelease: it creates no GitHub Release and produces workflow artifacts. A manual run from `master` publishes only with `publish_github_release=true` and `targets=both`; with `publish_github_release=false`, it creates no GitHub Release and produces workflow artifacts. An enabled signed iOS job still uploads to App Store Connect for TestFlight processing when `IOS_ASC_ACTION=upload`, regardless of GitHub Release publication; for an artifacts-only signed build, leave `IOS_ASC_ACTION` unset. When publication is requested, an existing release or draft for that tag refuses the run before building. The publish job needs the Android job and one iOS job to succeed, builds `release-manifest.json` with `scripts/deploy/release_manifest.mjs` (which refuses a missing platform file), and does so draft-first: the release is created as a draft, its uploaded assets are re-downloaded and verified against the manifest and `SHA256SUMS`, and only then is it made public and verified once more. A failure leaves no public incomplete release. Pull requests never receive signing material.

Before 0.8.10, the store AAB job fails only when Android is selected; an iOS-only run skips that job. A source without store scripts can build the standard iOS profile, but its store iOS profile fails. To rebuild `v0.8.3` from `master`, choose `targets=both` and `publish_github_release=false` to request the APK and iOS IPA as workflow artifacts only; the old source has no store profile, so the AAB job fails. The selected iOS profile is signed when `IOS_RELEASE_ENABLED=true`; otherwise its IPA is unsigned. The run resolves `2f93f64e`. See [`DEPLOYMENT_GATES.md`](../DEPLOYMENT_GATES.md#mobile-environments) for the signing settings. The standalone `ios-unsigned-build.yml` still builds an unsigned test IPA of a tag, `dev` or `master` on demand.

### Release checklist for every version

1. Promote `dev` to `master` with a merge commit, deploy the Web application through `release-production.yml`, and verify the served revision.
2. Create the annotated `vX.Y.Z` tag on the verified `master` commit. The tag push starts `mobile-release.yml`.
3. Confirm the run finished with Android and iOS both green and that the GitHub Release lists the APK, AAB, IPA, `release-manifest.json` and `SHA256SUMS`. The job summary states whether the IPA is signed.
4. Reconcile `master` into `dev` through a non-squash pull request and run `npm run verify:branch-reconciliation`.

## Environments and configuration

Required environments:

- `development-web`, restricted to `dev`
- `production-web`, restricted to `master` and protected by explicit approval
- `android-release`, restricted to `v*` tags and `master`, with required reviewers
- `ios-release`, restricted to `v*` tags and `master`, with required reviewers

Both web environments define these variables with environment-specific values:

- `SFTP_PORT`
- `WEB_SERVER_DIR`
- `WEB_RELEASES_DIR`
- `WEB_SMOKE_URL`
- `ENVIRONMENT_NAME`
- `EXPECTED_DEPLOYMENT_HOST`

Both web environments define separate values for these secrets:

- `SFTP_SERVER`
- `SFTP_USERNAME`
- `SFTP_PRIVATE_KEY`
- `SFTP_PRIVATE_KEY_PASSPHRASE`
- `SFTP_HOST_FINGERPRINT`

`development-web` additionally defines `HTTP_BASIC_USERNAME` and `HTTP_BASIC_PASSWORD`. Never copy production credentials blindly, place secret values in repository variables, or include credentials in URLs, logs, artifacts, screenshots, or PR descriptions.

The Netcup callers pass no smoke bypass token. Remove the historical Domenca `SMOKE_BYPASS_TOKEN` Environment secret after validating the new candidate smoke. A future Netcup filter exception requires fresh evidence and a separately reviewed workflow change. The old Domenca WAF procedure in [`production-waf-smoke-exception.md`](production-waf-smoke-exception.md) is historical. A token value must never appear in a repository variable, source file, artifact, log, screenshot, or PR text.

The Netcup callers disable `USE_SSH_SMOKE_EGRESS`. Their runner pins the candidate Netcup IP directly while retaining hostname and SNI. Remove the old Environment variable after candidate smoke passes. The action retains a fingerprint-verified SOCKS option only for a separately reviewed response to a measured Netcup egress problem.

No htpasswd location is configured in GitHub. The development remote script accepts only the fixed private Netcup auth path and never emits password contents.

Apache readability is checked before promotion: the password file uses mode
0644 and its private parent directories allow traversal. The subscription home
still restricts other hosting users. Credential rotation must retain this policy.
Netcup reserves `/icons/` for shared server icons; application PWA and wallet
metadata icons therefore live at `/app-icons/`; `scripts/brand/draw_start_art.py` draws them.

The old Domenca deployment credentials must be replaced in both web Environments with a dedicated Netcup GitHub Actions key and the verified Netcup host fingerprint. Do not copy the operator's local migration key or the old Domenca CI key. Remove obsolete repository-scoped deployment secrets only after Netcup CI and rollback are proven.

## Backend coordination

The parent repository uses `backend` as its sole canonical backend gitlink. CI rejects duplicate backend gitlinks and verifies the canonical private repository URL and immutable commit shape. Cross-repository branch reachability is not enforced in the main PR workflow because the backend is private and GitHub's repository token cannot deterministically inspect it without widening permissions.

The backend follow-up migration must create backend `dev` from verified backend `master`, add the same topic/release/hotfix policy, protect both branches, and provide a read-only deterministic provenance mechanism. After that migration, parent `dev` gitlinks must point to commits reachable from backend `dev`; parent `master` gitlinks must point to commits reachable from backend `master`.

### Related repository migration ledger

Inspection found that each related repository still defaults to `master` and
has no `dev` branch. None is required for the main repository's workflow to
build or fail closed, so each migration belongs in its own reviewed PR:

- `kubus-project/art.kubus-backend`: create `dev` from verified `master`, split
  trusted integration/release CI, protect both branches, then enforce parent
  gitlink reachability from backend `dev` or `master` in trusted CI.
- `kubus-project/art.kubus.site`: keep public publishing on `master`; introduce
  a separate non-production environment before enabling automatic deploys from
  its future `dev` branch.
- `kubus-project/kubus.site`: keep the public corporate site on `master`; move
  ordinary site PRs to a protected `dev` branch and add preview/staging without
  reusing production hosting credentials.
- `kubus-project/admin.kubus`: create a protected `dev` branch and isolated
  admin staging environment before moving ordinary PRs; production admin
  credentials must remain restricted to `master`.
- `kubus-project/kubus-node`: create a protected `dev` branch and non-production
  node/runtime environment; release only reviewed `dev` commits through
  `master`, with hotfix reconciliation back to `dev`.

Do not change any related repository's default branch until its own `dev`
workflow, staging target, PR retargeting, protections, and secret boundaries
have been validated.

## Branch protection expectations

Protect `dev` with required pull requests, resolved conversations, deletion/force-push protection, and the `PR validation required` status check. Squash merge is appropriate for ordinary PRs. A single-maintainer repository need not require another person's approval.

Protect `master` with required pull requests, resolved conversations, deletion/force-push protection, the same stable release-candidate aggregate check, and successful staging deployment where GitHub supports deployment gates. Workflow provenance rejects every source except same-repository `dev` and `hotfix/*`. Release PRs use merge commits.

Administrative bypass is for emergencies only. Default-branch changes wait until staging has been validated, open PRs have been safely retargeted, the production workflow no longer depends on `workflow_run`, and protections are active.

## Failure recovery

- No deployment run: first verify that the event was a manual dispatch on `dev`. Opening or closing an unmerged pull request is not a deployment trigger.
- Waiting for `development-web`: the deploy job has reached a GitHub Environment approval gate; no privileged deployment step has started until approval is granted.
- Failed build: inspect the reusable artifact job. No remote promotion occurred.
- A superseded staging run stops before switching. Check the upload cleanup result if it had already staged files and allow the newer serialized run to continue.
- Failed preparation or promotion: inspect the named host-policy/checksum or atomic-promotion step. A host-policy failure occurs before the physical webroot changes.
- Failed post-promotion smoke with successful rollback: the candidate was selected, a runtime assertion failed, and the rollback step restored the prior physical webroot. Treat the workflow as failed even though rollback succeeded.
- Failed PR validation: reproduce the failing job; do not bypass it.
- A superseded or interrupted upload uses `incoming-<SHA>-<run_id>-<run_attempt>`. Under the promotion lock the cleanup step removes this attempt’s upload. Shared files are eligible only before the switch when their recorded identities still match and no live, previous or pending release or concurrent attempt needs them. A cleanup warning leaves the job outcome intact. Check ownership before retrying cleanup.
- If pinned smoke fails during a switch, check automatic recovery, verify the prior revision and preserve diagnostics. A failed public receipt after finalization requires no rollback.
- Production smoke `root did not boot the Flutter application ... got 415`: inspect the Netcup response and logs before changing any filter. The old Domenca token and WAF runbook are historical. The rollback restores the previous release when smoke fails.
- Production failure before environment approval: no production mutation occurred.
- Hotfix release: reconcile the exact fix into `dev` before ordinary development proceeds.
- Lost or rotated credentials: stop deployment, rotate through environment settings, verify the host fingerprint out of band, and never commit replacement material.

## Historical branch-governance first-release procedure (not the Netcup host cutover)

1. Verify `master`, create `dev` at that exact commit, and create the migration topic branch from `origin/dev`.
2. Retarget ordinary open PRs only after confirming their old base equals or is contained by `dev` and their diff does not expand.
3. Merge the workflow/governance PR into `dev` only after local and PR validation pass.
4. Configure `development-web` with independently provisioned staging credentials, paths, host fingerprint, Basic Auth, and branch restriction.
5. Run the first staging deployment; verify SSH/SCP, guarded physical promotion, remote SHA-256, Basic Auth, noindex, exact revision, smoke, and a safe rollback drill.
6. Move production deployment values from repository scope into `production-web`, add the `master` restriction and approval gate, and validate the workflow locally without dispatching it.
7. Activate `dev` and `master` rulesets with the stable aggregate check. Confirm the staging deployment gate if the plan supports it.
8. Retarget or close remaining ordinary `master` PRs. Do not merge them during governance migration unless separately authorized.
9. Change the default branch to `dev` only after steps 3-8 are complete.
10. Open `dev -> master` as the first release PR, require a merge commit, and obtain explicit production authorization before merging or approving deployment.

## Manual GitHub configuration checklist

In **Settings > Environments**, create/review the four environments above, add branch/tag policies, add production approval, and populate environment-scoped values without exposing them. In **Settings > Rules > Rulesets**, apply the protection expectations to `dev` and `master`; ensure no direct-push bypass exists. In **Settings > General > Pull Requests**, keep squash merge for topic PRs and merge commits for releases. After the first verified staging deployment and PR cleanup, use **Settings > General > Default branch** to switch from `master` to `dev`.
