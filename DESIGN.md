---
name: Tablet M3
description: Touch-first Material 3 shell for native Wayland apps.
colors:
  primary: "#b9c6ff"
  on-primary: "#1d2e62"
  primary-container: "#364679"
  on-primary-container: "#dce1ff"
  surface: "#121318"
  surface-container: "#1e2029"
  surface-container-high: "#292b37"
  on-surface: "#e4e2eb"
  on-surface-variant: "#c6c5d4"
  outline-variant: "#454656"
  scrim: "#000000"
  error: "#ffb4ab"
typography:
  display:
    fontSize: "92px"
  headline:
    fontSize: "26px"
    fontWeight: 500
  title:
    fontSize: "17px"
    fontWeight: 500
  body:
    fontSize: "16px"
  label:
    fontSize: "14px"
    fontWeight: 600
  caption:
    fontSize: "12px"
  count-label:
    fontSize: "12px"
    fontWeight: 500
rounded:
  r2: "2px"
  r4: "4px"
  r13: "13px"
  r16: "16px"
  r20: "20px"
  r22: "22px"
  r24: "24px"
  r28: "28px"
  r30: "30px"
  r32: "32px"
spacing:
  gap: "8px"
  inset-12: "12px"
  inset-16: "16px"
  inset-24: "24px"
components:
  button-filled:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    typography: "{typography.label}"
    rounded: "{rounded.r24}"
    padding: "8px 16px"
    height: "48px"
  button-tonal:
    backgroundColor: "{colors.surface-container-high}"
    textColor: "{colors.on-surface}"
    typography: "{typography.label}"
    rounded: "{rounded.r24}"
    padding: "8px 16px"
    height: "48px"
  button-selected:
    backgroundColor: "{colors.primary-container}"
    textColor: "{colors.on-primary-container}"
    typography: "{typography.label}"
    rounded: "{rounded.r24}"
    padding: "8px 16px"
    height: "48px"
  switch-off:
    backgroundColor: "{colors.surface-container-high}"
    textColor: "{colors.on-surface-variant}"
    rounded: "{rounded.r16}"
    width: "52px"
    height: "32px"
  switch-on:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.r16}"
    width: "52px"
    height: "32px"
  text-field:
    backgroundColor: "{colors.surface-container-high}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
    rounded: "{rounded.r20}"
    padding: "8px 18px"
    height: "52px"
    width: "200px"
  count-badge:
    backgroundColor: "{colors.surface-container-high}"
    textColor: "{colors.on-surface-variant}"
    typography: "{typography.count-label}"
    rounded: "{rounded.r13}"
    padding: "0px 9px"
    height: "26px"
  setting-tile:
    backgroundColor: "{colors.surface-container}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.r32}"
    height: "66px"
  setting-tile-selected:
    backgroundColor: "{colors.primary-container}"
    textColor: "{colors.on-primary-container}"
    rounded: "{rounded.r22}"
    height: "66px"
  notification-card:
    backgroundColor: "{colors.surface-container}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.r24}"
    padding: "{spacing.inset-12}"
  gesture-indicator:
    backgroundColor: "{colors.on-surface}"
    rounded: "{rounded.r2}"
    width: "114px"
    height: "4px"
  recent-app-card:
    backgroundColor: "{colors.surface-container}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.r28}"
---

# Design System: Tablet M3

## Overview

**Creative North Star: "Touch-First Workbench"**

Tablet M3 uses familiar Android-style interaction to operate a Linux desktop. The design is practical and familiar: Material 3 shows up in control states, rounded shell surfaces, and gesture motion, not ornament.

The shell leaves the active app square and edge-to-edge within the reserved system bands. When the user calls up a panel, dark tonal surfaces and a scrim put the controls in front without pretending the app has gone away.

**Key Characteristics:**

- Thin system chrome around edge-to-edge apps.
- Dark tonal layers with a wallpaper-derived accent and a Soft Periwinkle fallback.
- Soft shapes, decisive feedback: state changes use tone, outlines, and motion.

This record is derived from the QML and Hyprland configuration. Dimensions are Qt logical pixels; sidecar previews translate selected controls into HTML/CSS and use the fallback palette. Preview ramps are generated swatches, not additional runtime colors.

## Colors

The fallback palette places Soft Periwinkle over cool Ink Slate. `Theme` reads dark Matugen roles from `colors.json` when available. Missing or invalid roles use the values above. No separate secondary or tertiary accent is defined. Source: `singletons/Theme.qml`.

### Primary

