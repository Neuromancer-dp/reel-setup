import QtQuick
import QtQuick.Controls.Basic
import Framecraft
// A big look at one thing, over the folder. Esc goes back
FocusScope {
    id: v
    required property var win
    property var pane: null
    property var f: null
    property var info: ({})
    property real zoom: 1
    visible: opacity > 0; opacity: f ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    readonly property bool pic: f !== null && f.kind === "image"
    function show(p, i) { const g = p.model.at(i); if (!g.path) return; pane = p; f = g; info = {}; zoom = 1; Sys.peek(g.path); forceActiveFocus(); }
    function close() { if (!f) return; f = null; pane.grab(); }
    function step(d) {
        const m = pane.model; let i = m.indexOf(f.path); if (i < 0) return;
        for (i += d; i >= 0 && i < m.count; i += d) { const g = m.at(i); if (!g.isDir && (!pic || g.kind === "image")) { pane.pick(i, ""); show(pane, i); return; } }
    }
    function zoomTo(z, x, y) { z = Math.max(1, Math.min(12, z)); const k = z / zoom, cx = (fl.contentX + x) * k - x, cy = (fl.contentY + y) * k - y; zoom = z; fl.contentX = Math.max(0, Math.min(cx, fl.contentWidth - fl.width)); fl.contentY = Math.max(0, Math.min(cy, fl.contentHeight - fl.height)); }
    Connections { target: Sys; enabled: v.f !== null; function onPeeked(p, i) { if (v.f && v.f.path === p) v.info = i; } }
    Keys.onPressed: (e) => { e.accepted = true; switch (e.key) { case Qt.Key_Escape: case Qt.Key_Space: case Qt.Key_Backspace: close(); break; case Qt.Key_Left: case Qt.Key_Up: step(-1); break; case Qt.Key_Right: case Qt.Key_Down: step(1); break; case Qt.Key_Plus: case Qt.Key_Equal: zoomTo(zoom * 1.4, fl.width / 2, fl.height / 2); break; case Qt.Key_Minus: zoomTo(zoom / 1.4, fl.width / 2, fl.height / 2); break; case Qt.Key_0: zoomTo(1, 0, 0); break; case Qt.Key_Delete: { const p = f.path; close(); pane.model.selectPaths([p]); pane.remove(false); break; } case Qt.Key_Return: Desk.open([f.path]) || win.openWith([f.path]); break; default: e.accepted = false; } }
    Rectangle { anchors.fill: parent; color: Theme.alpha(Theme.bg, 0.93) }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true; onClicked: (m) => { if (m.button === Qt.BackButton || m.button === Qt.LeftButton && !v.pic) v.close(); } }
    Item {
        anchors { fill: parent; topMargin: 60; bottomMargin: 14; leftMargin: 14; rightMargin: 14 }
        Flickable {
            id: fl
            visible: v.pic
            anchors.fill: parent; clip: true; contentWidth: width * v.zoom; contentHeight: height * v.zoom; boundsBehavior: Flickable.StopAtBounds; interactive: v.zoom > 1
            Image { id: small; anchors.fill: big; fillMode: Image.PreserveAspectFit; visible: big.status !== Image.Ready && !moving.visible; source: v.pic ? "image://thumb/" + encodeURIComponent(v.f.path) + "?" + v.f.mtime : ""; sourceSize: Qt.size(256, 256); asynchronous: true; cache: false }
            Image { id: big; readonly property bool anim: v.f !== null && /\.(gif|webp|apng)$/i.test(v.f.name); width: fl.contentWidth; height: fl.contentHeight; fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false; mipmap: true; visible: !moving.visible; property int want: v.zoom > 1.5 ? 4096 : 2048; source: v.pic ? "image://thumb/" + encodeURIComponent(v.f.path) + "?" + v.f.mtime : ""; sourceSize: Qt.size(want, want); retainWhileLoading: true }
            AnimatedImage { id: moving; visible: v.pic && big.anim && frameCount > 1; anchors.fill: big; fillMode: Image.PreserveAspectFit; source: v.pic && big.anim ? "file://" + v.f.path.split("/").map(encodeURIComponent).join("/") : ""; cache: false }
            MouseArea { width: fl.contentWidth; height: fl.contentHeight; onDoubleClicked: (m) => v.zoomTo(v.zoom > 1 ? 1 : 2.5, m.x - fl.contentX, m.y - fl.contentY); onWheel: (w) => v.zoomTo(v.zoom * (w.angleDelta.y > 0 ? 1.2 : 1 / 1.2), w.x - fl.contentX, w.y - fl.contentY); onClicked: (m) => { const x = m.x - fl.contentX; if (v.zoom === 1 && Math.abs(x - fl.width / 2) > (big.paintedWidth / 2 || fl.width / 2)) v.close(); } }
        }
        Rectangle {
            visible: !v.pic && v.f !== null && (v.info.text || "") !== ""
            anchors.centerIn: parent; width: Math.min(parent.width, 940); height: parent.height; radius: Theme.r(20); color: Theme.surface
            Flickable { id: tf; anchors.fill: parent; anchors.margins: 22; contentHeight: te.height; clip: true; acceptedButtons: Qt.NoButton; ScrollBar.vertical: Bar {}
                TextEdit { id: te; width: tf.width - 14; readOnly: true; selectByMouse: true; textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap; text: v.f !== null && !v.pic ? (v.info.text || "") + (v.info.more ? "\n\n(only the start is shown)" : "") : ""; color: Theme.text; selectionColor: Theme.accent; selectedTextColor: Theme.inkAccent; font.family: "Hack Nerd Font"; font.pixelSize: 13 } }
        }
        Pic { id: other; visible: !v.pic && v.f !== null && !(v.info.text || ""); anchors.centerIn: parent; readonly property bool doc: got; width: doc ? parent.width : 220; height: doc ? parent.height : 220; path: v.f && !v.pic ? v.f.path : ""; kind: v.f ? v.f.kind : ""; mtime: v.f ? v.f.mtime : 0; ask: 1600 }
    }
    Item {
        width: parent.width; height: 56
        Btn { id: bk; x: 12; anchors.verticalCenter: parent.verticalCenter; plain: true; icon: 0xF004D; tip: "Back (Esc)"; onClicked: v.close() }
        Column { anchors { left: bk.right; leftMargin: 10; right: acts.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            Txt { width: parent.width; text: v.f ? v.f.name : ""; heading: true; weight: 650; font.pixelSize: 15; elide: Text.ElideMiddle }
            Txt { width: parent.width; font.pixelSize: Theme.small; color: Theme.dim; text: (v.info.rows || []).filter(r => ["Dimensions", "Length", "Pages", "Size", "Inside"].includes(r.k)).map(r => r.v).join("  ·  ") }
        }
        Row { id: acts; spacing: 6; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            Btn { visible: v.pic; plain: true; icon: 0xF0142; turn: 180; tip: "Previous"; onClicked: v.step(-1) }
            Btn { visible: v.pic; plain: true; icon: 0xF0142; tip: "Next"; onClicked: v.step(1) }
            Btn { visible: v.pic && Sys.niri; plain: true; icon: 0xF0E09; tip: "Use as wallpaper"; onClicked: { Sys.wallpaper(v.f.path); v.win.toast("Wallpaper changed"); } }
            Btn { visible: v.f !== null && !v.f.isDir; icon: 0xF03CC; label: "Open in app"; onClicked: { if (!Desk.open([v.f.path])) v.win.openWith([v.f.path]); } }
        }
    }
}
