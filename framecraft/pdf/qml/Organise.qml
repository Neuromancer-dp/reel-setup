import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Framecraft
import Framecraft.Pdf
// All the pages at once: choose some, turn them, take them out, move them, add more
Item {
    id: o
    required property var view
    readonly property var doc: view.doc
    property var chosen: []
    property int moving: -1
    property int target: -1
    property int anchor: -1
    onVisibleChanged: if (visible) { chosen = [view.cur]; anchor = view.cur; Qt.callLater(() => gv.positionViewAtIndex(view.cur, GridView.Contain)); }
    function has(i) { return chosen.includes(i); }
    function click(i, mods) {
        if (mods & Qt.ShiftModifier && anchor >= 0) { const a = Math.min(anchor, i), b = Math.max(anchor, i), l = []; for (let x = a; x <= b; ++x) l.push(x); chosen = l; }
        else if (mods & Qt.ControlModifier) { chosen = has(i) ? chosen.filter(x => x !== i) : chosen.concat([i]); anchor = i; }
        else { chosen = [i]; anchor = i; }
    }
    function sorted() { return chosen.slice().sort((a, b) => a - b); }
    Connections { target: o.doc; function onChanged() { o.chosen = o.chosen.filter(i => i < o.doc.pages); } }

    Row {
        id: bar
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 4 }
        spacing: 6; height: 40
        Txt { height: 36; rightPadding: 8; color: Theme.dim; text: o.chosen.length === 1 ? "Page " + (o.chosen[0] + 1) : o.chosen.length + " pages chosen" }
        Btn { icon: 0xF0465; tip: "Turn left"; enabled: o.chosen.length > 0; onClicked: o.doc.rotate(o.chosen, -90) }
        Btn { icon: 0xF0467; tip: "Turn right"; enabled: o.chosen.length > 0; onClicked: o.doc.rotate(o.chosen, 90) }
        Btn { icon: 0xF0A7A; tip: "Take out"; enabled: o.chosen.length > 0 && o.chosen.length < o.doc.pages; onClicked: { o.doc.removePages(o.chosen); o.chosen = []; } }
        Btn { icon: 0xF0207; label: "Save as a new PDF"; enabled: o.chosen.length > 0; onClicked: o.view.exportPages(o.sorted()) }
        Rectangle { width: 1; height: 22; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
        Btn { icon: 0xF0415; label: "Blank page"; onClicked: { const at = o.chosen.length ? Math.max(...o.chosen) + 1 : o.doc.pages; o.doc.addBlank(at); o.chosen = [at]; } }
        Btn { icon: 0xF0219; label: "Add a file"; onClicked: add.open() }
        Btn { label: "Done"; on: true; onClicked: o.view.organise = false }
    }
    GridView {
        id: gv
        anchors { top: bar.bottom; topMargin: 14; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        readonly property int cols: Math.max(1, Math.floor((o.width - 40) / 200))
        width: cols * 200; cellWidth: 200; cellHeight: 260; clip: true; boundsBehavior: Flickable.StopAtBounds; bottomMargin: 40
        ScrollBar.vertical: Bar {}
        model: o.doc.ready ? o.doc.pages : 0
        delegate: Item {
            id: cell
            required property int index
            width: 200; height: 260
            readonly property size s: { o.doc.rev; return o.doc.sizes[index] || Qt.size(612, 792); }
            readonly property real f: Math.min(160 / s.width, 210 / s.height)
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 184; height: 226; radius: Theme.r(14)
                color: o.has(cell.index) ? Theme.alpha(Theme.accent, 0.28) : cma.containsMouse ? Theme.hover : "transparent" }
            Rectangle { visible: o.target === cell.index && o.moving >= 0 && o.moving !== cell.index; x: o.moving > cell.index ? 2 : parent.width - 5; y: 14; width: 4; height: 210; radius: 2; color: Theme.accent }
            Rectangle {
                id: thumb
                anchors.horizontalCenter: parent.horizontalCenter; y: 14 + (210 - height) / 2
                width: cell.s.width * cell.f; height: cell.s.height * cell.f; color: "white"
                opacity: o.moving === cell.index ? 0.4 : 1
                PdfPage { anchors.fill: parent; doc: o.doc; page: cell.index }
            }
            Txt { anchors.horizontalCenter: parent.horizontalCenter; y: 234; font.pixelSize: 12; weight: o.has(cell.index) ? 650 : 450; color: o.has(cell.index) ? Theme.text : Theme.dim; text: cell.index + 1 }
            MouseArea {
                id: cma; anchors.fill: parent; hoverEnabled: true
                property point from; property bool drag: false
                onPressed: (m) => { from = Qt.point(m.x, m.y); drag = false; }
                onPositionChanged: (m) => {
                    if (!pressed) return;
                    if (!drag && Math.hypot(m.x - from.x, m.y - from.y) > 10) { drag = true; o.moving = cell.index; }
                    if (drag) { const p = mapToItem(gv.contentItem, m.x, m.y); const i = gv.indexAt(p.x, p.y); if (i >= 0) o.target = i; }
                }
                onReleased: { if (drag && o.target >= 0 && o.target !== o.moving) { const t = o.target; o.doc.movePage(o.moving, t); o.chosen = [t]; o.anchor = t; } o.moving = -1; o.target = -1; drag = false; }
                onClicked: (m) => { if (!drag) o.click(cell.index, m.modifiers); }
                onDoubleClicked: { o.view.organise = false; o.view.goPage(cell.index); }
            }
        }
    }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_A && e.modifiers & Qt.ControlModifier) { const l = []; for (let i = 0; i < doc.pages; ++i) l.push(i); chosen = l; e.accepted = true; }
        else if (e.key === Qt.Key_Delete && chosen.length && chosen.length < doc.pages) { doc.removePages(chosen); chosen = []; e.accepted = true; }
    }
    FileDialog { id: add; title: "Add pages from"; nameFilters: ["PDFs and pictures (*.pdf *.png *.jpg *.jpeg *.webp *.tif *.tiff *.bmp)"]; fileMode: FileDialog.OpenFiles
        currentFolder: "file://" + o.doc.path.slice(0, o.doc.path.lastIndexOf("/"))
        onAccepted: {
            let at = o.chosen.length ? Math.max(...o.chosen) + 1 : o.doc.pages, n = 0;
            for (const f of Sys.local(selectedFiles)) { const k = o.doc.insertFile(at, f); at += k; n += k; }
            if (n) o.view.toast(n === 1 ? "Added 1 page" : "Added " + n + " pages");
        } }
}
