import QtQuick
import QtQuick.Controls.Basic
import Framecraft
import Framecraft.Media
// Light and colour. Moving a slider shows it at once; letting go makes it a step that undo takes back.
Column {
    id: lk
    required property var doc
    spacing: 14
    readonly property var cur: doc.look
    function val(k) { return cur[k] || 0; }
    function set(k, v, keep) { const l = Object.assign({}, cur); delete l.t; l[k] = v; doc.setLook(l, keep); }
    function preset(l) { doc.setLook(l, true); }
    Txt { text: "Light and colour"; heading: true; weight: 650; font.pixelSize: 16; topPadding: 6 }
    Flow {
        width: parent.width; spacing: 6
        Repeater {
            model: [["Original", {}], ["Vivid", { saturation: 0.35, contrast: 0.15 }], ["Warm", { warmth: 0.5, saturation: 0.1 }], ["Cool", { warmth: -0.45 }], ["Bright", { brightness: 0.3, contrast: 0.05 }], ["Moody", { brightness: -0.15, contrast: 0.25, saturation: -0.25, vignette: 0.5 }], ["Black and white", { mono: 1, contrast: 0.2 }], ["Faded", { contrast: -0.3, saturation: -0.3, brightness: 0.1 }]]
            Btn { required property var modelData; implicitHeight: 32; label: modelData[0]; onClicked: lk.preset(modelData[1]) }
        }
    }
    Repeater {
        model: [["brightness", "Light", 0xF00DF], ["contrast", "Contrast", 0xF0197], ["saturation", "Colour", 0xF03D8], ["warmth", "Warmth", 0xF050F], ["vignette", "Dark edges", 0xF02F2]]
        Column {
            required property var modelData
            width: lk.width; spacing: 2
            Item { width: parent.width; height: 22
                Ico { id: li; cp: parent.parent.modelData[2]; size: 16; color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                Txt { anchors { left: li.right; leftMargin: 8; verticalCenter: parent.verticalCenter } text: parent.parent.modelData[1] }
                Txt { anchors { right: parent.right; verticalCenter: parent.verticalCenter } font.pixelSize: Theme.small; color: Theme.dim; text: Math.round(sl.value * 100) }
            }
            Slider {
                id: sl; width: parent.width; from: parent.modelData[0] === "vignette" ? 0 : -1; to: 1; stepSize: 0.01
                value: lk.val(parent.modelData[0])
                onMoved: lk.set(parent.modelData[0], value, false)
                onPressedChanged: if (!pressed) lk.set(parent.modelData[0], value, true)
                background: Rectangle { x: sl.leftPadding; y: sl.topPadding + sl.availableHeight / 2 - 2; width: sl.availableWidth; height: 4; radius: 2; color: Theme.cardHi
                    Rectangle { x: sl.from < 0 ? Math.min(parent.width / 2, sl.visualPosition * parent.width) : 0; width: sl.from < 0 ? Math.abs(sl.visualPosition - 0.5) * parent.width : sl.visualPosition * parent.width; height: 4; radius: 2; color: Theme.accent } }
                handle: Rectangle { x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width); y: sl.topPadding + sl.availableHeight / 2 - 9; width: 18; height: 18; radius: 9; color: Theme.accent; scale: sl.pressed ? 1.15 : 1 }
                TapHandler { acceptedButtons: Qt.LeftButton; onDoubleTapped: lk.set(sl.parent.modelData[0], 0, true) }
            }
        }
    }
    Item { width: 1; height: 2 }
    Btn { label: "Reset colours"; icon: 0xF006F; enabled: Object.keys(lk.cur).filter(k => k !== "t" && lk.cur[k]).length > 0; onClicked: lk.preset({}) }
    Txt { width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Theme.small; color: Theme.faint; text: "Double-click a slider to put it back. What you draw keeps its colours." }
}
