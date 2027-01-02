# Public entity pages and technical SEO

> **Target update 2026-09-22 (decision D-12).** The semantic entity
> renderer remains mandatory, but it is no longer intended to look or behave as
> a separate SEO/marketing page. For a canonical artwork/profile/institution/etc.
> URL, the semantic response is the **first app.kubus product frame**: same
> information hierarchy, current kubus-family visual grammar, and no generic
> marketing header/footer or bridge CTA before the entity. Flutter continues on
> the exact same localized canonical URL and should consume the same normalized
> public presentation/bootstrap data where safe. The same canonical URL is the
> preferred verified native-app link.
>
> Current implementation: `web/public_flutter_takeover.js` only listens for
> `kubus:public-entity-ready` and never synthesizes it; there is no timed
> readiness fallback. 150 seconds after the tap (or the automatic start) the section
> offers Retry and the app link, but nothing is stopped: the page stays readable and
> an app that still arrives takes over. The event is dispatched by
> `lib/widgets/public_entity_takeover_ready.dart` at the end of the frame that
> builds the requested entity, so it follows a meaningful frame as the contract
> below requires.
>
> Canonical public-entry detail: `APP_NATIVE_PUBLIC_ENTRY.md`. Product priorities
> and delivery status belong to [Roadmap](ROADMAP.md). These target notes do not
> authorize an indexing or canonical policy change.

`/`, `/en` and `/sl` boot the Flutter application directly as an indexable
app shell. Semantic server entity rendering applies to deeper public routes,
compact aliases, sitemaps and robots. Root and locale shell routes are not
redirects to a separate SEO homepage.

## Architecture

`app.kubus.site` has two coordinated web layers:

- The Flutter application owns `/`, `/app/*`, and progressively enhances
  eligible canonical entity responses in place.
- The existing Express service renders localized public HTML for `/en/*`,
  `/sl/*`, compact share aliases, robots, and sitemaps. The static host routes
  only that finite surface through `web/seo-proxy.php` to `api.kubus.site`.

The renderer reads the existing PostgreSQL public models. It does not call an
authenticated API or branch on user agent. The semantic response is complete
before any optional Flutter, MapLibre, wallet, or application JavaScript runs.
With takeover disabled or unavailable, the semantic entity frame remains the
usable fallback. The existing “Open in art.kubus” `/app/<compact-entity-path>`
bridge is current transitional/rollback compatibility, not the target
public-entry UX. The server page is set in Sofia Sans. Artwork pages have their
own compact header; the other pages use the shared family header and footer. The
artist shown is the linked artist's credited name, then the recorded artist name,
then the linked artist profile's name, never the uploader's.

The Flutter handoff and authenticated-action boundary are defined in
[`public-entry-access-policy.md`](public-entry-access-policy.md). In particular,
ordinary eligible entity handoffs are public reads even when local account
metadata is stale; authentication begins at an identity-required action.

## Progressive takeover runtime contract

The browser URL is the routing source of truth. A canonical entry such as
`/en/artworks/:id` is parsed directly by Flutter and is not rewritten to a
compact or `/app/*` path during initial takeover. Compact paths remain an
internal routing abstraction and a compatibility entry surface.

With the takeover flag enabled, an eligible `200` entity response contains its
complete semantic document, an inert full-viewport Flutter host, and
non-blocking root-relative bootstrap resources. Flutter 3.44.2 uses the
single-view `hostElement` engine option; multi-view mode is not needed. The
application **must** dispatch `kubus:public-entity-ready` only after the requested
entity screen has produced a meaningful frame. The controller in
`web/public_flutter_takeover.js` listens for that event and validates entity
type, stable ID, and current pathname before atomically switching accessibility
state and crossfading for 200 ms. Reduced-motion clients switch without the
crossfade. A generic engine frame, loader completion, or fixed delay is never a
readiness signal.

The inactive surface is inert and `aria-hidden` according to its actual visual
state, so only one interface is keyboard- and screen-reader-active. The SSR DOM
is retained as the no-JavaScript, slow-network, unsupported-browser, and
bootstrap-failure fallback. Private, missing, hub, XML, and error responses do
not contain takeover resources.

The generated service worker remains an unregister-only tombstone. It has no
fetch listener, navigation fallback, precache manifest, or cached `index.html`;
canonical navigations therefore continue to reach the renderer and preserve
real `404`/`503` status codes. Root-relative entrypoint, asset, CanvasKit,
MapLibre, font, and worker paths prevent nested canonical routes from resolving
assets below the entity URL. MapLibre is not downloaded with an entity detail;
the shared map widget loads and awaits its runtime only when the visitor enters
the map.