- **Soft Periwinkle / Deep Indigo Ink** (`primary` / `on-primary`): filled actions and active cues, including the dock running indicator, the gesture indicator in use, and focus strokes where the component calls for one.
- **Slate Indigo / Pale Periwinkle** (`primary-container` / `on-primary-container`): sustained selection without the emphasis of a pressed or filled action, such as an on-state Quick Settings tile.

### Neutral

- **Ink Slate** (`surface`): status bar and Quick Shade base. **Raised Ink Slate** (`surface-container`): sheets, notification cards, and the keyboard. **Bright Ink Slate** (`surface-container-high`): fields, tonal buttons, and compact badges.
- **Soft White / Muted Silver Lilac** (`on-surface` / `on-surface-variant`): main text versus dates, metadata, placeholders, and supporting copy. **Slate Outline** (`outline-variant`): low-emphasis borders and dividers.
- **Black Scrim** (`scrim`): apply alpha according to the overlay or backdrop. **Soft Coral** (`error`) is reserved for error text, not a third accent.

**The Paired Roles Rule.** Keep foregrounds paired with their background role. Use `on-primary` on `primary` and `on-primary-container` on `primary-container`; a wallpaper update can change both.

## Typography

The hierarchy uses a single Qt application font at the current system setting. There is no bundled display face, fixed line-height scale, or letter-spacing scale. `M3Text` uses native Qt rendering and plain text by default. Sources: `singletons/Theme.qml` and `components/M3Text.qml`.

- **Display:** the centered Lock Screen time (92 px). The Home and shade clocks are much smaller (28 px).
- **Headline and title:** the Multitask Overview heading (26 px Medium; 22 px during split selection), shade section headings (22 px), and notification summaries (17 px Medium).
- **Body and labels:** base text and fields (16 px), action labels (14 px DemiBold), and compact metadata (12–14 px). Use elision for one-line titles and statuses; allow notification summaries and bodies to wrap.

**The Qt Font Rule.** Use the Qt application font through `Theme.fontFamily`; do not assume Roboto or select a separate display face.

## Layout

- **System bands:** the status bar paints 28 px and reserves 27 px. Its actions sit left, clock center, indicators right. The bottom layer paints inside a 34 px surface; tiled apps stop 33 px above the bottom edge through a bottom `gaps_out`, not an exclusive zone, so shell overlays and their scrims still reach the edge. The split keyboard reserves its height minus those 33 px. The input strip contracts from 34 px to 20 px with the keyboard; the visible indicator is thinner than this strip. Native app tiles have zero gaps, borders, and rounding. Sources: `layers/StatusBar.qml`, `layers/EdgeHitboxes.qml`, `hypr/tablet-m3.lua`.
- **Home:** horizontal pages retain a five-column, four-row grid in both orientations. Side margins grow from 16 px in portrait to 36 px in landscape; icon boxes adapt within 44–56 px. Folder squircles use a quiet 1 px `outline-variant` border at rest, and page indicator dots wrap their 8 px visual pills in 24–34 × 28 px touch targets. The persistent dock sits centered 34 px above the bottom edge (clear of the 34 px bottom gesture strip), holds up to 7 apps with adaptive slot width and spacing, and keeps docked apps exclusive to the dock rather than duplicating them on Home pages. Source: `layers/DesktopHome.qml`.
- **Quick Shade:** top-aligned, centered, and capped at 1024 px fully open, with 24 px inner side insets. Controls and notifications stack unless the content area is at least 780 px wide and wider than tall. Tile grid stays two columns with 8 px gutters. Source: `layers/QuickShade.qml`.
- **Multitask Overview:** a horizontal, snapping card row centers the current window. Card width is the smaller of 620 px or 72% of the viewport, with 18 px between cards. Source: `layers/RecentsOverview.qml`.
- **Touch spacing:** the shared action button has a 48 px minimum in both dimensions; the field is 52 px high by default. Compact system bands and keyboard rows have their own sizing rather than sharing the large-control footprint.

## Elevation & Depth

Tonal at rest, layered in motion. The main shell layers use surface contrast and thin outlines instead of drop shadows. The dark scrims peak at 0.56 in Quick Shade, 0.55 in the Settings sheet, and 0.78 in Multitask Overview. Home contents scale down and fade as an overlay takes over. Tiled app windows have compositor shadows disabled.

**The Tonal Depth Rule.** Separate resting planes by tone; use a scrim, scale, and position for modal and moving layers rather than adding drop shadows.

## Shapes

