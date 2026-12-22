import QtQuick
import qs
// Round or pill button. Squashes a little when pressed.
Rectangle {
    id: b
    property int icon: 0
    property string label: ""
    property bool on: false
    property bool plain: false
    property int iconSize: 18
    property color tint: Theme.accent
    signal clicked(var mouse)
    implicitHeight: 40
    implicitWidth: label === "" ? implicitHeight : row.implicitWidth + 30
    radius: Theme.r(area.pressed ? Math.min(14, height / 2) : height / 2)
    color: on ? tint : area.containsMouse ? Theme.cardHi : plain ? "transparent" : Theme.card
    scale: area.pressed ? 0.94 : 1
    opacity: enabled ? 1 : 0.4
    Behavior on radius { NumberAnimation { duration: Theme.fast } }
    Behavior on color { ColorAnimation { duration: Theme.fast } }
    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Ico { visible: b.icon > 0; cp: b.icon; size: b.iconSize; color: b.on ? Theme.inkAccent : Theme.text; anchors.verticalCenter: parent.verticalCenter }
        Txt { visible: b.label !== ""; text: b.label; weight: 600; color: b.on ? Theme.inkAccent : Theme.text; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (m) => b.clicked(m) }
}
