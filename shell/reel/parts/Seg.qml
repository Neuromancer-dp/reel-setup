import QtQuick
import qs
// Pick one of a few. options: [[value, label], ...]
Row {
    id: s
    property var options: []
    property var value
    signal picked(var v)
    spacing: 4
    Repeater {
        model: s.options
        Rectangle {
            id: o
            required property var modelData
            readonly property bool on: s.value === modelData[0]
            width: tx.implicitWidth + 28; height: 36; radius: Theme.r(on ? 18 : 10)
            color: on ? Theme.accent : ma.containsMouse ? Theme.cardHi : Theme.alpha(Theme.cardHi, 0.55)
            Behavior on radius { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Txt { id: tx; anchors.centerIn: parent; text: o.modelData[1]; weight: 620; font.pixelSize: 13; color: o.on ? Theme.inkAccent : Theme.text }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: s.picked(o.modelData[0]) }
        }
    }
}
