---
name: Spotlightify
description: A hotkey music launcher drawn as a guide map, land for the song that's playing and water for search, divided by one living coastline.
colors:
  land-green: "#8ED462"
  night-land-default: "#3E5C2A"
  water: "#F5F1E4"
  water-dark: "#1D1F1B"
  ink: "#2C2E2A"
  ink-dark: "#F1EDE0"
  ink-secondary: "#3C3E39"
  ink-secondary-dark: "#DCD8CB"
  ink-muted: "#595B54"
  ink-muted-dark: "#B2AFA3"
  ink-faint: "#6A6C65"
  ink-faint-dark: "#9A978C"
  capsule-ink: "#2C2E2A"
  chip-glyph: "#F5F1E4"
  sun: "#F5E211"
  coral: "#FF705D"
  pond: "#2BA0FF"
  lilac: "#EBC1FF"
typography:
  display:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "76px"
    fontWeight: 800
    letterSpacing: "-3px"
  search:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "28px"
    fontWeight: 600
    letterSpacing: "-0.6px"
  lyric-active:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "26px"
    fontWeight: 700
    letterSpacing: "-0.6px"
  headline:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "24px"
    fontWeight: 700
    letterSpacing: "-0.8px"
  title:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "20px"
    fontWeight: 700
    letterSpacing: "-0.4px"
  lyric-neighbour:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "18px"
    fontWeight: 600
    letterSpacing: "-0.2px"
  row-title:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "15px"
    fontWeight: 600
  body:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 500
  control:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 600
  label:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 700
    letterSpacing: "0.8px"
  caption:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "11px"
    fontWeight: 600
    fontFeature: "tnum"
  mono:
    fontFamily: "SF Mono, ui-monospace, monospace"
    fontSize: "17px"
    fontWeight: 600
rounded:
  card: "30px"
  capsule: "9999px"
spacing:
  row-gap: "4px"
  chip-inset: "4px"
  row-lead: "6px"
  control-gap: "8px"
  list-inset: "12px"
  water-stack: "16px"
  column-gap: "18px"
  shore-clearance: "22px"
  edge-top: "24px"
  water-trailing: "30px"
  window-inset: "32px"
  land-padding: "34px"
components:
  capsule-sun:
    backgroundColor: "{colors.sun}"
    textColor: "{colors.capsule-ink}"
    typography: "{typography.control}"
    rounded: "{rounded.capsule}"
    padding: "4px 4px 4px 14px"
    height: "34px"
  capsule-coral:
    backgroundColor: "{colors.coral}"
    textColor: "{colors.capsule-ink}"
    typography: "{typography.control}"
    rounded: "{rounded.capsule}"
    padding: "4px 4px 4px 14px"
    height: "34px"
  capsule-lilac:
    backgroundColor: "{colors.lilac}"
    textColor: "{colors.capsule-ink}"
    typography: "{typography.control}"
    rounded: "{rounded.capsule}"
    padding: "4px 4px 4px 14px"
    height: "34px"
  capsule-chip:
    backgroundColor: "{colors.capsule-ink}"
    textColor: "{colors.chip-glyph}"
    rounded: "{rounded.capsule}"
    size: "26px"
  outline-capsule:
    textColor: "{colors.ink}"
    typography: "{typography.label}"
    rounded: "{rounded.capsule}"
    padding: "0 13px"
    height: "30px"
  outline-capsule-active:
    backgroundColor: "{colors.pond}"
    textColor: "{colors.capsule-ink}"
    rounded: "{rounded.capsule}"
    padding: "0 13px"
    height: "30px"
  row-selected:
    backgroundColor: "{colors.sun}"
    textColor: "{colors.capsule-ink}"
    typography: "{typography.row-title}"
    rounded: "{rounded.capsule}"
    padding: "7px 16px 7px 6px"
  search-field:
    textColor: "{colors.ink}"
    typography: "{typography.search}"
    height: "54px"
  keycap:
    textColor: "{colors.ink}"
    rounded: "{rounded.capsule}"
    padding: "0 7px"
    height: "20px"
  setup-field:
    textColor: "{colors.ink}"
    typography: "{typography.mono}"
    rounded: "{rounded.capsule}"
    padding: "0 18px"
    height: "44px"
