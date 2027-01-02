# Design system

This is the permanent design contract for art.kubus (PRODUCT). It is the single
source of truth for PRODUCT visual semantics and hover motion. Historical audits
explain earlier decisions; they do not override this contract. Technical ownership
belongs in [Architecture](ARCHITECTURE.md); product priorities belong in the
[Roadmap](ROADMAP.md).

## Identity and hierarchy

Preserve the kubus family grammar while using platform-native interaction density.
The app is an instrument for discovering art, people and places. Real artwork,
geography and authored identity carry its character. Start with one dominant image,
title, map or number. Group with space. Use at most three type levels and one
break from the grid. Check the composition at 320 px first.

**One semantic idea, one primary expression.** Content, identity, status,
affordance, progress and atmosphere are different roles. A role label and verified
check may coexist; a heading, icon box and large glyph all naming the same section
are redundant. Remove a container that provides no grouping, identity, status,
action or atmosphere.

## Typography

Use `KubusFamilyType` in `lib/utils/kubus_family_tokens.dart`. Sofia Sans carries
controls, labels and prose at 15, 17, 21 or 24 px. Numerals use 34 or 44 px.
Reserve Space Mono for exact machine values. Let names and enlarged text wrap.

Use `KubusSquareTitle` with the plain, localized sentence-case word. It supplies
one heading, a purple stop and measured geometry. An island destination falls.
A page entered with Back rises. Keep each corner 13 px clear at its nearest
edge. Content begins 34 px below the lowest letter or control. A cube stair
stands 21 px from the word. Use both corners for actions, context or counts.
Measure in the real squares font. Phone sizes are 10 and 8 px per cell.
On narrow phones try 7 and 6 before falling back to Sofia Sans. Desktop uses
13 or 10 where space permits. A gallery follows the ramp with staggered photos.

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

Read `KubusFamilyColors.of(context)` and the shared semantic roles. Keep colors
out of domain models. Preserve marker, category and chart data colors.

| Role | Light | Dark |
| --- | --- | --- |
| App ground | #f4f5f2 | #11181b |
| Ink | #11181b | #eaece7 |
| Supporting text | #465357 | #a3afb3 |
| Active, focus, links, unread | #1f5fd0 | #3f83ff |
| Offset block | #c9cec7 | #3a4447 |
| App stop | #92278f | #c77dd0 |

Status text uses ink and a meaningful icon. State also needs a spoken name.
Keep member colors on their marks. A personal accent cannot change selection.

## Layout, spacing and surfaces

Use `KubusSpace` steps 8, 13, 21, 34, 55, 89 and 144. At 390 px the grid has
four columns, 21 px gutters and 13 px gaps. At 1440 px it has twelve columns,
40 px margins and 21 px gaps. The title occupies columns 2–4 and the reading
area starts at column 5. Use `KubusGrid` and `KubusPage` to adapt to constraints.

Keep controls, images and avatars square. Omit hairlines, eyebrow labels, pills,
page counters, gradients, glass, blur and soft shadows. Floating elements alone
stand on `KubusOffsetBlock`, 6 px down and right on phones and 8 px on desktop.

### Navigation

`KubusIsland` keeps Map, AR, Community, Home and Profile in tab order.
Use 48 px targets, a 4 px inner edge and a 56 px plate. On phones show
the current icon and name together. Below 360 px the four icon cells are
44 px wide. The named cell takes the remaining width.
Keep the 15 px, weight 800 label and drop its icon if the pair will not fit
with 6 px side padding. Leave at least 8 px outside the plate and block.
Keep the phone plate
centred 21 px above the bottom or 8 px above the gesture area, whichever is
higher. Hide it for the keyboard. Use `KubusIslandMetrics.slot` for tools and
sheets and `contentClearance` for lists. The last item ends 34 px above the
plate and at least 89 px above the bottom.

On desktop, reserve space for both blocks and align the upright pair with
the open panel at x 40 from 1024 px wide and x 21 below that.
Highlight the current icon. Keep the upright rail icon-only at
every height and in every language. Show each name in the family tooltip to
the right of its cell on hover and immediately on keyboard focus. Give each
target one spoken name and expose its selected state. Keep the five positions
fixed when switching places. Short windows omit the second plate, then
tighten spacing and use 44 px targets. Scroll below the minimum height and
keep all destinations available through the open island.

