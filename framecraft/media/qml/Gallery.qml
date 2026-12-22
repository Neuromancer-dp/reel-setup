import QtQuick
import QtQuick.Controls.Basic
import Framecraft
import Framecraft.Media
// Pictures and videos, one after another in the folder they came from. Esc goes back.
FocusScope {
    id: g
    property var win: null
    property bool closeWindow: false
    property var list: []
    property string path: ""
    readonly property int at: list.indexOf(path)
    readonly property bool isVideo: kindOf(path) === "video"
    readonly property bool dirty: pic.doc.dirty
    readonly property string title: path.split("/").pop()
    property var then: null                 // what to do once the unsaved question is answered
    signal closed()
    visible: opacity > 0
    opacity: 0
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }

    function kindOf(p) { return /\.(mp4|mkv|webm|mov|avi|m4v|wmv|flv|mpg|mpeg|ts|3gp|ogv)$/i.test(p) ? "video" : "image"; }
    function open(p) { list = pic.doc.siblings(p); if (!list.includes(p)) list = [p]; path = ""; show(p, true); opacity = 1; }
    function show(p, force) {
        if (!force && pic.doc.dirty) { then = () => show(p, true); leave.open(); return; }
        path = p;
        if (isVideo) { pic.doc.release(); vid.active = true; vid.item.open(p); vid.item.forceActiveFocus(); }
        else { if (vid.item) vid.item.stop(); pic.open(p); pic.forceActiveFocus(); }
    }
    function step(d) { const i = at + d; if (i >= 0 && i < list.length) show(list[i]); }
    function close(force) {
        if (!force && pic.doc.dirty) { then = () => close(true); leave.open(); return; }
        if (vid.item) { vid.item.stop(); vid.item.full(false); }
        opacity = 0; closed(); later.restart();
        if (closeWindow) Qt.callLater(() => win.close());
    }
    function toast(t, bad) { win.toast(t, bad); }
    // gone from the folder: the next one shows instead
    function gone(p) { const i = list.indexOf(p); list = list.filter(x => x !== p); if (!list.length) close(true); else show(list[Math.min(i, list.length - 1)], true); }

    // once it has faded out, the picture and the player are let go
    Timer { id: later; interval: 400; onTriggered: if (!g.visible) { if (pic.doc.busy) restart(); else { pic.doc.release(); vid.active = false; } } }

    Rectangle { anchors.fill: parent; color: g.isVideo ? "#000000" : Theme.bg }
    ImagePane { id: pic; gal: g; anchors.fill: parent; visible: !g.isVideo }
    Loader { id: vid; active: false; anchors.fill: parent; visible: g.isVideo; sourceComponent: VideoPane { gal: g } }

    Sheet {
        id: leave; title: "Save the changes to “" + pic.doc.name + "”?"
        Txt { width: parent.width; wrapMode: Text.Wrap; color: Theme.dim; text: pic.doc.writable ? "The picture as it is now goes to the trash, so it can be brought back." : "This kind of file can't be changed, so a copy is made." }
        buttons: [
            Btn { label: "Don't save"; onClicked: { leave.close(); pic.doc.revert(); const t = g.then; g.then = null; if (t) t(); } },
            Btn { label: "Cancel"; onClicked: { leave.close(); g.then = null; } },
            Btn { label: "Save"; on: true; onClicked: { leave.close(); pic.saveThen(g.then); g.then = null; } }
        ]
    }
}
