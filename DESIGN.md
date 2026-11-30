---
name: E-Duud
description: Монгол penny-auction апп — live дуудлага худалдааг "одоо тоглож буй" дуу шиг харуулна.
colors:
  canvas: "#0B0F0E"
  surface: "#141A18"
  surface-high: "#1D2522"
  fill: "#3D7E908A"
  hairline: "#1FDCEBE4"
  hairline-strong: "#38DCEBE4"
  ink: "#EEF3F0"
  ink-soft: "#CCEEF3F0"
  muted: "#99EEF3F0"
  accent: "#3DDC97"
  cta-ink: "#04140D"
  danger: "#FF6B6B"
  warn: "#FFB547"
  gold: "#E9C46A"
  gold-light: "#F4DC9C"
  light-canvas: "#F4F6F5"
  light-surface: "#FFFFFF"
  light-surface-high: "#E9EEEC"
  light-fill: "#1F5E6E68"
  light-hairline: "#1F1E2A26"
  light-hairline-strong: "#381E2A26"
  light-ink: "#0E1512"
  light-ink-soft: "#C70E1512"
  light-muted: "#990E1512"
  light-accent: "#087A51"
  light-cta-ink: "#FFFFFF"
  light-danger: "#C42834"
  light-warn: "#94590A"
  light-gold: "#80600A"
  light-gold-light: "#B8902A"
typography:
  display:
    fontFamily: "Manrope, sans-serif"
    fontSize: "40px"
    fontWeight: 800
    letterSpacing: "-0.3px"
    fontFeature: "tnum"
  price-hero:
    fontFamily: "Manrope, sans-serif"
    fontSize: "44px"
    fontWeight: 800
    lineHeight: 1.1
    letterSpacing: "-0.5px"
    fontFeature: "tnum"
  headline:
    fontFamily: "Manrope, sans-serif"
    fontSize: "23px"
    fontWeight: 800
    letterSpacing: "-0.3px"
  title:
    fontFamily: "Manrope, sans-serif"
    fontSize: "22px"
    fontWeight: 800
  body:
    fontFamily: "Manrope, sans-serif"
    fontSize: "14px"
    fontWeight: 500
    lineHeight: 1.5
  label:
    fontFamily: "Manrope, sans-serif"
    fontSize: "13px"
    fontWeight: 700
  nav-label:
    fontFamily: "Manrope, sans-serif"
    fontSize: "11.5px"
    fontWeight: 600
rounded:
  chip: "14px"
  control: "18px"
  tile: "20px"
  card: "24px"
  art: "28px"
  nav: "30px"
  sheet: "32px"
  pill: "999px"
spacing:
  xxs: "4px"
  xs: "8px"
  sm: "12px"
  md: "16px"
  gutter: "20px"
  lg: "24px"
  section: "40px"
components:
  button-bid:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.cta-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    height: "56px"
    width: "100%"
  button-primary:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.cta-ink}"
    rounded: "{rounded.control}"
    padding: "16px 24px"
  button-primary-busy:
    backgroundColor: "{colors.surface-high}"
    textColor: "{colors.muted}"
  input:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.control}"
    padding: "16px"
  chip-token:
    backgroundColor: "{colors.surface-high}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    padding: "8px 14px"
  chip-status:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.pill}"
    padding: "5px 10px"
  card-request:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.tile}"
    padding: "16px"
  nav-floating:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.nav}"
    height: "64px"
  nav-item-active:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.ink}"
    rounded: "{rounded.card}"
  auction-tile:
    rounded: "{rounded.tile}"
    width: "148px"
  now-artwork:
    rounded: "{rounded.art}"
---

# Design System: E-Duud

## Overview

**Creative North Star: "Now Playing"**

A live auction is the track that is playing right now. The item photo is the album cover, the countdown is the scrub bar, and the bid is the play button. One live item owns the screen: a large square artwork, its name and leader, a big tabular price, a progress timer, and one jade accent bid control. Everything else (upcoming, ended) sits below as horizontal album shelves that snap a whole card at a time.

