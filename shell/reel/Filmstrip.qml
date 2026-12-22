import QtQuick
import Quickshell
import Quickshell.Widgets
import qs
import qs.parts

// A small map of the current workspace: one frame per window, as wide as its column.
Item {
    id: strip
    property string output: ""
    property real outputWidth: 1920
    readonly property var ws: Niri.activeOn(output)
    readonly property real maxWidth: 460
    readonly property int frameH: 32
    property var focusItem: null
    property string hoverTitle: ""

    readonly property var map: {
        let list = ws ? Niri.windowsOn(ws.id) : [];
        let cols = {}, floats = [];
        for (let w of list) {
            let p = w.layout ? w.layout.pos_in_scrolling_layout : null;
            if (p) (cols[p[0]] = cols[p[0]] || []).push(w); else floats.push(w);
        }
        let keys = Object.keys(cols).map(Number).sort((a, b) => a - b);
        let widths = keys.map(k => {
            let tw = cols[k][0].layout.tile_size ? cols[k][0].layout.tile_size[0] : outputWidth / 2;
            return Math.max(32, Math.min(88, tw / outputWidth * 92));
        });
        let total = widths.reduce((a, b) => a + b, 0) + floats.length * 34;
        let f = total > maxWidth ? maxWidth / total : 1;
        let out = {}, x = 0;
        keys.forEach((k, i) => {
            let c = cols[k].sort((a, b) => a.layout.pos_in_scrolling_layout[1] - b.layout.pos_in_scrolling_layout[1]);
            let h = (frameH - 3 * (c.length - 1)) / c.length;
            c.forEach((w, j) => out[w.id] = { x: x, y: j * (h + 3), w: widths[i] * f, h: h, floating: false });
            x += widths[i] * f + 4;
        });
        for (let w of floats) { out[w.id] = { x: x, y: 3, w: 26, h: 26, floating: true }; x += 30; }
        return { at: out, width: Math.max(0, x - 4), ids: Object.keys(out) };
    }
    implicitWidth: map.ids.length === 0 ? empty.implicitWidth : map.width
    implicitHeight: frameH
    Behavior on implicitWidth { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

    Txt {
        id: empty
        anchors.centerIn: parent
        visible: strip.map.ids.length === 0
        text: Anime.t("Nothing open yet", "なにもないよ (・ω・)")
        color: Theme.faint
    }

    Repeater {
        model: ScriptModel { values: strip.map.ids }
        Rectangle {
            id: frame
            required property var modelData
            readonly property var win: { void Niri.rev; return Niri.windows[modelData] || null; }
            readonly property var at: strip.map.at[modelData] || { x: x, y: y, w: 32, h: 32, floating: false }
            readonly property bool current: String(Niri.focusedId) === String(modelData)
            readonly property var entry: { void DesktopEntries.applications.values.length; return win ? DesktopEntries.heuristicLookup(win.app_id || "") : null; }
            x: at.x; y: at.y; width: at.w; height: at.h
            radius: Theme.r(at.floating ? 13 : Math.min(10, height / 2.4))
            color: win && win.is_urgent ? Theme.bad : current ? Theme.accent : hover.containsMouse ? Theme.cardHi : Theme.card
            onCurrentChanged: { if (current) { strip.focusItem = frame; pop.restart(); } }
            Component.onCompleted: { if (current) strip.focusItem = frame; born.start(); }
            Component.onDestruction: if (strip.focusItem === frame) strip.focusItem = null
            Behavior on x { NumberAnimation { duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
            Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
            Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 200 } }
            NumberAnimation { id: born; target: frame; property: "scale"; from: 0.3; to: 1; duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring }
            // Squash when it takes focus
            SequentialAnimation {
                id: pop
                NumberAnimation { target: sq; property: "yScale"; to: 0.82; duration: 80; easing.type: Easing.OutQuad }
                NumberAnimation { target: sq; property: "yScale"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 3 }
            }
            transform: Scale { id: sq; origin.y: frame.height; origin.x: frame.width / 2 }
            IconImage {
                id: icon
                anchors.centerIn: parent
                implicitSize: Math.min(20, frame.height - 4)
                source: frame.win ? Quickshell.iconPath(frame.entry && frame.entry.icon ? frame.entry.icon : (frame.win.app_id || ""), true) : ""
                visible: source != ""
            }
            Txt {
                anchors.centerIn: parent
                visible: !icon.visible && !own.visible
                text: frame.win ? (frame.win.app_id || "?").split(".").pop().charAt(0).toUpperCase() : ""
                weight: 750
                color: frame.current ? Theme.inkAccent : Theme.text
            }
            Ico { id: own; anchors.centerIn: parent; visible: !!frame.win && frame.win.app_id === "org.quickshell"; cp: 0xF0493; size: 18; color: frame.current ? Theme.inkAccent : Theme.accent }
            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: strip.hoverTitle = containsMouse && frame.win ? (frame.win.title || frame.win.app_id || "") : ""
                onClicked: (m) => { if (m.button === Qt.MiddleButton) Niri.closeWindow(Number(frame.modelData)); else Niri.focusWindow(Number(frame.modelData)); }
            }
        }
    }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real acc: 0
        onWheel: (e) => {
            acc += e.angleDelta.y || e.angleDelta.x;
            if (Math.abs(acc) >= 120) { Niri.action(acc < 0 ? "FocusColumnRight" : "FocusColumnLeft"); acc = 0; }
        }
    }
}
