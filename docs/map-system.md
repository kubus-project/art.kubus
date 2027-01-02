# Map system

## Globe and user-location presentation

The web globe uses the public site's astronomical solar model (UTC subsolar
position), with a camera-projected soft night field. The globe sky, horizon and fog
match the current family ground; black or white is the canvas fallback. The solar
position does not depend on the theme. The field fades into the local map and pauses
when hidden, backgrounded or reduced motion is requested. Reduced motion retains
the correct solar state at entry; native flat maps do not gain a decorative globe.

Location layers share one real fix: the contrasting dot, a separate paint-only
expanding ring, measured accuracy and a screen-sized north-aligned heading sector.
The ring is decorative and never changes measured accuracy. Missing compass data
hides the sector. Device heading is never inferred from camera bearing or walking
course. Heading expires after ten seconds and requires a fix younger than thirty
seconds. The compass plugin's Android high-confidence status maps to 15 degrees;
its medium/low statuses (30/45) fail the shared 25-degree reliability threshold.
iOS supplies native heading accuracy. Browser geolocation emulation cannot accept
either native sensor implementation. Offscreen maps pause the shared animation;
reduced motion retains a static fix, accuracy and reliable heading.

This is the durable technical contract for the shared product map. It complements
[Architecture](ARCHITECTURE.md), [Design system](DESIGN_SYSTEM.md) and the
[guest-first entry contract](GUEST_FIRST_ENTRY.md). Historical measurements are
evidence for a particular revision/environment, not permanent performance guarantees.

## Ownership

| Concern | Owner |
| --- | --- |
| Camera, gestures, selection, style epoch, same-coordinate spiderfy | `KubusMapController` |
| MapLibre source/layer mutations, ordering and styling | `MapLayersManager` and `KubusMarkerLayerStyler` |
| Marker features, clustering, canonical icons and covers | `KubusMapMarkerSyncEngine` |
| Visual sync scheduling | `MapMarkerRenderCoordinator` / visual sync coordinator |
| Deep-link and search targets | `MapTargetCoordinator` and `MapTargetIntent` |
| Renderer capabilities | `KubusMapCapabilities` |
| Spatial framing / minimum zoom | `MapSpatialFraming` |
| Marker LOD and cover stages | `KubusMarkerLod` |
| Result constraints | `resolveMapConstraints` and `KubusMapConstraintStrip` |
| Nearby results and panel lifecycle | Nearby controller and existing draggable-sheet controller |

Phone and desktop screens share policies and services while owning their layout.
Do not introduce a second renderer, selection model or independent source writer.
Small editor/picker maps have a separate task and do not redefine product-map state.

## Initialization and capability

Wait for the attached map and current style before installing custom assets/layers
or applying a target. `KubusMapCapabilities.resolve` enables globe only for the web
renderer with the `mapGlobe` feature flag. Native and flag-disabled paths use flat
Mercator with the same selection, filters, clusters and constraints. Bundled globe
projection is injected by the style service for the capable renderer. With the
isometric view enabled each map opens at 54.736 degrees pitch and 18 degrees
bearing; flattening it applies to that page only. Keep vendored runtime/worker
compatibility checks.

Style reloads discard custom assets. Controller/manager style epochs reinstall them
without losing controller selection. Asynchronous work must belong to the current
controller and style epoch before registering state or publishing sources. A stale
completion must not mark an image as registered in a replacement style. Preserve
manager queue guards and controller lifecycle disposal.

Overlapping direct marker syncs also need latest-request ownership within the same
style: an older feature-building completion must not overwrite a newer dataset.
Source-publication generation and controller/style freshness are separate guards.
Do not use source generation to cancel useful cover jobs on every ordinary refresh.

## Basemap provider

The basemap is OpenFreeMap's public OpenMapTiles vector tiles, keyless: no API key,
account or paid service. Every provider URL lives in the two bundled styles
(`assets/map_styles/kubus_{light,dark}.json`) and nowhere in Dart: the vector source
(`https://tiles.openfreemap.org/planet`), the glyph endpoint, and the source
`attribution`. Dart only mirrors the attribution text (`kubusMapAttributionCredit`,
asserted equal to the styles by `kubus_map_chrome_test.dart`) and names the sources
in the attribution dialog.

