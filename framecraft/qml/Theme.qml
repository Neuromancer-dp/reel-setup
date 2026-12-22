pragma Singleton
import QtQuick
import Framecraft
// Reel's look. Same names as in the shell, so parts can move between the two
QtObject {
    id: root
    property var c: Look.colors
    property var set: Look.settings
    property var old: ({})
    property real t: 1
    property NumberAnimation blend: NumberAnimation { target: root; property: "t"; from: 0; to: 1; duration: 600; easing.type: Easing.InOutQuad }
    property Connections watch: Connections { target: Look; function onColorsChanged() { root.old = root.last; root.last = Look.colors; root.t = 0; root.blend.restart(); } }
    property var last: ({})
    Component.onCompleted: last = Look.colors
    function pick(k, fallback) {
        let to = Qt.color(c[k] || fallback);
        if (t >= 1 || !old[k]) return to;
        let f = Qt.color(old[k]);
        return Qt.rgba(f.r + (to.r - f.r) * t, f.g + (to.g - f.g) * t, f.b + (to.b - f.b) * t, 1);
    }
    readonly property color bg: pick("surface_container_lowest", "#0c0e13")
    readonly property color surface: pick("surface", "#121318")
    readonly property color solidCard: pick("surface_container_high", "#282a2f")
    readonly property color cardHi: pick("surface_bright", "#38393f")
    readonly property color card: alpha(cardHi, 0.35 + glass * 0.4)
    readonly property color text: pick("on_surface", "#e2e2e9")
    readonly property color dim: pick("on_surface_variant", "#c4c6d0")
    readonly property color faint: pick("outline", "#8e9099")
    readonly property color line: pick("outline_variant", "#44474f")
    readonly property color accent: pick("primary", "#adc6ff")
    readonly property color inkAccent: pick("on_primary", "#102f60")
    readonly property color accentSoft: pick("primary_container", "#2b4678")
    readonly property color inkSoft: pick("on_primary_container", "#d8e2ff")
    readonly property color warm: pick("tertiary", "#debcdf")
    readonly property color inkWarm: pick("on_tertiary", "#3f2844")
    readonly property color bad: pick("error", "#ffb4ab")
    readonly property color inkBad: pick("on_error", "#690005")
    readonly property color hover: alpha(cardHi, 0.55)
    readonly property real glass: set.glass ?? 0.62
    readonly property real round: set.shape ?? 1
    readonly property real speed: set.motion ?? 1
    readonly property string font: "Google Sans Flex"
    readonly property string iconFont: "Hack Nerd Font"
    readonly property string head: set.anime && (set.animeFont ?? true) ? "Mochiy Pop One" : set.headFont || ""
    readonly property int small: 12
    readonly property int body: 14
    readonly property int fast: 140 * speed
    readonly property int normal: 240 * speed
    readonly property var spring: [0.34, 1.32, 0.42, 1, 1, 1]
    function r(n) { return n * round; }
    function alpha(col, a) { return Qt.rgba(col.r, col.g, col.b, a); }
    readonly property var icons: ({ folder: 0xF024B, file: 0xF0214, image: 0xF021F, video: 0xF022B, audio: 0xF0223, pdf: 0xF0226, archive: 0xF05C4, disk: 0xF05EE, doc: 0xF022C, sheet: 0xF021B, slides: 0xF0227, font: 0xF06D6, text: 0xF0219, code: 0xF022E, package: 0xF03D3, exec: 0xF0493, ebook: 0xF00BD, model: 0xF09D1, raw: 0xF0100 })
    readonly property var placeIcons: ({ home: 0xF02DC, monitor: 0xF0379, doc: 0xF0219, download: 0xF01DA, pictures: 0xF02E9, music: 0xF075A, movie: 0xF0381, usb: 0xF129E, disk: 0xF02CA, sd: 0xF0479, disc: 0xF05EE, phone: 0xF011C, cloud: 0xF015F })
    // calm tints so kinds can be told apart, blended towards the theme
    function tint(kind) {
        const h = { image: 0.42, raw: 0.42, video: 0.76, audio: 0.92, pdf: 0.01, archive: 0.11, disk: 0.11, package: 0.11, doc: 0.6, sheet: 0.37, slides: 0.06, code: 0.52, exec: 0.52, model: 0.82, ebook: 0.08, font: 0.7 }[kind];
        if (h === undefined) return dim;
        const lit = surface.hslLightness > 0.5;
        return Qt.tint(Qt.hsla(h, 0.5, lit ? 0.38 : 0.74, 1), alpha(accent, 0.22));
    }
}
