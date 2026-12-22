import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs
import qs.parts

// The strip at the bottom. Every panel grows out of it, so the shell is one object.
PanelWindow {
    id: win
    readonly property string output: screen ? screen.name : ""
    readonly property bool mine: Ui.screen === output || Quickshell.screens.length === 1
    readonly property string panel: mine ? Ui.panel : ""
    readonly property bool open: panel !== ""
    readonly property int barH: 48
    readonly property var size: open ? Ui.sizes[panel] : [0, 0]

    WlrLayershell.namespace: "reel"
    // Overlay, so the strip and panels also work over fullscreen windows
    WlrLayershell.layer: Ui.cfg.autohide || open ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusiveZone: Ui.cfg.autohide ? 0 : barH + 6

    // Hidden, the strip takes no space at all. It comes back at the bottom edge,
    // with any panel or volume change, in the overview, and on an empty workspace.
    readonly property bool shown: !Ui.cfg.autohide || open || (mine && Ui.osd !== "") || near.hovered || edgeHover.hovered || linger.running || Niri.overview || (Ui.cfg.showEmpty && film.map.ids.length === 0)
    Timer { id: linger; interval: Ui.cfg.hideDelay }
    readonly property bool touched: near.hovered || edgeHover.hovered || open
    onTouchedChanged: if (!touched) linger.restart()
    anchors { bottom: true; left: true; right: true }
    implicitHeight: screen ? screen.height : 1080
    color: "transparent"

    mask: Region {
        item: win.open ? all : win.shown ? catcher : edge
        Region { item: win.open || !win.shown ? null : buddy }
    }
    BackgroundEffect.blurRegion: Region { item: island; radius: island.radius }

    Item { id: all; anchors.fill: parent }
    Item { id: edge; anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } width: parent.width * 0.6; height: 2; HoverHandler { id: edgeHover } }
    // Sits where the strip will end up, so a quick flick to the edge still lands on it
    Item { id: catcher; x: island.x - 10; y: win.height - island.height - 10; width: island.width + 20; height: win.height - y; HoverHandler { id: near } }
    MouseArea { anchors.fill: parent; enabled: win.open; onClicked: Ui.close() }

    RectangularShadow {
        anchors.fill: island
        radius: island.radius; blur: 34; spread: 2; offset.y: 8
        color: Qt.rgba(0, 0, 0, win.open ? 0.5 : 0.3)
        opacity: island.opacity
    }

    Buddy {
        id: buddy
        visible: Ui.cfg.buddy && !Ui.greeting
        y: island.y - height - 4      // stands just clear of the strip
        targetX: {
            void film.x; void bar.x; void island.x; void island.width; void film.map;
            let f = film.focusItem;
            let c = f ? film.map.at[f.modelData] : null;
            let mid = c ? c.x + c.w / 2 : film.width / 2;
            return island.x + bar.x + film.x + mid;
        }
    }

    Rectangle {
        id: island
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - 6 + hide
        property real hide: Ui.greeting || !win.shown ? win.barH + 44 : 0
        width: Math.max(bar.implicitWidth + 28, win.open ? win.size[0] + 28 : 0, Ui.osd !== "" ? 340 : 0)
        height: win.barH + (win.open ? Math.min(win.size[1], win.height - 120) + 14 : Ui.osd !== "" && win.mine ? 52 : 0)
        radius: win.open ? Theme.radius + 4 : Ui.osd !== "" ? Theme.radius : Theme.r(win.barH / 2)
        color: Theme.alpha(Theme.surface, Theme.glass)
        border.width: 1
        border.color: Theme.alpha(Theme.text, 0.08)
        Behavior on width { NumberAnimation { duration: Theme.morph; easing.type: Easing.BezierSpline; easing.bezierCurve: win.open ? Theme.spring : Theme.smooth } }
        Behavior on height { NumberAnimation { duration: Theme.morph; easing.type: Easing.BezierSpline; easing.bezierCurve: win.open ? Theme.spring : Theme.smooth } }
        Behavior on radius { NumberAnimation { duration: Theme.morph } }
        Behavior on hide { NumberAnimation { duration: Math.max(1, 380 * Theme.speed); easing.type: Easing.BezierSpline; easing.bezierCurve: win.shown ? Theme.spring : Theme.smooth } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        ClippingRectangle { anchors.fill: parent; radius: island.radius; color: "transparent"; visible: Anime.on && opacity > 0; opacity: win.open ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 220 } }
            Deco { anchors { right: parent.right; top: parent.top } } }

        // --- panels
        Item {
            id: stage
            anchors { fill: parent; margins: 14; bottomMargin: win.barH }
            clip: true
            Repeater {
                model: Ui.panels
                Loader {
                    id: slot
                    required property string modelData
                    readonly property bool current: win.panel === modelData
                    property bool used: false
                    // These keep their state after closing
                    readonly property bool keep: ["lisa", "booru", "gallery", "launcher"].indexOf(modelData) >= 0
                    width: Ui.sizes[modelData][0]
                    height: Math.min(Ui.sizes[modelData][1], win.height - 120)
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    active: current || opacity > 0.01 || (keep && used)
                    visible: opacity > 0.01
                    enabled: current
                    opacity: current ? 1 : 0
                    scale: current ? 1 : 0.96
                    transformOrigin: Item.Bottom
                    source: "panels/" + modelData.charAt(0).toUpperCase() + modelData.slice(1) + ".qml"
                    onLoaded: if (current) start()
                    onCurrentChanged: if (current) { used = true; if (item) start(); }
                    function start() { item.forceActiveFocus(); if (item.opened) item.opened(); }
                    Behavior on opacity { NumberAnimation { duration: slot.current ? 220 : 110; easing.type: Easing.OutQuad } }
                    Behavior on scale { NumberAnimation { duration: Theme.morph; easing.type: Easing.OutCubic } }
                }
            }
            Keys.onEscapePressed: Ui.close()
        }

        // --- volume / brightness
        Item {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            height: 30
            opacity: Ui.osd !== "" && !win.open ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            property string kind: ""
            Connections { target: Ui; function onOsdChanged() { if (Ui.osd !== "") osdBox.kind = Ui.osd; } }
            id: osdBox
            readonly property real val: kind === "brightness" ? Ui.brightness : kind === "mic" ? (Ui.micMuted ? 0 : 1) : Ui.volume
            readonly property bool off: kind === "volume" ? Ui.muted : kind === "mic" ? Ui.micMuted : false
            Ico { id: oi; width: 28; height: 30; size: 20; color: osdBox.off ? Theme.faint : Theme.accent; cp: osdBox.kind === "brightness" ? 0xF00E0 : osdBox.kind === "mic" ? (osdBox.off ? 0xF036D : 0xF036C) : osdBox.off ? 0xF0581 : 0xF057E }
            Rectangle {
                anchors { left: oi.right; right: ot.left; leftMargin: 10; rightMargin: 12; verticalCenter: parent.verticalCenter }
                height: 10; radius: 5; color: Theme.cardHi
                Rectangle { height: parent.height; radius: 5; width: Math.max(10, parent.width * Math.min(1, osdBox.val)); color: osdBox.off ? Theme.faint : Theme.accent; Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } }
            }
            Txt { id: ot; anchors.right: parent.right; height: 30; width: 36; horizontalAlignment: Text.AlignRight; weight: 700; text: osdBox.kind === "mic" ? (osdBox.off ? "Off" : "On") : osdBox.off ? "Mute" : Math.round(osdBox.val * 100) }
        }

        // --- visualiser, behind the strip's contents
        Binding { target: Music; property: "dockBars"; value: win.shown && !win.open && Ui.cfg.musicDock }
        Bars {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 22; rightMargin: 22; bottomMargin: 1 }
            height: win.barH * 0.86; gap: 2
            color: Theme.accent
            opacity: Ui.playing && Ui.cfg.musicDock && !win.open ? 0.3 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }

        // --- the strip itself
        Row {
            id: bar
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            height: win.barH
            spacing: 14

            // clock
            Item {
                width: clk.implicitWidth + 8; height: parent.height
                Row {
                    id: clk
                    anchors.verticalCenter: parent.verticalCenter
                    x: 6
                    spacing: 8
                    Roll { text: Qt.formatDateTime(Ui.now, Ui.clockFmt) }
                    Txt { visible: Ui.cfg.showDate; text: Anime.text ? Ui.now.getDate() + "日(" + Anime.weekday + ")" : Qt.formatDateTime(Ui.now, "ddd d"); color: Theme.dim; weight: 500; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Ui.toggle("today") }
            }

            // workspaces
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5
                Repeater {
                    model: ScriptModel { objectProp: "id"; values: Niri.workspacesOn(win.output) }
                    Rectangle {
                        id: dot
                        required property var modelData
                        readonly property bool here: modelData.is_active
                        readonly property bool has: modelData.active_window_id !== null
                        width: here ? 26 : 9; height: here ? 22 : 9; radius: Theme.r(height / 2)
                        anchors.verticalCenter: parent.verticalCenter
                        color: here ? Theme.accentSoft : has ? Theme.dim : Theme.line
                        Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                        Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        Txt { anchors.centerIn: parent; visible: dot.here; text: dot.modelData.name || Anime.num(dot.modelData.idx); font.pixelSize: Theme.small; weight: 750; color: Theme.inkSoft }
                        MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: dot.here ? Niri.action("ToggleOverview") : Niri.focusWorkspace(dot.modelData.id) }
                    }
                }
            }

            Filmstrip { id: film; anchors.verticalCenter: parent.verticalCenter; output: win.output; outputWidth: win.width }

            // music
            Item {
                visible: Ui.player !== null
                width: 32; height: 32
                anchors.verticalCenter: parent.verticalCenter
                Rounded {
                    id: disc
                    anchors.fill: parent; radius: Theme.r(16); decode: 64
                    source: Ui.player ? Ui.player.trackArtUrl : ""
                    Ico { anchors.centerIn: parent; cp: 0xF075A; size: 16; visible: disc.img.status !== Image.Ready; color: Theme.accent }
                    Rectangle { anchors.centerIn: parent; width: 7; height: 7; radius: 4; color: Theme.surface; visible: disc.img.status === Image.Ready }
                }
                Rectangle { anchors.fill: parent; anchors.margins: -2; radius: Theme.r(18); color: "transparent"; border.width: 2; border.color: Theme.accent; opacity: Ui.playing ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.RightButton) Ui.player.togglePlaying(); else Ui.toggle("media"); } }
            }

            // tray
            Row {
                id: trayRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                visible: items.length > 0
                // Passive means the app has nothing to show right now; the network and
                // Bluetooth applets repeat what the strip already shows
                readonly property var items: SystemTray.items.values.filter(i => !Ui.cfg.tidyTray || i.status !== Status.Passive && !/nm-applet|blueman/i.test(i.id + " " + i.title))
                Repeater {
                    model: ScriptModel { values: trayRow.items }
                    IconImage {
                        id: ti
                        required property var modelData
                        implicitSize: 17
                        source: modelData.icon
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -3
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: (m) => {
                                if (m.button === Qt.MiddleButton) ti.modelData.secondaryActivate();
                                else if (m.button === Qt.RightButton || ti.modelData.onlyMenu) { let p = ti.mapToItem(null, 0, 0); ti.modelData.display(win, p.x, p.y - 8); }
                                else ti.modelData.activate();
                            }
                        }
                    }
                }
            }

            // phone
            Item {
                visible: Ui.cfg.showPhone && Mobile.here
                width: 20; height: parent.height
                Ico { anchors.centerIn: parent; cp: Mobile.d.charging ? 0xF0E1D : 0xF011C; size: 18; color: Mobile.charge >= 0 && Mobile.charge <= 15 ? Theme.bad : Theme.text }
                Rectangle { visible: Mobile.notes.length > 0; x: 14; y: 14; width: 7; height: 7; radius: 4; color: Theme.warm }
                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: Ui.toggle("phone") }
            }

            // status
            Item {
                width: st.implicitWidth + 8; height: parent.height
                Row {
                    id: st
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Rectangle { visible: Notes.unread > 0; width: ur.implicitWidth + 12; height: 20; radius: Theme.r(10); color: Theme.warm; anchors.verticalCenter: parent.verticalCenter; Txt { id: ur; anchors.centerIn: parent; text: Notes.unread; font.pixelSize: Theme.small; weight: 750; color: Theme.inkWarm } }
                    Ico { visible: Ui.cfg.dnd; cp: 0xF009B; size: 16; color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                    Ico { visible: Ui.caffeine; cp: 0xF0176; size: 16; color: Theme.warm; anchors.verticalCenter: parent.verticalCenter }
                    Ico { visible: Ui.muted; cp: 0xF0581; size: 17; color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                    Ico { visible: Bluetooth.devices.values.some(d => d.connected); cp: 0xF02CB; size: 16; color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                    Ico { cp: Networking.devices.values.some(d => d.connected) ? 0xF05A9 : 0xF05AA; size: 17; color: Networking.devices.values.some(d => d.connected) ? Theme.text : Theme.bad; anchors.verticalCenter: parent.verticalCenter }
                    // battery: the pill fills up
                    Rectangle {
                        visible: Ui.hasBattery
                        width: 40; height: 20; radius: 7; color: Theme.cardHi
                        anchors.verticalCenter: parent.verticalCenter
                        ClippingRectangle {
                            anchors.fill: parent; radius: 7; color: "transparent"
                            Rectangle { height: parent.height; width: parent.width * Ui.percent / 100; color: Ui.charging ? Theme.warm : Ui.percent <= 15 ? Theme.bad : Theme.accent }
                        }
                        Txt { anchors.centerIn: parent; text: Ui.percent; font.pixelSize: 11; weight: 800; color: Ui.percent > 45 ? (Ui.charging ? Theme.inkWarm : Theme.inkAccent) : Theme.text }
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: Ui.toggle("control")
                    onWheel: (w) => { if (Ui.sink && Ui.sink.audio) Ui.sink.audio.volume = Math.max(0, Math.min(1, Ui.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05))); }
                }
            }
        }
    }

    // --- anime mode: cat ears on the strip, and a speech bubble
    component Ear: Item {
        id: ear
        property bool west: true
        width: 34; height: 21; visible: Anime.ears && !Ui.greeting; y: island.y - height + 1.5
        transform: Rotation { id: tw; origin.x: 17; origin.y: 21 }
        Shape {
            anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
            transform: Scale { origin.x: 17; xScale: ear.west ? 1 : -1 }
            ShapePath { strokeWidth: -1; fillColor: Theme.alpha(Theme.surface, Math.min(1, Theme.glass + 0.2)); PathSvg { path: "M0 21 C3 14 3 7 4 2 Q5 -1 8 1 C18 6 28 13 34 21 Z" } }
            ShapePath { strokeWidth: -1; fillColor: Theme.accent; PathSvg { path: "M7 20 C8 15 8 11 8.6 7 C15 11 20 15 24 20 Z" } }
        }
        SequentialAnimation { id: twitch; loops: 2
            NumberAnimation { target: tw; property: "angle"; to: ear.west ? -11 : 11; duration: 70 }
            NumberAnimation { target: tw; property: "angle"; to: 0; duration: 130 } }
        Timer { running: ear.visible && win.shown; interval: 5000; repeat: true; onTriggered: { interval = 4000 + Math.random() * 9000; twitch.restart(); } }
    }
    Ear { x: island.x + 20 }
    Ear { west: false; x: island.x + island.width - 54 }
    Bubble { who: "strip"; visible: opacity > 0 && Anime.chibi && buddy.visible && win.shown; x: Math.max(8, Math.min(win.width - width - 8, buddy.x + buddy.width / 2 - width / 2)); y: buddy.y - height - 6 }

    // window title on hover
    Rectangle {
        visible: opacity > 0
        opacity: film.hoverTitle !== "" && !win.open && Ui.osd === "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        anchors.horizontalCenter: parent.horizontalCenter
        y: island.y - (Anime.chibi ? 100 : 58)
        width: Math.min(520, tip.implicitWidth + 28); height: 32; radius: Theme.r(16)
        color: Theme.alpha(Theme.solidCard, 0.94)
        Txt { id: tip; property string keep: ""; anchors { fill: parent; leftMargin: 14; rightMargin: 14 } text: keep }
        Connections { target: film; function onHoverTitleChanged() { if (film.hoverTitle !== "") tip.keep = film.hoverTitle; } }
    }

    IdleInhibitor { window: win; enabled: Ui.caffeine }
}
