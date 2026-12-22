import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

// Desktop widgets: above the wallpaper, below every window. Drag to move, right-click for settings.
PanelWindow {
    id: win
    readonly property string output: screen ? screen.name : ""
    // Is any of the desktop in view? If not, widgets stop working in the background.
    readonly property bool seen: {
        void Niri.rev;
        if (Niri.overview) return true;
        let ws = Niri.activeOn(output); if (!ws) return true;
        let cols = {};
        for (let w of Niri.windowsOn(ws.id)) { let l = w.layout, p = l ? l.pos_in_scrolling_layout : null; if (p) cols[p[0]] = Math.max(cols[p[0]] || 0, l.tile_size[0]); }
        return Object.values(cols).reduce((a, b) => a + b + Ui.cfg.gaps, 0) < width * 0.94;
    }
    function on(t) { return Ui.widget(t).on; }
    WlrLayershell.namespace: "reel-widgets"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    property bool typing: false
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    Binding { target: Music; property: "deskBars"; value: win.seen && (win.on("Player") || win.on("Wave") || win.on("Mascot")) }
    Binding { target: Music; property: "deskLyrics"; value: win.seen && win.on("Lyrics") }
    Binding { target: Stats; property: "wanted"; value: win.seen && win.on("System") || Ui.settings && Ui.settingsPage === "widgets" }

    LazyLoader { active: Themes.fx !== "none"; Petals { screen: win.screen; run: win.seen && !Ui.greeting } }

    // Only the widgets themselves take the mouse
    component Spot: Region { property int n: 0; item: { void rep.count; return rep.itemAt(n); } }
    mask: Region { Spot { n: 0 } Spot { n: 1 } Spot { n: 2 } Spot { n: 3 } Spot { n: 4 } Spot { n: 5 } Spot { n: 6 } Spot { n: 7 } Spot { n: 8 } Spot { n: 9 } Spot { n: 10 } Spot { n: 11 } Spot { n: 12 } }

    Repeater {
        id: rep
        model: Ui.widgetKinds
        Item {
            id: box
            required property var modelData
            readonly property string kind: modelData[0]
            readonly property var c: Ui.widget(kind)
            property real dx: 0
            property real dy: 0
            property bool held: false
            readonly property bool shown: c.on && !Ui.greeting
            width: load.item && c.on ? load.item.implicitWidth * c.s : 0
            height: load.item && c.on ? load.item.implicitHeight * c.s : 0
            x: Math.max(0, Math.min(win.width - width, c.x * win.width - width / 2 + dx))
            y: Math.max(0, Math.min(win.height - height, c.y * win.height - height / 2 + dy))
            z: held ? 10 : 0
            opacity: shown ? 1 : 0
            scale: held ? 1.04 : shown ? 1 : 0.8
            Behavior on opacity { NumberAnimation { duration: Theme.normal } }
            Behavior on scale { NumberAnimation { duration: Theme.morph; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
            Loader {
                id: load
                active: box.c.on
                source: "widgets/" + box.kind + ".qml"
                width: item ? item.implicitWidth : 0; height: item ? item.implicitHeight : 0
                scale: box.c.s; transformOrigin: Item.TopLeft
                Binding { target: load.item; when: load.item !== null && load.item.live !== undefined; property: "live"; value: win.seen }
                Binding { target: win; when: load.item !== null && load.item.typing !== undefined; property: "typing"; value: load.item ? load.item.typing === true : false }
            }
            DragHandler {
                target: null
                onActiveChanged: {
                    box.held = active;
                    if (active) return;
                    let snap = v => Math.round(v / 10) * 10;
                    let nx = snap(box.x + box.width / 2) / win.width, ny = snap(box.y + box.height / 2) / win.height;
                    box.dx = 0; box.dy = 0;
                    Ui.setWidget(box.kind, { x: nx, y: ny });
                }
                onCentroidChanged: if (active) { box.dx = centroid.scenePosition.x - centroid.scenePressPosition.x; box.dy = centroid.scenePosition.y - centroid.scenePressPosition.y; }
            }
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: Ui.openSettings("widgets") }
        }
    }
}
