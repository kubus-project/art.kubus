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

Choose Sofia Sans by role in `KubusFamilyType`
(`lib/utils/kubus_family_tokens.dart`). Leads are 19 px on phones and 21 px on
wide layouts, headings 24 and 34 px, and object titles 44 and 63 px. Reserve
Space Mono for exact machine values. Let names and enlarged text wrap.

Use `KubusSquareTitle` with the plain, localized sentence-case word. It supplies
one heading, a purple stop and measured geometry. By default the title falls on
an island destination and rises on a pushed page. Give the page one title; a
record's own name can fill that role. Keep the accents of localized names, and
measure the full painted ramp, accents included, before placing controls. Keep
each corner 13 px clear at its nearest edge. Content begins 34 px below the
lowest letter or control. A cube stair stands 21 px from the word. Use both
corners for actions, context or counts. Measure in the real squares font. Phone
sizes are 10 and 8 px per cell. On narrow phones try 7 and 6 before falling back
to Sofia Sans. Desktop uses 13 or 10 where space permits. A gallery follows the
ramp with staggered photos.

### kubus family wordmark

The wordmarks are art.***kubus***, ***kubus*** and ***kubus*** Node. Brand names
are written in lower case; `Node` keeps its capital. Set only `kubus` in Sofia
Sans 800 italic, also inside Slovene inflections. Set `art.` and `Node` in 400
upright, even in a bold italic heading. Other text keeps its surrounding style.

Render displayed names and prose, including posts, comments and tags, with
`KubusFamilyBrandText` or its `span` helper. The characters, selection, links and
spoken text stay as written. Leave inputs, addresses, handles, paths and
technical identifiers untouched.