On signed-in public detail entry, artwork, institution, event and collectible
list preloads wait for the seeded entity to become ready, fail, resolve as
missing or be replaced. The existing warm-up timeout bounds an abandoned
entry. Account restoration, notifications and promotion recovery still start
normally. Marker links keep their map warm-up. Guests keep the existing
public-read path without account warm-up.

## Browser history policy

- Initial canonical entry retains the exact localized pathname, query, and
  fragment; startup replacement uses that same route name and creates no
  canonical-to-compact hop.
- Mobile detail, map, artist, and authentication screens use the existing
  Navigator stack. Back returns to the prior interactive entity frame rather
  than revealing the inactive SSR surface.
- Desktop shell sub-screens retain their in-shell stack. Browser Back consumes
  that stack before it may leave the canonical entry route, matching the visible
  back control.
- Contextual sign-in receives the exact canonical return route. Cancellation
  returns to the entity without a second canonical/compact history entry.
- Subsequent explicit app navigation may use the established compact internal
  route model; it must not redirect the initial entry between compact and
  localized forms.

This design is deployable through the current atomic static release and Node
deployment on the existing LiteSpeed/cPanel host. The local PHP gateway removes
the need for server-level `mod_proxy` or a LiteSpeed External App. It has a
compile-time fixed HTTPS upstream, accepts only the public route allowlist,
forwards no cookie or authorization header, rejects non-GET/HEAD methods, and
preserves only an explicit response-header allowlist.

## Route ownership and canonicals

Canonical public routes use stable IDs, not mutable or synthetic slugs.

| Entity | English | Slovenian | Compact alias |
| --- | --- | --- | --- |
| Artwork | `/en/artworks/:id` | `/sl/umetnine/:id` | `/a/:id` |
| Profile | `/en/profiles/:id` | `/sl/profili/:id` | `/u/:id` |
| Institution | `/en/institutions/:id` | `/sl/institucije/:id` | `/i/:id` |
| Event | `/en/events/:id` | `/sl/dogodki/:id` | `/e/:id` |
| Exhibition | `/en/exhibitions/:id` | `/sl/razstave/:id` | `/x/:id` |
| Public post | `/en/posts/:id` | `/sl/objave/:id` | `/p/:id` |
| Collection | `/en/collections/:id` | `/sl/zbirke/:id` | `/c/:id` |
| Collectible | `/en/collectibles/:id` | `/sl/zbirateljski-predmeti/:id` | `/n/:id` |
| Map marker | `/en/map/:id` | `/sl/zemljevid/:id` | `/m/:id` |

An institution (a row of the institutions table, not a user profile) has its own
canonical page. Its former `/en/profiles/:id` and `/sl/profili/:id` URLs answer
301 to it, and its compact aliases answer 308 straight to it. Slovenian points
to Slovenian for institutions only, and only while the institution's Slovenian
description is checked (`description_sl_state = 'checked'`, owner decision
2026-11-22): then each locale page is its own canonical with reciprocal
`en`/`sl`/`x-default` alternates and both are in the institutions sitemap. An
institution without a checked Slovenian description keeps a usable Slovenian
page, but that page canonicalizes to the English one and is in no sitemap and no
alternate pair; the English page then declares only `en` and `x-default`. The
gateway and the app do not compute any of this: the canonical, the alternates and
the sitemap come from the backend renderer's search policy
(`institutionLocaleContent` in `publicSearchPolicy.js`), and the gateway passes
the document through unchanged. Institution pages are server
rendered first and, like every entity page, taken over by the app when it
boots: the app has an institution screen (`InstitutionDetailScreen`), the
gateway maps `institutions` / `institucije` to the `institution` takeover type
(`takeoverTargetForPath` in `web/seo-proxy.php`, the backend's
`TAKEOVER_ENTITY_TYPES`), the deep-link parser, Android app links and share
links route the two URLs to that screen, and the id always names an institution
record, never an account. See the backend's `docs/SEO_PUBLIC_PAGES.md`, "Institution pages".
A renderer that does not know `/i/:id` yet answers it with a JSON 404; the gateway
then returns `web/404.html` with HTTP 404, as for any unknown address.

