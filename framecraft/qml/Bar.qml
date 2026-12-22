import QtQuick
import QtQuick.Controls.Basic
import Framecraft
ScrollBar {
    id: s
    policy: size < 1 ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
    minimumSize: 0.06; padding: 3; implicitWidth: 13
    contentItem: Rectangle { implicitWidth: 7; radius: 4; color: s.pressed ? Theme.accent : Theme.faint; opacity: s.pressed || s.hovered ? 0.9 : s.active ? 0.6 : 0.25; Behavior on opacity { NumberAnimation { duration: 150 } } }
    background: null
}
