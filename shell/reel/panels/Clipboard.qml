import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.parts

FocusScope {
    id: root
    property var items: []
    readonly property var shown: { let s = field.text.toLowerCase(); return s === "" ? items : items.filter(i => i.text.toLowerCase().indexOf(s) >= 0); }
    readonly property string pics: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/reel-clip"
    function opened() { field.text = ""; field.input.forceActiveFocus(); lister.running = true; }
    function use(i) {
        if (!i) return;
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | cliphist decode | wl-copy', "sh", i.raw]);
        Ui.close();
    }
    function drop(i) {
        if (!i) return;
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | cliphist delete', "sh", i.raw]);
        items = items.filter(x => x !== i);
    }
    Process {
        id: lister
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.items = text.split("\n").filter(l => l).slice(0, 200).map(l => {
                    let t = l.indexOf("\t"), body = l.slice(t + 1);
                    return { raw: l, id: l.slice(0, t), text: body, image: /^\[\[ binary data .*(png|jpe?g|webp|bmp|gif)/.test(body) };
                });
                list.currentIndex = 0;
                let im = root.items.filter(i => i.image).slice(0, 30);
                dec.command = ["sh", "-c", 'mkdir -p -m 700 "$0"; for i in "$@"; do [ -s "$0/$i" ] || printf "%s\\t" "$i" | cliphist decode > "$0/$i"; done', root.pics].concat(im.map(i => i.id));
                if (im.length) dec.running = true;
            }
        }
    }
    property int decoded: 0
    Process { id: dec; onExited: root.decoded++ }

    Binding { target: Ui; property: "clipH"; value: Math.max(170, Math.min(520, 62 + list.contentHeight)) }
    ListView {
        id: list
        anchors { fill: parent; bottomMargin: 58 }
        clip: true; spacing: 4
        model: root.shown
        verticalLayoutDirection: ListView.BottomToTop
        highlightMoveDuration: 160
        highlight: Rectangle { radius: Theme.inner; color: Theme.accentSoft }
        delegate: Item {
            id: row
            required property var modelData
            readonly property bool sel: ListView.isCurrentItem
            width: ListView.view.width
            height: modelData.image ? 96 : Math.min(64, t.implicitHeight + 24)
            Rounded { visible: row.modelData.image; x: 10; y: 8; width: 150; height: 80; radius: Theme.r(12); source: row.modelData.image && root.decoded > 0 ? "file://" + root.pics + "/" + row.modelData.id : "" }
            Txt {
                id: t
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: row.modelData.image ? 174 : 16; rightMargin: 50 }
                text: row.modelData.image ? row.modelData.text.replace(/^\[\[ binary data | \]\]$/g, "") : row.modelData.text
                wrapMode: Text.Wrap; maximumLineCount: 2; color: row.sel ? Theme.inkSoft : Theme.text
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.use(row.modelData) }
            Btn { visible: row.sel; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } implicitHeight: 32; icon: 0xF01B4; iconSize: 15; plain: true; onClicked: root.drop(row.modelData) }
        }
    }
    Txt { anchors.centerIn: list; visible: root.shown.length === 0; text: root.items.length ? "No matches" : "Things you copy will show up here"; color: Theme.faint }
    Field {
        id: field
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        icon: 0xF0147; hint: "Search what you copied"
        onAccepted: root.use(root.shown[list.currentIndex])
        Keys.onUpPressed: list.incrementCurrentIndex()
        Keys.onDownPressed: list.decrementCurrentIndex()
        Keys.onPressed: (e) => { if (e.key === Qt.Key_Delete && field.text === "") { root.drop(root.shown[list.currentIndex]); e.accepted = true; } }
    }
}
