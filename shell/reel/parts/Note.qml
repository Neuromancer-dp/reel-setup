import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs
// One notification, used by the pop-ups and the Today panel
Rectangle {
    id: n
    property var note: null
    property bool hovered: hov.hovered
    signal closed()
    height: col.implicitHeight + 26
    radius: Theme.r(22)
    color: Theme.card
    HoverHandler { id: hov }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.MiddleButton; onClicked: (m) => { if (!n.note) return; if (m.button === Qt.MiddleButton) n.note.dismiss(); else Notes.activate(n.note); } }
    Rounded {
        id: pic
        x: 13; y: 13; width: 42; height: 42; radius: Theme.r(14); decode: 96
        readonly property string ico: n.note ? n.note.image || Quickshell.iconPath(n.note.appIcon || n.note.desktopEntry || "", true) : ""
        source: ico
        color: n.note && n.note.urgency === NotificationUrgency.Critical ? Theme.bad : Theme.accentSoft
        Ico { anchors.centerIn: parent; cp: 0xF009A; visible: pic.ico === ""; color: Theme.inkSoft; size: 20 }
    }
    Column {
        id: col
        anchors { left: pic.right; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 14; topMargin: 13 }
        spacing: 2
        Txt { width: parent.width - 24; text: n.note ? n.note.appName + (Anime.text && n.note.appName ? "  " + Anime.kao(n.note.summary) : "") : ""; font.pixelSize: Theme.small; color: Theme.accent; weight: 600; visible: text !== "" }
        Txt { width: parent.width - 8; text: n.note ? n.note.summary : ""; font.pixelSize: 15; weight: 650; wrapMode: Text.Wrap; maximumLineCount: 2 }
        Txt { width: parent.width; text: n.note ? n.note.body : ""; color: Theme.dim; wrapMode: Text.Wrap; maximumLineCount: 4; visible: text !== ""; textFormat: Text.StyledText }
        Flow {
            width: parent.width; spacing: 6; topPadding: 6
            visible: acts.count > 0
            Repeater {
                id: acts
                model: n.note ? n.note.actions.filter(a => a.identifier !== "default") : []
                Btn { required property var modelData; implicitHeight: 32; label: modelData.text; color: Theme.cardHi; onClicked: modelData.invoke() }
            }
        }
    }
    Btn { anchors { right: parent.right; top: parent.top; margins: 8 } implicitHeight: 26; icon: 0xF0156; iconSize: 13; plain: true; opacity: n.hovered ? 1 : 0; onClicked: { n.closed(); if (n.note) n.note.dismiss(); } }
}
