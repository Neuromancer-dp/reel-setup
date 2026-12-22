import QtQuick
import QtQuick.Controls.Basic
import Framecraft
// The one kind of dialog
Popup {
    id: s
    property string title
    default property alias body: hold.data
    property alias buttons: foot.data
    property real wide: 440
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(wide, (parent ? parent.width : wide) - 40)
    modal: true; focus: true; padding: 22
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle { color: Theme.alpha(Theme.bg, 0.6) }
    background: Rectangle { color: Theme.solidCard; radius: Theme.r(26) }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.fast } NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Theme.normal; easing.type: Easing.OutCubic } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 90 } }
    contentItem: Column {
        spacing: 16
        Txt { width: parent.width; text: s.title; heading: true; font.pixelSize: 19; weight: 680; wrapMode: Text.Wrap; maximumLineCount: 4 }
        Column { id: hold; width: parent.width; spacing: 12 }
        Row { id: foot; anchors.right: parent.right; spacing: 8 }
    }
}
