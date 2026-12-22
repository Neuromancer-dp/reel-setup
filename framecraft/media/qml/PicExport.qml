import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Framecraft
import Framecraft.Media
// Save a copy: another kind of file, smaller, or somewhere else
Sheet {
    id: pe
    required property var doc
    property string kind: "jpg"
    property int longest: 0
    property string folder: ""
    title: "Save a copy"
    wide: 520
    readonly property var kinds: [{ k: "jpg", n: "JPG", d: "Photos, small" }, { k: "png", n: "PNG", d: "Sharp, see-through" }, { k: "webp", n: "WebP", d: "Small, for the web" }, { k: "avif", n: "AVIF", d: "Smallest" }].filter(c => doc.canWrite(c.k))
    function show() {
        const p = doc.path, ext = p.split(".").pop().toLowerCase();
        kind = ["png", "webp", "avif"].includes(ext) ? ext : "jpg";
        folder = p.slice(0, p.lastIndexOf("/")); longest = 0; quality.value = 88;
        const base = doc.name.replace(/\.[^.]+$/, "");
        name.text = doc.freeName(folder, base + " (copy)", "." + kind).split("/").pop();
        open(); name.input.forceActiveFocus(); name.input.select(0, name.text.lastIndexOf("."));
    }
    function setKind(k) { kind = k; name.text = name.text.replace(/\.[^.]*$/, "") + "." + k; }
    Grid {
        columns: 4; spacing: 8; width: parent.width
        Repeater {
            model: pe.kinds
            Rectangle {
                required property var modelData
                width: (pe.availableWidth - 24) / 4; height: 64; radius: Theme.r(16)
                color: pe.kind === modelData.k ? Theme.accent : ka.containsMouse ? Theme.cardHi : Theme.card
                Column { anchors.centerIn: parent; spacing: 2
                    Txt { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.n; weight: 700; color: pe.kind === modelData.k ? Theme.inkAccent : Theme.text }
                    Txt { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.d; font.pixelSize: 11; color: pe.kind === modelData.k ? Theme.inkAccent : Theme.dim } }
                MouseArea { id: ka; anchors.fill: parent; hoverEnabled: true; onClicked: pe.setKind(modelData.k) }
            }
        }
    }
    Item { width: parent.width; height: 34; visible: pe.kind !== "png"
        Txt { id: ql; text: "Quality"; anchors.verticalCenter: parent.verticalCenter; width: 70 }
        Slider { id: quality; anchors { left: ql.right; right: qv.left; rightMargin: 8; verticalCenter: parent.verticalCenter } from: 40; to: 100; stepSize: 1; value: 88
            background: Rectangle { x: quality.leftPadding; y: quality.topPadding + quality.availableHeight / 2 - 2; width: quality.availableWidth; height: 4; radius: 2; color: Theme.cardHi; Rectangle { width: quality.visualPosition * parent.width; height: 4; radius: 2; color: Theme.accent } }
            handle: Rectangle { x: quality.leftPadding + quality.visualPosition * (quality.availableWidth - width); y: quality.topPadding + quality.availableHeight / 2 - 9; width: 18; height: 18; radius: 9; color: Theme.accent } }
        Txt { id: qv; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 30; horizontalAlignment: Text.AlignRight; text: quality.value; color: Theme.dim }
    }
    Row {
        spacing: 6
        Txt { text: "Size"; width: 70; height: 32 }
        Repeater {
            model: [["Full", 0], ["Large", 2560], ["Medium", 1600], ["Small", 1024]]
            Btn { required property var modelData; implicitHeight: 32; label: modelData[0]; plain: pe.longest !== modelData[1]; on: !plain; enabled: modelData[1] === 0 || Math.max(pe.doc.size.width, pe.doc.size.height) > modelData[1]
                tip: modelData[1] ? "At most " + modelData[1] + " pixels across" : pe.doc.size.width + " × " + pe.doc.size.height; onClicked: pe.longest = modelData[1] }
        }
    }
    Field { id: name; width: parent.width; hint: "Name"; onAccepted: go.clicked(null) }
    Item { width: parent.width; height: 32
        Txt { anchors { left: parent.left; right: ch.left; rightMargin: 8; verticalCenter: parent.verticalCenter } color: Theme.dim; elide: Text.ElideMiddle; text: "In " + pe.folder.replace(/^\/home\/[^/]+/, "~") }
        Btn { id: ch; anchors.right: parent.right; implicitHeight: 32; label: "Change"; plain: true; onClicked: pick.open() }
    }
    FolderDialog { id: pick; currentFolder: "file://" + pe.folder; onAccepted: pe.folder = Sys.local([selectedFolder])[0] }
    buttons: [
        Btn { label: "Cancel"; onClicked: pe.close() },
        Btn { id: go; label: "Save"; on: true; enabled: name.text.trim() !== ""
            onClicked: { let n = name.text.trim(); if (!/\.[a-z0-9]+$/i.test(n)) n += "." + pe.kind; pe.close(); pe.doc.saveAs(pe.folder + "/" + n, quality.value, pe.longest); } }
    ]
}