- The styles are the Kubus cartography (our palette and layer structure, derived from
  the CARTO Positron look) drawn on OpenFreeMap data; OpenFreeMap's stock styles are
  not used, and no CARTO resource is requested.
- Fonts must be Noto Sans Regular, Bold, Italic or Bold Italic: OpenFreeMap does not
  composite a missing font out of a stack, so an unknown face drops the labels.
- For place labels prefer the local name and keep the style's English fallback
  where it is defined.
- There is no production fallback basemap. If OpenFreeMap is unreachable no basemap
  tiles are drawn until it recovers.
- Buildings first exist at z13 (footprint detail at z14). The styles' semantic-zoom
  contract and `production_map_styles_test.dart` depend on it.
- The credit is "OpenFreeMap © OpenMapTiles Data from OpenStreetMap". Keep Credits
  visible and accessible at every width. Use the compact control when space is short
  and open the full source credits in the attribution dialog.
- OpenStreetMap's community raster tile servers are never a fallback: their usage
  policy forbids unrestricted production use.
- `MAP_STYLE_LIGHT_ASSET` / `MAP_STYLE_DARK_ASSET` select a different checked-in style;
  that is the provider switch. `production_map_styles_test.dart` validates whatever is
  configured.
- Keep source layers and label fields compatible with the tile schema. Pass bundled
  styles to the web plugin as asset keys with a single leading `assets/`, never with
  the web `assets/` prefix already applied. The bundled styles are the style
  fallback; the demo-tile fallback is debug-only and never used on the web.

## Marker presentation and grouping

Canonical marker visibility depends on marker data and canonical icon assets, never
on artwork downloads. Distant records use a shared family diamond. City markers
use the approved isometric models. An eligible close model can show a photograph
on its authored plane. Other photographs stay on the card. Use the themed models and
manifests in `assets/map_models/` produced by `tool/export_marker_models.cjs`.
Thresholds belong in `KubusMarkerLod`, not scattered widget conditions. Prefetch
warms decoded artwork before close-level display.

At street zoom institutions grow like buildings. Every other record follows the
artwork curve, which from zoom 18 is 45% of the building scale
(`map_marker_style_config.dart`).

Preserve feature identity, hitboxes, selected-marker representation and grouping
semantics through LOD changes. Selected markers are pinned out of ordinary clusters;
same-coordinate records keep their shared representation and spiderfy. Geographic
cluster spacing and maximum span represent real spatial groups, not a fixed marker
budget. The regroup gate separates topology changes from visual-only LOD changes
and uses hysteresis to absorb camera jitter. Equivalent data, cover completion or
return navigation must not restart an unrelated entrance animation.

### Animals at venues

Billy and Rolli sit small on the steps of one eligible venue at a time
(`gang_presence.dart`): usually one of them, occasionally both, some days neither.
Memorials, places of worship and the listed excluded venues carry none. When
animals are off, hide both the drawing and the tip.

A tip starts from a recorded visitor fact. Keep any joke gentle and about the
animal. Where the language has no line for it, the tip is the plain localized
fact; with no approved line there is no tip.

### Programme flags

