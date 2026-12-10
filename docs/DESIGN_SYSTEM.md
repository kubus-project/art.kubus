# Design system

This is the permanent design contract for art.kubus (PRODUCT). It is the single
source of truth for PRODUCT visual semantics and hover motion. Historical audits
explain earlier decisions; they do not override this contract. Technical ownership
belongs in [Architecture](ARCHITECTURE.md); product priorities belong in the
[Roadmap](ROADMAP.md).

## Identity and hierarchy

Preserve the kubus family grammar while using platform-native interaction density.
The app is an instrument for discovering art, people and places. Real artwork,
geography and authored identity carry its character. Structural surfaces, hairlines,
contextual fields and cropped glyphs support that content. Avoid generic dashboard
cards, decorative gradients and repeated nested containers.

**One semantic idea, one primary expression.** Content, identity, status,
affordance, progress and atmosphere are different roles. A role label and verified
check may coexist; a heading, icon box and large glyph all naming the same section
are redundant. Remove a container that provides no grouping, identity, status,
action or atmosphere.

## Typography

Sofia Sans carries content, headings, names and prose. Space Mono carries the
selective structural register: controls, roles, ordinals, selected metadata and
exact machine values. Case follows the meaning of the text; neither blanket
uppercase nor a machine-only mono restriction is appropriate.

Use the typography roles in `lib/utils/design_tokens.dart`. Compatibility helper
names referring to Inter do not establish a different font contract. Use metric
value and label roles for statistics, rather than tiny navigation badges. Values
lead, labels follow, secondary context comes next, and decoration comes last.
Allow labels and long names to wrap. Increased system text scale must grow the
composition instead of clipping values or reducing all text to fit.

### kubus family wordmark

In visible authored product copy, emphasize the standalone `kubus` word in the
family names with Sofia Sans weight 800 and italic styling. This applies to
`art.kubus`, `kubus Node`, and standalone `kubus` references. Within the first
two names, keep the `art.` prefix and ` Node` suffix at weight 400 and normal
style, even when the surrounding heading is bold italic. Other prose retains its
surrounding text style.
Render these references through `KubusFamilyBrandText` or its `span` helper so
matching is escaped and consistent. Apply it only to authored brand copy and
screen identity. URLs, package identifiers, protocol and signing values, and
user-authored content retain their original rendering and exact text.
Header widgets (`KubusHeaderText`, `KubusHeaderTitleBlock`) never detect the
brand on their own, because their titles can carry user content; pass
`brandTitle: true` only for authored brand copy. The matcher also leaves hosts,
package identifiers and paths (`art.kubus.site`, `com.kubus.app`) plain.

## Color and themes

Use `Theme.of(context).colorScheme`, the selected theme accent and shared semantic
tokens. `KubusProductPalette` defines light/dark ground, surface, raised surface,
foreground, muted foreground, rules and semantic accents. Do not store UI colors
in domain models. Keep destructive, warning, success and focus meanings consistent;
purple is reserved for explicitly supported AI/system indicators.

Contextual color identifies a destination or category, not an invented status.
Light and dark themes retain the same hierarchy and readable media overlays.
Color alone must never convey state, permission or selection.

## Layout, spacing and surfaces

Use existing spacing, radius, border and sizing tokens. Breakpoints respond to
the component's available width, safe areas and text scale. Desktop and mobile
share composition and state ownership; adapt density and wrapping rather than
creating unrelated visual languages. Test 320, 360, 393, 412 and 430 logical pixels,
tablet and desktop, portrait/landscape and English/Slovenian.

Use flat structural surfaces for ordinary content and forms. Contextual glass is
appropriate for map panels and overlays where the underlying spatial context
matters. Reuse `KubusMapGlassSurface` and its platform backdrop architecture:
consistent translucency, bounded backdrop region, contrast, borders, radius and
elevation. Nearby Art and its cards belong to the same contextual family. Do not
add an independent glass style or increase full-screen blur to mask a local defect.

Keep image viewports stable while loading or failing. Preserve source aspect ratio;
do not stretch or overwrite uploaded media. A cached unchanged image must not
replay a reveal. Preserve usable content during refresh and use the shared media
resolvers and `KubusCachedImage`.

## Components and iconography