Compact and known long-form aliases redirect directly to the English canonical
with HTTP 308. `?lang=sl` redirects directly to Slovenian. Canonical documents
never redirect. Arbitrary static-host paths return `web/404.html` with HTTP 404,
and unknown paths under a Slovene route name (`/umetnine/x`, `/profili/x`, ...)
return `web/404.sl.html` with HTTP 404 (`web/.htaccess`); unknown localized
routes return the renderer's equivalent accessible HTML 404.
Private, draft, moderated, deleted, placeholder, duplicate, or missing entity
identifiers all return the same safe 404 and disclose no existence information.

## Localization and discovery

Each localized document sets `html[lang]`. Under the backend's index ownership
policy v1, genuinely translated content uses same-language canonicals,
reciprocal English/Slovenian alternates, and English `x-default`. Untranslated
Slovenian entity routes remain usable with HTTP 200 and canonicalize to the
English owner without locale alternates. Missing translations use the existing
public source text without claiming machine translation. The production smoke
derives the expected owner from the renderer's reciprocal alternate declarations
and rejects partial or mismatched declarations.

Public collection hubs use real links, paginated canonical URLs, and become
`noindex, follow` when empty. Supported artist, institution, artwork, event,
exhibition, collection, collectible, profile, post, map, Ljubljana, and Maribor
routes are derived from real eligible rows. Unsupported filters and pages return
404 rather than creating indexable combinations.

## Indexing and structured data

`seoIndexingPolicy.js` is the single eligibility policy. It requires public,
published, non-deleted, non-moderated, non-placeholder, substantive content and
applies entity-specific checks. The same policy gates documents, hubs, and
sitemaps.

Target: visible content, safe bootstrap and JSON-LD share one normalized
public presentation. The current renderer does not yet satisfy the PRODUCT
first-frame or safe shared-bootstrap target. Its attribution path can put the
record owner before the artwork artist; Wave 1 measures that, Wave 2 separates
authorship, contribution and provenance. The following schema types remain the
technical contract:

- artwork: `VisualArtwork`
- artist profile: `ProfilePage` plus `Person`
- institution page: `WebPage` whose main entity is the venue type for its kind
  (`Museum`, `ArtGallery`, `Library`, `CivicStructure`, else `Organization`) with
  the address, geo, opening hours and admission only where the record stores them
- event: `Event`
- exhibition: `ExhibitionEvent`
- post: `SocialMediaPosting`
- collection: `CollectionPage` plus `ItemList`
- collectible: `VisualArtwork`
- map marker: `Place`
- every entity: `BreadcrumbList`
- backend home renderer, where used: `WebSite`, `Organization`, and
  `WebApplication` (the public root and locale shells are Flutter)

All text is stripped, normalized, escaped, and truncated at a word boundary.
JSON-LD is serialized with `<`, `>`, `&`, and Unicode line separators escaped.
Only HTTP(S) media URLs or known relative storage paths are emitted. Entity
images are preferred; `web/images/social-preview.png` (1280×640, the approved art.kubus
social image, a byte-identical copy of `docs/branding/social-preview.png`) is the
branded fallback. Favicons are dark-backed (`web/favicon*.png`, `favicon.ico`)
because the logo glyph is white and a transparent icon is blank on the white
surface search results draw it on; regenerate them with the brand-asset script
in the release evidence if the logo changes.

## Sitemaps, robots, caching, and failures

`/sitemap.xml` indexes paginated entity sitemaps below configured limits.
`/sitemaps/<type>-<page>.xml` contains only eligible canonicals, valid `lastmod`,
reciprocal locale alternates, and useful image metadata. `/robots.txt` references
the sitemap and discourages private/infinite surfaces without using robots rules
as an indexing policy.

Public HTML is cacheable for 60 seconds in a browser and 300 seconds at a shared
cache with stale controls; XML has a longer shared TTL. Redirects are immutable.
404 and 503 responses are not stored. Renderer/database failures return a
controlled HTML 503 and never a fake 404 or empty 200. Responses set a restrictive
CSP and do not vary on cookies or authentication state.

## Deployment and rollback

1. Deploy the root-hosted Flutter web artifact while
   `FEATURE_ENABLE_PUBLIC_FLUTTER_TAKEOVER=false`.
2. Verify bootstrap, CanvasKit, MapLibre, fonts, and the unregister-only service
   worker from their root URLs.
3. Deploy the renderer with `FEATURE_ENABLE_SEO_PUBLIC_PAGES=true` and takeover
   support still disabled, then verify raw canonical HTML and error semantics.
4. Enable `FEATURE_ENABLE_PUBLIC_FLUTTER_TAKEOVER`, purge cached canonical HTML,
   and smoke-test EN/SL, slow load, failed bundle, browser Back, and no-JS.