Use genuine font faces, align the wordmark responsively and give a composed mark
one accessible name. Use beside the graphical logo follows the [canonical
wordmark specification](https://github.com/kubus-project/art.kubus.site/blob/master/docs/CONTENT-AND-BRAND.md#2-brand-identity--wordmark-typography).

## App icon

The app icon is the entrance from the street stickers: a violet wall, a dark
doorway and the cube on a teal plinth inside it, in flat pixels. It is the icon on
Android, iOS and the installed web app only. The launch screens, browser tab and
boot loader keep the a.k mark. Both are drawn by
`scripts/brand/draw_start_art.py`; never edit a drawn file by hand.

## Color and themes

Read `KubusFamilyColors.of(context)` and the shared semantic roles. Keep colors
out of domain models. Preserve marker, category and chart data colors.

| Role | Light | Dark |
| --- | --- | --- |
| App ground | #f4f5f2 | #11181b |
| Ink | #11181b | #eaece7 |
| Supporting text | #465357 | #a3afb3 |
| Active, focus, links | #1f5fd0 | #3f83ff |
| Offset block | #c9cec7 | #3a4447 |
| App stop | #92278f | #c77dd0 |

Status text uses ink and a meaningful icon. State also needs a spoken name.
Keep member colors on their marks. Widgets take colors from these roles, never a
literal.

Settings and map filters use the same square tick, `KubusCheckSquare`. A checked,
enabled square uses the chosen accent, or family blue by default. The chosen
accent is for the person's own highlights, such as ticks and the main button of
a form. Links, focus and the island do not follow it. The island's selected cell
is in reverse contrast, and unread follows [Navigation](#navigation).

## Layout, spacing and surfaces

Use `KubusSpace` steps 8, 13, 21, 34, 55, 89 and 144. At 390 px the grid has
four columns, 21 px gutters and 13 px gaps. At 1440 px it has twelve columns,
40 px margins and 21 px gaps. On a standard wide `KubusPage` the title occupies
columns 2–4 and the reading area starts at column 5. At 1440 px a profile or wide
record cover runs from the left edge, under the menu, to x 899, and its text
starts at x 920; the opening geometry scales these measures. Use `KubusGrid` and
`KubusPage` to adapt to constraints.

Keep corners square and portraits 1:1. Respect each picture's frame. Omit
hairlines, eyebrow labels, pills, page counters, gradients, glass, blur and soft
shadows. Floating elements alone stand on `KubusOffsetBlock`, 6 px down and right
on phones and 8 px on desktop. A control over a photograph or the map gets the
block; over ground or a default drawing it is a plain icon.

### Navigation

`KubusIsland` keeps Map, AR, Community, Home and Profile in tab order. For a
guest the last place is labelled Account on the phone and Sign in on the upright
rail.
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

The upright island begins at 900 px. When the shell supplies Back, the single
arrow stands above the upright menu and the page draws none.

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

Use `KubusIcon` and `KubusGlyph` from the shared drawing set, which is checked
against `tool/family/kubus_glyph_paths.json`. `KubusIcon.arrow` rotates Back
clockwise by one, two or three quarter-turns for up, right or down. Chevrons
start down. Use a defined state variant where there is one and name the state
accessibly. A missing meaning takes a text label.
Give icon-only controls an accessible name and at least a 44 px target.
Use `KubusPressable` for one action spanning a drawing, with keyboard activation
and a visible two-pixel focus frame. Use `KubusCubeStair` for diagonal menus,
with flat labels, photo faces for people and dashed edges for open actions.

## Subject pages

Show no action for supporting an artist until the
[support contract](design/ARTIST_SUPPORT_CONTRACT.md) is met. Add no generic
RSVP: attendance is proof-based. Never show the legacy `Artwork.rewards` value
as KUB8, a price or a score.

- **Settings on a phone.** Signed in, show the personal destinations before the
  app destinations. Search only the entries this person can open.
- **Settings on a wide window.** Keep the title, destination list and detail
  together. Mark the current group in bold with a 13 px square and the current
  destination with one ink bar. Set totals in the large numeral role.
- **Found.** Open it once, when a confirmed visit adds a work. Show only the count
  and badge the server returns for that find. Return to the work.
- **Walk around.** Offer a walk around a scan only when the device can show it.
  Open it in the picture's place and keep a way back to the picture.
- **Badges.** Group them into series by category. Give each step its own drawing.
  Show rarity with one to five plinth steps and leave unearned drawings
  uncoloured.
- **Records.** Open with the photograph. Set the institution's sign, the event
  date or the exhibition dates at its lower edge. Without a photograph the square
  takes the lead.
- **Artwork.** Show the whole picture. Hang the map square against its lower edge,
  below a wide picture or beside a tall one where space allows.
- **Record fit.** On a phone measure the name and actions first. Without a
  photograph, shrink the date or sign to leave them above the island, down to
  200 px where width allows. Stack the actions if either label will not fit.
- **Place and map.** Keep the place and its map link together, also in the facts
  table, 13 px apart in small type or 21 px in body type. Put the link below if
  the pair would wrap.
- **Empty results.** For a successful empty result use one sentence, one useful
  action when there is one and the open cube where it fits. Kiwi appears only on
  empty Saved and follows the animal switch.
- **Words.** Address one person informally in Slovene (`ti`). Write the action in
  natural Slovene and let the label take the space it needs.

## Order of sections

The order of the sections on Home and on the profile is the owner's decision. Do
not reorder them without it.

## Data presentation

Lead with the number and let labels wrap. Keep selection explicit, chart keys
legible and Share and Export reachable at narrow widths. Preserve the underlying
calculations, queries and permissions.

## Profile composition

Owner and visitor profiles use `ProfileOpening`. It opens with the cover
photograph and lets the square portrait cross its lower edge. The title or name
sits beside the portrait where it fits, and the name wraps below when necessary.

The cover is centred in its measured crop. When it is absent or cannot be read,
the portrait takes its place, larger. On phones measure the identity and actions
above the island before choosing the portrait size.

The owner changes the cover in the profile editor. In IPFS fallback mode a notice
that it is unsupported takes the editor's place. While no cover is set, the
desktop editor shows an institution or artist drawing from
`assets/profile_covers/`; the institution role comes first, and a personal
profile gets no drawing. The stable account or institution ID picks one of three
variants (UTF-8 FNV-1a modulo three, plus one; variant one without an ID) and the
palette follows the theme. The drawing is decorative: never uploaded or saved.

Use the shared `AvatarWidget` for account and institution portraits. Keep
authored pictures first, including existing proxies that may serve an upload.
When a picture is missing, confirmed as generated, or fails to load, draw a
local square using the stable ID of the person or institution wherever the
portrait appears. People use an upright mirrored grid. Institutions use a stack of cubes. A venue keeps its own ID
and only an explicit manager picture can replace its drawing. Editorial
logos and their credits stay separate. Never save a drawing to the profile.

The family reference in `tool/portraits/avatar.cjs` defines both drawings.
Run `node tool/portraits/generate.cjs --check` to check the palette and SVG
fixtures, or omit `--check` to regenerate them. The Flutter tests compare
the complete SVG for both themes against those fixtures.

Put the verified seal beside a verified name. Set the handle and public roles
together below. Edit and Public view are owner actions. Show visitor actions
according to permission. Where presence is shown, keep it a separate square in the
portrait's upper right corner and require fresh, visible data for online.

On phones, actions, biography and figures follow the identity. On wide screens
the reading column aligns with the shared opening. Show the available work,
activity and recognition before owner tools, and show counts once. Profile works
use the profile layout of `ArtworkWall`: equal 4:5 frames and a 34 px step on wide
walls, with the wall measuring how many works fit.

## Community

An adaptive single video prefers its recorded or learned aspect. An unknown clip
starts at 16:9 and corrects differences over 3% as better geometry arrives,
easing over 220 ms, or at once with reduced motion. Keep the viewport cap, one
stable stage for mixed carousels (4:3 by default) and compact quoted previews.

In the flat feed, hashtags and mentions are inline text in the active color. The
raised surface belongs to the chip variant. Only actionable labels take focus and
activate.

## Link cursors

On the web, the family arrow becomes a cube over everything that can be
pressed. HTML links use the shared native cursor stylesheet. Give each action one
name, keyboard focus and the matching pointer. Use `KubusFlatTap` for flat feed
actions, and `KubusTapArea` where the surrounding control already names the action
and only the tap and pointer are needed. Leave inert text, selection, map drags,
resize handles and video controls to their own cursors.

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
expressive glyphs drift inward, scale and counter-float. Exit settles over the entry duration and stops at rest.

Motion is paint-only. The `MouseRegion` sits outside the transform so layout and
hit regions stay stable. Reuse `KubusHoverResponse` and `KubusGhostGlyph`; never
hand-roll competing tile hover behavior. The action tile answers the pointer.
Touch-only interfaces never receive continuous hover motion.

### Reduced motion

Honor `MediaQuery.disableAnimations` and operating-system `prefers-reduced-motion`.
Reduced motion gives the lifted position, shadow, field, edge and indicator
immediately, then remains stationary: no float and no glyph drift or scale.
Exit is immediate. Never override the user's preference or gate visible feedback
on animation. Verify reduced motion first in a real browser.

### Exclusions and navigation

`KubusEntityCard` uses its own one-shot lift/media response and no motion under
reduced motion. `DesktopActionButton` keeps its button response. `DesktopCard`, rails, forms and list rows stay flat;
the profile cover field and heroes are identity fields. Do not extend continuous floating
to these surfaces without a deliberate design decision.

Screen transitions use current routing ownership and platform-appropriate behavior.
Preserve the appropriate scroll and panel state on return. Avoid empty
intermediate frames, repeated entrances on equivalent data, competing
scale/fade/slide effects and continuous animation on hidden screens. For markers,
camera return, panels and credits, follow the [Map system](map-system.md).

## Accessibility and acceptance

Preserve keyboard focus, meaningful semantics, contrast, text scaling and touch
targets. Decorative glyphs are excluded from semantics. Loading/error states retain
stable dimensions.

Visual changes need inspected screenshots or frame sequences from real screens,
with environment, source revision, viewport, theme, locale and motion preference.
Widget tests and compilation do not establish visual or device acceptance.

`test/design/product_v5_motion_contract_doc_test.dart` pins the constants and
canonical authority. Existing action-tile widget tests pin entry, full
float period, counter-float, rest return, disposal and reduced motion. The tile
system and semantic guards in `test/design/` apply too.

`scripts/qa/product_motion_acceptance.mjs` measures painted pixels at DPR 2 in
Chromium and Firefox. Preserve 14 settled samples over at least one full 2200 ms
cycle, rise ≥1.5 px, normal peak-to-peak ≥1 px, reduced peak-to-peak ≤0.6 px, accent
shadow, disabled stillness and return to rest. Adaptive capture deadlines account
for slow screenshots; insufficient samples remain inconclusive failures. Captures are
steered to unsampled float phases (no phase hole above a quarter period), because a
steady cadence of whole periods otherwise samples one phase and reads a still tile
as a failure. A hover
change updates code, this contract, widget tests and browser acceptance together.
