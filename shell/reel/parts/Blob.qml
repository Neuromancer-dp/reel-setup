import QtQuick
import QtQuick.Shapes
import qs
// Soft scalloped shape: 0 lobes is a circle, 4 a clover, 8 a flower, 12 a cookie
Item {
    id: b
    property int lobes: 12
    property real depth: 0.05
    property real turn: 0            // degrees
    property color color: Theme.accent
    // anime mode turns every scalloped shape into a cherry blossom
    readonly property bool blossom: Anime.on && lobes > 0 && depth > 0.03
    readonly property var pts: {
        let n = 200, out = [], rx = width / 2, ry = height / 2, a0 = turn * Math.PI / 180;
        for (let i = 0; i <= n; i++) {
            let a = i / n * Math.PI * 2, k = 1 - 2 * depth * (1 - Math.pow((Math.cos(lobes * (a - a0)) + 1.0001) / 2.0001, 0.62));
            if (blossom) {
                let s = (Math.cos(5 * (a - a0)) + 1.0001) / 2.0001;      // 1 at a petal's tip
                k = 1 - 0.25 * (1 - Math.pow(s, 0.55)) - 0.075 * Math.pow(s, 26);
            }
            out.push(Qt.point(rx + rx * k * Math.sin(a), ry - ry * k * Math.cos(a)));
        }
        return out;
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath { strokeWidth: -1; fillColor: b.color; PathPolyline { path: b.pts } }
    }
}