The settled viewport's public venue read (`/api/public-map/venues`) shows an
institution's events and exhibitions as flags on its own marker, not as markers of their
own. A flag marks a programme window in the device's local time
(`public_programme_flags.dart`). The window starts at midnight on the opening day. An
exhibition (`startsOn`, `endsOn`) includes its last day, or only the opening day when
its end is unknown; one with no official dates is timed by the local days its instants
fall on. An event stops at its end (`endsAt`), or three hours after its scheduled
start. A programme with no start gives no flag.
Only items whose `scheduleStatus` is `scheduled` or `published` count (an allowlist;
cancelled, withdrawn, postponed, draft, archived, unknown and missing statuses do not).
One small flag in the exhibition colour when there is an exhibition, one in the event
colour when there is an event, exhibition first, drawn by `ArtMarkerCubeIconRenderer` as
a pole and a flat slanted pennant above the badge (the exhibition pennant is
swallow-tailed, the event pennant cut straight, so the type is not told by colour alone;
no gradient or shadow; the image gains transparent headroom on top, the body keeps its
place). The flag state is part of every badge icon id and of the renderer's cache key,
so a venue that gains or loses programme redraws and no stale icon is reused; the sync
engine rebuilds every feature from the marker list on each pass and writes the source
when the payload (which carries the icon id) differs, so a flag-only change re-renders
the marker. The flags reach the badge in `ArtMarker.programmeFlags`, a field that
`ArtMarker.fromMap`/`toMap` never read or write (a payload cannot claim a programme
through its metadata), set by `ProgrammeFlagDecorator` in the screen's visible-marker
computation; the loaded marker list is not touched, so a viewport refresh can never lose
or double a flag, and no marker, source or renderer is added. The marker stays at the
true venue coordinates; selection, the programme control (whose accessible name says "On
now: ..." with the counts of what the flags stand for, else what the programme holds)
and `handleProgrammeTap` are unchanged. The far diamond stays plain. Events and exhibitions
that are not at an institution are ordinary event and exhibition markers; a creator's own
event or exhibition marker whose `subjectId` is a programme item currently counted at a
held venue is left off the map by `ProgrammeFlagDecorator` (`institutionProgrammeIds`),
so that programme shows only as the flag. It is left off only while the institution
marker that carries the flag is in the list the map draws (after the user's filters),
and never when it is the selected or deep-linked marker (`keepIds`). The colours are
coral and violet (`KubusColorRoles.exhibition`, #673ab7 light and #b39ddb dark, kept
apart from the street-art amber and the achievement gold).

While the map is hidden (another tab or route over it, or the app in the background:
`_pollingEnabled` false; only the `resumed` lifecycle state counts as foreground, so a
hidden browser tab stops it too) the programme work stands still in both map screens:
`PublicProgrammeViewportLoader.suspend()` cancels the waiting idle, any retry and the
measuring of the viewport, drops a read on the wire (the page already being fetched
still completes, its result is ignored) and forgets what was read, and
`ProgrammeFlagsTracker.suspend()` stops its clock and failure timers and reports nothing,
so no hidden redraw happens. When the map is visible again the tracker recomputes from the
venues it holds and the screen reads the current viewport once.

How the read is made cheap and the flags kept true:

- Camera idles are debounced (`PublicProgrammeViewportLoader.scheduleLoad`, 400 ms after
  the last idle); a burst is one request. Programmatic moves are not skipped, because a
  search or deep link lands somewhere new and needs its flags. A request that a newer
  one has replaced is dropped before it is sent, and a paged fetch stops between pages
  (`ProgrammeReadControl.isSuperseded`, bound to the request, not to its area).
- The read covers the viewport plus 35 percent on each side (held to the route's 20 x 30
  degree limit, with a hair to spare so rounding can never put the request over it, and
  the service tolerates 1e-9 of it); a viewport inside the area of the last complete
  read costs no request. A viewport wider than the route's limits is never sent and
  never counted as read (`isPublicVenueBoundsReadable`, one test shared by the service
  guard and the loader): the flags are cleared, as at world scale, and a view zoomed in
  inside it is read like any other. A read that hit the page ceiling is never taken as
  covering anything, but it is remembered for 60 seconds for its own area, so a pan
  inside a very dense area is not read again on every settle. The nearby panel lists the
  programme of the wider read area, not of the exact viewport (on purpose:
  a pan inside the area refreshes nothing). The map screens rebuild for a
  settled read only while the nearby panel is open.
- A failed read is retried by the loader itself, with no camera move: after 15 seconds,
  then 60 seconds, through the same debounced path and with the viewport as it is then.
  Then it waits for the next idle. A new idle or load replaces a waiting retry and
  starts the count again; a read that succeeds ends it. A failure does not push back an
  idle that is already waiting: that one reads the newer view sooner than a retry would.
  An error thrown by the receiver of a read (a rebuild) is logged, not taken as a failed
  read.
- `getPublicVenueProjectionsInBounds` follows the route's pages (200 each) up to five
  pages (1000 venues). Hitting that ceiling is counted (`debugPublicVenueCeilingHits`)
  and logged once in debug; venues beyond it get no flags in that viewport.
- `ProgrammeFlagsTracker` recomputes the flags from the loaded venues, with no request,
  at the next instant a programme starts or ends and at least every five minutes. Failed
  reads keep the flags (a dropped connection must not blank the map) for one cycle of
  five minutes counted from the first failure; later failures, the loader's retries
  among them, neither restart nor shorten it, and a good read ends it. When it runs out
  without a good read the flags are cleared and the screen reads the viewport again
  (`onExpired`), so a connection that comes back within about a minute of that read needs no camera
  move; after that a camera move or a resume reads again. The screens also
  recompute when the app resumes from the background, where timers have not run, and
  read again there when the last good read is older than five minutes.

## Cover and media work

`KubusMarkerCoverLoader` owns bounded downloads, resolved-URL/physical-size cache
keys, in-flight deduplication, queued display versus prefetch lanes, decoded-image
LRU disposal, viewport cancellation and failure backoff. Selected/display artwork
precedes background prefetch; obsolete offscreen work must not delay current work.
Every eligible visible individual can eventually show a cover; do not reintroduce
a center-only fixed cover count. Missing/failed artwork leaves the canonical marker.

Use `ArtworkMediaResolver.resolveCover` for suitable thumbnails. Bound decoding by
the loader's physical-size and decoded-pixel limits; preserve aspect ratio and
avoid archival downloads for tiny marker faces. Active decoded pins and registered
images have independent bounds. MapLibre registration is append-only within a style
epoch, so a spent registration budget keeps canonical badges until a style reload.
The source constants are authoritative: do not copy historical conflicting caps
into a new permanent guarantee.

`KubusCoverWorkGate` serializes rasterization/readback and spaces work more widely
while the camera moves. Coalesced cover refreshes must publish usable artwork within
a bounded window without rebuilding GeoJSON for every image. Preserve disposal,
stale-work preconditions and pending-request delivery. Tune pacing and coalescing
only against paired measurements of latency, source writes and frame distribution.
Bounded fetch/decode prefetch also runs during the continuous zoom approach;
requiring camera idle would skip that band entirely. Prefetch never rasterizes or
registers icons, and changed viewport demand cancels stale queued work.

`KubusCachedImage` and the shared failure registry support card/detail continuity.
Keep image dimensions stable and retain decoded content during refresh. A cover
replacement preserves marker geometry and selection; no blank frame or second
unrelated entrance is acceptable. No screen constructs its own IPFS gateway URL.

## Navigation, camera and panel continuity

Map search, filters and Nearby stay in the map layout, with the family header and
offset panels. Switch follow mode off before framing a deliberate target such as a
search result or deep link (`yieldFollowToDeliberateCamera`): every compass heading
update re-aims the camera while following and cancels the move.

Programmatic product-map movement goes through `KubusMapController.animateTo` /
`fitBounds`. The programmatic-move flag separates automatic framing from deliberate
engagement; preserve the tested `map_engaged` contract. Initial framing, style reload,
deep-link framing and responsive restoration do not become deliberate user gestures.

Direct targets use the deterministic map-target contract after readiness. A pushed
entity route keeps the map mounted, so Back preserves camera, filters, search and
appropriate selection. `KubusMapSessionMemory` carries in-memory camera/search/
filter/selection state across responsive layout swaps and is cleared at signout.
It is not process-death persistence. Explicit targets and walking navigation retain
their established precedence. Both layouts preserve the selected marker through
zoom/pan topology changes and style reloads. Background taps, explicit dismissal,
and removal of the actual record still clear selection; camera motion alone does not.

The standard selected-marker card uses the approved anchor layout. It opens below
the marker on mobile and beside it on desktop, with a square-ended line to the
live projection. The shared viewport planner falls back to safe above-marker
placement when space or enlarged text calls for it. The mobile camera may make
one composition correction after selection. Following and active walking keep
their camera control.

Nearby sheet extent and scroll position belong to its existing controller lifecycle.
Marker overlays must not recreate it on unrelated updates. Floating controls follow
the sheet's measured edge within safe viewport bounds; use extent notifications and
local listeners, rather than rebuilding the entire map on every drag frame.

## Reliability and evidence

Test theme/style changes, stale completions, equivalent-source deduplication,
coalescing, cached covers, viewport cancellation, panel/overlay transitions and Back
during active transitions. A basemap/media failure degrades content without erasing
valid markers or entering a map recreation loop. Walking route sources/layers remain
owned and restored through the same style lifecycle.

Measure network, decoding, rasterization/GPU readback, image registration, source
construction/write and final paint separately. Report cold/warm conditions, fixture
revision, browser/device, frame p50/p95/p99, misses and memory where measured. RAF
intervals are not physical-device presented-frame measurements. Compilation is not
smoothness evidence. Existing [spatial evidence](evidence/product-v5-spatial/README.md)
retains its dated browser/emulator experiments and explicit platform limitations.
