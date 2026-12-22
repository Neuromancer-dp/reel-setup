import QtQuick
import qs
import qs.parts

FocusScope {
    focus: true
    Txt { id: ti; text: "Hold Super and press"; font.pixelSize: Theme.title; weight: 720; round: 100; x: 10; y: 4 }
    Row {
        anchors { top: ti.bottom; topMargin: 18; left: parent.left; right: parent.right; leftMargin: 10 }
        spacing: 26
        Repeater {
            model: Keymap.groups
            Column {
                required property var modelData
                width: 303; spacing: 6
                Txt { text: modelData[0]; color: Theme.accent; weight: 680; bottomPadding: 4 }
                Repeater {
                    model: modelData[1]
                    Item {
                        required property var modelData
                        width: 303; height: 34
                        Rectangle { id: key; width: Math.max(34, kt.implicitWidth + 18); height: 30; radius: Theme.r(10); color: Theme.card; Txt { id: kt; anchors.centerIn: parent; text: modelData[0]; weight: 680; font.pixelSize: 13 } }
                        Txt { anchors { left: key.right; leftMargin: 12; right: parent.right; verticalCenter: key.verticalCenter } text: modelData[1]; color: Theme.dim }
                    }
                }
            }
        }
    }
}
