# Product

<!-- impeccable:product-schema 1 -->

## Platform

linux

Tablet M3 is a native Linux tablet shell for Hyprland on Wayland, built with Quickshell (Qt 6/QML). Android is an interaction reference, not the runtime or app platform.

## Users

Lenovo Legion Y700 Gen4 (TB322FC) owners running Linux who want to use the tablet directly by touch, without reaching for a mouse or physical keyboard for routine tasks. Other Linux tablets are welcome, but the Y700 Gen4 is the design and hardware reference; broader device compatibility is secondary.

## Product Purpose

Make native Linux apps practical to use on a handheld tablet. A user should be able to launch and switch apps, type, adjust system controls, and return to their work without leaving the touch workflow.

## Positioning

Tablet M3 puts Android-style launcher, navigation, and multitasking workflows in the Wayland shell itself. The apps and system services remain native Linux; the shell makes those tools usable by touch rather than replacing them.

## Operating Context

- Users launch installed desktop apps from Home, organize them into folders, and pin frequently used apps in the persistent dock. There is no separate app drawer.
- Apps normally use the available screen below the status bar. Users can go Home, go back, quick-switch windows, or open Multitask Overview from the screen edges. The overview supports live previews, split-screen pairing, and floating windows.
- Quick Settings and Notifications provide access to common system controls without leaving the current app. The on-screen keyboard supports text and common Linux key combinations and shares the bottom edge with navigation gestures.
- The tablet is used in portrait and landscape. Display rotation and touch-input orientation must stay synchronized. Power-button behavior distinguishes plugged-in use (display blanking) from battery use (suspend).

## Capabilities and Constraints

- The shell depends on Hyprland and Quickshell; it does not provide equivalent integration on arbitrary Wayland compositors. The [README](README.md) documents tested versions and system dependencies.
- Some capabilities depend on available hardware and helpers: sensor-driven rotation on `iio-sensor-proxy`, automatic keyboard focus integration on `fcitx5`, predictive back gestures on `hyprgrass`, and haptics on compatible force-feedback hardware and permissions.
- Touch is the primary interaction, not the only one. Existing pointer and keyboard alternatives remain useful, including documented right-click actions and keybindings.

## Brand Commitments

The project name is **Tablet M3**. Material 3 and Android-style interaction are established references; neither implies that this is an Android app or runs Android apps.

## Evidence on Hand

- [README.md](README.md): documented workflows, runnable setup, dependencies, and Y700 Gen4 hardware notes.
- [shell.qml](shell.qml): native shell entry point and the IPC interface for navigation, settings, and input.
- [layers/](layers/): implemented Home, status bar, Quick Shade, Multitask Overview, on-screen keyboard, edge gestures, and Lock Screen.

## Product Principles

1. When familiar touch workflows conflict with desktop conventions, favor touch while retaining native Linux apps and controls.
2. Let the foreground app keep the screen. Make routine controls and navigation reachable without replacing the task at hand.
3. Treat touch alignment and navigation as core workflows: rotation must keep input aligned, and the keyboard must not block the way back out.
4. Resolve hardware and interaction tradeoffs on the Y700 Gen4 first. Do not assume optional hardware or companion services exist on other devices.