- Use full pills for the shared 48 px action button (radius is half its actual height). The field is a softly rounded rectangle (20 px) with a visible stroke.
- Use larger corners on containers: notification card (24 px), preview card (28 px), Home dock (30 px), Settings sheet (32 px). Quick Shade keeps square top corners and rounds only the bottom (42 px closing to 28 px at full open). The keyboard rounds only its top in overlay mode (24 px); it sits flush with square corners in split layout.
- A change in shape can signal state: Quick Settings tiles tighten from 32 px unselected to 22 px selected. Predictive Back is a detached pill that stretches and morphs rather than a permanent edge button.

## Components

**Soft shapes, decisive feedback.** Keep the resting state quiet; distinguish selection, focus, and press by their actual state rather than relying on hover.

### Buttons and fields

- **`M3Button`:** filled, tonal (default), and selected. Centered 14 px DemiBold label; 8 px vertical and 16 px horizontal padding. The foreground-tinted state layer is 8% on hover and 14% pressed; keyboard focus adds a 2 px foreground outline; disabled opacity is 45%. Source: `components/M3Button.qml`.
- **`M3Switch`:** Material 3 switch (52 × 32 track in a 48 px target) for every binary on/off setting. Off: high-container track, 2 px muted outline, 16 px thumb; on: primary track, 24 px on-primary thumb; 28 px while pressed. Not self-toggling: bind `checked` to state and flip it in `onClicked`. Source: `components/M3Switch.qml`.
- **`M3Field`:** high-container fill; 1 px outline at rest changes to a 2 px primary stroke on focus. Text selection uses the primary foreground/background pair. Tapping an already-focused field can re-open the on-screen keyboard without taking over text selection. Source: `components/M3Field.qml`.

### Tiles, badges, and cards

- **Quick Settings tile:** 66 px high, icon plus name and status. The unselected fill lifts a tone on hover/press. Selected uses the accent container, shifting to primary when pressed. Keyboard focus has a 2 px primary stroke. Wi-Fi and Bluetooth have a separate detail control.
- **Open-window count:** non-interactive 26 px pill in the high container tone, with a muted 12 px Medium label. It is not a filter.
- **Notification card:** a low-contrast container with 12 px inset, muted app name, emphasized summary, and supporting body. Swipe moves it directly and fades it; Dismiss remains available as a button.
- **Recent app card:** a window preview framed by its title and actions, with restrained outlines: 1 px neutral normally, 2 px primary for the current card, 3 px primary for the selected split candidate. The preview body has its own focus outline. A centered resting card can transition from a static thumbnail to live content.

### Navigation and motion

- **Dock & Home reordering:** translucent dock container with a thin outline, pinned app shortcuts (up to 7), and a primary underline for running apps. Press scales the shortcut; long-press and drag lifts an icon into a tonal drag ghost (`surface-container-high` with a 2 px `primary` outline) to reorder across Home pages, insert into or swap with dock slots, or drag out of the dock onto Home, with neighboring icons sliding smoothly and a `primary-container` drop-slot highlight. Releasing a long-press without dragging (or right-clicking) opens app options and the Customize Dock sheet.
- **Bottom gesture indicator:** a 114 × 4 px foreground line at rest, on a 128 × 8 px scrim backing. It widens to 122 px and changes to primary on press/drag. Keep the visual separate from the larger touch area and above the on-screen keyboard.
- **Predictive Back:** side-specific pill with arrow, using the primary container while tracking and primary at commit. A haptic tick marks the threshold when supported. Source: `shell.qml`.
- **Motion:** direct drags follow the finger; springs carry release velocity into the settle or return, with rubber-band resistance where the gesture needs it. The default spatial spring uses stiffness 420 and damping ratio 0.82. Short component feedback remains a separate animation (70 ms tile press scale; 100 ms gesture-indicator width). Source: `components/AndroidSpring.qml`.

## Do's and Don'ts

- Do use `Theme` roles for new QML controls and `M3Button`, `M3Switch`, `M3Field`, or `M3Text` where their behavior fits.
- Do keep focus, selection, and press states distinct; keep visible text or an accessible name on interactive controls.
- Do preserve the bottom gesture path when adding a keyboard-aware sheet or overlay.
- Do keep direct manipulation tied to finger motion, then hand off velocity to `AndroidSpring` where the existing interaction does.

- Don't hard-code the fallback accent into a control that should follow Matugen.
- Don't turn full-size app windows into rounded cards; the rounded preview belongs in Multitask Overview.
- Don't turn small status or gesture visuals into the only input target; preserve their separate input areas.
- Don't add a separate app drawer or turn the persistent dock into a scrolling row as a visual-system change.
