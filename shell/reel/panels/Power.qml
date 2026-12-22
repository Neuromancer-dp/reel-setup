import QtQuick
import Quickshell
import qs
import qs.parts

FocusScope {
    id: root
    focus: true
    property int cur: 0
    property int armed: -1       // restart and power off ask for a second press
    function opened() { cur = 0; armed = -1; }
    readonly property var acts: [
        ["Lock", 0xF033E, false, [Quickshell.shellPath("scripts/lock.sh")]],
        ["Sleep", 0xF0594, false, ["systemctl", "suspend"]],
        ["Log out", 0xF0343, true, ["niri", "msg", "action", "quit", "--skip-confirmation"]],
        ["Restart", 0xF0709, true, ["systemctl", "reboot"]],
        ["Power off", 0xF0425, true, ["systemctl", "poweroff"]]]
    function go(i) {
        cur = i;
        if (acts[i][2] && armed !== i) { armed = i; disarm.restart(); return; }
        Ui.close();
        Quickshell.execDetached(acts[i][3]);
    }
    Timer { id: disarm; interval: 3500; onTriggered: root.armed = -1 }
    Keys.onLeftPressed: { cur = (cur + 4) % 5; armed = -1; }
    Keys.onRightPressed: { cur = (cur + 1) % 5; armed = -1; }
    Keys.onReturnPressed: go(cur)
    Row {
        anchors.centerIn: parent; spacing: 12
        Repeater {
            model: root.acts
            Rectangle {
                id: b
                required property var modelData
                required property int index
                readonly property bool sel: root.cur === index
                readonly property bool hot: root.armed === index
                width: 108; height: 128; radius: Theme.r(sel ? 26 : 40)
                color: hot ? Theme.bad : sel ? Theme.accent : Theme.card
                Behavior on radius { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                Behavior on color { ColorAnimation { duration: 160 } }
                readonly property color ink: hot ? Theme.inkBad : sel ? Theme.inkAccent : Theme.text
                Column {
                    anchors.centerIn: parent; spacing: 12
                    Ico { cp: b.modelData[1]; size: 30; color: b.ink; anchors.horizontalCenter: parent.horizontalCenter }
                    Txt { text: b.hot ? "Press again" : b.modelData[0]; weight: 650; color: b.ink; anchors.horizontalCenter: parent.horizontalCenter }
                    Txt { visible: Anime.text; text: b.hot ? "ほんとに？" : ["ロック", "おやすみ", "またね", "もう一回", "お疲れさま"][b.index]; font.pixelSize: 12; color: b.ink; opacity: 0.8; anchors.horizontalCenter: parent.horizontalCenter }
                }
                MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: root.cur = b.index; onClicked: root.go(b.index) }
            }
        }
    }
}
