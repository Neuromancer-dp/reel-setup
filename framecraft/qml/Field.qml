import QtQuick
import Framecraft
Rectangle {
    id: f
    property alias text: input.text
    property alias input: input
    property string hint: ""
    property int icon: 0
    property bool clearable: false
    signal accepted()
    signal edited()
    implicitHeight: 36; implicitWidth: 220
    radius: Theme.r(height / 2)
    color: Theme.card
    border.width: input.activeFocus ? 2 : 0; border.color: Theme.accent
    Ico { id: ic; visible: f.icon > 0; cp: f.icon; size: 17; x: 13; height: parent.height; color: input.activeFocus ? Theme.accent : Theme.dim }
    TextInput {
        id: input
        anchors { left: parent.left; right: parent.right; leftMargin: f.icon ? 38 : 16; rightMargin: f.clearable ? 34 : 16; verticalCenter: parent.verticalCenter }
        color: Theme.text; selectionColor: Theme.accent; selectedTextColor: Theme.inkAccent
        font.family: Theme.font; font.pixelSize: Theme.body; clip: true; selectByMouse: true
        onAccepted: f.accepted()
        onTextEdited: f.edited()
        Txt { anchors.fill: parent; text: f.hint; color: Theme.faint; visible: input.text === "" }
    }
    Btn { visible: f.clearable && input.text !== ""; plain: true; icon: 0xF0156; iconSize: 14; implicitHeight: 26; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } onClicked: { input.text = ""; f.edited(); } }
}
