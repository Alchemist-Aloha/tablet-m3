# Tablet M3

A touch-first **Material 3** tablet shell for **Hyprland (Lua)** built with **Quickshell (Qt6 / QML)**, originally developed and tuned for Linux tablets such as the **Lenovo Legion Y700 Gen4 (TB322FC)**.

It brings an Android-style tablet experience to Wayland: edge-to-edge full-screen apps, interactive pull-down Quick Settings & Notifications, a paginated 5×4 desktop launcher with a persistent dock, live window previews in Multitask Overview, a full-width on-screen keyboard with LRA haptic feedback, predictive back gestures, auto-rotation with synchronized touch orientation, and smart charger-aware power-button sleep.

---

## Features

- **Home Screen (`layers/DesktopHome.qml`)**
  - Clean paginated **5×4 grid** showing all installed desktop apps and user-created **app folders** (no separate app drawer).
  - Persistent, non-scrolling bottom **dock** with running-app indicators and matching icon sizing.
  - Inline app search, optional `wttr.in` weather badge, long-press / right-click options for folders and dock pinning, and downward pull anywhere on empty desktop space to open Quick Settings.
- **Status Bar & Interactive Quick Shade (`layers/StatusBar.qml`, `layers/QuickShade.qml`)**
  - Top status bar with quick-access **Multitask** and **Keyboard** buttons on the left, **centered clock**, and system indicators (Night Light, Do Not Disturb, Power Saver, Bluetooth, Wi-Fi, Battery) on the right.
  - Pull down from the status bar (or drag back up from anywhere on the shade, scrim, or bottom indicator) with **1:1 finger tracking** and AOSP `SpringForce` velocity handoff (`components/AndroidSpring.qml`).
  - Inline **Wi-Fi** & **Bluetooth** sub-sheets, Volume & Brightness sliders, Adaptive Brightness toggle, GPU **Night Light** shader (`hypr/nightlight.frag`), MPRIS media controls, swipe-to-dismiss notifications, and Power menu.
- **Multitask Overview (`layers/RecentsOverview.qml`)**
  - Live Wayland window previews (`ScreencopyView`), swipe-up card dismissal with rubber-band physics, **split-screen pairing**, freeform floating toggle, and "Clear all".
- **Full-Width On-Screen Keyboard (`layers/VirtualKeyboard.qml`, `components/TouchKeys.qml`)**
  - Flush bottom panel rendered below the compact bottom pull-up gesture indicator so navigation gestures are never blocked.
  - External apps get a terminal shortcut row (`Esc`, `Tab`, one-shot `Ctrl`/`Alt`, and cursor arrows), direct `-` and `/`, and an `Fn` layer with F1–F12, Home/End, PgUp/PgDn, Insert, and Delete. Arm Shift before Tab for reverse completion; modifiers can be combined.
  - Long-press alternates, emoji, clipboard history, input method switching, drag-to-hide, and `fcitx5` focus integration (`hypr/fcitx-focus.cpp`).
- **Haptic Feedback (`hypr/haptics.c`, `singletons/Haptics.qml`)**
  - Persistent low-latency Linux `evdev` force-feedback daemon supporting dual-motor LRA actuators (distinct profiles for key tap, modifier tap, UI tick, and heavy long-press).
- **Touch Gestures & Edge Controls (`layers/EdgeHitboxes.qml`, `shell.qml`)**
  - Minimal `20px` bottom pull-up gesture pill: tap for Home, swipe up to dismiss keyboard/shade or go Home, swipe up & hold for Multitask Overview, swipe left/right to quick-switch windows.
  - Left/right edge **Predictive Back** pill powered by `hyprgrass`.
- **Tablet-Native Windowing, Rotation & Power (`hypr/tablet-m3.lua`, `bin/`)**
  - Zero outer/inner gaps, zero borders, and square corners so apps fill 100% of the screen below the status bar; terminal apps (`Terminal=true`) launch cleanly via Konsole (for working Qt6 Wayland touchscreen mouse reporting in TUIs like `btop`, `yazi`, and `fresh`).
  - Accelerometer auto-rotation (`bin/tablet-m3-rotate`) that always keeps Hyprland's `touchdevice` and `tablet` transforms synchronized with the panel orientation.
  - Smart power-button handling (`bin/tablet-m3-control power-button`, `bin/tablet-m3-sleep-watch`): blanks the display (`DPMS off`) when connected to USB-C power, or enters `s2idle` suspend when on battery.
  - Passwordless swipe/tap **Lock Screen** (`layers/LockScreen.qml`) with media controls and notification previews.

---

## Directory Layout

```text
tablet-m3/
├── shell.qml                 # ShellRoot entrypoint, IPC handlers, predictive back pill
├── bin/
│   ├── qs                    # Quickshell wrapper (supports custom local runtime or system qs)
│   ├── tablet-m3-mode        # Mode switcher & startup launcher
│   ├── tablet-m3-control     # Compositor/system helper (Wi-Fi, BT, rotate, DPMS/sleep, terminal launch, etc.)
│   ├── tablet-m3-rotate      # iio-sensor-proxy accelerometer watcher with debounced touch-sync
│   └── tablet-m3-sleep-watch # logind PrepareForSleep monitor for clean post-resume recovery
├── components/               # Reusable Material 3 controls, AOSP spring physics, TouchKeys
├── layers/                   # DesktopHome, StatusBar, QuickShade, RecentsOverview, VirtualKeyboard, EdgeHitboxes, LockScreen
├── overlays/                 # SettingsSheet, HardwareOsd, ToastBanner, PolkitDialog
├── singletons/               # ShellState, Compositor, Theme, Haptics
└── hypr/                     # Hyprland Lua config, Night Light shader, and optional C/C++ helpers
```