Unread uses an 8 px light-theme active blue square in both themes
with a 2 px plate-colour ring. Include the count in the accessible name and
open panel. Hold, right-click, use the context-menu key or Shift+F10 on any
cell to open all places. Enter activates the place, returning from a secondary
page or opening the list on its own root. Pin the family below the scrolling
list and reveal keyboard focus. Invites require a session. Use
`AppConfig.allowsDestination` for routes, suggestions, remembered visits and
cards. Keep visits hidden by a build switch in storage.

Pull or press the top handle, or press the desktop family square. Give the
handle 89 × 44 px below the status inset. Screen controls take priority
inside it. Paint the top inset and 13 px strip in ground except on Map. The open
island also lists the four family words and sentinel's watchful eyes. Use
`KubusFamilyWord` for the marks and burst. Keep the family burst and gaze
steps under reduced motion. Show other shell transitions instantly.

Keep image viewports stable while loading or failing. Preserve source aspect ratio;
do not stretch or overwrite uploaded media. A cached unchanged image must not
replay a reveal. Preserve usable content during refresh and use the shared media
resolvers and `KubusCachedImage`.

## Components and iconography

Use `KubusIcon` and `KubusGlyph` for interface drawings. The 100 approved
drawings plus invite are checked against `tool/family/kubus_glyph_paths.json`.
Full arrows rotate Back clockwise by one turn for up, two for right and three
for down. Use `KubusIcon.arrow`. Chevrons start down. A missing meaning takes
a text label. State changes keep the plain icon and name the state in words.
Give icon-only controls an accessible name and at least a 44 px target.
Use `KubusPressable` for one action spanning a drawing, with keyboard activation
and a visible two-pixel focus frame. Use `KubusCubeStair` for diagonal menus,
with flat labels, photo faces for people and dashed edges for open actions.

## Data presentation

Lead with the number and let labels wrap. Keep selection explicit, chart keys
legible and Share and Export reachable at narrow widths. Preserve the underlying
calculations, queries and permissions.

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
decorative cover placeholder behind the identity. Use `ProfileCover` to resolve the
profile ID, role, image, variant and theme. Render it through `ProfileCoverMedia`
in every layout, including direct links and venue headers. Show the owner's cover first. If it is absent or fails, artist and institution
profiles use the local 2:1 drawings in `assets/profile_covers/`. The institution
role takes precedence. Select one of three variants by the stable account
or institution ID (UTF-8 FNV-1a modulo three, plus one). Without an ID use
variant one. The palette follows the theme. A drawing is decorative and
never becomes an upload, attribution, avatar or account field. Other accounts
omit missing covers. Profile editing keeps the owner's cover controls.

Use the shared `AvatarWidget` for account and institution portraits. Keep
authored pictures first, including existing proxies that may serve an upload.
When a picture is missing, confirmed as generated, or fails to load, draw a
local square using the same subject ID as the cover. People use an upright
mirrored grid. Institutions use a stack of cubes. A venue keeps its own ID
and only an explicit manager picture can replace its drawing. Editorial
logos and their credits stay separate. Never save a drawing to the profile.

The family reference in `tool/portraits/avatar.cjs` defines both drawings.
Run `node tool/portraits/generate.cjs --check` to check the palette and SVG
fixtures, or omit `--check` to regenerate them. The Flutter tests compare
the complete SVG for both themes against those fixtures.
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
Use a square avatar and preserve the separate upper-right active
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

## Link cursors

On the web, the family arrow becomes a cube over everything that can be
pressed. HTML links use the shared native cursor stylesheet. Flutter draws its
controls inside its view, so a part that opens something without being a button
is a `KubusTapArea`: it carries the tap and the pointer together. Leave inert
text, selection, map drags, resize handles and video controls to their own
cursors.

The web shell maps Flutter's pointer to the same cube on fine pointers with
hover (`web/family/flutter-cursor.css`), in the purple of the theme the app
wears (`setWebPageTheme`). Forced colours keep the system cursors.

## PRODUCT hover motion

These rules apply only to existing PRODUCT tiles until their screens move.
Family screens omit the continuous float and ghost glyphs.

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

The app icon is the entrance from the street stickers: a violet wall, a dark doorway and the
cube on a teal plinth inside it, in flat pixels (owner decision, 25 December 2026). It is the icon on Android,
iOS and the installed web app only. The launch screens, browser tab and boot loader keep the
a.k mark. Both are drawn by `scripts/brand/draw_start_art.py`; never edit a drawn file by hand.
