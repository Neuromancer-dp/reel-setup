import QtQuick
import qs
// Colour square and hue bar. Set color, listen to picked.
Item {
    id: k
    property color color: "#ff8fb8"
    property real h: 0
    property real s: 0
    property real v: 1
    property bool mine: false
    signal picked(string hex)
    implicitWidth: 260; implicitHeight: 190
    onColorChanged: { if (mine) return; if (color.hsvHue >= 0) h = color.hsvHue; s = color.hsvSaturation; v = color.hsvValue; }
    function send() { mine = true; picked(Anime.hex(Qt.hsva(h, s, v, 1))); mine = false; }
    Rectangle {
        id: sq
        width: parent.width; height: parent.height - 34; radius: 14; color: Qt.hsva(k.h, 1, 1, 1)
        Rectangle { anchors.fill: parent; radius: 14; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#ffffffff" } GradientStop { position: 1; color: "#00ffffff" } } }
        Rectangle { anchors.fill: parent; radius: 14; gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "#ff000000" } } }
        Rectangle { x: k.s * parent.width - 9; y: (1 - k.v) * parent.height - 9; width: 18; height: 18; radius: 9; color: k.color; border.width: 3; border.color: "#ffffff" }
        MouseArea { anchors.fill: parent; preventStealing: true; cursorShape: Qt.CrossCursor
            function go(m) { k.s = Math.max(0, Math.min(1, m.x / width)); k.v = 1 - Math.max(0, Math.min(1, m.y / height)); k.send(); }
            onPressed: (m) => go(m); onPositionChanged: (m) => go(m) }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 22; radius: 11
        gradient: Gradient { orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#ff0000" } GradientStop { position: 0.17; color: "#ffff00" } GradientStop { position: 0.33; color: "#00ff00" } GradientStop { position: 0.5; color: "#00ffff" } GradientStop { position: 0.67; color: "#0000ff" } GradientStop { position: 0.83; color: "#ff00ff" } GradientStop { position: 1; color: "#ff0000" } }
        Rectangle { x: k.h * (parent.width - 22); width: 22; height: 22; radius: 11; color: Qt.hsva(k.h, 1, 1, 1); border.width: 3; border.color: "#ffffff" }
        MouseArea { anchors.fill: parent; preventStealing: true; cursorShape: Qt.PointingHandCursor
            function go(m) { k.h = Math.max(0, Math.min(0.999, m.x / width)); k.send(); }
            onPressed: (m) => go(m); onPositionChanged: (m) => go(m) }
    }
}
