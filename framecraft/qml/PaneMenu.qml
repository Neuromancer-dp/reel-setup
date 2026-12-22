import QtQuick
import QtQuick.Controls.Basic
import Framecraft
Item {
    id: root
    required property var pane
    required property var win
    property var sel: []
    property var one: null
    property var apps: []
    readonly property bool many: sel.length > 1
    readonly property bool any: sel.length > 0
    function at(i) {
        sel = pane.chosen(); one = sel.length === 1 ? pane.model.at(pane.model.indexOf(sel[0])) : null;
        apps = any && !(one && one.isDir) ? Desk.appsFor(sel[0]).slice(0, 7) : [];
        Sys.findPhones();
        const m = pane.trash ? (any ? binned : bin) : any ? item : empty;
        m.popup();
    }
    Instantiator { model: root.apps; delegate: Act { required property var modelData; text: modelData.name; cp: 0xF03CC; onTriggered: Desk.openWith(modelData.id, root.sel) } onObjectAdded: (i, o) => withMenu.insertItem(i, o); onObjectRemoved: (i, o) => withMenu.removeItem(o) }
    Instantiator { model: Sys.phones; delegate: Act { required property var modelData; text: "Send to " + modelData.name; cp: 0xF011C; onTriggered: Sys.toPhone(modelData.id, root.sel) } onObjectAdded: (i, o) => moreMenu.insertItem(i, o); onObjectRemoved: (i, o) => moreMenu.removeItem(o) }
    Pop {
        id: item
        Act { text: root.one && root.one.isDir ? "Open" : root.many ? "Open all" : "Open"; cp: 0xF0770; keys: "Enter"; onTriggered: root.pane.openChosen() }
        Act { shown: root.one !== null && root.one.isDir; text: "Open in new tab"; cp: 0xF0415; onTriggered: root.win.newTab(root.sel[0]) }
        Act { shown: root.one !== null && root.one.isDir; text: "Open beside this one"; cp: 0xF10AB; onTriggered: root.win.beside(root.sel[0]) }
        Pop { id: withMenu; title: "Open with"; property int cp: 0xF03CC; enabled: !(root.one && root.one.isDir); Act { text: "Other app…"; cp: 0xF01D8; onTriggered: root.win.openWith(root.sel) } }
        Act { shown: root.one !== null && !root.one.isDir && (root.one.kind === "exec" || /\.appimage$/i.test(root.one.name)); text: "Run it"; cp: 0xF040A; onTriggered: root.win.run(root.sel[0]) }
        Act { shown: root.pane.model.searching !== "" || root.pane.path === "recent://"; text: "Show in its folder"; cp: 0xF024B; onTriggered: root.pane.go(root.sel[0].slice(0, root.sel[0].lastIndexOf("/")) || "/"), root.pane.waiting = [root.sel[0]] }
        Sep {}
        Act { text: "Cut"; cp: 0xF0190; keys: "Ctrl X"; onTriggered: Sys.put(root.sel, true) }
        Act { text: "Copy"; cp: 0xF018F; keys: "Ctrl C"; onTriggered: Sys.put(root.sel, false) }
        Act { text: root.many ? "Rename " + root.sel.length + " items…" : "Rename"; cp: 0xF0455; keys: "F2"; onTriggered: Qt.callLater(root.pane.rename) }
        Act { text: "Duplicate"; cp: 0xF018F; keys: "Ctrl D"; shown: root.pane.real; onTriggered: { Ops.duplicate(root.sel); root.win.expect(root.pane); } }
        Sep {}
        Act { shown: root.one !== null && (root.one.kind === "archive" || /\.(jar|iso|cbz)$/i.test(root.one.name)); text: "Extract here"; cp: 0xF003C; onTriggered: { Ops.extract(root.sel[0], root.pane.real ? root.pane.path : root.one.where); root.win.expect(root.pane); } }
        Pop { id: zipMenu; title: "Compress"; property int cp: 0xF05C4
            Act { text: "ZIP, opens anywhere"; cp: 0xF05C4; onTriggered: { Ops.compress(root.sel, "zip"); root.win.expect(root.pane); } }
            Act { text: "7Z, smallest"; cp: 0xF05C4; onTriggered: { Ops.compress(root.sel, "7z"); root.win.expect(root.pane); } }
            Act { text: "TAR.ZST, fastest"; cp: 0xF05C4; onTriggered: { Ops.compress(root.sel, "tar.zst"); root.win.expect(root.pane); } }
        }
        Pop { id: moreMenu; title: "More"; property int cp: 0xF01D8
            Act { shown: root.one !== null && root.one.kind === "image" && Sys.niri; text: "Use as wallpaper"; cp: 0xF0E09; onTriggered: { Sys.wallpaper(root.sel[0]); root.win.toast("Wallpaper changed"); } }
            Act { shown: root.one !== null && root.one.isDir; text: root.win?.pinned(root.sel[0]) ? "Unpin from sidebar" : "Pin to sidebar"; cp: 0xF0403; onTriggered: root.win.pin(root.sel[0]) }
            Act { shown: root.one !== null && root.one.isDir; text: "Terminal here"; cp: 0xF018D; onTriggered: Sys.terminal(root.sel[0]) }
            Act { text: root.many ? "Copy locations" : "Copy location"; cp: 0xF0337; onTriggered: { Sys.putText(root.sel.join("\n")); root.win.toast("Location copied"); } }
        }
        Act { text: "Details"; cp: 0xF02FD; keys: "Alt Enter"; onTriggered: root.win.props(root.sel) }
        Sep {}
        Act { text: "Move to trash"; cp: 0xF01B4; keys: "Del"; danger: true; onTriggered: root.pane.remove(false) }
    }
    Pop {
        id: empty
        Act { text: "New folder"; cp: 0xF0257; enabled: root.pane.writable; onTriggered: root.pane.make(true) }
        Act { text: "New text file"; cp: 0xF0752; enabled: root.pane.writable; onTriggered: root.pane.make(false) }
        Act { text: "Paste"; cp: 0xF0192; keys: "Ctrl V"; enabled: root.pane.writable && Sys.canPaste; onTriggered: root.pane.paste() }
        Act { text: "Undo " + Ops.undoLabel.toLowerCase(); cp: 0xF054C; keys: "Ctrl Z"; shown: Ops.undoLabel !== ""; onTriggered: Ops.undo() }
        Sep {}
        Act { text: "Select all"; cp: 0xF0486; keys: "Ctrl A"; onTriggered: root.pane.model.selectAll() }
        Act { text: "Terminal here"; cp: 0xF018D; enabled: root.pane.real; onTriggered: Sys.terminal(root.pane.path) }
        Act { text: root.win?.pinned(root.pane.path) ? "Unpin from sidebar" : "Pin to sidebar"; cp: 0xF0403; enabled: root.pane.real; onTriggered: root.win.pin(root.pane.path) }
        Act { text: "Details"; cp: 0xF02FD; enabled: root.pane.real; onTriggered: root.win.props([root.pane.path]) }
    }
    Pop { id: binned
        Act { text: "Put back"; cp: 0xF0819; onTriggered: root.pane.restore(false) }
        Act { text: "Delete for good"; cp: 0xF01B4; danger: true; onTriggered: root.pane.remove(true) }
    }
    Pop { id: bin
        Act { text: "Select all"; cp: 0xF0486; onTriggered: root.pane.model.selectAll() }
        Act { text: "Empty trash"; cp: 0xF01B4; danger: true; enabled: root.pane.model.count > 0; onTriggered: root.win.emptyTrash() }
    }
}
