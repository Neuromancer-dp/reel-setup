import QtQuick
import Framecraft
// The crop frame over the picture, in fractions of it. Enter or Apply keeps it.
Item {
    id: cr
    required property var pane
    property real fx: 0; property real fy: 0; property real fw: 1; property real fh: 1
    property real aspect: 0                  // width / height in picture pixels; 0 is free
    readonly property real ww: width; readonly property real hh: height
    readonly property real pr: pane.doc.size.height > 0 ? pane.doc.size.width / pane.doc.size.height : 1   // the picture's own shape
    function reset() { aspect = 0; fx = 0; fy = 0; fw = 1; fh = 1; }
    // the biggest frame of this shape, kept around the middle of the current one
    function shape(a) {
        aspect = a; if (!a) return;
        const k = a / pr;   // width/height in fractions
        const cx = fx + fw / 2, cy = fy + fh / 2;
        let w = fw, h = w / k; if (h > fh) { h = fh; w = h * k; }
        if (w > 1) { w = 1; h = w / k; } if (h > 1) { h = 1; w = h * k; }
        fx = Math.max(0, Math.min(1 - w, cx - w / 2)); fy = Math.max(0, Math.min(1 - h, cy - h / 2)); fw = w; fh = h;
    }
    function apply() {
        if (fx < 0.001 && fy < 0.001 && fw > 0.999 && fh > 0.999) { pane.use("view"); return; }
        pane.doc.push({ t: "crop", x: fx, y: fy, w: fw, h: fh }); reset(); pane.use("view");
    }
    // dim outside the frame
    Rectangle { color: "#99000000"; x: 0; y: 0; width: cr.ww; height: cr.fy * cr.hh }
    Rectangle { color: "#99000000"; x: 0; y: (cr.fy + cr.fh) * cr.hh; width: cr.ww; height: cr.hh - y }
    Rectangle { color: "#99000000"; x: 0; y: cr.fy * cr.hh; width: cr.fx * cr.ww; height: cr.fh * cr.hh }
    Rectangle { color: "#99000000"; x: (cr.fx + cr.fw) * cr.ww; y: cr.fy * cr.hh; width: cr.ww - x; height: cr.fh * cr.hh }
    Item {
        id: frame
        x: cr.fx * cr.ww; y: cr.fy * cr.hh; width: cr.fw * cr.ww; height: cr.fh * cr.hh
        Rectangle { anchors.fill: parent; color: "transparent"; border.width: 2; border.color: "white" }
        // thirds, while moving
        Repeater { model: 2; Rectangle { required property int index; x: frame.width * (index + 1) / 3; width: 1; height: frame.height; color: "#88ffffff"; visible: drag.pressed || handles.busy } }
        Repeater { model: 2; Rectangle { required property int index; y: frame.height * (index + 1) / 3; height: 1; width: frame.width; color: "#88ffffff"; visible: drag.pressed || handles.busy } }
        MouseArea {
            id: drag; anchors.fill: parent; cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real sx; property real sy; property real ox; property real oy
            onPressed: (m) => { const p = mapToItem(cr, m.x, m.y); sx = p.x; sy = p.y; ox = cr.fx; oy = cr.fy; }
            onPositionChanged: (m) => { const p = mapToItem(cr, m.x, m.y); cr.fx = Math.max(0, Math.min(1 - cr.fw, ox + (p.x - sx) / cr.ww)); cr.fy = Math.max(0, Math.min(1 - cr.fh, oy + (p.y - sy) / cr.hh)); }
            onDoubleClicked: cr.apply()
        }
    }
    // corners and sides
    Item {
        id: handles; anchors.fill: parent
        property bool busy: false
        Repeater {
            model: [[0, 0], [0.5, 0], [1, 0], [1, 0.5], [1, 1], [0.5, 1], [0, 1], [0, 0.5]]
            Item {
                required property var modelData
                readonly property bool corner: modelData[0] !== 0.5 && modelData[1] !== 0.5
                width: 30; height: 30
                x: (cr.fx + cr.fw * modelData[0]) * cr.ww - 15; y: (cr.fy + cr.fh * modelData[1]) * cr.hh - 15
                visible: corner || cr.aspect === 0
                Rectangle { anchors.centerIn: parent; width: parent.corner ? 16 : (parent.modelData[1] === 0.5 ? 6 : 22); height: parent.corner ? 16 : (parent.modelData[1] === 0.5 ? 22 : 6); radius: 3; color: "white"; border.width: 1; border.color: "#55000000" }
                MouseArea {
                    anchors.fill: parent; preventStealing: true
                    cursorShape: parent.corner ? (parent.modelData[0] === parent.modelData[1] ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : (parent.modelData[0] === 0.5 ? Qt.SizeVerCursor : Qt.SizeHorCursor)
                    onPressed: handles.busy = true
                    onReleased: handles.busy = false
                    onPositionChanged: (m) => {
                        const p = mapToItem(cr, m.x, m.y), px = Math.max(0, Math.min(1, p.x / cr.ww)), py = Math.max(0, Math.min(1, p.y / cr.hh));
                        const hx = parent.modelData[0], hy = parent.modelData[1], min = 0.03;
                        let l = cr.fx, t = cr.fy, r = cr.fx + cr.fw, b = cr.fy + cr.fh;
                        if (hx === 0) l = Math.min(px, r - min); if (hx === 1) r = Math.max(px, l + min);
                        if (hy === 0) t = Math.min(py, b - min); if (hy === 1) b = Math.max(py, t + min);
                        if (cr.aspect) {   // keep the shape: the width leads, the opposite corner stays
                            const k = cr.aspect / cr.pr; let w = r - l, h = w / k;
                            if (hy === 0) t = b - h; else b = t + h;
                            if (t < 0 || b > 1) { h = hy === 0 ? b : 1 - t; h = Math.min(h, hy === 0 ? b - 0 : 1 - t); w = h * k; if (hy === 0) t = b - h; else b = t + h; if (hx === 0) l = r - w; else r = l + w; }
                            if (l < 0) { l = 0; w = r; h = w / k; if (hy === 0) t = b - h; else b = t + h; }
                            if (r > 1) { r = 1; w = 1 - l; h = w / k; if (hy === 0) t = b - h; else b = t + h; }
                        }
                        cr.fx = l; cr.fy = t; cr.fw = r - l; cr.fh = b - t;
                    }
                }
            }
        }
    }
    // shapes and turning, under the picture
    Rectangle {
        parent: cr.pane
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 }
        visible: cr.visible; z: 6
        height: 48; radius: 24; width: br.width + 16; color: Theme.alpha(Theme.solidCard, 0.95)
        Row { id: br; anchors.centerIn: parent; spacing: 4
            Repeater {
                model: [["Free", 0], ["Original", -1], ["Square", 1], ["4:3", 4 / 3], ["3:2", 3 / 2], ["16:9", 16 / 9], ["9:16", 9 / 16]]
                Btn { required property var modelData; implicitHeight: 34; label: modelData[0]
                    readonly property real want: modelData[1] === -1 ? cr.pane.doc.size.width / Math.max(1, cr.pane.doc.size.height) : modelData[1]
                    plain: Math.abs(cr.aspect - want) > 1e-4; on: !plain
                    onClicked: cr.shape(want) }
            }
            Rectangle { width: 1; height: 24; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
            Btn { plain: true; implicitHeight: 34; icon: 0xF0465; tip: "Turn left"; onClicked: cr.pane.rotate(-90) }
            Btn { plain: true; implicitHeight: 34; icon: 0xF0467; tip: "Turn right"; onClicked: cr.pane.rotate(90) }
            Btn { plain: true; implicitHeight: 34; icon: 0xF10E7; tip: "Flip sideways"; onClicked: cr.pane.flip(true) }
            Rectangle { width: 1; height: 24; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
            Btn { implicitHeight: 34; label: "Cancel"; plain: true; onClicked: { cr.reset(); cr.pane.use("view"); } }
            Btn { implicitHeight: 34; label: "Crop"; icon: 0xF012C; on: true; onClicked: cr.apply() }
        }
    }
}
