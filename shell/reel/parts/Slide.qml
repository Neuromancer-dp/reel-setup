import QtQuick
import qs
// Fat slider with the icon inside the filled part.
Item {
    id: s
    property real value: 0
    property int icon: 0
    property bool muted: false
    signal moved(real v)
    signal iconClicked()
    implicitHeight: 44
    Rectangle { anchors.fill: parent; radius: Theme.r(16); color: Theme.card }
    Rectangle {
        width: Math.max(44, parent.width * Math.min(1, s.value)); height: parent.height; radius: Theme.r(16)
        color: s.muted ? Theme.cardHi : Theme.accent
        Behavior on width { enabled: !area.pressed; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }
    Ico { cp: s.icon; width: 44; height: 44; color: s.muted ? Theme.text : Theme.inkAccent }
    Txt { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: Math.round(s.value * 100); weight: 650; font.pixelSize: Theme.small; color: s.value > 0.92 && !s.muted ? Theme.inkAccent : Theme.dim }
    MouseArea {
        id: area
        anchors.fill: parent
        property bool onIcon: false
        function set(x) { s.moved(Math.max(0, Math.min(1, x / width))); }
        onPressed: (m) => { onIcon = m.x < 40 && s.value > 0.12; if (!onIcon) set(m.x); }
        onPositionChanged: (m) => { if (onIcon && Math.abs(m.x - 22) > 24) onIcon = false; if (!onIcon) set(m.x); }
        onReleased: if (onIcon) s.iconClicked()
        onWheel: (w) => s.moved(Math.max(0, Math.min(1, s.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}
