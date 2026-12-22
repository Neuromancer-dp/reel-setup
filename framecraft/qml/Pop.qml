import QtQuick
import QtQuick.Controls.Basic
import Framecraft
// A right-click or button menu
Menu {
    id: m
    implicitWidth: 250; padding: 6; overlap: 6
    delegate: Act {}
    background: Rectangle { color: Theme.solidCard; radius: Theme.r(16); border.width: 1; border.color: Theme.alpha(Theme.line, 0.7) }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.fast } NumberAnimation { property: "scale"; from: 0.95; to: 1; duration: Theme.fast; easing.type: Easing.OutCubic } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }
}