---

## Requirements

- **Hyprland** (with Lua config support; tested on Hyprland 0.57+)
- **Quickshell** (Qt6 / QML; tested on Quickshell 0.3+)
- Core utilities: `bash`, `jq`, `nmcli` (NetworkManager), `bluetoothctl` (BlueZ), `wpctl` / PipeWire, `upower`, `wtype`, `grim`, `curl`, `gdbus`
- Optional enhancements:
  - `iio-sensor-proxy` (`monitor-sensor`) for automatic screen rotation
  - `konsole` (recommended for touch-friendly terminal apps) or another Wayland terminal emulator
  - `hyprgrass` plugin for left/right edge predictive back gestures
  - `fcitx5` for automatic on-screen keyboard focus tracking

---

## Installation & Setup

### 1. Clone into your Quickshell config directory

```bash
git clone https://github.com/Alchemist-Aloha/tablet-m3.git ~/.config/quickshell/tablet-m3
```

### 2. Source `hypr/tablet-m3.lua` from your Hyprland Lua config

Add the following near the end of `~/.config/hypr/hyprland.lua`:

```lua
local tablet_config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local m3_module = tablet_config .. "/quickshell/tablet-m3/hypr/tablet-m3.lua"
local f = io.open(m3_module, "r")
if f then
    f:close()
    dofile(m3_module)
end
```

### 3. (Optional) Build the native C/C++ helpers

Install the optional runtime helpers into `~/.local/share/tablet-m3/runtime/usr/`:

```bash
mkdir -p ~/.local/share/tablet-m3/runtime/usr/bin \
         ~/.local/share/tablet-m3/runtime/usr/lib/fcitx5 \
         ~/.local/share/tablet-m3/runtime/usr/share/fcitx5/addon

# LRA haptic feedback daemon
gcc -O2 -Wall ~/.config/quickshell/tablet-m3/hypr/haptics.c \
    -o ~/.local/share/tablet-m3/runtime/usr/bin/tablet-m3-haptics

# Session lock check helper (Wayland ext-session-lock)
gcc -O2 -Wall ~/.config/quickshell/tablet-m3/hypr/check-unlocked.c \
    -o ~/.local/share/tablet-m3/runtime/usr/bin/tablet-m3-check-unlocked \
    -lwayland-client

# fcitx5 focus bridge addon (auto-opens OSK when tapping text fields)
g++ -O2 -shared -fPIC ~/.config/quickshell/tablet-m3/hypr/fcitx-focus.cpp \
    -o ~/.local/share/tablet-m3/runtime/usr/lib/fcitx5/libtabletm3focus.so \
    $(pkg-config --cflags --libs Fcitx5Core gio-2.0)
cp ~/.config/quickshell/tablet-m3/hypr/tabletm3focus.conf \
    ~/.local/share/tablet-m3/runtime/usr/share/fcitx5/addon/
```

### 4. Start Tablet M3

```bash
# Direct launch via Quickshell
TABLET_M3_MODE_START=1 ~/.config/quickshell/tablet-m3/bin/qs -c tablet-m3 -n -d
```

Or bind `SUPER + SHIFT + M` (configured automatically by `hypr/tablet-m3.lua`) to toggle via `bin/tablet-m3-mode`.

---

## IPC Commands

You can control the shell from scripts or keybindings using `qs ipc`:

```bash
QS=~/.config/quickshell/tablet-m3/bin/qs

$QS ipc -c tablet-m3 call shell home          # Go to Desktop Home
$QS ipc -c tablet-m3 call shell shade         # Open Quick Settings & Notifications
$QS ipc -c tablet-m3 call shell recents       # Open Multitask Overview
$QS ipc -c tablet-m3 call shell close         # Close active panels / keyboard
$QS ipc -c tablet-m3 call shell lock          # Lock screen
$QS ipc -c tablet-m3 call osk toggle          # Toggle on-screen keyboard
$QS ipc -c tablet-m3 call settings sheet      # Open Settings sheet
$QS ipc -c tablet-m3 call settings rotate     # Rotate display & sync touch by 90°
$QS ipc -c tablet-m3 call settings syncTouch  # Force touch transform to match display
```

---

## Hardware Notes (Lenovo Legion Y700 Gen4)

- The display panel output defaults to `DSI-1` (override with `TABLET_M3_ROTATION_OUTPUT`).
- `bin/tablet-m3-rotate` maps `iio-sensor-proxy` orientations (`normal` → `0`, `left-up` → `1`, `bottom-up` → `2`, `right-up` → `3`) for natively portrait panels (`1904×3040`) and forces Hyprland's `input:touchdevice` and `input:tablet` transforms to stay locked to the actual monitor transform.
- `hypr/haptics.c` automatically discovers `FF_RUMBLE`-capable `/dev/input/event*` devices (such as dual AW86927 LRA motors); ensure your user has write permission (e.g., `input` group / udev rule) to feel key and UI haptics.
