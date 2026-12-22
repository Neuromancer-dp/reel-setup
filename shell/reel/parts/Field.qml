import QtQuick
import qs
Rectangle {
    id: f
    property alias text: input.text
    property alias input: input
    property string hint: ""
    property int icon: 0xF0349
    property bool password: false
    signal accepted()
    implicitHeight: 48
    radius: Theme.r(18)
    color: Theme.card
    Ico { id: ic; cp: f.icon; x: 16; height: parent.height; color: Theme.accent }
    TextInput {
        id: input
        anchors { left: ic.right; right: parent.right; leftMargin: 12; rightMargin: 16; verticalCenter: parent.verticalCenter }
        color: Theme.text; selectionColor: Theme.accent; selectedTextColor: Theme.inkAccent
        font.family: Theme.font; font.pixelSize: 16; clip: true; selectByMouse: true
        echoMode: f.password ? TextInput.Password : TextInput.Normal
        onAccepted: f.accepted()
        cursorDelegate: Rectangle { width: 2; radius: 1; color: Theme.accent; visible: input.activeFocus }
        Txt { anchors.fill: parent; text: f.hint; color: Theme.faint; font.pixelSize: 16; visible: input.text === "" }
    }
}
