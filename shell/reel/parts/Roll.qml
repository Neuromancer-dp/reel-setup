import QtQuick
import qs
// Text whose changed characters roll upwards
Row {
    id: r
    property string text: ""
    property int px: 17
    property int weight: 750
    property color color: Theme.text
    Repeater {
        model: r.text.length
        Item {
            id: cell
            required property int index
            readonly property string ch: r.text.charAt(index)
            property string shown: ch
            property string old: ""
            width: now.implicitWidth; height: r.px * 1.3
            clip: true
            onChChanged: { old = shown; shown = ch; roll.restart(); }
            property real t: 1
            NumberAnimation { id: roll; target: cell; property: "t"; from: 0; to: 1; duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring }
            Txt { id: now; text: cell.shown; font.pixelSize: r.px; weight: r.weight; round: 100; color: r.color; height: parent.height; y: parent.height * (1 - cell.t) }
            Txt { text: cell.old; visible: cell.t < 1; font.pixelSize: r.px; weight: r.weight; round: 100; color: r.color; height: parent.height; y: -parent.height * cell.t }
        }
    }
}