The world is a deep jade night tinted by the artwork itself. The ambient backdrop pulls three colours from the active item's image and spreads them as slow-drifting, heavily dimmed blobs over the canvas base, cross-fading in 900ms when the item changes. Text is jade-tinted ink, never neutral grey. Jade accent is the single action voice. Depth comes from soft drop shadows under artwork and from one glass surface, the floating nav.

Density is low on the hero and medium on shelves and forms. The auction data (price, leader, bid count, remaining time) is the content; the music-player grammar is the frame, not a copy of any player's icons or layout.

**Key Characteristics:**
- Image-derived ambient colour field over a canvas base, with a bottom-darkening scrim for contrast.
- One jade accent action per screen; jade accent also marks progress and the active tab.
- Manrope throughout; money and counts are weight 800 with tabular figures.
- Large rounded square artwork (20-28px corners) with deep soft shadows.
- 1px hairlines (ink-tinted, about 12%) for borders and dividers.
- Floating Liquid Glass capsule nav (blur 24 + saturation 1.7) as the primary frosted chrome.

## Colors

A "jade" palette: deep jade-tinted neutrals, one jade accent, and a small set of semantic hues that each mean one thing. Gold is held back for winners. The app follows the system light/dark setting, so every role has a dark and a light value (YAML: plain names are dark, `light-` prefixed are light).

| Role | Token | Dark | Light |
|---|---|---|---|
| Canvas | canvas | #0B0F0E | #F4F6F5 |
| Surface (cards, sheets) | surface | #141A18 | #FFFFFF |
| Surface high (raised, chips, busy) | surface-high | #1D2522 | #E9EEEC |
| Fill (inputs, skeletons) | fill | #7E908A at 24% | #5E6E68 at 12% |
| Hairline / strong hairline | hairline, hairline-strong | #DCEBE4 at 12% / 22% | #1E2A26 at 12% / 22% |
| Ink (primary text) | ink | #EEF3F0 | #0E1512 |
| Ink soft (secondary) | ink-soft | ink at 80% | ink at 78% |
| Muted (hints, inactive) | muted | ink at 60% | ink at 60% |
| Accent | accent | #3DDC97 | #087A51 |
| CTA ink (on accent fills) | cta-ink | #04140D | #FFFFFF |
| Danger | danger | #FF6B6B | #C42834 |
| Warn | warn | #FFB547 | #94590A |
| Gold / gold light | gold, gold-light | #E9C46A / #F4DC9C | #80600A / #B8902A |

