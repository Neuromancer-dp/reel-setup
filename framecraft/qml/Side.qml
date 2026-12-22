import QtQuick
import QtQuick.Controls.Basic
import Framecraft
Item {
    id: side
    required property var win
    readonly property string at: win.pane ? win.pane.path : ""
    component Place: Rectangle {
        id: p
        property int cp: 0; property string label; property string path; property bool eject: false; property bool pin: false; property string dev; property bool bin: false
        readonly property bool on: path !== "" && side.at === path
        width: parent ? parent.width : 0; height: 34; radius: Theme.r(12)
        color: da.containsDrag ? Theme.alpha(Theme.accent, 0.45) : on ? Theme.alpha(Theme.accent, 0.24) : ma.containsMouse ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Ico { x: 10; height: parent.height; cp: p.cp; size: 18; color: p.on ? Theme.accent : Theme.dim }
        Txt { x: 38; height: parent.height; width: parent.width - x - (ej.visible ? 34 : 8); text: p.label; weight: p.on ? 640 : 520 }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: (m) => { if (m.button === Qt.RightButton) { ctx.p = p; ctx.popup(); } else if (p.path === "") Desk.mount(p.dev); else if (m.button === Qt.MiddleButton) side.win.newTab(p.path, true); else side.win.pane.go(p.path); } }
        Btn { id: ej; visible: p.eject; plain: true; implicitHeight: 28; icon: 0xF01EA; iconSize: 15; tip: "Eject safely"; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } onClicked: Desk.eject(p.dev) }
        DropArea { id: da; anchors.fill: parent; keys: ["text/uri-list"]; enabled: p.path !== "" && p.path !== "recent://" && p.path !== "pc://"; onDropped: (d) => { const u = Array.from(d.urls), i = Sys.dragging; d.accept(Qt.CopyAction); Qt.callLater(() => side.win.pane.take(u, p.path, i)); } }
    }
    component Head: Txt { property bool first: false; height: first ? 26 : 38; leftPadding: 12; bottomPadding: 4; verticalAlignment: Text.AlignBottom; font.pixelSize: 11; weight: 650; color: Theme.faint }
    Pop { id: ctx; property var p
        Act { text: "Open in new tab"; cp: 0xF0415; enabled: !!ctx.p && ctx.p.path !== ""; onTriggered: side.win.newTab(ctx.p.path) }
        Act { text: "Open beside this one"; cp: 0xF10AB; enabled: !!ctx.p && ctx.p.path !== ""; onTriggered: side.win.beside(ctx.p.path) }
        Act { shown: ctx.p?.pin ?? false; text: "Unpin"; cp: 0xF0403; onTriggered: side.win.pin(ctx.p.path) }
        Act { shown: ctx.p?.eject ?? false; text: "Eject"; cp: 0xF01EA; onTriggered: Desk.eject(ctx.p.dev) }
        Act { shown: ctx.p?.bin ?? false; text: "Empty trash"; cp: 0xF01B4; danger: true; onTriggered: side.win.emptyTrash() }
    }
    Flickable {
        anchors.fill: parent; contentHeight: col.height; clip: true; acceptedButtons: Qt.NoButton; boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Bar {}
        Column {
            id: col
            width: parent.width; spacing: 1
            Place { cp: 0xF0379; label: "This PC"; path: "pc://" }
            Head { text: "Places" }
            Repeater { model: Sys.places(); Place { required property var modelData; cp: Theme.placeIcons[modelData.icon]; label: modelData.name; path: modelData.path } }
            Place { cp: 0xF0150; label: "Recent"; path: "recent://" }
            Place { cp: 0xF01B4; label: "Trash"; path: "trash://"; bin: true }
            Head { text: "Pinned" }
            Repeater { model: Conf.all.pins || []; Place { required property var modelData; cp: 0xF024B; label: modelData.split("/").pop() || "System"; path: modelData; pin: true } }
            Rectangle {
                width: parent.width; height: 34; radius: Theme.r(12); visible: !(Conf.all.pins || []).length || Sys.dragging
                color: pd.containsDrag ? Theme.alpha(Theme.accent, 0.4) : "transparent"; border.width: 1; border.color: Theme.alpha(Theme.line, pd.containsDrag ? 1 : 0.5)
                Txt { anchors.centerIn: parent; text: "Drop a folder to pin it"; font.pixelSize: Theme.small; color: Theme.faint }
                DropArea { id: pd; anchors.fill: parent; keys: ["text/uri-list"]; onDropped: (d) => { d.accept(Qt.CopyAction); Sys.local(Array.from(d.urls)).filter(p => Sys.isDir(p) && !side.win.pinned(p)).forEach(p => side.win.pin(p)); } }
            }
            Head { text: "Drives" }
            Place { cp: 0xF02CA; label: "This laptop"; path: "/" }
            Repeater { model: Desk.drives; Place { required property var modelData; cp: Theme.placeIcons[modelData.kind] || 0xF02CA; label: modelData.name; path: modelData.path; dev: modelData.id; eject: modelData.eject; opacity: path ? 1 : 0.65 } }
        }
    }
}
