import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.parts

// Every picture under ~/Pictures, newest first. Shares its thumbnail cache with the old gallery.
FocusScope {
    id: root
    readonly property string script: Quickshell.shellPath("scripts/gallery.py")
    property var items: []              // [path, mtime, size, thumb, state]
    property string dir: ""
    property string base: ""
    property var ready: ({})
    property int rev: 0
    property int todo: 0
    property bool viewing: false
    readonly property var shown: {
        let q = field.text.trim().toLowerCase();
        if (q === "") return items;
        let w = q.split(/\s+/);
        return items.filter(i => { let h = i[0].slice(base.length).toLowerCase(); return w.every(x => h.indexOf(x) >= 0); });
    }
    readonly property var cur: shown[grid.currentIndex] || null
    function opened() { viewing = false; if (Ui.arg !== "") field.text = Ui.arg; grid.forceActiveFocus(); if (!scan.running) scan.running = true; }
    Process {
        id: scan
        command: ["python3", "-I", root.script, "scan"]
        stdout: StdioCollector {
            onStreamFinished: {
                let r; try { r = JSON.parse(text); } catch (e) { return; }
                root.dir = r.thumbDir; root.base = r.root;
                let m = {}; let miss = 0;
                for (let i of r.items) { if (i[4] === 1) m[i[3]] = true; else if (i[4] === 0) miss++; }
                root.ready = m; root.rev++;
                if (r.items.length !== root.items.length || (r.items[0] && root.items[0] && r.items[0][0] !== root.items[0][0])) root.items = r.items;
                if (miss > 0 && !thumbs.running) thumbs.running = true;
            }
        }
    }
    Process {
        id: thumbs
        command: ["nice", "python3", "-I", root.script, "thumbs"]
        stdout: SplitParser { onRead: (l) => { if (l.startsWith("progress ")) { let p = l.split(" "); root.todo = p[2] - p[1]; } else if (l !== "done" && !l.startsWith("fail ")) root.ready[l] = true; } }
        onExited: { root.todo = 0; root.rev++; }
    }
    Timer { running: thumbs.running; interval: 400; repeat: true; onTriggered: root.rev++ }
    function step(d) { let i = grid.currentIndex + d; if (i >= 0 && i < shown.length) grid.currentIndex = i; }
    function name(i) { return i ? i[0].slice(base.length + 1) : ""; }
    function useAsWall() { if (cur) Ui.setWallpaper(cur[0], 0.5, 0.5); }
    Keys.onPressed: (e) => {
        let k = e.key, rowN = Math.floor(grid.width / grid.cellWidth);
        if (k === Qt.Key_Escape && viewing) viewing = false;
        else if (field.input.activeFocus) { if (k === Qt.Key_Down || k === Qt.Key_Return) grid.forceActiveFocus(); else return; }
        else if (k === Qt.Key_Left) step(-1);
        else if (k === Qt.Key_Right) step(1);
        else if (k === Qt.Key_Up && !viewing) step(-rowN);
        else if (k === Qt.Key_Down && !viewing) step(rowN);
        else if (k === Qt.Key_Return || k === Qt.Key_Space) viewing = !viewing;
        else if (k === Qt.Key_W) useAsWall();
        else if (k === Qt.Key_Plus || k === Qt.Key_Equal) view.zoomBy(1.4);
        else if (k === Qt.Key_Minus) view.zoomBy(1 / 1.4);
        else if (k === Qt.Key_Slash) { viewing = false; field.input.forceActiveFocus(); }
        else return;
        e.accepted = true;
    }
    IpcHandler { target: "gallery"; function view(i: int): void { grid.currentIndex = i; root.viewing = true; } function state(): string { return JSON.stringify({ pictures: root.items.length, viewing: root.viewing }); } }
    GridView {
        id: grid
        anchors { fill: parent; bottomMargin: 58 }
        clip: true; focus: true
        cellWidth: width / Math.floor(width / 178); cellHeight: cellWidth
        model: root.shown
        cacheBuffer: 600
        keyNavigationEnabled: false
        delegate: Item {
            id: c
            required property var modelData
            required property int index
            readonly property bool has: { void root.rev; return root.ready[modelData[3]] === true; }
            width: grid.cellWidth; height: grid.cellHeight
            Rectangle { anchors { fill: parent; margins: 1 } radius: Theme.r(18); color: "transparent"; border.width: 3; border.color: Theme.accent; visible: c.GridView.isCurrentItem && grid.activeFocus }
            Image { anchors { fill: parent; margins: 5 } source: c.has ? Ui.fileUrl(root.dir + "/" + c.modelData[3]) : ""; asynchronous: true; sourceSize.width: 200; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 180 } }
                scale: ma.containsMouse ? 1.03 : 1; Behavior on scale { NumberAnimation { duration: 160 } } }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { grid.currentIndex = c.index; grid.forceActiveFocus(); root.viewing = true; } }
        }
    }
    Item {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 48
        Field { id: field; width: 420; hint: "Search names and folders" ; input.onTextChanged: grid.currentIndex = 0 }
        Txt { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } color: Theme.dim; text: root.todo > 0 ? root.todo + " previews to go" : root.shown.length + " pictures" }
    }
    Viewer {
        id: view
        anchors.fill: parent
        open: root.viewing
        source: root.cur ? Ui.fileUrl(root.cur[0]) : ""
        fallback: root.cur ? Ui.fileUrl(root.dir + "/" + root.cur[3]) : ""
        caption: root.name(root.cur)
        onPrev: root.step(-1); onNext: root.step(1); onClosed: root.viewing = false
        Btn { icon: 0xF0147; label: "Copy"; onClicked: Quickshell.execDetached(["sh", "-c", 'wl-copy -t "$(file -b --mime-type -- "$1")" < "$1"', "sh", root.cur[0]]) }
        Btn { icon: 0xF03CC; label: "Open"; onClicked: { Quickshell.execDetached(["xdg-open", root.cur[0]]); Ui.close(); } }
        Btn { icon: 0xF02E9; label: "Set as wallpaper"; on: true; onClicked: root.useAsWall() }
    }
}