| Purpose | Reference implementation |
| --- | --- |
| Destination shortcut | `KubusActionTile` (stacked, inline or compact) |
| Dense management destination | Compact `KubusActionTile` / `KubusActionSidebarTile` |
| Metric | `KubusStatCard` |
| Grouped content | `KubusCard` |
| Analytical or long-form content | `KubusReadingSurface` |
| Empty/error state | `EmptyStateCard` |
| Page identity | `KubusDashboardHeader` / `KubusAtmosphere` |
| Profile identity | `ProfileIdentityHero` |
| Map contextual surface | `KubusMapGlassSurface` |
| Utility | Existing compact button or icon control |

Icons must add information: Back, search, expand, upload, location, warning and
verification qualify. Icon-only controls require semantic labels and meaningful
tap targets (at least 44 logical pixels). A status chip owns its state icon.
`KubusGhostGlyph` is cropped, low-opacity atmosphere behind content, bounded away
from values, wrapped in `IgnorePointer` and `ExcludeSemantics`. Never pair it with
a foreground copy of the same identity symbol.

Buttons express one clear primary action and quieter secondary utilities using
existing components. Preserve permission and interaction behavior. Avoid duplicated
CTAs, arbitrary button heights, oversized secondary controls and detached rows.
Flat form controls and entity/search/picker rows keep their appropriate shapes.

## Data presentation

Metrics are data, not destination tiles. `KubusStatCard` expressive layouts use a
value, label and one ghost glyph; dense layouts use a compact identity device.
Values remain legible and labels wrap. Analytics overview cards use measured rows
that grow with text, with explicit metric selection and chart-series color keys.
Date filters, Share and Export retain a clear hierarchy and usable narrow layouts.
Calculations, queries and permissions are technical contracts, not visual choices.

## Profile composition

Owner and visitor profiles use the shared identity composition. At ordinary mobile
widths, keep the avatar left of the display name, handle, role and verification
group. Wrap unusually long names and enlarged text before abandoning that
relationship. Actions follow the identity group; ownership changes the action set,
not the composition. Retain Edit, Share, Analytics, Follow and Message where their
real permissions allow them.

The shared profile hierarchy is identity → biography/practice → statistics →
artworks/portfolio → public contributions → posts → achievements. Owner management
tools follow that public sequence. The owner desktop board puts identity,
biography and inline counts across the top right. The portrait and edit action
begin the next row at left, beside a four-item staggered portfolio row; public
contributions and recognition continue below in two columns. Avoid repeating
inline counts as statistic cards. The standalone public desktop profile uses the
390 px left reading pane shown in boards 021/058, with actions spanning that pane.

Profile identity follows the frozen 0.8.9 profile boards: a compact avatar and
name row, localized role and place details, count summary, then permission-led
actions. The biography and work follow in normal flow. Do not put glass or a
decorative cover placeholder behind the identity. When a user has supplied a
cover, show that real image in the profile media area with the shared media
resolver; when no cover exists, omit that media item. Profile editing continues
to expose cover management to the owner.
On mobile the avatar's lower-right badge uses the role's contextual color and
corresponding artist, institution or account icon. Verification qualifies its
accessible label only when verified; a role icon never grants verification.
The mobile avatar badge is the single role/verification indicator, including its
accessible label; do not repeat role chips inside the identity panel. Desktop
keeps its name-adjacent role badges.
When an account has both artist and institution roles, show both glyphs and announce both roles in the
single mobile badge. A verified role badge keeps the role glyph and adds a small
check; a verified account without a role uses the verification glyph. Desktop
continues to show each role and verification beside the name. Owner avatars
provide a labelled edit action, separate from presence and role/verification
indicators.
Preserve the canonical rounded-square avatar and the separate upper-right active
presence indicator. Presence appears only for fresh, visible provider data; do not
invent an online status or cover it with the identity badge.
Desktop retains name-adjacent role and verification composition. Profile media
uses the source aspect ratio and saved focal metadata when supported, with
`BoxFit.cover` only inside a measured parent viewport. A failed authored image
may show its normal media error state; a profile with no authored cover has no
cover image or fallback field.

Single-video Community stages use the recorded media aspect (then an aspect
already learned this session), bounded by the measured usable host viewport.
Portrait videos may fill that usable height on phones; landscape, square and
ultrawide videos use a proportionate stage with room for controls. Desktop keeps
its viewport cap. Poster and player share the same geometry. When the reference
has no geometry, the stable 16:9 fallback does not resize after playback metadata
arrives. This fallback cannot establish correct cold portrait sizing; existing
media needs recorded geometry before that case can be accepted.
Mixed carousels retain one 4:3 stage and quoted previews remain compact.

