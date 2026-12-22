import QtQuick
import qs
// One setting: name, short explanation, and a control on the right
Item {
    id: o
    property string name: ""
    property string info: ""
    default property alias control: slot.data
    width: parent ? parent.width : 0
    height: Math.max(56, tx.implicitHeight + 20)
    Column {
        id: tx
        anchors { left: parent.left; leftMargin: 20; right: slot.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
        Txt { width: parent.width; text: o.name; font.pixelSize: 15; weight: 560 }
        Txt { width: parent.width; text: o.info; visible: text !== ""; font.pixelSize: 12; color: Theme.dim; wrapMode: Text.Wrap }
    }
    Row { id: slot; anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } spacing: 8 }
}
