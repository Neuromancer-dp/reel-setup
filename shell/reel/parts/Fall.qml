import QtQuick
import qs
import "../Chibi.js" as Art
// Things drifting over the wallpaper: petals, snow, rain and so on. Moves 30 times a second while running.
Item {
    id: f
    property string kind: Themes.fx
    property int amount: ({ rain: 46, snow: 40, stars: 34, fireflies: 18, embers: 26, bubbles: 18, code: 24 })[kind] || 22
    property bool running: true
    property real t: 0
    // settled colours, so the pictures aren't redrawn on every step of a colour change
    property string a: Anime.on && Ui.cfg.animeColour !== "wall" ? ({ miku: "#7fe5de", yume: "#d5c6ff" })[Ui.cfg.animeColour] || "#ffbdd4" : Theme.c.primary || "#adc6ff"
    property string b: Anime.on && Ui.cfg.animeColour !== "wall" ? "#ee86ab" : Theme.c.tertiary || "#debcdf"
    readonly property string art: kind === "code" || kind === "none" ? "" : Anime.url(Art.fx(kind, a, b))
    // size, size range, speed, speed range, sideways drift, sway, tumble, moves up
    readonly property var m: ({ petals: [13, 15, 34, 34, 0.32, 18, 1, 0], notes: [18, 15, 34, 34, 0.32, 18, 0.2, 0], snow: [5, 11, 26, 34, 0.08, 26, 0, 0], rain: [34, 40, 460, 240, 0.1, 0, 0, 0], leaves: [14, 14, 30, 30, 0.4, 34, 1, 0],
        embers: [6, 12, 34, 52, -0.12, 22, 0, 1], bubbles: [9, 26, 24, 32, 0, 14, 0, 1], stars: [5, 13, 0, 0, 0, 0, 0, 0], fireflies: [14, 14, 0, 0, 0, 70, 0, 0], code: [16, 0, 70, 120, 0, 0, 0, 0] })[kind] || [0, 0, 0, 0, 0, 0, 0, 0]
    Timer { running: f.running && f.visible && f.kind !== "none"; interval: f.kind === "stars" ? 100 : f.kind === "code" ? 80 : 33; repeat: true; onTriggered: f.t += interval / 1000 }
    Repeater {
        model: f.kind === "none" ? 0 : f.amount
        Item {
            id: p
            required property int index
            // each one gets its own steady numbers from its index
            function r(k) { let v = Math.sin((index + 1) * k) * 43758.5453; return v - Math.floor(v); }
            readonly property bool code: f.kind === "code"
            readonly property bool still: f.kind === "stars" || f.kind === "fireflies"
            readonly property real s: f.m[0] + r(12.9) * f.m[1]
            readonly property real pad: code ? 260 : 80
            readonly property real start: r(37.7) * (f.height + pad)
            readonly property real lane: code ? (index + 0.3) * f.width / f.amount : r(93.9) * f.width * (1 + Math.max(0, f.m[4]) * 0.8)
            readonly property real fall: (start + f.t * (f.m[2] + r(78.2) * f.m[3])) % (f.height + pad)
            readonly property int step: code ? Math.floor(fall / 90) : 0
            readonly property real sway: f.m[5] * (1 + r(5.3))
            width: s; height: s
            x: lane - (still ? 0 : fall * f.m[4]) + (sway ? Math.sin(f.t * 0.7 + index) * sway : 0)
            y: still ? r(37.7) * f.height + (f.kind === "fireflies" ? Math.cos(f.t * 0.43 + index * 2) * 40 : 0) : f.m[7] ? f.height + 40 - fall : fall - pad / 2 - (code ? pad / 2 : 0)
            opacity: f.kind === "stars" ? 0.15 + 0.75 * Math.pow(Math.abs(Math.sin(f.t * (0.25 + r(8.1) * 0.5) + index)), 2) : f.kind === "fireflies" ? Math.max(0, Math.sin(f.t * (0.6 + r(8.1)) + index * 1.7)) : f.kind === "embers" ? (0.4 + r(61.7) * 0.6) * (1 - fall / (f.height + pad)) : f.kind === "rain" ? 0.25 + r(61.7) * 0.35 : 0.55 + r(61.7) * 0.4
            rotation: f.m[6] === 1 ? r(3.1) * 360 + Math.sin(f.t * 0.6 + index * 2) * 70 : f.m[6] ? Math.sin(f.t * 0.6 + index * 2) * 18 : f.kind === "rain" ? 6 : 0
            Image {
                visible: !p.code; anchors.fill: parent; source: f.art; sourceSize: Qt.size(64, 64); smooth: true; asynchronous: true
                transform: Scale { origin.x: p.width / 2; xScale: f.m[6] === 1 ? 0.55 + 0.45 * Math.abs(Math.cos(f.t * 0.8 + p.index)) : 1 }
            }
            Loader {
                active: p.code; layer.enabled: p.code     // one picture per column, redrawn only when a letter changes
                sourceComponent: Column { Repeater { model: 13; Text { required property int index; text: "ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉ0123456789".charAt((p.index * 7 + index * 11 + p.step * (index % 3)) % 35); font.pixelSize: 16; font.family: "Noto Sans CJK JP"; height: 19; color: index === 12 ? "#ffffff" : f.a; opacity: Math.pow((index + 1) / 13, 1.6) } } }
            }
        }
    }
}
