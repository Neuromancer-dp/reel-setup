import QtQuick
import qs
Rectangle {
    id: t
    property bool on: false
    signal toggled(bool v)
    implicitWidth: 54; implicitHeight: 32; radius: Theme.r(16)
    color: on ? Theme.accent : Theme.cardHi
    Behavior on color { ColorAnimation { duration: Theme.fast } }
    Rectangle {
        readonly property int d: area.pressed ? 26 : t.on ? 24 : 18
        width: d; height: d; radius: Theme.r(d / 2)
        x: t.on ? parent.width - width - 4 : 16 - width / 2; anchors.verticalCenter: parent.verticalCenter
        color: t.on ? Theme.inkAccent : Theme.faint
        Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
        Behavior on width { NumberAnimation { duration: 160 } }
        Behavior on height { NumberAnimation { duration: 160 } }
        Ico { anchors.centerIn: parent; cp: 0xF012C; size: 14; color: Theme.accent; visible: t.on }
    }
    MouseArea { id: area; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: t.toggled(!t.on) }
}
