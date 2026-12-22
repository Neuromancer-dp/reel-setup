import QtQuick
import qs
// Visualiser bars. `mid` grows them from the centre line instead of the bottom.
Item {
    id: v
    property color color: Theme.accent
    property bool mid: false
    property real gap: 3
    property real least: 0
    readonly property real w: (width + gap) / Music.count - gap
    Repeater {
        model: Music.count
        Rectangle {
            required property int index
            readonly property real f: Music.bars[index]
            x: index * (v.w + v.gap); width: v.w; radius: Theme.r(v.w / 2); color: v.color
            height: Math.max(v.least, f * v.height)
            y: v.mid ? (v.height - height) / 2 : v.height - height
            Behavior on height { NumberAnimation { duration: 70 } }
        }
    }
}