Immediate takeover rollback is feature-flagged: disable
`FEATURE_ENABLE_PUBLIC_FLUTTER_TAKEOVER` and purge canonical HTML. The PHP gateway
adds the takeover shell to a page that has none, unless the renderer answers with
`X-Kubus-Takeover: off`. With a renderer that does not send this header the flag
alone is not a rollback: restore the prior web release instead. The flag restores
the known-good SSR document and explicit `/app/*` bridge without a database
migration or app rollback. If the web artifact itself must be rolled back,
restore the prior atomic release after disabling takeover, retain the service
worker tombstone, and repeat raw HTML, real 404, bridge, and `/app/*` smoke tests.
Disabling `FEATURE_ENABLE_SEO_PUBLIC_PAGES` is reserved for renderer rollback.

## Local development and validation

From the backend worktree, after building Flutter web in the adjacent app
worktree:

```text
npm ci
npm test
npm run seo:preview
```

The QA server listens on `http://127.0.0.1:4175`, serves deterministic public
records, and mounts the Flutter build at `/app`. Validate raw responses with
`curl`, parse sitemap XML and JSON-LD in tests, then run the browser suite at
desktop and mobile sizes in Chromium and Firefox. The preview fixture exists
only under `scripts/qa`; production always uses PostgreSQL.

### Deployed canonical takeover smoke check

After a production rollout, run the versioned smoke contract against a real
eligible canonical entity and a real missing entity. It is deliberately opt-in:
local development can keep takeover disabled, while a production activation
fails closed when the renderer does not emit its complete takeover contract.

```text
PUBLIC_TAKEOVER_URL=https://app.kubus.site/en/artworks/<real-id>
PUBLIC_TAKEOVER_MISSING_URL=https://app.kubus.site/en/artworks/<missing-id>
EXPECT_PUBLIC_FLUTTER_TAKEOVER=true
npm --prefix scripts/qa run qa:public-takeover
```

The check validates raw SSR content and canonical metadata, real 404 semantics,
root JavaScript asset MIME types, the unregister-only service worker, exact
entity-ready handoff in Chromium and Firefox, and that the browser retains the
canonical localized URL. Set `EXPECT_PUBLIC_FLUTTER_TAKEOVER=false` only for
the intentional pre-activation rollout phase.

The `production-web` GitHub environment must define `PUBLIC_TAKEOVER_URL`,
`PUBLIC_TAKEOVER_MISSING_URL`, and `EXPECT_PUBLIC_FLUTTER_TAKEOVER=true` once
production activation is complete. The atomic web deployment then runs the
same canonical smoke in Chromium and Firefox before finalizing a release; a
failure invokes the existing web-release rollback.

For the Flutter repository run `flutter test`, the QA contract tests under
`scripts/qa`, `flutter analyze`, and `flutter build web --release`. For the
backend run lint and Jest. The generated screenshots belong under
`output/playwright/artifacts/seo-public-pages/` and are not runtime assets.

## Accessibility and known limitations

Public HTML provides landmarks, headings, alt text, visible focus styles,
keyboard links, contrast-aware colors, and reduced-motion rules. Flutter web
semantics remains controlled by the existing opt-in build flag; SEO does not
enable it. This preserves the current Google Sign-In DOM-overlay mitigation.

The web origin requires its standard PHP cURL extension. Renderer availability
still depends on the Oracle API origin; gateway connection failures return a
non-cacheable, non-indexable 503. Entity translations are limited to fields
already stored by the product.

## Root and locale homepages

`/`, `/en` and `/sl` boot the Flutter application directly and stay indexable static shells. They are **three documents**, each its own
canonical: `/` (x-default alternate, the `WebSite`/`Organization` structured data naming `art.kubus` at `https://app.kubus.site/`), `/en`
(English) and `/sl` (Slovenian title, description and Open Graph), with reciprocal `hreflang` (en, sl, x-default) on all three. `/en` and `/sl`
are derived from the **built** root document by `scripts/deploy/locale_shells.mjs` (run by `scripts/deploy/prepare_web_artifact.mjs`) and served by
`.htaccess` when `index.en.html` / `index.sl.html` exist (the source tree, which has none, falls back to the root document). A change to the root
head that the derivation cannot find fails the build. Contracts: `scripts/ci/locale_shells.test.mjs` (CI), `scripts/qa/production_seo_contract.mjs`
(post-deployment). Search Console recrawl of `/`, `/en` and `/sl` is a post-deployment action; Google's displayed site name and favicon follow later.
