import QtQuick
import qs
import qs.parts
Panel {
    id: w
    implicitWidth: 340; implicitHeight: 128
    MouseArea { anchors.fill: parent; onClicked: Ui.open("phone") }
    Ring {
        id: ring; x: 18; y: 20; width: 88; height: 88; thick: 9; value: Mobile.charge / 100
        color: Mobile.d.charging ? Theme.warm : Mobile.charge <= 15 && Mobile.here ? Theme.bad : Theme.accent
        Ico { anchors.centerIn: parent; cp: Mobile.d.charging ? 0xF0241 : 0xF011C; size: 32; color: Mobile.here ? Theme.text : Theme.faint }
    }
    Column {
        anchors { left: ring.right; leftMargin: 18; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 3
        Txt { width: parent.width; text: Mobile.d.name || "No phone yet"; font.pixelSize: 16; weight: 700; round: 100 }
        Txt { width: parent.width; color: Theme.dim; text: Mobile.said || (Mobile.here ? Mobile.charge + "%" + (Mobile.notes.length ? ", " + Mobile.notes.length + " new" : "") : "Not nearby") }
        Row { spacing: 6; topPadding: 6; visible: Mobile.here
            Btn { implicitHeight: 34; icon: 0xF048A; onClicked: Mobile.pickFiles() }
            Btn { implicitHeight: 34; icon: 0xF0147; onClicked: Mobile.send({ do: "clipboard" }) }
            Btn { implicitHeight: 34; icon: 0xF009E; onClicked: Mobile.ring() } }
    }
}
