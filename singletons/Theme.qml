pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string fontFamily: Qt.application.font.family
    readonly property var emphasizedIn: [0.05, 0.7, 0.1, 1.0, 1, 1]
    readonly property var emphasizedOut: [0.3, 0.0, 0.8, 0.15, 1, 1]

    // Material 3 Expressive / AOSP SpringForce physics tokens
    readonly property real springFastSpatialK: 800
    readonly property real springFastSpatialD: 0.65
    readonly property real springDefaultSpatialK: 420
    readonly property real springDefaultSpatialD: 0.82
    readonly property real springSnappySpatialK: 540
    readonly property real springSnappySpatialD: 0.86
    readonly property real springEffectsK: 700
    readonly property real springEffectsD: 1.0

    readonly property int touch: 48
    readonly property int gap: 8
    property bool reduceMotion: false
    property real fontScale: 1.0

    function sp(px: real): int {
        return Math.max(10, Math.round(px * fontScale));
    }
    readonly property color scrim: "#000000"
    readonly property color primary: role("primary", "#b9c6ff")
    readonly property color fgPrimary: role("on_primary", "#1d2e62")
    readonly property color primaryContainer: role("primary_container", "#364679")
    readonly property color fgPrimaryContainer: role("on_primary_container", "#dce1ff")
    readonly property color surface: role("surface", "#121318")
    readonly property color surfaceContainer: role("surface_container", "#1e2029")
    readonly property color surfaceContainerHigh: role("surface_container_high", "#292b37")
    readonly property color fgSurface: role("on_surface", "#e4e2eb")
    readonly property color fgSurfaceVariant: role("on_surface_variant", "#c6c5d4")
    readonly property color outlineVariant: role("outline_variant", "#454656")
    readonly property color error: role("error", "#ffb4ab")
    property var palette: ({})

    function role(name: string, fallback: string): color {
        const item = palette[name];
        const value = typeof item === "string" ? item : typeof item?.dark === "string" ? item.dark : item?.dark?.color;
        return typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value) ? value : fallback;
    }

    function scrimFor(alpha) {
        return Qt.rgba(scrim.r, scrim.g, scrim.b, Math.max(0, Math.min(1, alpha)));
    }

    // AOSP / Material rubber-band overscroll resistance curve:
    // Asymptotically approaches `limit` as `offset` grows, with initial slope `factor` (0.55).
    function rubberBand(offset: real, limit: real, factor: real): real {
        const f = factor > 0 ? factor : 0.55;
        if (limit <= 0 || offset === 0) return 0;
        const sign = offset < 0 ? -1 : 1;
        const abs = Math.abs(offset);
        return sign * (f * abs * limit) / (limit + f * abs);
    }

    FileView {
        id: tokens
        path: Quickshell.statePath("colors.json")
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                root.palette = parsed.colors?.dark ?? parsed.colors ?? parsed.dark ?? parsed;
            } catch (error) {
                console.warn("Could not read Matugen colors:", error);
            }
        }
    }
}
