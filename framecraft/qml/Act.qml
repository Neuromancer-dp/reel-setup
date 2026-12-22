import QtQuick
import QtQuick.Controls.Basic
import Framecraft
MenuItem {
    id: a
    property int cp: 0
    property string keys: ""
    property bool danger: false
    property bool shown: true
    visible: shown
    height: shown ? 34 : 0
    implicitHeight: 34
    leftPadding: 10; rightPadding: 10
    contentItem: Item {
        Ico { id: ic; cp: a.checkable ? (a.checked ? 0xF012C : 0) : a.cp || (a.subMenu ? a.subMenu.cp || 0 : 0); size: 17; width: 22; height: parent.height; color: a.highlighted ? Theme.inkAccent : a.danger ? Theme.bad : Theme.dim }
        Txt { anchors { left: ic.right; leftMargin: 9; right: k.left } height: parent.height; text: a.text; weight: 520; color: a.highlighted ? Theme.inkAccent : a.danger ? Theme.bad : Theme.text }
        Txt { id: k; anchors.right: parent.right; height: parent.height; text: a.keys; font.pixelSize: Theme.small; color: a.highlighted ? Theme.inkAccent : Theme.faint }
    }
    arrow: Ico { visible: a.subMenu !== null; cp: 0xF0142; size: 17; x: a.width - width - 8; height: a.height; color: a.highlighted ? Theme.inkAccent : Theme.dim }
    indicator: null
    opacity: enabled ? 1 : 0.4
    background: Rectangle { radius: Theme.r(11); color: a.highlighted ? Theme.accent : "transparent" }
}
