import QtQuick
import QtQuick.Controls.Basic
import Framecraft
Item {
    id: v
    required property var win
    readonly property var pane: win.pane
    readonly property int n: pane ? pane.model.selectedCount : 0
    property var f: null
    property var info: ({})
    property string size
    function look() {
        const s = pane ? pane.chosen() : [];
        const g = s.length === 1 ? pane.model.at(pane.model.indexOf(s[0])) : null;
        if (g && f && g.path === f.path && g.mtime === f.mtime) return;
        f = g && g.path ? g : null; info = {}; size = "";
        if (f) Sys.peek(f.path);
        if (visible && (f && f.isDir || s.length > 1)) Sys.measure(s); else Sys.stopMeasuring();
    }
    Timer { id: soon; interval: 90; onTriggered: v.look() }
    onPaneChanged: soon.restart()
    onVisibleChanged: if (visible) { f = null; soon.restart(); }
    Connections { target: v.visible && v.pane ? v.pane.model : null; function onSelectionChanged() { soon.restart(); } function onLoaded() { soon.restart(); } }
    Connections { target: Sys; enabled: v.visible; function onPeeked(p, i) { if (v.f && v.f.path === p) v.info = i; } function onMeasured(p, b, files, dirs, done) { const s = v.pane.chosen(); if (p.length === s.length && p[0] === s[0]) v.size = Sys.sizeText(b) + ", " + files.toLocaleString(Qt.locale(), "f", 0) + " file" + (files === 1 ? "" : "s") + (done ? "" : "…"); } }
    Flickable {
        anchors.fill: parent; anchors.margins: 14; contentHeight: col.height; clip: true; acceptedButtons: Qt.NoButton; boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Bar { anchors.right: parent ? parent.right : undefined; anchors.rightMargin: -11 }
        Column {
            id: col
            width: parent.width; spacing: 12
            Rectangle {
                visible: v.f !== null
                width: parent.width; height: txt.visible ? Math.max(120, Math.min(420, txt.height + 24)) : width * 0.86; radius: Theme.r(18); color: Theme.alpha(Theme.bg, 0.4); clip: true
                Pic { visible: !txt.visible; anchors.fill: parent; anchors.margins: v.f && v.f.kind === "folder" ? parent.width * 0.24 : pic.got ? 8 : parent.width * 0.22; id: pic; path: v.f ? v.f.path : ""; kind: v.f ? v.f.kind : ""; mtime: v.f ? v.f.mtime : 0; ask: 512 }
                Text { id: txt; visible: (v.info.text || "") !== ""; x: 14; y: 12; width: parent.width - 28; text: (v.info.text || "").slice(0, 3000); textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere; maximumLineCount: 26; elide: Text.ElideRight; font.family: "Hack Nerd Font"; font.pixelSize: 11; lineHeight: 1.15; color: Theme.dim }
                MouseArea { anchors.fill: parent; onClicked: v.win.viewer.show(v.pane, v.pane.model.indexOf(v.f.path)) }
            }
            Txt { visible: v.f !== null; width: parent.width; text: v.f ? v.f.name : ""; heading: true; font.pixelSize: 17; weight: 680; wrapMode: Text.WrapAnywhere; maximumLineCount: 4 }
            Row { visible: v.f !== null && !v.pane.trash; spacing: 8
                Btn { label: "Open"; on: true; onClicked: v.pane.openChosen() }
                Btn { icon: 0xF03CC; tip: "Open with…"; visible: v.f !== null && !v.f.isDir; onClicked: v.win.openWith([v.f.path]) }
                Btn { icon: 0xF0208; tip: "Quick look (Space)"; onClicked: v.win.viewer.show(v.pane, v.pane.model.indexOf(v.f.path)) }
                Btn { icon: 0xF02FD; tip: "All details"; onClicked: v.win.props([v.f.path]) }
            }
            Column { visible: v.f !== null; width: parent.width; spacing: 9
                Fact { visible: v.f !== null && v.f.isDir; k: "Size"; val: v.size || "Counting…" }
                Repeater { model: v.info.rows || []; Fact { required property var modelData; k: modelData.k; val: modelData.v } }
                Fact { visible: v.f !== null && v.f.where !== ""; k: v.pane && v.pane.trash ? "Was at" : "In"; val: v.f ? v.f.where.replace(Sys.home, "~") : "" }
            }
            // notes pinned to this
            Column {
                id: pinned; visible: v.f !== null && !v.pane.trash; width: parent.width; spacing: 6; topPadding: 4
                readonly property var list: { Notes.all; return v.f ? Notes.pinnedTo(v.f.path) : []; }
                Item { width: parent.width; height: 28
                    Txt { anchors.verticalCenter: parent.verticalCenter; text: pinned.list.length ? "Notes" : ""; weight: 650; color: Theme.dim; font.pixelSize: Theme.small }
                    Btn { anchors { right: parent.right; verticalCenter: parent.verticalCenter } implicitHeight: 28; plain: true; icon: 0xF039D; label: pinned.list.length ? "" : "Add a note"; tip: "A note pinned to this"; onClicked: Notes.openNew(v.f.path) } }
                Repeater { model: pinned.list
                    Rectangle { required property var modelData; width: pinned.width; height: nc.height + 18; radius: Theme.r(14); color: na.containsMouse ? Theme.cardHi : Theme.card
                        Column { id: nc; x: 12; y: 9; width: parent.width - 24; spacing: 2
                            Txt { width: parent.width; text: modelData.title; weight: 600 }
                            Txt { width: parent.width; visible: text !== ""; text: modelData.preview; color: Theme.dim; font.pixelSize: Theme.small; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight } }
                        MouseArea { id: na; anchors.fill: parent; hoverEnabled: true; onClicked: Notes.open(modelData.path) } } }
            }
            Column { visible: v.f === null; width: parent.width; spacing: 10; topPadding: 60
                Ico { anchors.horizontalCenter: parent.horizontalCenter; size: 44; cp: v.n > 1 ? 0xF018F : 0xF0208; color: Theme.alpha(Theme.faint, 0.6) }
                Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; heading: v.n > 1; font.pixelSize: v.n > 1 ? 18 : 14; weight: 600; color: v.n > 1 ? Theme.text : Theme.dim; wrapMode: Text.Wrap; text: v.n > 1 ? v.n + " selected" : "Pick something to see it here" }
                Txt { visible: v.n > 1; width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.dim; text: v.size }
            }
        }
    }
}
