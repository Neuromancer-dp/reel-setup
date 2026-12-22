import QtQuick
import Framecraft
// The picture for a file: a thumbnail when it has one, otherwise a card with its icon
Item {
    id: p
    property string path; property string kind; property real mtime; property bool isLink: false
    property int ask: 256
    property bool hot: false
    readonly property bool can: kind === "image" || kind === "video" || kind === "pdf" || kind === "audio"
    readonly property bool got: can && img.status === Image.Ready
    readonly property bool tiny: width < 40
    readonly property var special: Sys.places().find(x => x.path === path)
    Folder { visible: p.kind === "folder"; anchors.fill: parent; open: p.hot; glyph: p.special ? Theme.placeIcons[p.special.icon] : 0 }
    Rectangle {
        visible: p.kind !== "folder" && !p.got && !p.tiny
        anchors.centerIn: parent; width: parent.width * 0.74; height: parent.height * 0.88; radius: Theme.r(width * 0.13)
        color: Qt.tint(Theme.solidCard, Theme.alpha(Theme.tint(p.kind), 0.16)); border.width: 1; border.color: Theme.alpha(Theme.tint(p.kind), 0.25)
        Ico { anchors.centerIn: parent; anchors.verticalCenterOffset: ext.visible ? -parent.height * 0.08 : 0; cp: Theme.icons[p.kind] || Theme.icons.file; size: parent.width * 0.48; color: Theme.tint(p.kind) }
        Txt { id: ext; visible: text !== "" && p.width > 60; anchors { bottom: parent.bottom; bottomMargin: parent.height * 0.08; horizontalCenter: parent.horizontalCenter } width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; weight: 650; font.pixelSize: Math.max(9, Math.min(13, p.width * 0.11)); color: Theme.tint(p.kind); text: { const n = p.path.split("/").pop(), i = n.lastIndexOf("."); return i > 0 && n.length - i < 9 ? n.slice(i + 1).toUpperCase() : ""; } }
    }
    Ico { visible: p.tiny && p.kind !== "folder" && !p.got; anchors.centerIn: parent; cp: Theme.icons[p.kind] || Theme.icons.file; size: parent.width * 0.85; color: Theme.tint(p.kind) }
    Image {
        id: img
        anchors.fill: parent
        source: p.can && p.path ? "image://thumb/" + encodeURIComponent(p.path) + "?" + p.mtime : ""
        sourceSize: Qt.size(p.ask, p.ask); fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false; smooth: true; mipmap: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Rectangle { visible: p.got && !p.tiny && p.kind !== "image"; width: 24; height: 24; radius: Theme.r(8); color: Theme.alpha(Theme.bg, 0.75); x: (img.width + img.paintedWidth) / 2 - 28; y: (img.height + img.paintedHeight) / 2 - 28; Ico { anchors.centerIn: parent; size: 14; cp: p.kind === "video" ? 0xF040A : Theme.icons[p.kind] || 0; color: Theme.text } }
    }
    Rectangle { visible: p.isLink && !p.tiny; width: 20; height: 20; radius: 10; color: Theme.solidCard; anchors { left: parent.left; bottom: parent.bottom } Ico { anchors.centerIn: parent; size: 12; cp: 0xF0337 } }
}
