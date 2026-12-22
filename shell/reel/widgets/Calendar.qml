import QtQuick
import qs
import qs.parts
Panel {
    id: w
    implicitWidth: 300; implicitHeight: 290
    readonly property date first: new Date(Ui.now.getFullYear(), Ui.now.getMonth(), 1)
    readonly property int lead: (first.getDay() + 6) % 7
    readonly property int days: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
    MouseArea { anchors.fill: parent; onClicked: Ui.open("today") }
    Txt { x: 24; y: 16; text: Qt.formatDate(Ui.now, "MMMM"); font.pixelSize: 22; weight: 740; round: 100; color: Theme.accent }
    Grid { x: 17; y: 54; columns: 7
        Repeater { model: ["M", "T", "W", "T", "F", "S", "S"]; Txt { required property string modelData; width: 38; height: 24; horizontalAlignment: Text.AlignHCenter; text: modelData; font.pixelSize: 12; color: Theme.faint } }
        Repeater { model: w.lead + w.days
            Item { required property int index; readonly property int d: index - w.lead + 1; readonly property bool now: d === Ui.now.getDate(); width: 38; height: 32
                Blob { anchors.centerIn: parent; width: 34; height: 34; lobes: 8; depth: 0.07; visible: parent.now }
                Txt { anchors.centerIn: parent; visible: parent.d > 0; text: parent.d; font.pixelSize: 13; weight: parent.now ? 780 : 500; color: parent.now ? Theme.inkAccent : parent.d < Ui.now.getDate() ? Theme.faint : Theme.text } } } }
}
