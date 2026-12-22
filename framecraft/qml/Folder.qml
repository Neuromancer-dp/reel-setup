import QtQuick
import Framecraft
// A soft two-layer folder in the theme's colours
Item {
    id: f
    property int glyph: 0
    property bool open: false
    readonly property color behind: Theme.surface.hslLightness > 0.5 ? Qt.darker(Theme.accent, 1.35) : Theme.accentSoft
    readonly property real w: width
    readonly property real h: height
    readonly property real q: Math.min(w * 0.11, Theme.r(w * 0.09))
    Rectangle { x: 0; y: f.h * 0.12; width: f.w * 0.46; height: f.h * 0.4; radius: f.q; color: f.behind }
    Rectangle { x: 0; y: f.h * 0.21; width: f.w; height: f.h * 0.5; radius: f.q; color: f.behind }
    Rectangle {
        x: 0; width: f.w; y: f.h * (f.open ? 0.42 : 0.31); height: f.h * 0.88 - y; radius: f.q
        gradient: Gradient { GradientStop { position: 0; color: Qt.lighter(Theme.accent, 1.06) } GradientStop { position: 1; color: Qt.tint(Theme.accent, Theme.alpha(Theme.accentSoft, 0.3)) } }
        Behavior on y { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
        Ico { anchors.centerIn: parent; cp: f.glyph; visible: f.glyph > 0; size: f.w * 0.3; color: Theme.alpha(Theme.inkAccent, 0.55) }
    }
}
