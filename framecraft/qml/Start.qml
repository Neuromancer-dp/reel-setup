import QtQuick
import QtQuick.Controls.Basic
import Framecraft
// The page the app opens on: drives and how full they are, then your folders
Item {
    id: s
    required property var pane
    required property var win
    readonly property var drives: [{ name: "This laptop", kind: "disk", path: "/", id: "", eject: false }].concat(Desk.drives)
    function look() { if (visible) Sys.weigh(drives.map(d => d.path).filter(p => p)); }
    onVisibleChanged: look()
    onDrivesChanged: look()
    Component.onCompleted: look()
    Timer { interval: 10000; repeat: true; running: s.visible && s.win.active; onTriggered: s.look() }
    Connections { target: Ops; function onFinished() { s.look(); } }
    // the empty parts: same mouse buttons as in a folder
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: (m) => { s.pane.grab(); s.pane.activated(); if (m.button === Qt.BackButton) s.pane.goBack(); else if (m.button === Qt.ForwardButton) s.pane.goAhead(); } }

    component Card: Rectangle {
        id: c
        property string path; property string dev; property bool pin: false; property bool eject: false
        signal mount()
        radius: Theme.r(20)
        color: da.containsDrag ? Theme.alpha(Theme.accent, 0.4) : ma.containsMouse ? Theme.cardHi : Theme.card
        scale: ma.pressed ? 0.98 : 1
        readonly property bool hot: da.containsDrag || ma.containsMouse
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Behavior on scale { NumberAnimation { duration: Theme.fast } }
        MouseArea {
            id: ma
            anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton | Qt.BackButton | Qt.ForwardButton
            onPressed: { s.pane.grab(); s.pane.activated(); }
            onClicked: (m) => { if (m.button === Qt.BackButton) s.pane.goBack(); else if (m.button === Qt.ForwardButton) s.pane.goAhead(); else if (m.button === Qt.RightButton) { ctx.c = c; ctx.popup(); } else if (!c.path) Desk.mount(c.dev); else if (m.button === Qt.MiddleButton) s.win.newTab(c.path, true); else s.pane.go(c.path); }
        }
        DropArea { id: da; anchors.fill: parent; keys: ["text/uri-list"]; enabled: c.path !== "" && c.path !== "/"; onDropped: (d) => { const u = Array.from(d.urls), i = Sys.dragging, to = c.path; d.accept(Qt.CopyAction); Qt.callLater(() => s.pane.take(u, to, i)); } }
    }
    component Head: Txt { heading: true; font.pixelSize: 17; weight: 680; height: 30 }
    Pop {
        id: ctx
        property var c: null
        Act { text: ctx.c && !ctx.c.path ? "Connect" : "Open"; cp: 0xF0770; onTriggered: if (ctx.c.path) s.pane.go(ctx.c.path); else Desk.mount(ctx.c.dev) }
        Act { text: "Open in new tab"; cp: 0xF0415; enabled: !!ctx.c && ctx.c.path !== ""; onTriggered: s.win.newTab(ctx.c.path) }
        Act { text: "Open beside this one"; cp: 0xF10AB; enabled: !!ctx.c && ctx.c.path !== ""; onTriggered: s.win.beside(ctx.c.path) }
        Act { shown: ctx.c?.pin ?? false; text: "Unpin"; cp: 0xF0403; onTriggered: s.win.pin(ctx.c.path) }
        Act { shown: ctx.c?.eject ?? false; text: "Eject safely"; cp: 0xF01EA; onTriggered: Desk.eject(ctx.c.dev) }
        Act { text: "Details"; cp: 0xF02FD; enabled: !!ctx.c && ctx.c.path !== "" && ctx.c.path !== "/"; onTriggered: s.win.props([ctx.c.path]) }
    }
    Flickable {
        id: fl
        anchors.fill: parent; anchors.margins: 14
        contentHeight: col.height; clip: true; acceptedButtons: Qt.NoButton; boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Bar {}
        Column {
            id: col
            width: fl.width - 12; spacing: 10
            Head { text: "Drives" }
            Grid {
                id: dg
                width: parent.width; spacing: 12; columns: Math.max(1, Math.floor(width / 330))
                Repeater {
                    model: s.drives
                    Card {
                        id: d
                        required property var modelData
                        readonly property var room: Sys.space[modelData.path] || null
                        readonly property real full: room && room.total ? room.used / room.total : 0
                        path: modelData.path; dev: modelData.id; eject: modelData.eject
                        width: Math.min(460, (dg.width - (dg.columns - 1) * 12) / dg.columns); height: 112
                        Rectangle { id: badge; x: 16; y: 16; width: 44; height: 44; radius: Theme.r(14); color: Theme.alpha(Theme.accent, 0.22); Ico { anchors.centerIn: parent; size: 24; cp: Theme.placeIcons[d.modelData.kind] || 0xF02CA; color: Theme.accent } }
                        Txt { x: 74; y: 16; width: parent.width - 74 - (d.eject ? 50 : 16); height: 22; text: d.modelData.name; font.pixelSize: 15; weight: 650 }
                        Txt { x: 74; y: 39; width: parent.width - 74 - (d.eject ? 50 : 16); height: 20; font.pixelSize: 13; color: Theme.dim; text: !d.path ? "Not connected, click to open" : d.room ? Sys.sizeText(d.room.free) + " free of " + Sys.sizeText(d.room.total) : "" }
                        Rectangle {
                            visible: d.path !== ""; x: 16; y: 76; width: parent.width - 32; height: 10; radius: Theme.r(5); color: Theme.alpha(Theme.faint, 0.28)
                            Rectangle { height: parent.height; radius: parent.radius; width: d.room ? Math.max(height, parent.width * d.full) : 0; color: d.full > 0.9 ? Theme.bad : Theme.accent; Behavior on width { NumberAnimation { duration: 500 * Theme.speed; easing.type: Easing.OutCubic } } }
                        }
                        Txt { visible: d.room !== null && d.path !== ""; x: 16; y: 90; height: 16; font.pixelSize: 11; color: d.full > 0.9 ? Theme.bad : Theme.faint; text: d.room ? Sys.sizeText(d.room.used) + " used, " + Math.round(d.full * 100) + "%" : "" }
                        Btn { visible: d.eject; plain: true; icon: 0xF01EA; tip: "Eject safely"; anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 14 } onClicked: Desk.eject(d.dev) }
                    }
                }
            }
            Item { width: 1; height: 6 }
            Head { text: "Folders" }
            Grid {
                id: fg
                readonly property var items: Sys.places().map(p => ({ name: p.name, path: p.path, pin: false })).concat((Conf.all.pins || []).map(p => ({ name: p.split("/").pop() || "System", path: p, pin: true })))
                width: parent.width; spacing: 12; columns: Math.max(1, Math.floor(width / 200))
                Repeater {
                    model: fg.items
                    Card {
                        id: f
                        required property var modelData
                        path: modelData.path; pin: modelData.pin
                        width: (fg.width - (fg.columns - 1) * 12) / fg.columns; height: 68
                        Folder { x: 14; width: 44; height: 44; anchors.verticalCenter: parent.verticalCenter; open: f.hot; glyph: { const p = Sys.places().find(x => x.path === f.path); return p ? Theme.placeIcons[p.icon] : 0; } }
                        Txt { x: 70; height: parent.height; width: parent.width - 82; text: f.modelData.name; weight: 600 }
                    }
                }
            }
        }
    }
}
