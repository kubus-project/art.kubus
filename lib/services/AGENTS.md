# lib/services/ — Agent Notes (repo-grounded)

Checked against the code on 2026-12-04 (release 0.8.9 in progress).

## Mission
Keep services reusable and centralized: all backend I/O, storage, auth, and AR live here.

Preflight: read the root `AGENTS.md` and the nearest scoped `AGENTS.md` (`lib/**`) before making changes.

## Branch governance

The root `AGENTS.md` branch, worktree, CI, and release rules are mandatory here.

Work on a topic branch created from the current `origin/dev`.
Do not commit directly to `dev` or `master`.
Ordinary pull requests target `dev`.
Only release and emergency hotfix pull requests target `master`.

## One API host
- There is one production API host and every API request uses the configured base URL. The second API host and failover between API hosts were removed from the app in release 0.8.9 (owner decision, 4 December 2026); the standby behind that host is being retired on the server: do not add a fallback host, health-based host switching or any new reference to a standby or peer. The choice between a person's own Node routes (`lib/services/node/`) is a separate mechanism and stays.
- `BackendApiService` sends every request (JSON, sign-in, signed action, delete, upload) to `AppConfig.baseApiUrl` and retries none of them against another origin. Host hints in a server answer (`preferred*BaseUrl`, `switchRecommended`, node or peer URLs) are not parsed. `NODE_NOT_WRITABLE` and a 503 surface as the existing error state; no write is dropped silently.
- `PublicFallbackService` counts answers from the configured API only: snapshot mode starts after three consecutive failures and ends after two answers; a live read that comes back answered, even as a handled 404, resets the failure count.
- `PublicActionOutboxService` keeps its local queue and idempotency keys and replays to the one API; a 2xx replay answer without a `results` list is a failed replay and keeps the queue.

## Storage + media rules
- Storage resolution must go through `StorageConfig.resolveUrl(...)` (`lib/services/storage_config.dart`).
- UI/media callers should use `MediaUrlResolver.resolve(...)` (`lib/utils/media_url_resolver.dart`).
- Artwork cover selection must use `ArtworkMediaResolver.resolveCover(...)` (`lib/utils/artwork_media_resolver.dart`).
- IPFS gateway selection + overrides are centralized in `StorageConfig` (`IPFS_GATEWAY`, `IPFS_GATEWAYS`; `STORAGE_HTTP_BACKEND` for the HTTP backend).

## Backend API access
- Use `BackendApiService` as the single API gateway (`lib/services/backend_api_service.dart`).
	- Auth tokens are loaded/issued via `ensureAuthLoaded()` / `_ensureAuthBeforeRequest()`.
	- Re-auth handling and retry logic are centralized in `_request()`.
	- Avoid direct `http` usage in providers/screens unless there is no service.
- Account sign-in works without a wallet; require a wallet only for wallet-scoped operations.

## AR services
- AR entrypoint is `ARService` (`lib/services/ar_service.dart`).
	- It resolves model URLs via `StorageConfig.resolveUrl(...)` before launching AR viewers.
- AR integration orchestration uses `ARIntegrationService` / `ARManager` (imported in screens).

## Logging
- Use `AppConfig.debugPrint(...)` and guard logs with `kDebugMode` where needed.
- `BackendApiService` includes `_debugLogThrottled(...)` to avoid log spam; follow that pattern.
- Never log tokens or private material.

## Modeling
- Service-local structs must be named with `*Dto`, `*Payload`, or `*Record`.
- Do not introduce new domain models that collide with existing ones (`Artwork`, `ArtMarker`, etc.).

## UI separation
- Services must not depend on widgets or UI colors. Use the theme system from `lib/utils/design_tokens.dart` at the UI layer instead. (A few older services import widgets; do not copy that.)

## Audit watchlist (services)
- Map web style URL normalization (`MapStyleService`) must not double-prefix `assets/` and must have a production-safe fallback.
- Auth gating must not treat wallet-only presence as a logged-in account (`AuthGatingService` is token based); app-lock should only activate when PIN/biometric is configured.

## Keeping this file true
A change that makes this file wrong (a path, class, flag, command or rule) updates it in the same pull request. At each release it is read against the code once and re-dated.
