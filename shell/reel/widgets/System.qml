import QtQuick
import qs
import qs.parts
Panel {
    id: w
    implicitWidth: 340; implicitHeight: 236
    component Dial: Column {
        property real v: 0
        property string name: ""
        property string val: ""
        property color tint: Theme.accent
        spacing: 6
        Ring { width: 84; height: 84; value: parent.v; color: parent.tint; Txt { anchors.centerIn: parent; text: parent.parent.val; font.pixelSize: 19; weight: 740; round: 100 } }
        Txt { text: parent.name; color: Theme.dim; font.pixelSize: 12; anchors.horizontalCenter: parent.horizontalCenter }
    }
    Row { x: 22; y: 20; spacing: 22
        Dial { v: Stats.d.cpu; name: "Processor"; val: Math.round(Stats.d.cpu * 100) + "%" }
        Dial { v: Stats.d.mem; name: Stats.d.used.toFixed(1) + " of " + Math.round(Stats.d.total) + " GB"; val: Math.round(Stats.d.mem * 100) + "%"; tint: Theme.warm }
        Dial { v: Stats.d.temp / 100; name: "Temperature"; val: Math.round(Stats.d.temp) + "°"; tint: Stats.d.temp > 85 ? Theme.bad : Theme.text } }
    Column { x: 24; y: 142; width: parent.width - 48; spacing: 1
        Repeater { model: 3; Item { required property int index; readonly property var t: Stats.d.top[index]; width: parent.width; height: 20
            Txt { width: parent.width - 60; text: parent.t ? parent.t[0] : ""; font.pixelSize: 13 } Txt { anchors.right: parent.right; text: parent.t ? parent.t[1].toFixed(1) + "%" : ""; font.pixelSize: 13; color: Theme.dim } } }
        Txt { topPadding: 3; text: "↓ " + Stats.rate(Stats.d.down) + "   ↑ " + Stats.rate(Stats.d.up); font.pixelSize: 12; color: Theme.accent } }
}