Hashtags and mentions use semantic foreground on the raised surface. Interactive
chips have the shared accent hover/focus response and keyboard activation; plain
metadata remains readable when no action is available. A selected-state visual
is used only by a surface that actually owns selection.

## PRODUCT hover motion

Machine-checked constants must equal `KubusHoverResponse`:

```text
liftDistance: 3
floatAmplitude: 1.5
floatPeriodMs: 2200
entryMs: 180
```

Pointer hover rises over 180 ms ease-out cubic, then floats around the lifted
position by ±1.5 logical pixels over a 2200 ms cycle. The surface remains 1.5–4.5
pixels above rest. Contextual accent shadow, field and edge answer the pointer;
expressive glyphs drift inward, scale and counter-float. Inline arrows may travel
2 pixels. Exit settles over the entry duration and stops at rest.

Motion is paint-only. The `MouseRegion` sits outside the transform so layout and
hit regions stay stable. Reuse `KubusHoverResponse` and `KubusGhostGlyph`; never
hand-roll competing tile hover behavior. Every action-tile layout and both dense
and expressive stat-card layouts answer the pointer. Informational stat cards keep
the default cursor and no button semantics. Disabled or loading tiles do not lift,
float or acquire the hover shadow. Touch-only interfaces never receive continuous
hover motion.

### Reduced motion

Honor `MediaQuery.disableAnimations` and operating-system `prefers-reduced-motion`.
Reduced motion gives the lifted position, shadow, field, edge and indicator
immediately, then remains stationary: no float, glyph drift/scale or arrow travel.
Exit is immediate. Never override the user's preference or gate visible feedback
on animation. Verify reduced motion first in a real browser.

### Exclusions and navigation

`KubusActionSidebarTile` stays a flat tinting row. `KubusEntityCard` uses its own
one-shot lift/media response and no motion under reduced motion. `DesktopActionButton`
keeps its button response. `DesktopCard`, rails, forms and list rows stay flat;
`KubusAtmosphere` and heroes are identity fields. Do not extend continuous floating
to these surfaces without a deliberate design decision.

Screen transitions use current routing ownership and platform-appropriate behavior.
Preserve map camera, selected marker and appropriate scroll/panel state on return.
Avoid empty intermediate frames, repeated entrances on equivalent data, competing
scale/fade/slide effects and continuous animation on hidden screens. Canonical
markers remain visible while artwork loads; cover replacement preserves geometry.

## Accessibility and acceptance

Preserve keyboard focus, meaningful semantics, contrast, text scaling and touch
targets. Decorative glyphs are excluded from semantics. Loading/error states retain
stable dimensions; map information is an icon control with explanation in a
separate accessible tooltip/dialog/sheet.

Visual changes need inspected screenshots or frame sequences from real screens,
with environment, source revision, viewport, theme, locale and motion preference.
Widget tests and compilation do not establish visual or device acceptance.

`test/design/product_v5_motion_contract_doc_test.dart` pins the constants and
canonical authority. Existing action-tile/stat-card widget tests pin entry, full
float period, counter-float, rest return, disposal and reduced motion. The tile
system and semantic guards remain active despite their historical filenames.

`scripts/qa/product_motion_acceptance.mjs` measures painted pixels at DPR 2 in
Chromium and Firefox. Preserve 14 settled samples over at least one full 2200 ms
cycle, rise ≥1.5 px, normal peak-to-peak ≥1 px, reduced peak-to-peak ≤0.6 px, accent
shadow, disabled stillness and return to rest. Adaptive capture deadlines account
for slow screenshots; insufficient samples remain inconclusive failures. Captures are
steered to unsampled float phases (no phase hole above a quarter period), because a
steady cadence of whole periods (Firefox paints take about 4.4 s, two periods) otherwise
samples one phase and reads a still tile as a failure. A hover
change updates code, this contract, widget tests and browser acceptance together.

## Brand Identity / Wordmark Typography

Official wordmarks are art.***kubus***, ***kubus*** and ***kubus*** Node: only `kubus` is bold
italic; `art.` and capitalized `Node` are regular upright. Apply this beside the existing
graphical logo, in headers, in designed brand compositions and in authored running text alike
(owner decision, 21 November 2026; the rendering rule is "kubus family wordmark" above);
technical identifiers and user-authored content retain exact spelling. Future frontend,
redesign and branding work must preserve the [canonical wordmark
specification](https://github.com/kubus-project/art.kubus.site/blob/master/docs/CONTENT-AND-BRAND.md#2-brand-identity--wordmark-typography),
including genuine font faces, responsive alignment and one combined accessible name.
