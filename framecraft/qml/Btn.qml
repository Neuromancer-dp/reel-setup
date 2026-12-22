import QtQuick
import Framecraft
Rectangle {
    id: b
    property int icon: 0
    property string label: ""
    property string tip: ""
    property bool on: false
    property bool plain: false
    property int iconSize: 18
    property int turn: 0
    property color tint: Theme.accent
    property color ink: tint === Theme.bad ? Theme.inkBad : Theme.inkAccent
    signal clicked(var mouse)
    implicitHeight: 36
    implicitWidth: label === "" ? implicitHeight : row.implicitWidth + 28
    radius: Theme.r(area.pressed ? Math.min(12, height / 2) : height / 2)
    color: on ? tint : area.containsMouse || activeFocus ? Theme.cardHi : plain ? Theme.alpha(Theme.cardHi, 0) : Theme.card
    scale: area.pressed ? 0.94 : 1
    opacity: enabled ? 1 : 0.35
    Accessible.role: Accessible.Button
    Accessible.name: label || tip
    Keys.onReturnPressed: b.clicked(null)
    Keys.onEnterPressed: b.clicked(null)
    Behavior on radius { NumberAnimation { duration: Theme.fast } }
    Behavior on color { ColorAnimation { duration: Theme.fast } }
    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7
        Ico { visible: b.icon > 0; cp: b.icon; size: b.iconSize; rotation: b.turn; color: b.on ? b.ink : Theme.text; anchors.verticalCenter: parent.verticalCenter }
        Txt { visible: b.label !== ""; text: b.label; weight: 600; color: b.on ? b.ink : Theme.text; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: (m) => b.clicked(m) }
    Tip { visible: b.tip !== "" && area.containsMouse && !area.pressed; text: b.tip; y: b.height + 6 }
}
