import QtQuick
import QtQuick.Shapes
import qs
// Progress ring with something in the middle
Item {
    id: r
    property real value: 0
    property real thick: 8
    property color color: Theme.accent
    property color track: Theme.alpha(Theme.text, 0.12)
    width: 72; height: 72
    Behavior on value { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
    component Arc: ShapePath {
        id: s
        property real sweep: 360
        fillColor: "transparent"; strokeWidth: r.thick; capStyle: ShapePath.RoundCap
        PathAngleArc { centerX: r.width / 2; centerY: r.height / 2; radiusX: (r.width - r.thick) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: s.sweep }
    }
    Shape {
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        Arc { strokeColor: r.track }
        Arc { strokeColor: r.color; sweep: Math.max(0.5, Math.min(1, r.value) * 360) }
    }
}
