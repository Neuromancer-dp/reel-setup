pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Colours come from the wallpaper (scripts/wall.py writes theme.json).
// One accent, one radius family, one motion curve for the whole shell.
Singleton {
    id: root
    property var c: ({})
    property string wallpaper: ""
    property string picture: ""      // what is shown: the wallpaper, or its tinted copy
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/reel"

    // Recolour smoothly: every colour blends from the old palette to the new one
    property var old: ({})
    property real t: 1
    NumberAnimation { id: blend; target: root; property: "t"; from: 0; to: 1; duration: 800; easing.type: Easing.InOutQuad }
    function pick(k, fallback) {
        let to = Qt.color(c[k] || fallback);
        if (t >= 1 || !old[k]) return to;
        let f = Qt.color(old[k]);
        return Qt.rgba(f.r + (to.r - f.r) * t, f.g + (to.g - f.g) * t, f.b + (to.b - f.b) * t, 1);
    }
    property color bg: pick("surface_container_lowest", "#0c0e13")
    property color surface: pick("surface", "#121318")
    property color solidCard: pick("surface_container_high", "#282a2f")
    property color card: alpha(cardHi, 0.35 + glass * 0.4)      // see-through, for use on top of a blurred panel
    property color cardHi: pick("surface_bright", "#38393f")
    property color text: pick("on_surface", "#e2e2e9")
    property color dim: pick("on_surface_variant", "#c4c6d0")
    property color faint: pick("outline", "#8e9099")
    property color line: pick("outline_variant", "#44474f")
    property color accent: pick("primary", "#adc6ff")
    property color inkAccent: pick("on_primary", "#102f60")
    property color accentSoft: pick("primary_container", "#2b4678")
    property color inkSoft: pick("on_primary_container", "#d8e2ff")
    property color warm: pick("tertiary", "#debcdf")
    property color bad: pick("error", "#ffb4ab")
    property color inkWarm: pick("on_tertiary", "#3f2844")
    property color inkBad: pick("on_error", "#690005")
    // words straight on the wallpaper stay pale, also in light themes
    readonly property bool lit: surface.hslLightness > 0.5
    readonly property color onWall: lit ? bg : text
    readonly property color onWallAccent: lit ? accentSoft : accent
    readonly property color wallShade: lit ? "#a0000000" : "#50000000"

    property real glass: 0.62        // strip and panel opacity, set from Settings
    readonly property string font: "Google Sans Flex"
    readonly property string iconFont: "Hack Nerd Font"
    readonly property int small: 12
    readonly property int body: 14
    readonly property int title: 22
    property real round: 1           // set from Themes: 0 is square, 1 is Reel's own
    function r(n) { return n * round; }
    readonly property real radius: r(26)
    readonly property real inner: r(16)
    property string head: ""         // heading font, empty for the normal one

    readonly property int fast: 140 * speed
    readonly property int normal: 240 * speed
    readonly property int morph: 420 * speed
    property real speed: 1          // set from Settings
    readonly property var spring: [0.34, 1.32, 0.42, 1, 1, 1]     // small overshoot
    readonly property var smooth: [0.2, 0, 0, 1, 1, 1]

    function alpha(col, a) { return Qt.rgba(col.r, col.g, col.b, a); }

    FileView {
        path: root.stateDir + "/theme.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                let t = JSON.parse(text());
                if (Object.keys(root.c).length) { root.old = root.c; root.t = 0; blend.restart(); }
                root.c = t.colors;
                root.wallpaper = t.wallpaper;
                root.picture = t.picture || t.wallpaper;
            } catch (e) {}
        }
    }
}