---

# Design System: Spotlightify

## Overview

**Creative North Star: "The Coastline"**

The panel is a printed guide map: two regions of flat colour divided by one smooth coast of headlands and bays. The land, on the left, is the song that's playing, dyed from its album art. The water, on the right, is cream paper where you search. The coast is alive: while you listen the land swells across the card, and the moment you type the coast pulls back and the water floods in. That redraw is the system's signature and its only large motion.

Everything is flat colour in a single grotesk. There is no glass, no gradient fill, no grain, no blur and no texture; depth comes from regions of colour meeting at a curve, not from surfaces stacked on surfaces. Controls are fat colour capsules carrying a round ink chip, read like the coloured markers in a map legend. Album art stays photographic and untinted, cropped into an uneven soft lobe the way a guide map frames a photo.

The panel is dense where it works (the water's result columns) and generous where it rests (the swollen land with a 76px title and a lyric column). Dark mode keeps the same map at night: the land holds its hue and drops to deep brightness, the water goes to near-black ink-water, and ink turns cream.

**Key Characteristics:**
- One card, two regions, one coastline that morphs between listening and working.
- Land colour is data: picked from the playing album's art, normalised so ink reads on it.
- Flat, unmodulated colour; one ambient card shadow is the only depth.
- Capsules everywhere: controls, selection, keycaps, fields.
- Hierarchy by size and weight in SF Pro, with tight negative tracking at display sizes.

## Colors

A cream-paper map with a dyed land, ink linework, and four bright legend colours.

### Primary
- **Album Land** (default Meadow Green, land-green): the land region. At runtime `ArtworkTint` replaces it with the most common vivid hue in the album art, saturation clamped to 0.42-0.74 and brightness to at least 0.80, then lifted (trading saturation for brightness in 0.04 steps) until relative luminance reaches 0.36 so ink clears 4.5:1. Neutral art (under ~6% coloured pixels) falls back to Meadow Green. Changes cross-fade over 0.6s.
- **Night Land** (night-land-default for the default green): dark mode derives it from the day land: same hue, saturation clamped 0.35-0.6, brightness fixed at 0.36. Cream ink sits on it.

### Secondary (the legend colours)
- **Sun Yellow** (sun): the primary action capsule (Play, Save Client ID, Play album), the selected result row, and the text selection in every field. Constant across themes.
- **Coral** (coral): the Like capsule, the liked-heart badge on the water, and error capsules and error chips.
- **Lilac** (lilac): the Lyrics capsule only.
- **Pond Blue** (pond): the active mode tab (Search, Recent, Queue) and the numbered setup step markers.

### Neutral
- **Cream Water / Ink-Water** (water / water-dark): the ground of the right side and of the card.
- **Map Ink / Cream Ink** (ink / ink-dark): primary text, the search underline, outline strokes, the selected theme dot, the text caret.
- **Secondary Ink** (ink-secondary / -dark): key legend descriptions.
- **Muted Ink** (ink-muted / -dark): subtitles, counts, empty-state copy, key-hint labels.
- **Faint Ink** (ink-faint / -dark): artwork placeholder glyphs on the water.
- **Capsule Ink** (capsule-ink, fixed, not themed): every label and chip that sits on a legend colour or on the yellow selection, in both themes.
- **Chip Glyph** (chip-glyph, fixed cream): the glyph inside an ink chip.

Ink tints on the water are opacity, not new colours: hover fills 6-7%, chip grounds 8%, hover chip 16%, skeleton bars 6/8/10%, outline strokes 50-55%, seek track 18%, artwork placeholder 7%. Secondary land text is land ink at 78%; faded lyrics 62-74%.

### Named Rules
**The Capsule Ink Rule.** Anything on sun, coral, pond, lilac, or the yellow selection uses fixed capsule ink (#2C2E2A), never the themed ink. In dark mode the legend colours stay bright and their text stays dark.

**The Dyed Land Rule.** The land is the only surface that changes colour, and only from the album art through `ArtworkTint`. Never hand-pick a land colour per screen; never tint the album art itself.

**The Four Markers Rule.** Sun, coral, lilac and pond are control and state colours, not decoration. Each has a fixed job (play/select, like/error, lyrics, active mode/steps); a new control borrows the job's colour or uses an ink outline.

## Typography

**Display Font:** SF Pro (system), with -apple-system fallback
**Body Font:** SF Pro (system)
**Label/Mono Font:** SF Mono (system monospaced) for the Client ID field and the redirect URI only

**Character:** One grotesk doing all the work. Weight runs heavy at the top (heavy 76px title, bold lyric) and settles to semibold and medium below; tracking tightens as size grows, from -3px at 76px to none at 15px.

### Hierarchy
- **Display** (heavy 800, 76px, -3px tracking, single line, scales down to 40%): the playing title on the swollen land, and the land's "Nothing playing" and gated-state titles. Always one line so the size never falls back to wrapped default leading.
- **Search** (semibold 600, 28px, -0.6px): the search field text on the water.
- **Lyric active** (bold 700, 26px, -0.6px): the sung line in the synced column. Neighbours use Lyric neighbour (semibold, 18px, -0.2px) at 62% (past) and 74% (upcoming); unsynced lyrics 16px at 85%.
- **Headline** (bold 700, 24px, -0.8px): the compact land title while working (28px for compact gated titles), and the setup and sign-in headings on the water (24px, -0.5px).
- **Title** (bold 700, 20px, -0.4px): "Start typing to search" above the key legend; empty-state titles at 19px. The compact current lyric is 17px bold, -0.3px; detail page titles are 17px bold.
- **Row title** (semibold 600, 15px): song names in result rows, the land's artist line (at 78%), the wordmark (bold, -0.3px). Browse rows 14px, album track rows 13px.
- **Body** (medium 500, 14px): empty-state and setup explanations in muted ink. Lyric status notes are 14px semibold at 70% on the land.
- **Control** (semibold 600, 13px): capsule labels and inline messages.
- **Label** (bold 700, 12px, +0.8px, uppercase): column headers (Songs, Artists, Albums with a muted count), the detail page type, and the Client ID field label. Outline capsule labels are 12px semibold, sentence case.
- **Caption** (semibold 600, 11-12px, tabular digits): durations, row indexes (two-digit, zero-padded), seek times, key-hint labels. Keycaps are 11px bold.

### Named Rules
**The Size Not Colour Rule.** Hierarchy comes from size and weight in one family. No second display face, no coloured headings; emphasis on the land is opacity of land ink.

**The Label Earns Its Caps Rule.** Uppercase tracked labels name a list column or a form field and sit directly above that list or field. They never sit above a headline as an eyebrow.

## Layout

One fixed card, 1080 x 680, inside a transparent window inset 32px on every side to hold the card's shadow. The card is split by the coastline, not by columns or panes.

**The coast.** `CoastlineShape` is a Catmull-Rom curve through five points, given as (fraction of height, offset in units of swell): (-0.02, 0.45), (0.17, 1.0), (0.45, -0.35), (0.73, 0.8), (1.02, 0.05). Its base x is `cardWidth x split`. The two positions:
- **Listening:** split 0.56, swell 56. Land content gets ~501px; the water starts ~665px from the left edge with ~345px of content width.
- **Working:** split 0.30, swell 40. Land content gets ~238px; the water starts ~377px from the left with ~633px of content width.

Content clearance is computed from the curve's extremes: land content stops at the deepest bay (`split x width - 0.45 x swell`) minus 34px land padding and 22px shore clearance; water content starts at the furthest headland (`split x width + 1.08 x swell`) plus 22px, with 30px trailing padding. Land content is also masked by the coast, so nothing shows past the shore mid-morph.

**Land column** (top 24px, leading 34px): header row 30px tall (logo mark 22px, wordmark, drag region, theme switch), then the lobe artwork (132px listening, 92px working), title, meta line, lyrics filling the remaining height, then the seek bar and capsule row 26px (24px compact) from the bottom.

**Water column** (top 24px, bottom 20px): mode tabs and Open Spotify on a 30px row, 20px down to the 54px search field, an optional inline message 16px below it, then 28px down to the content, and the key-hint footer 16px under that. Listening shows the key legend (rows 9px apart, keycap column 52px wide). Working shows songs beside a 272px browse column with a 36px gutter.

**Rhythm.** Lists breathe: 4px between rows, rows padded 7px vertical, 6px leading and 16px trailing, list headers inset 12px. Gaps grow with the boundary they mark: 4px between rows, 20px from controls to search, 28px from search to results, 36px between columns. Controls sit 8px apart; capsule chips inset 4px from the capsule edge.

### Named Rules
**The Shoreline Clearance Rule.** Content never touches the coast: every region measures its width from the curve's innermost or outermost point plus 22px, and land content is masked to the land shape.

## Elevation & Depth

The system is flat. Depth is two flat regions meeting at a curve, plus opacity of ink for hover and grounding. The card itself casts one soft ambient shadow onto the desktop; the window's system shadow is off so this is the only shadow.

### Shadow Vocabulary
- **Card lift** (black at 22%, 22px blur, 10px down): the card on the desktop. Nothing inside the card casts a shadow.

### Named Rules
**The Flat Map Rule.** No surface inside the card is raised. No inner shadows, no glass, no blur, no gradient fills. State is shown by fill colour, ink opacity, a 1.5px hover ring, or a 0.95 press scale.

## Shapes

Three forms, used consistently:
- **The coast**: a smooth organic curve of two headlands and two bays, full card height.
- **The capsule**: every control, selection, keycap, field and inline message is a fully rounded capsule; every chip, artwork thumb in a song row, and step marker is a circle.
- **The lobe**: album art for albums is cropped to `LobeShape`, a superellipse (exponent n = 3.4) sampled at 12 points with uneven radius factors (0.95-1.0) and closed with Catmull-Rom curves, so it reads as a soft, slightly hand-cut squircle. Artists are cropped to circles.

The card corner is 30px continuous. Rounded rectangles appear nowhere else in the shipped UI; every artwork call site crops to a lobe or a circle.

**The Capsule Or Coast Rule.** If it is a control, it is a capsule or a circle; if it is a region, it is bounded by the coast. No square buttons, no rectangular cards.

## Components

### Buttons

**Legend capsule (`MapCapsule`)** — the primary control; bright, fat and tactile.
- **Shape:** capsule, 34px tall; chip-only capsules at least 54px wide so the chip's edge is visible.
- **Anatomy:** a 13px semibold label in capsule ink and a 26px ink chip with an 11px bold cream SF Symbol. Text side padding 14px, chip side 4px, gap 8px.
- **Live state:** the chip rides the trailing edge at rest and slides to the leading edge when live (playing, liked, lyrics on) via a matched-geometry quick spring. In the compact land the labels drop and only the chip travels.
- **Fills:** sun (Play/Pause, Save Client ID, Play album/artist, Connect), coral (Like), lilac (Lyrics).
- **Hover / Press / Disabled:** 1.5px capsule-ink ring at 35%; press scales to 0.95 on a 0.2s spring; disabled at 50% opacity.

**Ink chip (`MapChipButton`)** — secondary transport (previous, next): a 34px circle of land ink at 8% (16% on hover), glyph at 36% of size, bold.

**Outline capsule (`OutlineCapsuleStyle`)** — the water's secondary control.
- **Rest:** 30px tall, 13px horizontal padding, 12px semibold ink, 1.2px ink stroke at 55%.
- **Hover:** ink fill at 7%. **Press:** 0.96 scale.
- **Active:** pond fill, capsule-ink text, no stroke (the selected mode).

### Chips
- **Theme switch:** a 1.2px ink-at-55% outline capsule, 3px padding, holding three 24px circles; the selected one fills with ink and its glyph turns water-coloured.
- **Inline message:** a capsule (6px vertical, 6px leading, 16px trailing) in coral for errors or land green for confirmations, with a 22px capsule-ink chip and 13px semibold capsule-ink text; loading swaps the chip for a small spinner.

### Inputs / Fields
- **Search field:** no box. A 20px bold magnifier, 28px semibold text, and a 2px ink capsule underline across the full water width, 54px tall. A 22px ink clear chip appears with a query.
- **Field editor:** selection is a sun-yellow highlight with capsule-ink text and the caret is ink (cream in dark), set on AppKit's field editor so no accent blue appears.
- **Setup field:** a 44px capsule with a 1.5px solid ink stroke, 18px horizontal padding, 17px semibold monospaced text.
- **Disabled:** the whole field at 50% opacity.

### Navigation
- **Mode switcher:** three capsules 6px apart; the active one fills pond, the others are plain ink text with no outline until hovered (ink 7% fill). Tab cycles.
- **Detail navigation:** a 28px outline circle back button, an uppercase page-type label, and a sun Play capsule at the trailing edge. Panes slide in from the trailing edge and out to the leading edge, cross-fading.
- **Key hints:** the footer row of keycaps with 11px muted labels, 22px apart, esc pinned trailing.

### Result rows
- **Song row:** a capsule row; 22px zero-padded index, 38px circular art, 15px title over a 12px muted subtitle, then playing (waveform) and liked (coral heart) badges and a tabular duration.
- **Browse row:** 38px lobe (album) or circle (artist), 14px title, and a 22px arrow chip at ink 8% that shows only on the hovered or selected row.
- **Selection:** the selected row is a sun capsule with capsule-ink text (secondary text at 78%); badges and the arrow chip turn capsule ink. Hover is ink at 6%.
- **Loading:** skeleton rows of ink-tinted capsules and circles in the same geometry. **Empty / error:** 19px bold title and 14px muted subtitle; errors add a 22px coral chip.

### Keycap
A key drawn as a small filled capsule: 11px bold ink, 7px horizontal padding, at least 24 x 20, ink at 8% fill, no stroke.

### Seek bar
Ink on land: a 4px land-ink track at 18% with a solid land-ink fill, thickening to 6px with a 14px knob on hover or drag; 11px tabular times at 78% either side. Click or drag to seek.

### Lyrics
On the swollen land, a synced column keeps the sung line about 30% down, masked to fade at top and bottom; lines are clickable to seek. On the compact land, only the sung line and the two after it, cross-fading upward 6px as they change.

### Signature: the coastline morph
Listening and working are two coast positions, and switching between them springs the whole coast (response 0.42s, damping 0.74, a slight overshoot) while the land content and water content re-flow to their new widths. Reduce Motion snaps it.

## Do's and Don'ts

### Do:
- **Do** move between listening and working by animating the coast (split 0.56 / swell 56 to split 0.30 / swell 40) on the coast spring; snap it under Reduce Motion.
- **Do** dye the land from the album art through `ArtworkTint`, keep it flat, and derive Night Land at brightness 0.36 for dark mode.
- **Do** put fixed capsule ink (#2C2E2A) on every legend colour and on the yellow selection in both themes.
- **Do** make every new control a capsule or circle: a legend capsule with a 26px ink chip for primary actions, an ink outline capsule for secondary ones.
- **Do** show selection as a sun-yellow capsule row, and text selection as sun yellow.
- **Do** crop album art to the lobe (artists to a circle) and leave it photographic and untinted.
- **Do** keep content 22px clear of the coast and mask land content to the land shape.

### Don't:
- **Don't** add glass, blur, grain, gradient fills, or inner shadows; the only shadow is the card's 22% ambient lift.
- **Don't** split the card into rectangular panes, cards or a now-playing footer; the coast is the only divider.
- **Don't** use the legend colours decoratively or swap their jobs (sun play/select, coral like/error, lilac lyrics, pond active mode).
- **Don't** use AppKit accent blue for selection, focus or the caret.
- **Don't** wrap the display title; it stays on one line and scales down.
- **Don't** place uppercase tracked labels above headlines as eyebrows.
- **Don't** echo Spotify's own green-and-black identity; the land's hue comes from the album art, and its default is a meadow green on cream paper.

## Open Directions

Left open by the finish review, not shipped and not rules: more than one landmass on the map, a photograph breaking the coastline, bolder lobe crops for artwork, and hand-drawn line work for the coast and outlines.
