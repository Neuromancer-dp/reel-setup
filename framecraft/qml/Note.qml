import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Window
import Framecraft
// A quick note in its own small window. Saves itself as you type.
Window {
    id: nw
    property string file: ""
    property string pin: ""
    property bool listing: false
    property bool loaded: false
    readonly property string heading: { const l = (body.text.split("\n").find(x => x.trim()) || "").replace(/^(#+|[-*]\s*(\[[ xX]\])?|>)\s*/, "").trim(); return l || "New note"; }
    width: 440; height: 460; minimumWidth: 300; minimumHeight: 240
    visible: true; color: "transparent"
    title: "Quick note · " + heading
    flags: Qt.Window | Qt.FramelessWindowHint

    function load(f) {
        save(); listing = false; loaded = false;
        file = f || Notes.create(); const n = f ? Notes.read(f) : { text: "", pinned: pin };
        body.text = n.text; pin = n.pinned || ""; loaded = true;
        body.forceActiveFocus(); body.cursorPosition = body.length;
    }
    function save() { if (!loaded || !file) return; file = Notes.write(file, body.text, pin); }
    function fresh() { pin = ""; load(""); }
    Component.onCompleted: load(file)
    onClosing: save()
    Timer { id: autosave; interval: 600; onTriggered: nw.save() }
    Shortcut { sequences: ["Ctrl+N"]; onActivated: nw.fresh() }
    Shortcut { sequences: ["Ctrl+W", "Escape"]; onActivated: nw.listing ? nw.listing = false : nw.close() }
    Shortcut { sequences: ["Ctrl+O"]; onActivated: nw.listing = !nw.listing }

    Rectangle {
        id: card
        anchors.fill: parent; radius: Theme.r(22)
        color: Theme.alpha(Theme.surface, Math.min(1, Theme.glass + 0.25)); border.width: 1; border.color: Theme.alpha(Theme.line, 0.6)
        // the top: drag it to move the window
        Item {
            id: top; width: parent.width; height: 48
            MouseArea { anchors.fill: parent; onPressed: nw.startSystemMove(); onDoubleClicked: nw.listing = !nw.listing }
            Ico { id: ni; x: 16; anchors.verticalCenter: parent.verticalCenter; cp: 0xF11D7; size: 18; color: Theme.accent }
            Txt { anchors { left: ni.right; leftMargin: 9; right: acts.left; rightMargin: 6; verticalCenter: parent.verticalCenter } text: nw.listing ? "All notes" : nw.heading; heading: true; weight: 650; color: nw.listing || body.text.trim() ? Theme.text : Theme.dim }
            Row { id: acts; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } spacing: 0
                Btn { plain: true; implicitHeight: 32; icon: 0xF039D; tip: "New note (Ctrl N)"; onClicked: nw.fresh() }
                Btn { plain: !nw.listing; on: nw.listing; implicitHeight: 32; icon: 0xF0279; tip: "All notes (Ctrl O)"; onClicked: nw.listing = !nw.listing }
                Btn { plain: !nw.pin; on: !!nw.pin; implicitHeight: 32; icon: nw.pin ? 0xF0403 : 0xF0931; tip: nw.pin ? "Pinned to " + nw.pin.split("/").pop() : "Pin to a file or folder"; onClicked: pinMenu.popup(this, width - 250, height + 4) }
                Btn { plain: true; implicitHeight: 32; icon: 0xF0156; tip: "Close (Esc)"; onClicked: nw.close() }
            }
        }
        // where it's pinned
        Rectangle {
            id: pinRow; visible: !!nw.pin && !nw.listing
            anchors { top: top.bottom; left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 } height: visible ? 30 : 0; radius: 15; color: Theme.alpha(Theme.accentSoft, 0.7)
            Ico { id: pi; x: 10; anchors.verticalCenter: parent.verticalCenter; cp: Sys.isDir(nw.pin) ? 0xF0256 : Theme.icons[Sys.kind(nw.pin)] || 0xF0214; size: 15; color: Theme.inkSoft }
            Txt { anchors { left: pi.right; leftMargin: 7; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: nw.pin.replace(/^\/home\/[^/]+/, "~"); elide: Text.ElideMiddle; font.pixelSize: Theme.small; color: Theme.inkSoft }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Sys.newWindow(nw.pin) }
        }
        // the note
        ScrollView {
            id: sv; visible: !nw.listing
            anchors { top: pinRow.bottom; topMargin: 4; left: parent.left; right: parent.right; bottom: foot.top; leftMargin: 6; rightMargin: 6 }
            ScrollBar.vertical: Bar {}
            TextArea {
                id: body
                wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; selectByMouse: true; persistentSelection: true
                font.family: Theme.font; font.pixelSize: 15; color: Theme.text; selectionColor: Theme.accent; selectedTextColor: Theme.inkAccent
                placeholderText: "Write something…\n\n# A heading\n- a list\n- [ ] something to do"; placeholderTextColor: Theme.faint
                leftPadding: 12; rightPadding: 12; topPadding: 8; bottomPadding: 12
                background: null
                onTextChanged: if (nw.loaded) autosave.restart()
                // a click on [ ] ticks it
                TapHandler {
                    onTapped: (ev) => {
                        const pos = body.positionAt(ev.position.x, ev.position.y), t = body.text, start = t.lastIndexOf("\n", pos - 1) + 1;
                        const m = /^(\s*[-*]\s\[)( |x|X)\]/.exec(t.slice(start, start + 12));
                        if (m && pos - start <= m[0].length + 1) { const at = start + m[1].length; body.remove(at, at + 1); body.insert(at, m[2] === " " ? "x" : " "); }
                    }
                }
                // Enter carries a list on
                Keys.onReturnPressed: (e) => {
                    const t = text, start = t.lastIndexOf("\n", cursorPosition - 1) + 1, line = t.slice(start, cursorPosition);
                    const m = /^(\s*)([-*+]\s(\[[ xX]\]\s)?|(\d+)\.\s)/.exec(line);
                    if (!m) { e.accepted = false; return; }
                    if (line.trim() === m[0].trim()) { remove(start, cursorPosition); return; }   // an empty item ends the list
                    const next = m[4] ? m[1] + (parseInt(m[4]) + 1) + ". " : m[1] + m[2].replace(/\[[xX]\]/, "[ ]");
                    insert(cursorPosition, "\n" + next);
                }
                NoteMarks { document: body.textDocument; accent: Theme.accent; dim: Theme.faint }
            }
        }
        // every note
        ListView {
            id: all; visible: nw.listing; clip: true
            anchors { top: top.bottom; left: parent.left; right: parent.right; bottom: foot.top; margins: 8 }
            model: Notes.all; spacing: 2; ScrollBar.vertical: Bar {}
            delegate: Rectangle {
                id: nr; required property var modelData
                width: all.width; height: 58; radius: Theme.r(14); color: modelData.path === nw.file ? Theme.accentSoft : na.containsMouse ? Theme.hover : "transparent"
                Column { anchors { left: parent.left; leftMargin: 12; right: nx.left; rightMargin: 6; verticalCenter: parent.verticalCenter } spacing: 2
                    Txt { width: parent.width; text: nr.modelData.title; weight: 600 }
                    Txt { width: parent.width; text: (nr.modelData.pinned ? "📌 " + nr.modelData.pinned.split("/").pop() + "  ·  " : "") + (nr.modelData.preview || Qt.formatDateTime(nr.modelData.mtime, "d MMM, hh:mm")); font.pixelSize: Theme.small; color: Theme.dim } }
                MouseArea { id: na; anchors.fill: parent; hoverEnabled: true; onClicked: nw.load(nr.modelData.path) }
                Btn { id: nx; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } implicitHeight: 30; plain: true; icon: 0xF0A7A; tip: "Move to trash"; opacity: na.containsMouse || hovered ? 1 : 0; property bool hovered: false
                    onClicked: { const p = nr.modelData.path; if (p === nw.file) { nw.loaded = false; body.text = ""; nw.file = ""; } Notes.remove(p); } }
            }
            Txt { anchors.centerIn: parent; visible: !Notes.all.length; color: Theme.dim; text: "No notes yet" }
        }
        // the bottom
        Item {
            id: foot; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 30
            Txt { anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter } font.pixelSize: 11; color: Theme.faint
                text: nw.listing ? Notes.all.length + (Notes.all.length === 1 ? " note" : " notes") + " in " + Notes.folder.replace(/^\/home\/[^/]+/, "~") : body.text.trim() ? "Saved as you type" : "" }
            // resize from the corner
            MouseArea { width: 22; height: 22; anchors { right: parent.right; bottom: parent.bottom } cursorShape: Qt.SizeFDiagCursor; onPressed: nw.startSystemResize(Qt.RightEdge | Qt.BottomEdge) }
        }
    }
    Pop { id: pinMenu; implicitWidth: 250
        Act { text: "Pin to a file…"; cp: 0xF0214; onTriggered: pickFile.open() }
        Act { text: "Pin to a folder…"; cp: 0xF0256; onTriggered: pickDir.open() }
        Act { text: "Show where it's pinned"; cp: 0xF03CC; enabled: !!nw.pin; onTriggered: Sys.newWindow(Sys.isDir(nw.pin) ? nw.pin : nw.pin.slice(0, nw.pin.lastIndexOf("/"))) }
        Act { text: "Unpin"; cp: 0xF0404; enabled: !!nw.pin; onTriggered: { nw.pin = ""; nw.save(); } }
    }
    FileDialog { id: pickFile; onAccepted: { nw.pin = Sys.local([selectedFile])[0]; nw.save(); } }
    FolderDialog { id: pickDir; onAccepted: { nw.pin = Sys.local([selectedFolder])[0]; nw.save(); } }
}
