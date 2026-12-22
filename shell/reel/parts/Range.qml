import QtQuick
import qs
// Slim slider with its value. Reports while dragging; the value is only saved on release.
Item {
    id: r
    property real value: 0
    property real from: 0
    property real to: 1
    property real step: 1
    property var show: v => String(v)
    signal moved(real v)
    property real live: value
    onValueChanged: if (!area.pressed) live = value
    implicitWidth: 270; implicitHeight: 36
    readonly property real f: (live - from) / (to - from)
    Item {
        id: tr
        width: parent.width - 66; height: parent.height
        Rectangle { anchors.verticalCenter: parent.verticalCenter; x: kn.x + 10; width: parent.width - x; height: 12; radius: 6; color: Theme.cardHi }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(0, kn.x - 4); height: 12; radius: 6; color: Theme.accent }
        Rectangle { id: kn; x: (parent.width - width) * r.f; anchors.verticalCenter: parent.verticalCenter; width: area.pressed ? 4 : 6; height: area.pressed ? 32 : 26; radius: 3; color: Theme.accent; Behavior on height { NumberAnimation { duration: 120 } } }
        MouseArea {
            id: area
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
            function at(x) { let v = r.from + Math.max(0, Math.min(1, x / width)) * (r.to - r.from); return Math.round(Math.round(v / r.step) * r.step * 1000) / 1000; }
            onPressed: (m) => r.live = at(m.x)
            onPositionChanged: (m) => r.live = at(m.x)
            onReleased: r.moved(r.live)
        }
    }
    Txt { anchors.right: parent.right; height: parent.height; width: 58; horizontalAlignment: Text.AlignRight; text: r.show(r.live); weight: 650; font.pixelSize: 13; color: Theme.dim }
}