### Accent
- **Jade Accent** (accent): the single action voice. The bid button, primary CTA, timer progress fill, active nav item, focused input border and cursor/selection, text selection handles, progress indicators, web focus ring, shelf links ("Бүгд"). It also tints splash and highlight at under 10%.
- **CTA Ink** (cta-ink): text and icons drawn on an accent fill. Dark mode uses a deep green-black (#04140D) because white on #3DDC97 is only about 2:1; light mode uses white on the deep jade. Never use plain white on the dark-mode accent.

### Neutral
- **Canvas** (canvas): scaffold and page background. Not pure black in dark, not pure white in light.
- **Surface** (surface): cards, request cards, sheets. **Surface High** (surface-high): token chip, snackbars, busy button, empty-state discs, glass nav fill.
- **Fill** (fill): input and skeleton backgrounds.
- **Ink / Ink Soft / Muted**: three text tiers (primary, secondary, hints and inactive nav). Alpha tiers over one ink colour keep them tinted with whatever sits beneath.
- **Hairline** and **Strong Hairline**: every border and divider; the strong one rims glass and snackbars.

### Semantic
- **Danger**: errors, destructive actions, last-second urgency and the live-state badge dot. **Warn**: cautions and waiting states. Success reuses the accent. Semantic hues are used at about 12-14% as backgrounds with the full hue as text.
- **Gold** (gold, gold-light): the final winning price and winner states. Only wins.

### Named Rules
**The One Voice Rule.** The jade accent is the only action colour. If something is jade, it is the bid, the primary CTA, progress, or the current location.

**The Tinted Not Grey Rule.** Neutrals carry a slight jade tint (canvas, surfaces, hairlines and ink all lean green-grey). No pure black, no pure white text, no iOS system greys.

**The Gold Means Won Rule.** Gold appears only where someone has won. No casino shimmer, no gold on buttons or decoration.

## Typography

**Display Font:** Manrope (Google Fonts, Cyrillic)
**Body Font:** Manrope

**Character:** One geometric-humanist family carries everything; hierarchy comes from weight (500-800) and size, not from a second face. Tabular figures keep prices and timers from jittering while they update live.

### Hierarchy
- **Display** (800, 40px, -0.3px tracking, tabular): large numeric moments.
- **Price Hero** (800, 44px, 1.1, -0.5px, tabular): the live price; it rolls upward on each new bid. Smaller prices use the same style at 15-28px.
- **Headline** (800, 23px): screen titles ("Одоо явагдаж буй") and shelf headers ("Удахгүй эхлэх", "Дууссан").
- **Title** (800, 22px): the live item's name; 16px/800 for request card titles.
- **Body** (500, 14px, 1.5): leader line, meta, helper text; tile meta is 12.5px.
- **Label** (700, 13px): field labels and small section labels. Sentence case, no tracking.
- **Nav Label** (600 inactive / 800 active, 11.5px).

### Named Rules
**The Tabular Money Rule.** Every price, countdown and count uses tabular figures at weight 700-800.

**The Plain Label Rule.** Section and field labels are sentence-case 13px/700 with no letter-spacing. No eyebrows.

## Layout

Mobile first with 20px horizontal gutters. The hero artwork is a square about 78% of the viewport width (capped at 360px). A PageView swipes between multiple live items with dot indicators below (active dot is a jade accent bar). The info block stacks name, then 4px, leader, 12px, price, 16px, timer bar, 24px, bid button. Shelves are horizontal lists of 148px tiles (184px wide) with 14px gaps and snap-by-card physics, separated by 40px.

At 900px and above (`Breakpoints.wide`), the floating bottom nav becomes a glass top capsule (max 1200px) with wordmark, the same three destinations and the token chip. The hero becomes two columns: artwork on the left with arrow buttons and dots, info and bid on the right. Forms sit in a 720px PageFrame. Grids switch to two columns at 700px and three at 1080px.

Content keeps bottom padding equal to the nav height plus gaps (`NavMetrics.bottomInset`) so the floating nav never covers it. Snackbars float 104px above the bottom for the same reason.

## Elevation & Depth

Depth has three sources: the ambient colour field behind everything, soft long drop shadows under artwork and cards, and one frosted Liquid Glass layer for floating chrome. Shadows are always blurred and offset downward. They are never hard-edged or offset sideways.

### Shadow Vocabulary
- **Artwork drop** (black 50%, blur 40, y 22): under the live hero artwork.
- **Card drop** (black 40%, blur 24): GlowCard surfaces.
- **Glass float** (black 35% dark / 12% light, blur 30, y 12): under the nav capsule.
- **Accent halo** (jade accent 38%, blur 26, y 10): under the bid button only; on primary CTA 30% at rest, 55% when pressed.
- **Urgency glow** (jade accent, blur 6-14, pulsing): on the timer fill in the final seconds.

### Named Rules
**The Liquid Glass Rule.** Glass belongs only to floating chrome: the nav capsule, the collapsed nav bubble, AppIconButton circles (same material, rim and highlight via `shared/liquid_glass.dart`), and chips laid over artwork. Content surfaces are jade-tinted, never frosted. The material is iOS 26 style:
- **Backdrop:** blur sigma ~24 composed with a saturation boost of 1.7, so scrolled content shows through blurred and vivid. Where `ImageFilter.compose` is unavailable (some web renderers) it falls back to blur only.
- **Translucency:** fill is surface at 42% in dark, white at 55% in light. Much more transparent than a card, never opaque.
- **Specular rim:** a 0.75px vertical-gradient stroke, brightest on the top edge (white 22% dark / 90% light) fading to 6% at the bottom.
- **Inner highlight:** white 8% fading to 0% over the top 40%.
- **Shadow:** soft, offset down (black 35% dark / 12% light, blur 30, y 12).
- **Active pill:** a lighter glass pill (ink 10% dark / black 6% light fill, its own rim). It is glass, never jade-tinted; the icon and label carry the accent.
- **Lifted-pill press:** press and hold (150ms) anywhere on the bar and the pill lifts: scale 1.12 on a spring (stiffness 320, damping 26), fill up to ~19% (12% light), stronger rim, white 10% blur-18 glow, icon scale 1.1, whole capsule fill +8% white. Dragging moves the pill with the finger, clamped to the bar and snapping between tabs with a selection haptic on each change. Release selects the tab under the pill and springs it back to rest. A quick tap still switches immediately. With reduced motion there is no scale, glow or spring: moves are instant and tap and drag still work.

**The Accent Halo Rule.** A coloured glow is reserved for the jade accent action and urgent progress. Ordinary surfaces get neutral black shadows.

## Shapes

Generous, soft rounding that scales with importance. Chips and snackbars use 14px, controls and inputs 18px, shelf tiles and request cards 20px, cards 24px, the hero artwork 28px, the nav capsule 30px, sheets 32px at the top. Status pills, the token chip, the bid button (56px high, 28px radius) and the top-nav items are full pills. All artwork is square (1:1). Borders are 1px hairlines. Focused inputs thicken to a 1.6px jade accent border.

## Components

### Buttons
- **Bid button:** the single isolated primary action. Full width, 56px pill, flat jade accent fill, gavel icon (20px) and "Санал өгөх" in 16px/800 cta-ink, accent halo. Press scales to 0.96 with medium haptic. Busy state turns surface-high with a jade accent spinner and no halo. Nothing tappable sits close to it.
- **Primary button:** same gradient and ink, 18px radius, 15.5px/800 label, optional icon that swings like a hammer strike on press.
- **Secondary:** transparent with a hairline border, 18px radius, ink label ("Ноорог хадгалах").
- **Press feedback:** every tappable element shrinks slightly (AnimatedPressable, 0.96-0.97) with a light haptic.

### Chips
- **Token chip:** surface-high at 70%, pill, jade accent diamond icon, 14px/800 tabular count. It sits top-right on Home and at the right of the wide top nav.
- **Status pill:** status hue at 14% fill, 12px/800 text in the full hue, pill shape.
- **Choice chips** (request category): surface tiles at control radius.
- **Glass chip:** white 7% fill, white 12% border, blurred, used over artwork (Liquid Glass Rule).

### Cards / Containers
- **Corner Style:** 20px for request cards and tiles, 24px for GlowCard.
- **Background:** surface at 78%.
- **Shadow Strategy:** card drop (see Elevation).
- **Border:** 1px hairline.
- **Internal Padding:** 16px.

### Inputs / Fields
- **Style:** surface at 70% fill, 1px hairline border, 18px radius, 16px padding, muted hints. The label sits above in 13px/700.
- **Focus:** the border becomes 1.6px jade accent, with a jade accent cursor and selection.
- **Error:** 1.4px danger border (1.8px when focused). The message is drawn by the field with an icon and text, never by colour alone.

### Navigation
- **Bottom (narrow):** a floating Liquid Glass capsule, max 480px, 64px high, 32px radius, 8px above the safe area, three labelled tabs (Нүүр, Хүсэлт, Профайл). The active tab sits in a lighter glass pill (ink 10% fill with its own specular rim, 26px radius) that slides on a spring (stiffness 320, damping 26); the active icon and label are jade accent and inactive ones are ink at 85%. Press and hold lifts the pill and lets it be dragged between tabs (see The Liquid Glass Rule). On scroll the bar collapses into a small glass bubble with the active icon at bottom-left, same material.
- **Top (≥900px):** the same Liquid Glass capsule (horizontal tabs, same pill and press interaction) beside the wordmark, with the token chip on the right.
- **Tab change:** content slides 22px in the direction of travel and fades from 25% (320ms, easeOutQuint). Branch state is preserved.

### Now Playing hero (signature)
Square artwork (28px radius, artwork drop) that does a "beat" on each new bid (1.0 to 1.03 to 1.0, 420ms). Below it: name, "Тэргүүлж буй:" leader, rolling hero price, then the timer bar. The timer bar is a 5px track in ink 14% with a jade accent fill whose length equals the exact remaining fraction of the time window, plus a 14px ink thumb. In the final 10 seconds the fill and thumb pulse with a glow, and the remaining time turns jade accent. Below the bar, remaining time sits on the left and bid count on the right, both 14px tabular.

### Album shelf tile
A square 20px-radius artwork, then 8px, a 14px title (one line, ellipsis), then meta: a jade accent clock plus start time for upcoming, or winner name plus a gold 15px price for ended. When there is no image, the placeholder is a gradient derived from the auction id's seed colours.

### Ambient backdrop (signature)
A canvas base painted with three radial blobs (alpha 0.62 / 0.42 / 0.40, mixed 80% toward the image colour). The blobs drift on a 40s loop and are covered by a top-to-bottom canvas scrim (10% to 72%). Colours come from the active image via ColorScheme.fromImageProvider, or from a deterministic seed when there is no image. Under reduced motion the drift stops and colour changes happen instantly.

## Content Rules

**The Fewer Words Rule (Цөөн үг).** A card or section gets a short title (2-5 words) plus at most ONE short supporting line (about 8 words or fewer), or none. No paragraphs, no step sequences written as sentences with arrows, no repeated disclaimers. Helper text under a field exists only for errors or a truly necessary hint. Help and legal pages are Read surfaces and may keep moderate paragraphs, trimmed of redundancy.

**The Icon Actions Rule (Icon үйлдэл).** Save and confirm actions that are not the screen's single main CTA are a check icon (`LucideIcons.check`) inside the glass `AppIconButton`, tooltip "Хадгалах", jade accent; muted and inactive when disabled or invalid, a small spinner inside the circle while saving. Sheet headers read "< | Title | check". Back/cancel is a chevron-left, edit is a pencil, delete is a trash can. Text buttons are kept only for the screen's one primary CTA (e.g. "Санал өгөх", "Хүсэлт илгээх", "Төлөх", "Эрх авах", "Зөвшөөрөх") and for the confirm buttons of destructive dialogs.

**The Balance Rule (Тэнцвэр).** Never put a narrow fixed-width button against one side of a card. A primary CTA inside a card is full-width; in a row layout it is a balanced trailing control (e.g. a glass icon button) vertically centred.

## Do's and Don'ts

### Do:
- **Do** let the active item's artwork tint the whole screen through AmbientBackdrop, and cross-fade it over 900ms when the item changes.
- **Do** keep exactly one jade accent action per screen and give it room.
- **Do** set every price, countdown and count in Manrope 800 with tabular figures.
- **Do** make the timer bar's length equal the true remaining fraction of the time window.
- **Do** use 1px hairlines (strong variant on glass) for borders and dividers.
- **Do** honour reduced motion: springs, beats, drift and slides collapse to instant changes.
- **Do** pad content by the nav inset so the floating nav never covers it.

### Don't:
- **Don't** use neutral greys for text; stay in ink, ink-soft and muted (all jade-tinted).
- **Don't** put white or ink text on a jade accent fill; use cta-ink.
- **Don't** use gold for anything except a win.
- **Don't** frost content cards; blur is for floating chrome and chips over artwork.
- **Don't** add eyebrow or kicker labels (small tracked uppercase lines above headings).
- **Don't** use hard-edged or sideways-offset shadows.
- **Don't** copy a music player's icons or layout; the auction data is the content.
